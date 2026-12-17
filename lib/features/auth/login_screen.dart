import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:loyallig_flutter/core/constants/app_colors.dart';
import 'package:loyallig_flutter/core/localization/app_localizations.dart';
import 'package:loyallig_flutter/core/routes/smooth_page_route.dart';
import 'package:loyallig_flutter/core/utils/device_helper.dart';
import 'package:loyallig_flutter/core/utils/keyboard_utils.dart';
import 'package:loyallig_flutter/core/widgets/custom_input.dart';
import 'package:loyallig_flutter/features/auth/forgot_password_screen.dart';
import 'package:loyallig_flutter/features/auth/login_otp_screen.dart';
import 'package:loyallig_flutter/features/auth/models/auth_session.dart';
import 'package:loyallig_flutter/features/auth/register_screen.dart';
import 'package:loyallig_flutter/features/auth/services/auth_service.dart';
import 'package:loyallig_flutter/features/auth/utils/social_auth_helper.dart';
import 'package:loyallig_flutter/features/auth/widgets/primary_button.dart';
import 'package:loyallig_flutter/features/auth/widgets/social_auth_section.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({this.authService, super.key});

  final AuthService? authService;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen>
    with SingleTickerProviderStateMixin {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _emailFocusNode = FocusNode();
  final _passwordFocusNode = FocusNode();
  late final _authService = widget.authService ?? AuthService();
  late final AnimationController _stepController;
  late final Animation<double> _stepCurve;
  bool _loading = false;
  bool _googleLoading = false;
  bool _appleLoading = false;
  String? _initiatedEmail;
  String? _errorMessage;

  bool get _isAnyLoading => _loading || _googleLoading || _appleLoading;
  bool get _isPasswordStep =>
      _initiatedEmail != null &&
      _initiatedEmail == _emailController.text.trim().toLowerCase();
  String? _emailError;
  String? _passwordError;

  @override
  void initState() {
    super.initState();
    _stepController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );
    _stepCurve = CurvedAnimation(
      parent: _stepController,
      curve: const Cubic(0.22, 1.0, 0.36, 1.0),
      reverseCurve: const Cubic(0.64, 0.0, 0.78, 0.0),
    );
    _stepController.addStatusListener((status) {
      if (mounted &&
          (status == AnimationStatus.completed ||
              status == AnimationStatus.dismissed)) {
        setState(() {});
      }
    });
    _emailController.addListener(_onEmailChanged);
    _passwordController.addListener(_clearError);
  }

  void _onEmailChanged() {
    final emailChangedAfterInitiate =
        _initiatedEmail != null &&
        _emailController.text.trim().toLowerCase() != _initiatedEmail;
    if (emailChangedAfterInitiate ||
        _errorMessage != null ||
        _emailError != null ||
        _passwordError != null) {
      setState(() {
        if (emailChangedAfterInitiate) {
          _initiatedEmail = null;
          _passwordController.clear();
          _stepController.reverse();
        }
        _errorMessage = null;
        _emailError = null;
        _passwordError = null;
      });
    }
  }

  void _clearError() {
    if (_errorMessage != null ||
        _emailError != null ||
        _passwordError != null) {
      setState(() {
        _errorMessage = null;
        _emailError = null;
        _passwordError = null;
      });
    }
  }

  bool _isValidEmail(String email) {
    return RegExp(r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$').hasMatch(email);
  }

  @override
  void dispose() {
    _stepController.dispose();
    _emailController.removeListener(_onEmailChanged);
    _passwordController.removeListener(_clearError);
    _emailController.dispose();
    _passwordController.dispose();
    _emailFocusNode.dispose();
    _passwordFocusNode.dispose();
    super.dispose();
  }

  void _goBackToEmailStep() {
    if (_isAnyLoading || !_isPasswordStep) return;
    _passwordFocusNode.unfocus();
    setState(() {
      _initiatedEmail = null;
      _passwordController.clear();
      _passwordError = null;
      _errorMessage = null;
    });
    _stepController.reverse().whenComplete(() {
      if (mounted && !_isPasswordStep) {
        _emailFocusNode.requestFocus();
      }
    });
  }

  Future<void> _handleLogin() async {
    if (_isAnyLoading) return;

    final email = _emailController.text.trim();
    String? emailErr;

    if (email.isEmpty) {
      emailErr = tr('auth_email_empty');
    } else if (!_isValidEmail(email)) {
      emailErr = tr('auth_email_invalid');
    }

    if (emailErr != null) {
      setState(() {
        _emailError = emailErr;
        _errorMessage = null;
      });
      return;
    }

    if (!_isPasswordStep) {
      await _initiateLogin(email);
      return;
    }

    final password = _passwordController.text.trim();
    String? passErr;
    if (password.isEmpty) {
      passErr = tr('auth_password_empty');
    } else if (password.length < 6) {
      passErr = tr('auth_password_min');
    }

    if (passErr != null) {
      setState(() {
        _passwordError = passErr;
        _errorMessage = null;
      });
      return;
    }

    await _loginWithPassword(email: email, password: password);
  }

  Future<void> _initiateLogin(String email) async {
    setState(() {
      _loading = true;
      _errorMessage = null;
      _emailError = null;
      _passwordError = null;
    });

    try {
      final result = await _authService.initiateLogin(email);
      if (!mounted) return;

      if (result.requiresOtp) {
        dismissKeyboard();
        setState(() {
          _loading = false;
          _initiatedEmail = null;
        });
        await Navigator.of(context).push<void>(
          SmoothPageRoute<void>(
            builder: (_) =>
                LoginOtpScreen(email: email, authProvider: result.authProvider),
          ),
        );
        return;
      }

      if (result.requiresPassword) {
        _emailFocusNode.unfocus();
        setState(() {
          _loading = false;
          _initiatedEmail = email.toLowerCase();
          _passwordController.clear();
          _passwordError = null;
        });
        _stepController.forward().whenComplete(() {
          if (!mounted || !_isPasswordStep) return;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted || !_isPasswordStep) return;
            _passwordFocusNode.requestFocus();
            unawaited(
              SystemChannels.textInput
                  .invokeMethod<void>('TextInput.show')
                  .catchError((_) {}),
            );
          });
        });
        return;
      }

      setState(() {
        _loading = false;
        _errorMessage = tr('auth_login_failed');
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _errorMessage = SocialAuthHelper.extractErrorMessage(
          e,
          fallbackMessage: tr('auth_login_failed'),
        );
      });
    }
  }

  Future<void> _loginWithPassword({
    required String email,
    required String password,
  }) async {
    dismissKeyboard();
    setState(() {
      _loading = true;
      _errorMessage = null;
      _emailError = null;
      _passwordError = null;
    });

    try {
      final deviceId = await DeviceHelper.getDeviceId();
      final deviceName = await DeviceHelper.getDeviceName();

      final session = await _authService.loginWithFields(
        email: email,
        password: password,
        deviceId: deviceId,
        deviceName: deviceName,
      );

      if (!mounted) return;
      setState(() => _loading = false);

      SocialAuthHelper.navigateAfterAuth(context, session: session);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _errorMessage = SocialAuthHelper.extractErrorMessage(
          e,
          fallbackMessage: tr('auth_login_failed'),
        );
      });
    }
  }

  Future<void> _runSocialSignIn({
    required Future<AuthSession?> Function() action,
    required String fallbackErrorKey,
    required ValueChanged<bool> setSpinner,
  }) async {
    if (_isAnyLoading) return;
    dismissKeyboard();

    setState(() {
      setSpinner(true);
      _errorMessage = null;
    });

    try {
      final session = await action();
      if (!mounted || session == null) return;

      SocialAuthHelper.navigateAfterAuth(context, session: session);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = SocialAuthHelper.extractErrorMessage(
          e,
          fallbackMessage: tr(fallbackErrorKey),
        );
      });
    } finally {
      if (mounted) setState(() => setSpinner(false));
    }
  }

  Future<void> _handleGoogleSignIn() => _runSocialSignIn(
    action: _authService.signInWithGoogle,
    fallbackErrorKey: 'auth_google_auth_failed',
    setSpinner: (v) => _googleLoading = v,
  );

  Future<void> _handleAppleSignIn() => _runSocialSignIn(
    action: _authService.signInWithApple,
    fallbackErrorKey: 'auth_apple_auth_failed',
    setSpinner: (v) => _appleLoading = v,
  );

  Widget _buildHeader(BuildContext context, Color textColor) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final backBtnBorder = isDark
        ? const Color(0xFF303030)
        : const Color(0xFFE5E7EB);
    final backBtnBg = isDark ? const Color(0xFF171717) : Colors.white;

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 40, 24, 0),
      child: AnimatedBuilder(
        animation: _stepController,
        builder: (context, child) {
          final v = _stepCurve.value.clamp(0.0, 1.0);
          return Row(
            children: [
              if (v > 0.0)
                ClipRect(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    widthFactor: v,
                    child: Opacity(
                      opacity: v,
                      child: Padding(
                        padding: const EdgeInsets.only(right: 12),
                        child: GestureDetector(
                          key: const ValueKey('login_back_to_email'),
                          onTap: _goBackToEmailStep,
                          child: Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: backBtnBg,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: backBtnBorder),
                            ),
                            child: Icon(
                              Icons.arrow_back_ios_new_rounded,
                              color: textColor,
                              size: 18,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              Expanded(child: child!),
            ],
          );
        },
        child: Text(
          tr('auth_login_title'),
          style: TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.bold,
            color: textColor,
          ),
        ),
      ),
    );
  }

  Widget _buildStepCarousel() {
    return ClipRect(
      child: AnimatedBuilder(
        animation: _stepController,
        builder: (context, _) {
          final v = _stepCurve.value.clamp(0.0, 1.0);
          final showEmail = v < 1.0;
          final showPassword = v > 0.0;
          final emailOpacity = (1.0 - (v / 0.55)).clamp(0.0, 1.0);
          final passwordOpacity = ((v - 0.18) / 0.72).clamp(0.0, 1.0);

          return Stack(
            alignment: Alignment.topCenter,
            children: [
              if (showEmail)
                IgnorePointer(
                  ignoring: _isPasswordStep,
                  child: FractionalTranslation(
                    translation: Offset(-v * 0.9, 0),
                    child: Opacity(
                      opacity: emailOpacity,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        child: CustomInput(
                          key: const ValueKey('login_email_step'),
                          label: tr('auth_email_label'),
                          hint: tr('auth_email_hint'),
                          controller: _emailController,
                          focusNode: _emailFocusNode,
                          keyboardType: TextInputType.emailAddress,
                          textInputAction: TextInputAction.next,
                          onSubmitted: (_) => _handleLogin(),
                          rightIcon: _emailError == null
                              ? Icons.check_circle
                              : null,
                          error: _emailError,
                          marginBottom: 0,
                        ),
                      ),
                    ),
                  ),
                ),
              if (showPassword)
                IgnorePointer(
                  ignoring: !_isPasswordStep,
                  child: FractionalTranslation(
                    translation: Offset((1.0 - v) * 0.9, 0),
                    child: Opacity(
                      opacity: passwordOpacity,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        child: CustomInput(
                          key: const ValueKey('login_password_step'),
                          label: tr('auth_password_label'),
                          hint: tr('auth_password_hint'),
                          controller: _passwordController,
                          focusNode: _passwordFocusNode,
                          isPassword: true,
                          textInputAction: TextInputAction.done,
                          onSubmitted: (_) => _handleLogin(),
                          error: _passwordError,
                          marginBottom: 0,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.darkText : AppColors.text;

    return PopScope(
      canPop: !_isPasswordStep,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _isPasswordStep) {
          _goBackToEmailStep();
        }
      },
      child: Scaffold(
        backgroundColor: isDark
            ? AppColors.darkBackground
            : AppColors.background,
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildHeader(context, textColor),
                const SizedBox(height: 20),

                _buildStepCarousel(),

                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // forgotPassword: alignItems: 'flex-end', marginBottom: 20
                      Align(
                        alignment: Alignment.centerRight,
                        child: Padding(
                          padding: const EdgeInsets.only(top: 14, bottom: 18),
                          child: GestureDetector(
                            onTap: () {
                              dismissKeyboard();
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => const ForgotPasswordScreen(),
                                ),
                              );
                            },
                            child: Text(
                              tr('auth_forgot_password_link'),
                              style: const TextStyle(
                                color: AppColors.secondaryText,
                                fontSize: 14,
                              ),
                            ),
                          ),
                        ),
                      ),

                      // Xəta Mesajı (Backend-dən gələn errorMessage)
                      if (_errorMessage != null)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          margin: const EdgeInsets.only(bottom: 16),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFEE2E2),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0xFFFCA5A5)),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.error_outline,
                                color: Color(0xFFDC2626),
                                size: 20,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  _errorMessage!,
                                  style: const TextStyle(
                                    color: Color(0xFFDC2626),
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),

                      // loginButton
                      PrimaryButton(
                        label: _loading
                            ? tr('common_loading')
                            : (_isPasswordStep
                                  ? tr('auth_login_button')
                                  : tr('auth_continue_button')),
                        onPressed: _isAnyLoading ? () {} : _handleLogin,
                        height: 52,
                        borderRadius: 12,
                      ),
                      const SizedBox(height: 20),

                      // divider & social buttons
                      SocialAuthSection(
                        onGoogleTap: _isAnyLoading ? null : _handleGoogleSignIn,
                        onAppleTap: _isAnyLoading ? null : _handleAppleSignIn,
                        isGoogleLoading: _googleLoading,
                        isAppleLoading: _appleLoading,
                      ),
                      const SizedBox(height: 24),

                      // footer
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            tr('auth_no_account_text'),
                            style: const TextStyle(
                              color: AppColors.secondaryText,
                              fontSize: 14,
                            ),
                          ),
                          GestureDetector(
                            onTap: () {
                              dismissKeyboard();
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => const RegisterScreen(),
                                ),
                              );
                            },
                            child: Text(
                              tr('auth_register_link'),
                              style: const TextStyle(
                                color: AppColors.base,
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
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
