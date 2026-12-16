import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/constants/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/responsive_utils.dart';
import '../../../providers/authority_app_provider.dart';
import '../../../widgets/command_status_badge.dart';

/// Authority Profile UI template for SAHAAY Authority App.
class AuthorityProfileScreen extends StatelessWidget {
  const AuthorityProfileScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AuthorityAppProvider>();
    final profile = provider.profile;

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: !embedded,
        title: const Text('Authority Profile'),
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
                        const CircleAvatar(
                          radius: 32,
                          backgroundColor: AppColors.primaryNavy,
                          child: Icon(
                            Icons.shield_rounded,
                            color: Colors.white,
                            size: 32,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                profile.name,
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                              const SizedBox(height: 4),
                              Text(profile.designation),
                              const SizedBox(height: 8),
                              CommandStatusBadge(
                                label: profile.officerId,
                                color: AppColors.primaryNavy,
                                backgroundColor: AppColors.surfaceSubtle,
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
                        leading: const Icon(Icons.security_rounded),
                        title: const Text('Assigned Role'),
                        subtitle: Text(profile.role),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.map_outlined),
                        title: const Text('Jurisdiction'),
                        subtitle: Text(profile.jurisdiction),
                        trailing: DropdownButton<String>(
                          value: profile.jurisdiction,
                          underline: const SizedBox.shrink(),
                          items: AppConstants.jurisdictions
                              .map(
                                (j) => DropdownMenuItem(
                                  value: j,
                                  child: Text(j),
                                ),
                              )
                              .toList(),
                          onChanged: (v) {
                            if (v != null) provider.setJurisdiction(v);
                          },
                        ),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.call_outlined),
                        title: const Text('EOC Control Room Line'),
                        subtitle: Text(profile.controlRoomPhone),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                OutlinedButton.icon(
                  onPressed: () async {
                    await provider.logoutAndClearCache();
                    if (!context.mounted) return;
                    Navigator.of(context).pushNamedAndRemoveUntil(
                      AppRoutes.login,
                      (route) => false,
                    );
                  },
                  icon: const Icon(
                    Icons.logout_rounded,
                    color: AppColors.emergencyRed,
                  ),
                  label: const Text(
                    'Sign Out of Command Center',
                    style: TextStyle(color: AppColors.emergencyRed),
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
