import 'dart:convert';
import 'dart:typed_data';

/// Real-world (Illustrator, Figma, Vite, CorelDRAW) SVG fayllarını `flutter_svg`
/// (`vector_graphics_compiler`) üçün uyğunlaşdıran köməkçi.
class SvgNormalizer {
  SvgNormalizer._();

  static final RegExp _styleTagRegex = RegExp(
    r'<style\b[^>]*>([\s\S]*?)<\/style>',
    caseSensitive: false,
  );
  static final RegExp _cdataRegex = RegExp(
    r'<!\[CDATA\[([\s\S]*?)\]\]>',
    caseSensitive: false,
  );
  static final RegExp _cssCommentRegex = RegExp(r'\/\*[\s\S]*?\*\/');
  static final RegExp _cssRuleRegex = RegExp(r'([^{}]+)\{([^{}]*)\}');
  static final RegExp _svgRootOpenTagRegex = RegExp(
    r'<svg\b([^>]*)>',
    caseSensitive: false,
  );
  static final RegExp _drawableTagRegex = RegExp(
    r'<([a-zA-Z][\w:-]*)((?:\s+[^<>]*?)?)(\/?)>',
  );

  static const Set<String> _stylableTags = {
    'svg',
    'g',
    'path',
    'rect',
    'circle',
    'ellipse',
    'line',
    'polyline',
    'polygon',
    'text',
    'tspan',
    'use',
  };

  /// SVG mətnini normalizə edir:
  /// - `<style>` CSS siniflərini/teqlərini elementlərin `style="..."` atributuna köçürür
  /// - `:root` / `--var` CSS dəyişənlərini həll edir
  /// - `pt`/`mm`/`cm`/`in`/`pc` kök ölçülərini `px`-ə çevirir
  /// - `viewBox` olduqda `%` `width`/`height`-i `viewBox` ölçülərinə çevirir
  static Uint8List normalize(Uint8List rawBytes) {
    if (rawBytes.isEmpty) return rawBytes;

    var svg = utf8.decode(rawBytes, allowMalformed: true).replaceFirst('\uFEFF', '');
    svg = _inlineCssStyles(svg);
    svg = _normalizeRootDimensions(svg);

    return Uint8List.fromList(utf8.encode(svg));
  }

  /// Brauzer-xüsusi və ya `vector_graphics`-in tam dəstəkləmədiyi SVG xüsusiyyətlərini
  /// yoxlayır (`<filter>`, `<pattern>`, `<foreignObject>`, xarici `<image>`, CSS və s.).
  static bool needsBrowserFallback(Uint8List normalizedBytes) {
    if (normalizedBytes.isEmpty) return false;
    final svg = utf8.decode(normalizedBytes, allowMalformed: true).toLowerCase();
    if (RegExp(r'<\s*(filter|pattern|foreignobject|fe[a-z]+)\b').hasMatch(svg)) {
      return true;
    }
    if (RegExp(r'@import\b|mix-blend-mode\s*:').hasMatch(svg)) {
      return true;
    }
    // Daxili `<image>` URL (http/https) və ya webp data URI
    if (RegExp(
      r'<image\b[^>]*(?:xlink:)?href\s*=\s*["\x27](?:https?:|data:image\/webp)',
    ).hasMatch(svg)) {
      return true;
    }
    // İç-içə <svg> teqləri
    if (_svgRootOpenTagRegex.allMatches(svg).length > 1) {
      return true;
    }
    return false;
  }

