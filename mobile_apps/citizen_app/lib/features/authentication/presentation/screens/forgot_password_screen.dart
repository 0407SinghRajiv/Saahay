import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/security/input_validator.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/responsive_utils.dart';
import '../../../../shared/widgets/custom_text_field.dart';
import '../../../../shared/widgets/error_message.dart';
import '../../../../shared/widgets/primary_button.dart';
import '../providers/auth_provider.dart';
import '../widgets/authentication_header.dart';

/// Password recovery screen powered by Supabase Auth `resetPasswordForEmail`.
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key, this.initialEmail});

  final String? initialEmail;

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _emailController;
  bool _submitted = false;

  @override
  void initState() {
    super.initState();
    _emailController = TextEditingController(text: widget.initialEmail ?? '');
  }

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _handleReset() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final auth = context.read<AuthProvider>();
    final sent = await auth.sendPasswordResetEmail(
      email: _emailController.text,
    );
    if (sent && mounted) {
      setState(() => _submitted = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Reset Password')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: ResponsiveUtils.pagePadding(context),
          child: ResponsiveContentContainer(
            maxWidth: 480,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const AuthenticationHeader(
                  title: 'Account recovery',
                  subtitle:
                      'Enter your registered email address to receive a password reset link',
                  badgeLabel: 'Password recovery',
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
                            const SizedBox(height: 14),
                          ],
                          if (_submitted && auth.infoMessage != null) ...[
                            ErrorMessage(
                              message: auth.infoMessage!,
                              isSuccess: true,
                            ),
                            const SizedBox(height: 16),
                          ],
                          CustomTextField(
                            controller: _emailController,
                            enabled: !auth.isLoading,
                            label: 'Registered Email Address',
                            hint: 'yourname@gmail.com',
                            prefixIcon: Icons.email_outlined,
                            keyboardType: TextInputType.emailAddress,
                            textInputAction: TextInputAction.done,
                            maxLength: InputValidator.maxEmailLength,
                            validator: InputValidator.validateEmail,
                            onFieldSubmitted: (_) => _handleReset(),
                          ),
                          const SizedBox(height: 18),
                          PrimaryButton(
                            label: 'Send Reset Link',
                            icon: Icons.send_rounded,
                            isLoading: auth.isLoading,
                            onPressed: _handleReset,
                          ),
                          const SizedBox(height: 12),
                          TextButton(
                            onPressed: auth.isLoading
                                ? null
                                : () {
                                    auth.clearMessages();
                                    Navigator.of(context).pop();
                                  },
                            child: const Text('Back to Sign In'),
                          ),
                        ],
                      ),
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
