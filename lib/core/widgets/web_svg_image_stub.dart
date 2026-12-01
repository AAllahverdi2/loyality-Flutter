import 'dart:typed_data';

import 'package:flutter/material.dart';

Widget buildWebSvgImage({
  required Uint8List bytes,
  required BoxFit fit,
  double? width,
  double? height,
  VoidCallback? onError,
}) {
  return SizedBox(width: width, height: height);
}