  /// SVG-nin `viewBox` və ya `width`/`height` nisbətini qaytarır.
  static double? extractAspectRatio(Uint8List rawBytes) {
    if (rawBytes.isEmpty) return null;
    final sampleLen = rawBytes.length > 2048 ? 2048 : rawBytes.length;
    final head = utf8.decode(rawBytes.sublist(0, sampleLen), allowMalformed: true);
    final match = _svgRootOpenTagRegex.firstMatch(head);
    if (match == null) return null;
    final attrs = match.group(1) ?? '';

    final viewBoxRaw = _readAttr(attrs, 'viewBox');
    if (viewBoxRaw != null && viewBoxRaw.trim().isNotEmpty) {
      final parts = viewBoxRaw.trim().split(RegExp(r'[ ,]+'));
      if (parts.length >= 4) {
        final w = double.tryParse(parts[2]);
        final h = double.tryParse(parts[3]);
        if (w != null && w > 0 && h != null && h > 0) {
          return w / h;
        }
      }
    }

    final wStr = _convertCssLengthToPx(_readAttr(attrs, 'width'));
    final hStr = _convertCssLengthToPx(_readAttr(attrs, 'height'));
    final w = wStr != null ? double.tryParse(wStr) : null;
    final h = hStr != null ? double.tryParse(hStr) : null;
    if (w != null && w > 0 && h != null && h > 0) {
      return w / h;
    }
    return null;
  }

  /// Əgər SVG faktiki olaraq yalnız tək raster `<image href="data:image/...;base64,...">`
  /// konteyneridirsə (məs: WebP daxil edilmiş SVG), həmin raster baytları çıxarır.
  static Uint8List? tryExtractSingleEmbeddedRaster(Uint8List rawBytes) {
    if (rawBytes.isEmpty) return null;
    final svg = utf8.decode(rawBytes, allowMalformed: true);
    if (RegExp(r'<(path|rect|circle|ellipse|polygon|polyline|line|text)\b',
            caseSensitive: false)
        .hasMatch(svg)) {
      return null;
    }

    final imageMatches = RegExp(
      r'''<image\b[^>]*(?:xlink:)?href\s*=\s*["']data:image\/(?:png|jpeg|jpg|webp|gif)[^;]*;base64,([^"']+)["']''',
      caseSensitive: false,
    ).allMatches(svg).toList();

    if (imageMatches.length != 1) return null;
    try {
      final b64 = imageMatches.first.group(1)!.replaceAll(RegExp(r'\s+'), '');
      final decoded = base64Decode(b64);
      return decoded.isEmpty ? null : decoded;
    } catch (_) {
      return null;
    }
  }

  static String _inlineCssStyles(String svg) {
    final styleMatches = _styleTagRegex.allMatches(svg).toList();
    if (styleMatches.isEmpty) return svg;

    final cssBuffer = StringBuffer();
    for (final m in styleMatches) {
      var block = m.group(1) ?? '';
      block = block.replaceAllMapped(_cdataRegex, (cm) => cm.group(1) ?? '');
      block = block.replaceAll(_cssCommentRegex, ' ');
      cssBuffer.writeln(block);
    }

    final rawCss = cssBuffer.toString();
    final cssVars = _extractCssVariables(rawCss);
    final rules = _parseCssRules(rawCss, cssVars);

    var result = svg.replaceAll(_styleTagRegex, '');
    if (rules.isEmpty) return result;

    result = result.replaceAllMapped(_drawableTagRegex, (match) {
      final fullTag = match.group(0)!;
      final tagName = match.group(1)!;
      final lowerTag = tagName.toLowerCase();
      if (!_stylableTags.contains(lowerTag)) return fullTag;

      final attrs = match.group(2) ?? '';
      final selfClose = match.group(3) ?? '';

      final id = _readAttr(attrs, 'id');
      final classes = (_readAttr(attrs, 'class') ?? '')
          .split(RegExp(r'\s+'))
          .where((c) => c.isNotEmpty)
          .toSet();

      final matchedDecls = <String, String>{};
      // Spesifiklik sırası: tag < .class < #id
      for (final specificity in const [0, 1, 2]) {
        for (final rule in rules) {
          if (rule.specificity != specificity) continue;
          if (_selectorMatches(rule.selector, lowerTag, id, classes)) {
            matchedDecls.addAll(rule.declarations);
          }
        }
      }

      if (matchedDecls.isEmpty) return fullTag;

      final existingStyle = _readAttr(attrs, 'style');
      if (existingStyle != null && existingStyle.trim().isNotEmpty) {
        matchedDecls.addAll(_parseDeclarations(existingStyle, cssVars));
      }

      final mergedStyle = matchedDecls.entries
          .map((e) => '${e.key}:${e.value}')
          .join(';');
      final updatedAttrs = _upsertAttr(attrs, 'style', mergedStyle);
      return '<$tagName$updatedAttrs$selfClose>';
    });

    return result;
  }

