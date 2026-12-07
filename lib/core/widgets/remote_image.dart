import 'dart:async';
import 'dart:collection';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:loyallig_flutter/core/constants/api_endpoints.dart';
import 'package:loyallig_flutter/core/constants/app_colors.dart';
import 'package:loyallig_flutter/core/network/api_client.dart';
import 'package:loyallig_flutter/core/widgets/svg_normalizer.dart';
import 'package:loyallig_flutter/core/widgets/web_svg_image.dart';

class _CachedRemoteAsset {
  const _CachedRemoteAsset({
    required this.rawBytes,
    required this.isSvg,
    this.normalizedSvgBytes,
    this.aspectRatio,
  });

  final Uint8List rawBytes;
  final Uint8List? normalizedSvgBytes;
  final bool isSvg;
  final double? aspectRatio;
}

/// Rastr (PNG, JPG, WebP, GIF və s.) və vektor (SVG) şəkilləri vahid şəkildə
/// yükləyən və göstərən şəbəkə şəkli vidceti.
class RemoteImage extends StatefulWidget {
  const RemoteImage({
    required this.url,
    this.fileName,
    this.headers,
    this.width,
    this.height,
    this.fit = BoxFit.contain,
    this.alignment = Alignment.center,
    this.errorBuilder,
    this.loadingBuilder,
    this.loadedBuilder,
    super.key,
  });

  final String url;
  final String? fileName;
  final Map<String, String>? headers;
  final double? width;
  final double? height;
  final BoxFit fit;
  final AlignmentGeometry alignment;
  final WidgetBuilder? errorBuilder;
  final WidgetBuilder? loadingBuilder;
  final Widget Function(BuildContext context, Widget child)? loadedBuilder;

  static const int _maxCacheEntries = 60;
  static const int _maxCacheableBytes = 3 * 1024 * 1024;
  static final LinkedHashMap<String, _CachedRemoteAsset> _cache =
      LinkedHashMap<String, _CachedRemoteAsset>();
  static final Map<String, Future<_CachedRemoteAsset?>> _inFlight = {};

  static void clearCache() {
    _cache.clear();
  }

  static bool isInternalApiUrl(String url) {
    final trimmed = url.trim();
    if (trimmed.isEmpty) return false;
    if (trimmed.startsWith('/')) return true;
    final targetUri = Uri.tryParse(trimmed);
    final baseUri = Uri.tryParse(ApiEndpoints.baseUrl);
    if (targetUri == null || baseUri == null || !targetUri.hasScheme) {
      return false;
    }
    return targetUri.scheme.toLowerCase() == baseUri.scheme.toLowerCase() &&
        targetUri.host.toLowerCase() == baseUri.host.toLowerCase() &&
        targetUri.port == baseUri.port;
  }

  static Map<String, String>? resolveRequestHeaders(
    String url,
    Map<String, String>? customHeaders,
  ) {
    if (isInternalApiUrl(url)) {
      return <String, String>{
        ...?customHeaders,
        ApiEndpoints.appTokenHeader: ApiEndpoints.appToken,
      };
    }
    if (customHeaders == null) return null;
    final sanitized = Map<String, String>.from(customHeaders)
      ..remove(ApiEndpoints.appTokenHeader);
    return sanitized.isEmpty ? null : sanitized;
  }

  static bool isSvgHint(String url, String? fileName) {
    final trimmedName = fileName?.trim().toLowerCase();
    if (trimmedName != null && trimmedName.endsWith('.svg')) {
      return true;
    }
    final path = Uri.tryParse(url.trim())?.path.toLowerCase();
    return path != null && path.endsWith('.svg');
  }

  static bool isSvgPayload(Uint8List bytes, String? contentType) {
    if (contentType != null && contentType.toLowerCase().contains('svg')) {
      return true;
    }
    if (bytes.isEmpty) return false;
    final sampleLen = bytes.length > 1024 ? 1024 : bytes.length;
    final head = utf8
        .decode(bytes.sublist(0, sampleLen), allowMalformed: true)
        .replaceFirst('\uFEFF', '')
        .trimLeft()
        .toLowerCase();
    if (head.startsWith('<svg')) return true;
    if ((head.startsWith('<?xml') ||
            head.startsWith('<!--') ||
            head.startsWith('<!doctype svg')) &&
        head.contains('<svg')) {
      return true;
    }
    return false;
  }

  @override
  State<RemoteImage> createState() => _RemoteImageState();
}

class _RemoteImageState extends State<RemoteImage> {
  static final Dio _externalDio = Dio(
    BaseOptions(
      connectTimeout: ApiEndpoints.connectTimeout,
      receiveTimeout: ApiEndpoints.receiveTimeout,
    ),
  );

  late bool _useDioLoader;
  bool _loading = false;
  bool _failed = false;
  _CachedRemoteAsset? _asset;

  @override
  void initState() {
    super.initState();
    _initMode(fromLifecycle: true);
  }

