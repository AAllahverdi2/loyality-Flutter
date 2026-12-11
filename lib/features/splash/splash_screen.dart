import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:loyallig_flutter/core/localization/app_localizations.dart';
import 'package:loyallig_flutter/core/network/network_monitor.dart';
import 'package:loyallig_flutter/core/network/token_storage.dart';
import 'package:loyallig_flutter/core/services/app_version_service.dart';
import 'package:loyallig_flutter/core/theme/app_theme.dart';
import 'package:loyallig_flutter/features/auth/biometric_lock_screen.dart';
import 'package:loyallig_flutter/features/auth/login_screen.dart';
import 'package:loyallig_flutter/features/auth/register_screen.dart';
import 'package:loyallig_flutter/features/auth/widgets/azera_logo.dart';
import 'package:loyallig_flutter/features/auth/widgets/primary_button.dart';
import 'package:loyallig_flutter/features/profile/pin_code_settings_screen.dart';
import 'package:loyallig_flutter/features/profile/services/profile_service.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  bool _isChecking = true;
  bool _waitingForReconnect = false;
  bool _waitingForUpdateResolution = false;

  @override
  void initState() {
    super.initState();
    NetworkMonitor.instance.reconnectNotifier.addListener(_onReconnected);
    AppVersionService.instance.stateNotifier.addListener(
      _onAppUpdateStateChanged,
    );
    _checkSessionAndBiometrics();
  }

  @override
  void dispose() {
    NetworkMonitor.instance.reconnectNotifier.removeListener(_onReconnected);
    AppVersionService.instance.stateNotifier.removeListener(
      _onAppUpdateStateChanged,
    );
    super.dispose();
  }

  void _onAppUpdateStateChanged() {
    if (mounted &&
        _waitingForUpdateResolution &&
        !AppVersionService.instance.isForceUpdateRequired) {
      _waitingForUpdateResolution = false;
      _checkSessionAndBiometrics();
    }
  }

  void _onReconnected() {
    if (mounted && _waitingForReconnect) {
      _waitingForReconnect = false;
      _checkSessionAndBiometrics();
    }
  }

  Future<void> _checkSessionAndBiometrics() async {
    try {
      final updateState = await AppVersionService.instance.checkForUpdate(
        force: true,
      );
      if (!mounted) return;
      if (updateState.isForceRequired) {
        _waitingForUpdateResolution = true;
        return;
      }

      final hasSession = await TokenStorage.hasValidSession();

      if (!hasSession) {
        if (mounted) setState(() => _isChecking = false);
        return;
      }

      // İstifadəçinin aktiv sessiyası var
      bool hasPin = await TokenStorage.hasPinCode();
      try {
        final profile = await ProfileService().getMyProfile(forceRefresh: true);
        if (profile != null) {
          hasPin = profile.hasPinCode;
        }
      } catch (e) {
        debugPrint('Splash profil yoxlanışı: $e');
        if (NetworkMonitor.isNetworkError(e) ||
            NetworkMonitor.instance.isOffline) {
          _waitingForReconnect = true;
          return;
        }
      }

      if (!mounted) return;
      if (NetworkMonitor.instance.isOffline) {
        _waitingForReconnect = true;
        return;
      }

      if (!hasPin) {
        // PIN kodu yoxdursa -> Məcburi PIN təyin etmə səhifəsinə yönləndiririk
        Navigator.of(context).pushReplacement(
          MaterialPageRoute<void>(
            builder: (_) => const PinCodeSettingsScreen(
              showHeader: false,
              isMandatorySetup: true,
            ),
          ),
        );
      } else {
        // PIN kodu varsa -> PIN daxil etmə və ya Biometrik kilid ekranına yönləndiririk
        Navigator.of(context).pushReplacement(
          MaterialPageRoute<void>(
            builder: (_) => const BiometricLockScreen(),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isChecking = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
      ),
      child: Theme(
        data: AppTheme.light,
        child: Scaffold(
          backgroundColor: Colors.white,
          body: SafeArea(
            child: Column(
              children: [
                // Center Logo
                const Expanded(
                  child: Center(
                    child: AzeraLogo(width: 260, height: 300),
                  ),
                ),

                // Bottom Buttons with safe padding (yalnız sessiya yoxdursa görünür)
                if (!_isChecking)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 36),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        PrimaryButton(
                          label: tr('splash_login'),
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const LoginScreen(),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        PrimaryButton(
                          label: tr('splash_register'),
                          outlined: true,
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const RegisterScreen(),
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  const Padding(
                    padding: EdgeInsets.only(bottom: 50),
                    child: SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        valueColor: AlwaysStoppedAnimation<Color>(Color(0xFFC91C1C)),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
