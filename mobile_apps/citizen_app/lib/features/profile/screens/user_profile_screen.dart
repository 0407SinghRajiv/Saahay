import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/constants/app_routes.dart';
import '../../../core/security/input_validator.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/responsive_utils.dart';
import '../../../providers/citizen_app_provider.dart';
import '../../../widgets/sahaay_brand_logo.dart';
import '../../../widgets/status_badge.dart';
import '../../authentication/presentation/providers/auth_provider.dart';

/// User Profile screen for SAHAAY Citizen App.
class UserProfileScreen extends StatelessWidget {
  const UserProfileScreen({super.key, this.embedded = false});

  final bool embedded;

  Future<void> _openEditProfileSheet(
    BuildContext context,
    AuthProvider auth,
    CitizenAppProvider provider,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _EditProfileSheet(
        auth: auth,
        provider: provider,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<CitizenAppProvider>();
    final auth = context.watch<AuthProvider>();
    final profile = provider.profile;

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: !embedded,
        title: const Text('My Profile'),
        actions: [
          IconButton(
            tooltip: 'Edit Profile',
            onPressed: () => _openEditProfileSheet(context, auth, provider),
            icon: const Icon(Icons.edit_outlined, size: 20),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: ResponsiveUtils.pagePadding(context),
          child: ResponsiveContentContainer(
            maxWidth: 680,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Row(
                      children: [
                        Container(
                          width: 60,
                          height: 60,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: AppColors.primaryBlueSoft,
                            borderRadius:
                                BorderRadius.circular(AppTheme.radiusCard),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: Text(
                            profile.fullName.isNotEmpty
                                ? profile.fullName[0].toUpperCase()
                                : 'C',
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w600,
                              color: AppColors.primaryNavy,
                            ),
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                profile.fullName,
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                profile.phone,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodyMedium
                                    ?.copyWith(
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                              ),
                              if (profile.email.isNotEmpty) ...[
                                const SizedBox(height: 2),
                                Text(
                                  profile.email,
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                              const SizedBox(height: 8),
                              StatusBadge(
                                label: profile.role,
                                color: AppColors.primaryBlue,
                                backgroundColor: AppColors.primaryBlueSoft,
                                showDot: true,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Card(
                  child: Column(
                    children: [
                      ListTile(
                        leading: const Icon(
                          Icons.location_on_outlined,
                          size: 20,
                          color: AppColors.textSecondary,
                        ),
                        title: const Text('Primary Taluka'),
                        subtitle: Text(profile.taluka),
                        trailing: DropdownButton<String>(
                          value: profile.taluka,
                          underline: const SizedBox.shrink(),
                          items: AppConstants.talukas
                              .map(
                                (t) => DropdownMenuItem(
                                  value: t,
                                  child: Text(t),
                                ),
                              )
                              .toList(),
                          onChanged: (value) {
                            if (value != null) {
                              provider.setSelectedTaluka(value);
                            }
                          },
                        ),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(
                          Icons.contact_emergency_outlined,
                          size: 20,
                          color: AppColors.textSecondary,
                        ),
                        title: const Text('Emergency Helpline'),
                        subtitle: Text(
                          profile.emergencyContact,
                          style: const TextStyle(
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      const Divider(height: 1),
                      SwitchListTile(
                        secondary: const Icon(
                          Icons.sms_outlined,
                          size: 20,
                          color: AppColors.textSecondary,
                        ),
                        title: const Text('SMS & Broadcast Alerts'),
                        subtitle: const Text(
                          'Receive district flood advisories via SMS',
                        ),
                        value: provider.smsAlertsEnabled,
                        onChanged: provider.toggleSmsAlerts,
                      ),
                      const Divider(height: 1),
                      SwitchListTile(
                        secondary: const Icon(
                          Icons.my_location_outlined,
                          size: 20,
                          color: AppColors.textSecondary,
                        ),
                        title: const Text('Share Location During SOS'),
                        subtitle: const Text(
                          'Attach GPS coordinates to emergency requests',
                        ),
                        value: provider.locationSharingPreviewEnabled,
                        onChanged: provider.toggleLocationPreview,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            const SahaayBrandLogo(
                              size: 48,
                              showBorder: true,
                              elevation: false,
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 4,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      Text(
                                        AppConstants.appName,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium
                                            ?.copyWith(
                                              color: AppColors.primaryNavy,
                                            ),
                                      ),
                                      const StatusBadge(
                                        label: 'v${AppConstants.appVersion}',
                                        color: AppColors.textSecondary,
                                        backgroundColor:
                                            AppColors.surfaceSubtle,
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    AppConstants.appFullTitle,
                                    style:
                                        Theme.of(context).textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceSubtle,
                            borderRadius:
                                BorderRadius.circular(AppTheme.radiusInner),
                          ),
                          child: Text(
                            '"${AppConstants.appTagline}"',
                            textAlign: TextAlign.center,
                            style:
                                Theme.of(context).textTheme.bodySmall?.copyWith(
                                      color: AppColors.primaryNavy,
                                      fontWeight: FontWeight.w500,
                                    ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                OutlinedButton.icon(
                  onPressed: auth.isLoading
                      ? null
                      : () async {
                          await context.read<AuthProvider>().signOut();
                          if (!context.mounted) return;
                          Navigator.of(context).pushNamedAndRemoveUntil(
                            AppRoutes.login,
                            (route) => false,
                          );
                        },
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(
                      color: AppColors.emergencyRed.withValues(alpha: 0.35),
                    ),
                  ),
                  icon: auth.isLoading
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppColors.emergencyRed,
                          ),
                        )
                      : const Icon(
                          Icons.logout_rounded,
                          size: 18,
                          color: AppColors.emergencyRed,
                        ),
                  label: Text(
                    auth.isLoading ? 'Signing Out...' : 'Sign Out',
                    style: const TextStyle(color: AppColors.emergencyRed),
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

class _EditProfileSheet extends StatefulWidget {
  const _EditProfileSheet({
    required this.auth,
    required this.provider,
  });

  final AuthProvider auth;
  final CitizenAppProvider provider;

  @override
  State<_EditProfileSheet> createState() => _EditProfileSheetState();
}

class _EditProfileSheetState extends State<_EditProfileSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _phoneController;
  late final TextEditingController _shopController;
  late String _selectedTaluka;
  late bool _isShopkeeper;
  String? _submitError;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final user = widget.auth.currentUser;
    final profile = widget.provider.profile;
    _nameController = TextEditingController(
      text: user?.fullName ?? profile.fullName,
    );
    _phoneController = TextEditingController(
      text:
          user?.phone ?? (profile.phone == 'Not provided' ? '' : profile.phone),
    );
    _shopController = TextEditingController(text: user?.shopName ?? '');
    _selectedTaluka = AppConstants.talukas.contains(profile.taluka)
        ? profile.taluka
        : AppConstants.talukas.first;
    _isShopkeeper = (user?.role ?? '').toLowerCase() == 'shopkeeper';
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _shopController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _saving = true;
      _submitError = null;
    });

    final ok = await widget.auth.updateProfile(
      fullName: _nameController.text,
      phone: _phoneController.text,
      taluka: _selectedTaluka,
      shopName: _isShopkeeper ? _shopController.text : null,
    );
    if (!mounted) return;

    if (ok) {
      await widget.provider.setSelectedTaluka(_selectedTaluka);
      if (!mounted) return;
      final messenger = ScaffoldMessenger.maybeOf(context);
      Navigator.of(context).pop();
      messenger?.showSnackBar(
        const SnackBar(content: Text('Profile updated successfully')),
      );
    } else {
      setState(() {
        _saving = false;
        _submitError =
            widget.auth.errorMessage ?? 'Unable to update profile right now.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          16,
          20,
          MediaQuery.viewInsetsOf(context).bottom + 20,
        ),
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Edit Profile',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                    IconButton(
                      onPressed:
                          _saving ? null : () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded, size: 20),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'Changes sync with your SAHAAY citizen account. Role cannot be altered.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 14),
                if (_submitError != null) ...[
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.emergencyRedSoft,
                      borderRadius:
                          BorderRadius.circular(AppTheme.radiusControl),
                    ),
                    child: Text(
                      _submitError!,
                      style: const TextStyle(
                        color: AppColors.emergencyRed,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                TextFormField(
                  controller: _nameController,
                  decoration: const InputDecoration(
                    labelText: 'Full Name',
                    prefixIcon: Icon(Icons.person_outline_rounded, size: 18),
                  ),
                  validator: InputValidator.validateFullName,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _phoneController,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'Mobile Number',
                    prefixIcon: Icon(Icons.phone_outlined, size: 18),
                  ),
                  validator: InputValidator.validateMobile,
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _selectedTaluka,
                  decoration: const InputDecoration(
                    labelText: 'Primary Taluka',
                    prefixIcon: Icon(Icons.location_on_outlined, size: 18),
                  ),
                  items: AppConstants.talukas
                      .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => _selectedTaluka = v);
                  },
                ),
                if (_isShopkeeper) ...[
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _shopController,
                    decoration: const InputDecoration(
                      labelText: 'Shop / Business Name',
                      prefixIcon: Icon(Icons.storefront_outlined, size: 18),
                    ),
                    validator: (v) =>
                        InputValidator.validateShopName(v, required: true),
                  ),
                ],
                const SizedBox(height: 18),
                FilledButton(
                  onPressed: _saving ? null : _save,
                  child: _saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('Save Changes'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