  static Map<String, String> _extractCssVariables(String css) {
    final vars = <String, String>{};
    for (final m in _cssRuleRegex.allMatches(css)) {
      final body = m.group(2) ?? '';
      for (final decl in body.split(';')) {
        final colon = decl.indexOf(':');
        if (colon <= 0) continue;
        final prop = decl.substring(0, colon).trim();
        if (prop.startsWith('--')) {
          vars[prop] = decl.substring(colon + 1).trim();
        }
      }
    }
    return vars;
  }

  static List<_CssRule> _parseCssRules(String css, Map<String, String> vars) {
    final rules = <_CssRule>[];
    for (final m in _cssRuleRegex.allMatches(css)) {
      final rawSelectors = (m.group(1) ?? '').trim();
      final body = (m.group(2) ?? '').trim();
      if (rawSelectors.isEmpty ||
          rawSelectors.startsWith('@') ||
          body.isEmpty) {
        continue;
      }

      final declarations = _parseDeclarations(body, vars);
      if (declarations.isEmpty) continue;

      for (final part in rawSelectors.split(',')) {
        final selector = part.trim();
        if (selector.isEmpty) continue;
        // Sadə tək selektorlar (`.cls`, `#id`, `path`, `g.cls`)
        final simple = selector.split(RegExp(r'\s+')).last;
        final specificity = simple.contains('#')
            ? 2
            : (simple.contains('.') ? 1 : 0);
        rules.add(
          _CssRule(
            selector: simple,
            specificity: specificity,
            declarations: declarations,
          ),
        );
      }
    }
    return rules;
  }

  static Map<String, String> _parseDeclarations(
    String body,
    Map<String, String> vars,
  ) {
    final map = <String, String>{};
    for (final part in body.split(';')) {
      final colon = part.indexOf(':');
      if (colon <= 0) continue;
      final prop = part.substring(0, colon).trim().toLowerCase();
      var val = part.substring(colon + 1).trim();
      if (prop.isEmpty || prop.startsWith('--') || val.isEmpty) continue;

      val = val.replaceAllMapped(
        RegExp(r'var\(\s*(--[\w-]+)\s*(?:,\s*([^)]+))?\)'),
        (vm) => vars[vm.group(1)] ?? vm.group(2)?.trim() ?? vm.group(0)!,
      );
      val = val.replaceAll(RegExp(r'\s*!important\s*$', caseSensitive: false), '');
      map[prop] = val;
    }
    return map;
  }

  static bool _selectorMatches(
    String selector,
    String tagName,
    String? id,
    Set<String> classes,
  ) {
    if (selector.startsWith('.')) {
      return classes.contains(selector.substring(1));
    }
    if (selector.startsWith('#')) {
      return id != null && id == selector.substring(1);
    }
    if (selector.contains('.')) {
      final idx = selector.indexOf('.');
      final selTag = selector.substring(0, idx).toLowerCase();
      final selClass = selector.substring(idx + 1);
      return (selTag.isEmpty || selTag == tagName) && classes.contains(selClass);
    }
    return selector.toLowerCase() == tagName;
  }

