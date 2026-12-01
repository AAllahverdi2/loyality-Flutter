import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

String _mapBoxFitToObjectFit(BoxFit fit) {
  return switch (fit) {
    BoxFit.cover => 'cover',
    BoxFit.fill => 'fill',
    BoxFit.fitWidth => 'scale-down',
    BoxFit.fitHeight => 'scale-down',
    BoxFit.none => 'none',
    BoxFit.scaleDown => 'scale-down',
    BoxFit.contain => 'contain',
  };
}

Widget buildWebSvgImage({
  required Uint8List bytes,
  required BoxFit fit,
  double? width,
  double? height,
  VoidCallback? onError,
}) {
  final base64Svg = base64Encode(bytes);
  final dataUri = 'data:image/svg+xml;base64,$base64Svg';
  final objectFit = _mapBoxFitToObjectFit(fit);

  return SizedBox(
    width: width,
    height: height,
    child: HtmlElementView.fromTagName(
      key: ValueKey('web_svg_${Object.hashAll(bytes)}_$objectFit'),
      tagName: 'img',
      hitTestBehavior: PlatformViewHitTestBehavior.transparent,
      onElementCreated: (Object element) {
        final img = element as JSObject;
        final style = img.getProperty<JSObject>('style'.toJS);
        style.setProperty('width'.toJS, '100%'.toJS);
        style.setProperty('height'.toJS, '100%'.toJS);
        style.setProperty('objectFit'.toJS, objectFit.toJS);
        style.setProperty('pointerEvents'.toJS, 'none'.toJS);
        style.setProperty('display'.toJS, 'block'.toJS);
        img.setProperty('draggable'.toJS, false.toJS);
        if (onError != null) {
          img.setProperty(
            'onerror'.toJS,
            ((JSAny? _) => onError()).toJS,
          );
        }
        img.setProperty('src'.toJS, dataUri.toJS);
      },
    ),
  );
}
