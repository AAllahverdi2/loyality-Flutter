import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:loyallig_flutter/core/localization/app_localizations.dart';
import 'package:loyallig_flutter/core/routes/smooth_page_route.dart';
import 'package:loyallig_flutter/core/utils/keyboard_utils.dart';
import 'package:loyallig_flutter/features/auth/models/auth_session.dart';
import 'package:loyallig_flutter/features/auth/two_factor_login_screen.dart';
import 'package:loyallig_flutter/features/main/main_screen.dart';
import 'package:loyallig_flutter/features/profile/pin_code_settings_screen.dart';

class SocialAuthHelper {
  SocialAuthHelper._();

  static void navigateAfterAuth(
    BuildContext context, {
    required AuthSession session,
  }) {
    if (!context.mounted) return;
    dismissKeyboard();

    if (session.requiresTwoFactor &&
        session.twoFactorToken != null &&
        session.twoFactorToken!.isNotEmpty) {
      Navigator.of(context).push(
        SmoothPageRoute<void>(
          builder: (_) => TwoFactorLoginScreen(
            twoFactorToken: session.twoFactorToken!,
          ),
        ),
      );
      return;
    }

    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(
        builder: (_) => session.hasPinCode
            ? const MainScreen()
            : const PinCodeSettingsScreen(
                showHeader: false,
                isMandatorySetup: true,
              ),
      ),
      (route) => false,
    );
  }

  static String extractErrorMessage(
    Object e, {
    required String fallbackMessage,
  }) {
    if (e is TimeoutException) {
      return tr('auth_sign_in_timeout');
    }
    if (e is FormatException) return fallbackMessage;
    if (e is DioException) {
      final data = e.response?.data;
      if (data != null) {
        if (data is Map) {
          final errorCode = data['errorCode']?.toString().trim();
          if (errorCode == 'auth.account_pending_deletion') {
            return tr('auth_account_pending_deletion');
          }
          final errors = data['errors'];
          String? firstListError;
          if (errors is List && errors.isNotEmpty) {
            firstListError = _nonEmptyString(errors.first);
          }
          return _nonEmptyString(data['errorMessage']) ??
              _nonEmptyString(data['message']) ??
              _nonEmptyString(data['title']) ??
              firstListError ??
              fallbackMessage;
        }
        if (data is String && data.trim().isNotEmpty) {
          return data.trim();
        }
      } else if (e.type == DioExceptionType.connectionTimeout ||
          e.type == DioExceptionType.connectionError) {
        return tr('auth_network_error');
      }
    } else if (e is Exception) {
      return e.toString().replaceFirst('Exception: ', '');
    }
    return fallbackMessage;
  }

  static String? _nonEmptyString(dynamic value) {
    final text = value?.toString().trim();
    if (text == null || text.isEmpty) return null;
    return text;
  }
}
