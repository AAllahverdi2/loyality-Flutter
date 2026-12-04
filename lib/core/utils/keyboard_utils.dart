import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Aktiv fokusları ləğv edib sistem klaviaturasını (xüsusən iOS-da) gizlədir.
void dismissKeyboard() {
  FocusManager.instance.primaryFocus?.unfocus();
  unawaited(
    SystemChannels.textInput
        .invokeMethod<void>('TextInput.hide')
        .catchError((_) {}),
  );
}