  @override
  void didUpdateWidget(covariant RemoteImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url || oldWidget.fileName != widget.fileName) {
      _asset = null;
      _failed = false;
      _loading = false;
      _initMode(fromLifecycle: true);
    }
  }

  void _initMode({bool fromLifecycle = false}) {
    final url = widget.url.trim();
    if (url.isEmpty) {
      _useDioLoader = false;
      _failed = true;
      return;
    }

    final cached = RemoteImage._cache[url];
    if (cached != null) {
      _useDioLoader = true;
      _asset = cached;
      return;
    }

    _useDioLoader = RemoteImage.isSvgHint(url, widget.fileName);
    if (_useDioLoader) {
      unawaited(_loadViaDio(fromLifecycle: fromLifecycle));
    }
  }

  void _switchToDioFallback() {
    if (!mounted || _useDioLoader || _failed) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _useDioLoader || _failed) return;
      setState(() {
        _useDioLoader = true;
        _failed = false;
      });
      unawaited(_loadViaDio());
    });
  }

  Future<void> _loadViaDio({bool fromLifecycle = false}) async {
    final url = widget.url.trim();
    if (url.isEmpty) {
      if (fromLifecycle) {
        _failed = true;
      } else if (mounted) {
        setState(() => _failed = true);
      }
      return;
    }

    final cached = RemoteImage._cache[url];
    if (cached != null) {
      RemoteImage._cache.remove(url);
      RemoteImage._cache[url] = cached;
      if (fromLifecycle) {
        _asset = cached;
        _loading = false;
        _failed = false;
      } else if (mounted) {
        setState(() {
          _asset = cached;
          _loading = false;
          _failed = false;
        });
      }
      return;
    }

    if (fromLifecycle) {
      _loading = true;
      _failed = false;
    } else if (mounted) {
      setState(() {
        _loading = true;
        _failed = false;
      });
    }

    final future = RemoteImage._inFlight.putIfAbsent(
      url,
      () => _fetchAsset(url, widget.headers),
    );

    _CachedRemoteAsset? asset;
    try {
      asset = await future;
    } finally {
      if (identical(RemoteImage._inFlight[url], future)) {
        RemoteImage._inFlight.remove(url);
      }
    }

    if (!mounted || widget.url.trim() != url) return;

    if (asset != null) {
      _putCache(url, asset);
      setState(() {
        _asset = asset;
        _loading = false;
        _failed = false;
      });
    } else {
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  static Future<_CachedRemoteAsset?> _fetchAsset(
    String url,
    Map<String, String>? customHeaders,
  ) async {
    try {
      final isInternalApi = RemoteImage.isInternalApiUrl(url);
      final client = isInternalApi ? ApiClient.instance.dio : _externalDio;
      final effectiveHeaders = RemoteImage.resolveRequestHeaders(
        url,
        customHeaders,
      );
      final mergedHeaders = <String, dynamic>{
        'Accept': '*/*',
        ...?effectiveHeaders,
      };
      final response = await client.get<List<int>>(
        url,
        options: Options(
          responseType: ResponseType.bytes,
          headers: mergedHeaders,
        ),
      );

      final rawData = response.data;
      if (rawData == null || rawData.isEmpty) return null;

      var bytes = rawData is Uint8List ? rawData : Uint8List.fromList(rawData);
      if (bytes.length >= 3 &&
          bytes[0] == 0xEF &&
          bytes[1] == 0xBB &&
          bytes[2] == 0xBF) {
        bytes = Uint8List.sublistView(bytes, 3);
      }
      if (bytes.isEmpty) return null;

      final contentType = response.headers.value(Headers.contentTypeHeader);
      final isSvg = RemoteImage.isSvgPayload(bytes, contentType);
      if (isSvg) {
        final embeddedRaster = SvgNormalizer.tryExtractSingleEmbeddedRaster(bytes);
        if (embeddedRaster != null) {
          return _CachedRemoteAsset(rawBytes: embeddedRaster, isSvg: false);
        }
        final normalized = SvgNormalizer.normalize(bytes);
        final ratio = SvgNormalizer.extractAspectRatio(normalized);
        return _CachedRemoteAsset(
          rawBytes: bytes,
          normalizedSvgBytes: normalized,
          isSvg: true,
          aspectRatio: ratio,
        );
      }
      return _CachedRemoteAsset(rawBytes: bytes, isSvg: false);
    } catch (_) {
      return null;
    }
  }

  static void _putCache(String url, _CachedRemoteAsset asset) {
    if (asset.rawBytes.length > RemoteImage._maxCacheableBytes) return;
    RemoteImage._cache.remove(url);
    while (RemoteImage._cache.length >= RemoteImage._maxCacheEntries) {
      RemoteImage._cache.remove(RemoteImage._cache.keys.first);
    }
    RemoteImage._cache[url] = asset;
  }

  Widget _buildLoading(BuildContext context) {
    if (widget.loadingBuilder != null) {
      return widget.loadingBuilder!(context);
    }
    return const Center(
      child: SizedBox(
        width: 18,
        height: 18,
        child: CircularProgressIndicator(
          strokeWidth: 2,
          color: AppColors.base,
        ),
      ),
    );
  }

  Widget _buildError(BuildContext context) {
    if (widget.errorBuilder != null) {
      return widget.errorBuilder!(context);
    }
    return const SizedBox.shrink();
  }

  Widget _wrapLoaded(BuildContext context, Widget child) {
    return widget.loadedBuilder != null
        ? widget.loadedBuilder!(context, child)
        : child;
  }

  void _markFailedAsync() {
    if (!mounted || _failed) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_failed) {
        setState(() => _failed = true);
      }
    });
  }

  Widget _buildBoundedWidget(
    BuildContext context,
    Widget Function(double? w, double? h, BoxConstraints constraints) builder,
  ) {
    final needsLayout =
        kIsWeb ||
        (widget.width != null && !widget.width!.isFinite) ||
        (widget.height != null && !widget.height!.isFinite);

    if (!needsLayout) {
      return builder(widget.width, widget.height, const BoxConstraints());
    }

    return LayoutBuilder(
      builder: (ctx, constraints) {
        final w = (widget.width != null && !widget.width!.isFinite)
            ? (constraints.hasBoundedWidth ? constraints.maxWidth : null)
            : widget.width;
        final h = (widget.height != null && !widget.height!.isFinite)
            ? (constraints.hasBoundedHeight ? constraints.maxHeight : null)
            : widget.height;
        return builder(w, h, constraints);
      },
    );
  }

  Widget _buildSvgContent(BuildContext context, _CachedRemoteAsset asset) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final defaultColor = isDark ? Colors.white : const Color(0xFF111827);

    return _buildBoundedWidget(context, (w, h, constraints) {
      if (kIsWeb) {
        var webW = w;
        var webH = h;
        if (webW == null && constraints.hasBoundedWidth) {
          webW = constraints.maxWidth;
        }
        if (webH == null && webW != null && asset.aspectRatio != null) {
          final rawH = webW / asset.aspectRatio!;
          webH = constraints.hasBoundedHeight
              ? rawH.clamp(1.0, constraints.maxHeight)
              : rawH;
        } else if (webH == null && constraints.hasBoundedHeight) {
          webH = constraints.maxHeight;
        }
        if (webW != null && webH != null && webW.isFinite && webH.isFinite) {
          return _wrapLoaded(
            context,
            buildWebSvgImage(
              bytes: asset.rawBytes,
              fit: widget.fit,
              width: webW,
              height: webH,
              onError: _markFailedAsync,
            ),
          );
        }
      }

      final svgBytes = asset.normalizedSvgBytes ?? asset.rawBytes;
      final svgWidget = SvgPicture.memory(
        svgBytes,
        fit: widget.fit,
        alignment: widget.alignment,
        theme: SvgTheme(currentColor: defaultColor),
        placeholderBuilder: (_) => _buildLoading(context),
        errorBuilder: (ctx, _, _) => _buildError(ctx),
      );

      final sizedSvg = (w != null || h != null)
          ? SizedBox(
              width: w,
              height: h,
              child: FittedBox(
                fit: widget.fit,
                alignment: widget.alignment,
                clipBehavior: Clip.hardEdge,
                child: svgWidget,
              ),
            )
          : svgWidget;

      return _wrapLoaded(context, sizedSvg);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) {
      return _buildError(context);
    }

    if (_useDioLoader) {
      if (_loading || _asset == null) {
        return _buildLoading(context);
      }
      final asset = _asset!;
      if (asset.isSvg) {
        return _buildSvgContent(context, asset);
      }
      return _buildBoundedWidget(
        context,
        (w, h, _) => _wrapLoaded(
          context,
          Image.memory(
            asset.rawBytes,
            width: w,
            height: h,
            fit: widget.fit,
            alignment: widget.alignment,
            errorBuilder: (ctx, _, _) => _buildError(ctx),
          ),
        ),
      );
    }

    return Image.network(
      widget.url,
      headers: RemoteImage.resolveRequestHeaders(widget.url, widget.headers),
      width: widget.width,
      height: widget.height,
      fit: widget.fit,
      alignment: widget.alignment,
      frameBuilder: (ctx, child, frame, wasSynchronouslyLoaded) {
        if (frame == null && !wasSynchronouslyLoaded) {
          return child;
        }
        return _wrapLoaded(ctx, child);
      },
      loadingBuilder: (ctx, child, progress) {
        if (progress == null) return child;
        return _buildLoading(ctx);
      },
      errorBuilder: (ctx, _, _) {
        _switchToDioFallback();
        return _buildLoading(ctx);
      },
    );
  }
}