  static String _normalizeRootDimensions(String svg) {
    final match = _svgRootOpenTagRegex.firstMatch(svg);
    if (match == null) return svg;

    var attrs = match.group(1) ?? '';
    final viewBoxRaw = _readAttr(attrs, 'viewBox');
    final rawWidth = _readAttr(attrs, 'width');
    final rawHeight = _readAttr(attrs, 'height');

    List<double>? vbSize;
    if (viewBoxRaw != null && viewBoxRaw.trim().isNotEmpty) {
      final parts = viewBoxRaw.trim().split(RegExp(r'[ ,]+'));
      if (parts.length >= 4) {
        final w = double.tryParse(parts[2]);
        final h = double.tryParse(parts[3]);
        if (w != null && w > 0 && h != null && h > 0) {
          vbSize = [w, h];
        }
      }
    }

    var resolvedW = _convertCssLengthToPx(rawWidth);
    var resolvedH = _convertCssLengthToPx(rawHeight);

    if (vbSize != null) {
      if (rawWidth != null && rawWidth.trim().endsWith('%')) {
        resolvedW = _formatNumber(vbSize[0]);
      }
      if (rawHeight != null && rawHeight.trim().endsWith('%')) {
        resolvedH = _formatNumber(vbSize[1]);
      }
    } else if (resolvedW != null &&
        resolvedH != null &&
        double.tryParse(resolvedW) != null &&
        double.tryParse(resolvedH) != null) {
      attrs = _upsertAttr(attrs, 'viewBox', '0 0 $resolvedW $resolvedH');
    } else {
      // Nə viewBox, nə də sabit ölçü varsa `StateError` qarşısını alır
      if ((rawWidth == null || rawWidth.trim().endsWith('%')) &&
          (rawHeight == null || rawHeight.trim().endsWith('%'))) {
        resolvedW = '200';
        resolvedH = '200';
        attrs = _upsertAttr(attrs, 'viewBox', '0 0 200 200');
      }
    }

    if (resolvedW != null && resolvedW != rawWidth) {
      attrs = _upsertAttr(attrs, 'width', resolvedW);
    }
    if (resolvedH != null && resolvedH != rawHeight) {
      attrs = _upsertAttr(attrs, 'height', resolvedH);
    }

    final replacement = '<svg$attrs>';
    return svg.replaceRange(match.start, match.end, replacement);
  }

  static String? _convertCssLengthToPx(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim().toLowerCase();
    if (trimmed.isEmpty || trimmed.endsWith('%')) return raw;

    final match = RegExp(r'^([+-]?\d*\.?\d+)\s*([a-z]*)$').firstMatch(trimmed);
    if (match == null) return raw;
    final value = double.tryParse(match.group(1)!);
    if (value == null) return raw;

    final unit = match.group(2)!;
    final px = switch (unit) {
      '' || 'px' => value,
      'pt' => value * 96.0 / 72.0,
      'pc' => value * 16.0,
      'in' => value * 96.0,
      'cm' => value * 96.0 / 2.54,
      'mm' => value * 96.0 / 25.4,
      _ => null,
    };
    if (px == null) return raw;
    return _formatNumber(px);
  }

  static String _formatNumber(double val) {
    return val == val.roundToDouble()
        ? val.toInt().toString()
        : val.toStringAsFixed(2);
  }

  static String? _readAttr(String attrs, String name) {
    final regex = RegExp(
      r'''(?<=^|\s)''' + RegExp.escape(name) + r'''\s*=\s*(?:"([^"]*)"|'([^']*)')''',
      caseSensitive: false,
    );
    final match = regex.firstMatch(attrs);
    return match?.group(1) ?? match?.group(2);
  }

  static String _upsertAttr(String attrs, String name, String value) {
    final safeValue = value.replaceAll('"', "'");
    final regex = RegExp(
      r'''(?<=^|\s)''' + RegExp.escape(name) + r'''\s*=\s*(?:"[^"]*"|'[^']*')''',
      caseSensitive: false,
    );
    if (regex.hasMatch(attrs)) {
      return attrs.replaceFirst(regex, '$name="$safeValue"');
    }
    return '$attrs $name="$safeValue"';
  }
}

class _CssRule {
  const _CssRule({
    required this.selector,
    required this.specificity,
    required this.declarations,
  });

  final String selector;
  final int specificity;
  final Map<String, String> declarations;
}
