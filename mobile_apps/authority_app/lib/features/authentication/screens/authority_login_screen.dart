import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/constants/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/responsive_utils.dart';
import '../../../providers/authority_app_provider.dart';
import '../../../widgets/sahaay_command_logo.dart';

/// Authority Officer Login UI template.
class AuthorityLoginScreen extends StatefulWidget {
  const AuthorityLoginScreen({super.key});

  @override
  State<AuthorityLoginScreen> createState() => _AuthorityLoginScreenState();
}

class _AuthorityLoginScreenState extends State<AuthorityLoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _officerIdController = TextEditingController(text: 'AUTH-DIST-001');
  final _officerNameController =
      TextEditingController(text: 'Rajeshwar Patil, IAS');
  final _passwordController = TextEditingController(text: '••••••••');

  String _selectedRole = AppConstants.officerRoles.first;
  String _selectedJurisdiction = AppConstants.jurisdictions.first;

  @override
  void dispose() {
    _officerIdController.dispose();
    _officerNameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _enterCommandCenter() {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    context.read<AuthorityAppProvider>().updateLoginTemplate(
          officerName: _officerNameController.text,
          role: _selectedRole,
          jurisdiction: _selectedJurisdiction,
        );
    context.read<AuthorityAppProvider>().setTabIndex(0);
    Navigator.of(context).pushReplacementNamed(AppRoutes.dashboard);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: ResponsiveUtils.pagePadding(context),
          child: ResponsiveContentContainer(
            maxWidth: 480,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 20),
                Row(
                  children: [
                    const SahaayCommandLogo(size: 54),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'SAHAAY Command',
                            style: Theme.of(context)
                                .textTheme
                                .headlineSmall
                                ?.copyWith(
                                  color: AppColors.primaryNavy,
                                  fontWeight: FontWeight.w800,
                                ),
                          ),
                          Text(
                            'Disaster Authority Incident Operations',
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Authorized Officer Sign In',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'UI template — RBAC & FastAPI auth will connect later.',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          const SizedBox(height: 18),
                          TextFormField(
                            controller: _officerIdController,
                            decoration: const InputDecoration(
                              labelText: 'Officer Service ID',
                              prefixIcon: Icon(Icons.badge_outlined),
                            ),
                            validator: (v) => (v == null || v.trim().isEmpty)
                                ? 'Enter Officer ID'
                                : null,
                          ),
                          const SizedBox(height: 14),
                          TextFormField(
                            controller: _officerNameController,
                            decoration: const InputDecoration(
                              labelText: 'Officer Display Name',
                              prefixIcon: Icon(Icons.person_outline_rounded),
                            ),
                          ),
                          const SizedBox(height: 14),
                          TextFormField(
                            controller: _passwordController,
                            obscureText: true,
                            decoration: const InputDecoration(
                              labelText: 'Command Passcode',
                              prefixIcon: Icon(Icons.lock_outline_rounded),
                            ),
                          ),
                          const SizedBox(height: 14),
                          DropdownButtonFormField<String>(
                            initialValue: _selectedRole,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Authority Role',
                              prefixIcon: Icon(Icons.security_rounded),
                            ),
                            items: AppConstants.officerRoles
                                .map(
                                  (r) => DropdownMenuItem(
                                    value: r,
                                    child: Text(r),
                                  ),
                                )
                                .toList(),
                            onChanged: (v) {
                              if (v != null) setState(() => _selectedRole = v);
                            },
                          ),
                          const SizedBox(height: 14),
                          DropdownButtonFormField<String>(
                            initialValue: _selectedJurisdiction,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Operational Jurisdiction',
                              prefixIcon: Icon(Icons.map_outlined),
                            ),
                            items: AppConstants.jurisdictions
                                .map(
                                  (j) => DropdownMenuItem(
                                    value: j,
                                    child: Text(j),
                                  ),
                                )
                                .toList(),
                            onChanged: (v) {
                              if (v != null) {
                                setState(() => _selectedJurisdiction = v);
                              }
                            },
                          ),
                          const SizedBox(height: 22),
                          FilledButton.icon(
                            onPressed: _enterCommandCenter,
                            icon: const Icon(Icons.login_rounded),
                            label: const Text('Enter Command Center'),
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
