import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/constants/app_routes.dart';
import '../../../../core/errors/auth_exception.dart';
import '../../../../core/security/input_validator.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/responsive_utils.dart';
import '../../../../shared/widgets/custom_text_field.dart';
import '../../../../shared/widgets/error_message.dart';
import '../../../../shared/widgets/password_text_field.dart';
import '../../../../shared/widgets/primary_button.dart';
import '../providers/auth_provider.dart';
import '../widgets/authentication_header.dart';

/// Production Citizen & Merchant Login screen connected to SAHAAY Supabase Auth.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _identifierController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _isEmailInput = true;

  @override
  void dispose() {
    _identifierController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _handleLogin() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final auth = context.read<AuthProvider>();
    final success = await auth.signIn(
      identifier: _identifierController.text,
      password: _passwordController.text,
    );

    if (!mounted) return;

    if (success) {
      Navigator.of(context).pushNamedAndRemoveUntil(
        AppRoutes.home,
        (route) => false,
      );
    }
  }

  void _openRegister() {
    context.read<AuthProvider>().clearMessages();
    Navigator.of(context).pushReplacementNamed(AppRoutes.register);
  }

  void _openForgotPassword() {
    context.read<AuthProvider>().clearMessages();
    Navigator.of(context).pushNamed(
      AppRoutes.forgotPassword,
      arguments: _identifierController.text.contains('@')
          ? _identifierController.text.trim()
          : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final isLoading = auth.isLoading;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: ResponsiveUtils.pagePadding(context),
          child: ResponsiveContentContainer(
            maxWidth: 480,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 12),
                const AuthenticationHeader(
                  title: 'Welcome Back',
                  subtitle: 'Sign in to continue',
                ),
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (auth.errorMessage != null) ...[
                            ErrorMessage(
                              message: auth.errorMessage!,
                              onDismiss: auth.clearMessages,
                            ),
                            if (auth.lastErrorType ==
                                    AuthErrorType.emailNotVerified &&
                                auth.pendingVerificationEmail != null) ...[
                              const SizedBox(height: 8),
                              Align(
                                alignment: Alignment.centerLeft,
                                child: TextButton.icon(
                                  onPressed: isLoading
                                      ? null
                                      : () async {
                                          final sent = await auth
                                              .resendVerificationEmail();
                                          if (sent && context.mounted) {
                                            Navigator.of(context).pushNamed(
                                              AppRoutes.emailVerification,
                                            );
                                          }
                                        },
                                  icon: const Icon(
                                    Icons.mark_email_read_outlined,
                                    size: 18,
                                  ),
                                  label:
                                      const Text('Resend verification email'),
                                ),
                              ),
                            ],
                            const SizedBox(height: 16),
                          ],
                          if (auth.infoMessage != null) ...[
                            ErrorMessage(
                              message: auth.infoMessage!,
                              isSuccess: true,
                              onDismiss: auth.clearMessages,
                            ),
                            const SizedBox(height: 16),
                          ],
                          CustomTextField(
                            controller: _identifierController,
                            enabled: !isLoading,
                            label: 'Email or Mobile Number',
                            hint: 'you@example.com or 98XXXXXXXX',
                            prefixIcon: _isEmailInput
                                ? Icons.email_outlined
                                : Icons.phone_outlined,
                            keyboardType: TextInputType.emailAddress,
                            maxLength: InputValidator.maxEmailLength,
                            autofillHints: const [AutofillHints.username],
                            validator: InputValidator.validateLoginIdentifier,
                            onChanged: (val) {
                              final hasAtOrLetters = val.contains('@') ||
                                  RegExp(r'[a-zA-Z]').hasMatch(val);
                              if (_isEmailInput != hasAtOrLetters) {
                                setState(() => _isEmailInput = hasAtOrLetters);
                              }
                            },
                          ),
                          const SizedBox(height: 16),
                          PasswordTextField(
                            controller: _passwordController,
                            enabled: !isLoading,
                            label: 'Password',
                            hint: 'Enter password',
                            textInputAction: TextInputAction.done,
                            autofillHints: const [AutofillHints.password],
                            validator: InputValidator.validateLoginPassword,
                            onFieldSubmitted: (_) => _handleLogin(),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            runSpacing: 4,
                            children: [
                              InkWell(
                                borderRadius: BorderRadius.circular(8),
                                onTap: isLoading
                                    ? null
                                    : () => auth.setRememberSession(
                                          !auth.rememberSession,
                                        ),
                                child: Padding(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 4),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      SizedBox(
                                        width: 24,
                                        height: 24,
                                        child: Checkbox(
                                          value: auth.rememberSession,
                                          activeColor: AppColors.primaryBlue,
                                          onChanged: isLoading
                                              ? null
                                              : (v) => auth.setRememberSession(
                                                    v ?? true,
                                                  ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Flexible(
                                        child: Text(
                                          'Keep me signed in',
                                          overflow: TextOverflow.ellipsis,
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall
                                              ?.copyWith(
                                                color: AppColors.primaryNavy,
                                                fontWeight: FontWeight.w500,
                                              ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              TextButton(
                                onPressed:
                                    isLoading ? null : _openForgotPassword,
                                child: const Text(
                                  'Forgot Password?',
                                  style: TextStyle(
                                    color: AppColors.primaryBlue,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 18),
                          PrimaryButton(
                            label: 'Sign In',
                            icon: Icons.arrow_forward_rounded,
                            isLoading: isLoading,
                            onPressed: _handleLogin,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Wrap(
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  runSpacing: 4,
                  children: [
                    Text(
                      "Don't have an account?",
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: AppColors.textSecondary,
                          ),
                    ),
                    TextButton(
                      onPressed: isLoading ? null : _openRegister,
                      child: const Text(
                        'Register',
                        style: TextStyle(
                          color: AppColors.primaryBlue,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
