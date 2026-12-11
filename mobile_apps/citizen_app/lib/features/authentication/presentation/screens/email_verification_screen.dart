import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/config/app_config.dart';
import '../../../../core/constants/app_routes.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/responsive_utils.dart';
import '../../../../shared/widgets/error_message.dart';
import '../../../../shared/widgets/primary_button.dart';
import '../providers/auth_provider.dart';
import '../widgets/authentication_header.dart';

/// Email verification screen shown after citizen registration when Supabase
/// requires email confirmation before granting a session.
///
/// Unverified accounts are NEVER automatically authenticated.
class EmailVerificationScreen extends StatefulWidget {
  const EmailVerificationScreen({super.key});

  @override
  State<EmailVerificationScreen> createState() =>
      _EmailVerificationScreenState();
}

class _EmailVerificationScreenState extends State<EmailVerificationScreen> {
  Timer? _cooldownTimer;
  int _secondsRemaining = 0;

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    super.dispose();
  }

  void _startCooldown() {
    _cooldownTimer?.cancel();
    setState(() {
      _secondsRemaining = AppConfig.resendVerificationCooldown.inSeconds;
    });
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_secondsRemaining <= 1) {
        timer.cancel();
        setState(() => _secondsRemaining = 0);
      } else {
        setState(() => _secondsRemaining--);
      }
    });
  }

  Future<void> _handleResend() async {
    final auth = context.read<AuthProvider>();
    final sent = await auth.resendVerificationEmail();
    if (sent && mounted) {
      _startCooldown();
    }
  }

  void _goToLogin() {
    context.read<AuthProvider>().returnToLoginFromVerification();
    Navigator.of(context).pushNamedAndRemoveUntil(
      AppRoutes.login,
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final email = auth.pendingVerificationEmail ?? 'your registered email';

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Verify Email'),
        automaticallyImplyLeading: false,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: ResponsiveUtils.pagePadding(context),
          child: ResponsiveContentContainer(
            maxWidth: 480,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const AuthenticationHeader(
                  title: 'Verification Email Sent',
                  subtitle:
                      'Confirm your email address before signing in to SAHAAY',
                  badgeLabel: 'Email verification required',
                ),
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          width: 56,
                          height: 56,
                          alignment: Alignment.center,
                          decoration: const BoxDecoration(
                            color: AppColors.primaryBlueSoft,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.mark_email_unread_outlined,
                            size: 26,
                            color: AppColors.primaryBlue,
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Check your inbox',
                          textAlign: TextAlign.center,
                          style:
                              Theme.of(context).textTheme.titleLarge?.copyWith(
                                    color: AppColors.primaryNavy,
                                    fontWeight: FontWeight.w600,
                                  ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'We sent an activation link to $email. Click the link in your email to verify your account, then return here to sign in.',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                height: 1.45,
                              ),
                        ),
                        const SizedBox(height: 16),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceSubtle,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.info_outline_rounded,
                                color: AppColors.primaryNavy,
                                size: 18,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Do not see the email? Check your Spam or Junk folder.',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (auth.errorMessage != null) ...[
                          const SizedBox(height: 14),
                          ErrorMessage(
                            message: auth.errorMessage!,
                            onDismiss: auth.clearMessages,
                          ),
                        ],
                        if (auth.infoMessage != null) ...[
                          const SizedBox(height: 14),
                          ErrorMessage(
                            message: auth.infoMessage!,
                            isSuccess: true,
                            onDismiss: auth.clearMessages,
                          ),
                        ],
                        const SizedBox(height: 20),
                        PrimaryButton(
                          label: "I've Verified — Go to Sign In",
                          icon: Icons.login_rounded,
                          onPressed: _goToLogin,
                        ),
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          onPressed: (auth.isLoading || _secondsRemaining > 0)
                              ? null
                              : _handleResend,
                          icon: const Icon(Icons.refresh_rounded),
                          label: Text(
                            _secondsRemaining > 0
                                ? 'Resend available in ${_secondsRemaining}s'
                                : 'Resend Verification Email',
                          ),
                        ),
                      ],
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
