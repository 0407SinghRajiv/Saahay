import 'package:flutter/material.dart';

import '../../../../core/security/input_validator.dart';
import '../../../../core/theme/app_colors.dart';

/// Displays live password strength bars and security checklist requirements.
class PasswordStrengthIndicator extends StatelessWidget {
  const PasswordStrengthIndicator({
    super.key,
    required this.password,
  });

  final String password;

  @override
  Widget build(BuildContext context) {
    final strength = InputValidator.evaluatePasswordStrength(password);

    final activeColor = switch (strength.score) {
      0 => AppColors.border,
      1 => AppColors.emergencyRed,
      2 => AppColors.warningOrange,
      3 => AppColors.primaryBlue,
      _ => AppColors.safeGreen,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Row(
                children: List.generate(4, (index) {
                  final filled = index < strength.score;
                  return Expanded(
                    child: Container(
                      height: 5,
                      margin: EdgeInsets.only(right: index < 3 ? 6 : 0),
                      decoration: BoxDecoration(
                        color: filled ? activeColor : AppColors.surfaceSubtle,
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                  );
                }),
              ),
            ),
            const SizedBox(width: 10),
            Text(
              strength.label,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: strength.score == 0
                        ? AppColors.textMuted
                        : activeColor,
                    fontWeight: FontWeight.w700,
                  ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 12,
          runSpacing: 4,
          children: [
            _RuleCheck(met: strength.hasMinLength, label: '8+ chars'),
            _RuleCheck(met: strength.hasUppercase, label: 'Uppercase'),
            _RuleCheck(met: strength.hasLowercase, label: 'Lowercase'),
            _RuleCheck(met: strength.hasDigit, label: 'Number'),
          ],
        ),
      ],
    );
  }
}

class _RuleCheck extends StatelessWidget {
  const _RuleCheck({required this.met, required this.label});

  final bool met;
  final String label;

  @override
  Widget build(BuildContext context) {
    final color = met ? AppColors.safeGreen : AppColors.textMuted;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          met ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
          size: 13,
          color: color,
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: color,
                fontWeight: met ? FontWeight.w600 : FontWeight.w500,
              ),
        ),
      ],
    );
  }
}
