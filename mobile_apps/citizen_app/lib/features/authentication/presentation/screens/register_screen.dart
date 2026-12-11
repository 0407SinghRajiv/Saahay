import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/constants/app_routes.dart';
import '../../../../core/security/input_validator.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/responsive_utils.dart';
import '../../../../shared/widgets/custom_text_field.dart';
import '../../../../shared/widgets/error_message.dart';
import '../../../../shared/widgets/password_text_field.dart';
import '../../../../shared/widgets/primary_button.dart';
import '../providers/auth_provider.dart';
import '../widgets/authentication_header.dart';
import '../widgets/password_strength_indicator.dart';

/// Production Citizen & Merchant Registration screen matching the SAHAAY
/// website `AuthModal.jsx` and `public.profiles` schema.
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _shopNameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  String _selectedRole = 'resident';
  String _selectedTaluka = AppConstants.talukas.first;
  bool _acceptedTerms = false;
  bool _showTermsError = false;

  @override
  void dispose() {
    _nameController.dispose();
    _shopNameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _handleRegister() async {
    FocusScope.of(context).unfocus();

    final formValid = _formKey.currentState?.validate() ?? false;
    if (!_acceptedTerms) {
      setState(() => _showTermsError = true);
    }
    if (!formValid || !_acceptedTerms) return;

    final auth = context.read<AuthProvider>();
    final result = await auth.register(
      fullName: _nameController.text,
      email: _emailController.text,
      phone: _phoneController.text,
      password: _passwordController.text,
      taluka: _selectedTaluka,
      role: _selectedRole,
      shopName: _selectedRole == 'shopkeeper' ? _shopNameController.text : '',
    );

    if (!mounted || result == null) return;

    if (result.isEmailConfirmationRequired) {
      Navigator.of(context).pushReplacementNamed(AppRoutes.emailVerification);
    } else if (auth.isAuthenticated) {
      Navigator.of(context).pushNamedAndRemoveUntil(
        AppRoutes.home,
        (route) => false,
      );
    }
  }

  void _openLogin() {
    context.read<AuthProvider>().clearMessages();
    Navigator.of(context).pushReplacementNamed(AppRoutes.login);
  }

  void _showTermsDialog() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Terms & Privacy Policy'),
        content: const SingleChildScrollView(
          child: Text(
            'SAHAAY Citizen Safety Network collects your name, email address, '
            'mobile number, and selected Ratnagiri taluka solely for delivering '
            'disaster early warnings, emergency SOS coordination, and relief '
            'shelter updates.\n\n'
            '• Your password is encrypted and never stored in plain text.\n'
            '• Your email is verified before activating full account access.\n'
            '• Emergency contact details are accessible only to authorized '
            'Ratnagiri District Disaster Management personnel during active operations.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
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
            maxWidth: 500,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 8),
                const AuthenticationHeader(
                  title: 'Create Account',
                  subtitle: 'Join SAHAAY for safer communities',
                ),
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _RoleSelectorGrid(
                            selectedRole: _selectedRole,
                            enabled: !isLoading,
                            onSelected: (role) {
                              setState(() => _selectedRole = role);
                            },
                          ),
                          const SizedBox(height: 16),
                          if (auth.errorMessage != null) ...[
                            ErrorMessage(
                              message: auth.errorMessage!,
                              onDismiss: auth.clearMessages,
                            ),
                            const SizedBox(height: 16),
                          ],
                          CustomTextField(
                            controller: _nameController,
                            enabled: !isLoading,
                            label: 'Full Name',
                            hint: 'Enter full name',
                            prefixIcon: Icons.person_outline_rounded,
                            textCapitalization: TextCapitalization.words,
                            maxLength: InputValidator.maxNameLength,
                            autofillHints: const [AutofillHints.name],
                            validator: InputValidator.validateFullName,
                          ),
                          if (_selectedRole == 'shopkeeper') ...[
                            const SizedBox(height: 16),
                            CustomTextField(
                              controller: _shopNameController,
                              enabled: !isLoading,
                              label: 'Shop / Business Name',
                              hint: 'Enter shop name',
                              prefixIcon: Icons.storefront_outlined,
                              textCapitalization: TextCapitalization.words,
                              maxLength: InputValidator.maxShopNameLength,
                              validator: (val) =>
                                  InputValidator.validateShopName(
                                val,
                                required: true,
                              ),
                            ),
                          ],
                          const SizedBox(height: 16),
                          CustomTextField(
                            controller: _emailController,
                            enabled: !isLoading,
                            label: 'Email Address',
                            hint: 'you@example.com',
                            prefixIcon: Icons.email_outlined,
                            keyboardType: TextInputType.emailAddress,
                            maxLength: InputValidator.maxEmailLength,
                            autofillHints: const [AutofillHints.email],
                            validator: InputValidator.validateEmail,
                          ),
                          const SizedBox(height: 16),
                          CustomTextField(
                            controller: _phoneController,
                            enabled: !isLoading,
                            label: 'Mobile Number',
                            hint: '+91 98XXXXXXXX',
                            prefixIcon: Icons.phone_outlined,
                            keyboardType: TextInputType.phone,
                            maxLength: InputValidator.maxPhoneLength,
                            inputFormatters: [
                              FilteringTextInputFormatter.allow(
                                RegExp(r'[0-9+\s()-]'),
                              ),
                            ],
                            autofillHints: const [AutofillHints.telephoneNumber],
                            validator: InputValidator.validateMobile,
                          ),
                          const SizedBox(height: 16),
                          DropdownButtonFormField<String>(
                            initialValue: _selectedTaluka,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Taluka',
                              prefixIcon: Icon(
                                Icons.location_on_outlined,
                                color: AppColors.textMuted,
                                size: 18,
                              ),
                            ),
                            items: AppConstants.talukas
                                .map(
                                  (t) => DropdownMenuItem(
                                    value: t,
                                    child: Text(
                                      t,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                )
                                .toList(),
                            onChanged: isLoading
                                ? null
                                : (value) {
                                    if (value != null) {
                                      setState(() => _selectedTaluka = value);
                                    }
                                  },
                            validator: InputValidator.validateTaluka,
                          ),
                          const SizedBox(height: 16),
                          PasswordTextField(
                            controller: _passwordController,
                            enabled: !isLoading,
                            label: 'Password',
                            hint: 'Minimum 8 characters',
                            textInputAction: TextInputAction.next,
                            autofillHints: const [AutofillHints.newPassword],
                            validator:
                                InputValidator.validateRegistrationPassword,
                            onChanged: (_) => setState(() {}),
                          ),
                          if (_passwordController.text.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            PasswordStrengthIndicator(
                              password: _passwordController.text,
                            ),
                          ],
                          const SizedBox(height: 16),
                          PasswordTextField(
                            controller: _confirmPasswordController,
                            enabled: !isLoading,
                            label: 'Confirm Password',
                            hint: 'Re-enter password',
                            textInputAction: TextInputAction.done,
                            validator: (val) =>
                                InputValidator.validateConfirmPassword(
                              val,
                              _passwordController.text,
                            ),
                            onFieldSubmitted: (_) => _handleRegister(),
                          ),
                          const SizedBox(height: 16),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              SizedBox(
                                width: 24,
                                height: 24,
                                child: Checkbox(
                                  value: _acceptedTerms,
                                  activeColor: AppColors.primaryBlue,
                                  onChanged: isLoading
                                      ? null
                                      : (val) {
                                          setState(() {
                                            _acceptedTerms = val ?? false;
                                            if (_acceptedTerms) {
                                              _showTermsError = false;
                                            }
                                          });
                                        },
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Wrap(
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      'I agree to the ',
                                      style:
                                          Theme.of(context).textTheme.bodySmall,
                                    ),
                                    InkWell(
                                      onTap: _showTermsDialog,
                                      child: Text(
                                        'Terms & Privacy Policy',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(
                                              color: AppColors.primaryBlue,
                                              fontWeight: FontWeight.w700,
                                              decoration:
                                                  TextDecoration.underline,
                                            ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          if (_showTermsError && !_acceptedTerms) ...[
                            const SizedBox(height: 6),
                            Text(
                              'Please accept Terms & Privacy Policy.',
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(
                                    color: AppColors.emergencyRed,
                                    fontWeight: FontWeight.w600,
                                  ),
                            ),
                          ],
                          const SizedBox(height: 20),
                          PrimaryButton(
                            label: 'Create Account',
                            icon: Icons.how_to_reg_rounded,
                            isLoading: isLoading,
                            onPressed: _handleRegister,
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
                      'Already have an account?',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: AppColors.textSecondary,
                          ),
                    ),
                    TextButton(
                      onPressed: isLoading ? null : _openLogin,
                      child: const Text(
                        'Sign In',
                        style: TextStyle(
                          color: AppColors.primaryBlue,
                          fontWeight: FontWeight.w700,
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

class _RoleSelectorGrid extends StatelessWidget {
  const _RoleSelectorGrid({
    required this.selectedRole,
    required this.enabled,
    required this.onSelected,
  });

  final String selectedRole;
  final bool enabled;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final options = const [
      (
        id: 'resident',
        title: 'Resident',
        icon: Icons.home_outlined,
      ),
      (
        id: 'shopkeeper',
        title: 'Shopkeeper',
        icon: Icons.storefront_outlined,
      ),
      (
        id: 'volunteer',
        title: 'Volunteer',
        icon: Icons.volunteer_activism_outlined,
      ),
    ];

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: options.map((opt) {
        final isSelected = selectedRole == opt.id;
        return ChoiceChip(
          selected: isSelected,
          onSelected: enabled ? (_) => onSelected(opt.id) : null,
          avatar: Icon(
            opt.icon,
            size: 16,
            color: isSelected ? AppColors.primaryNavy : AppColors.textSecondary,
          ),
          label: Text(opt.title),
          selectedColor: AppColors.primaryBlueSoft,
          labelStyle: TextStyle(
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
            color: isSelected ? AppColors.primaryNavy : AppColors.textSecondary,
          ),
          side: BorderSide(
            color: isSelected ? AppColors.primaryBlue : AppColors.border,
          ),
        );
      }).toList(),
    );
  }
}
