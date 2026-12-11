import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/responsive_utils.dart';
import '../../../providers/authority_app_provider.dart';
import '../../../widgets/command_status_badge.dart';

/// Rescue Operations coordination UI template for SAHAAY Authority App.
class RescueOperationsScreen extends StatelessWidget {
  const RescueOperationsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AuthorityAppProvider>();

    return Scaffold(
      appBar: AppBar(title: const Text('Rescue Operations')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: ResponsiveUtils.pagePadding(context),
          child: ResponsiveContentContainer(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ...provider.rescueTeams.map((unit) {
                  final (color, soft) = switch (unit.status) {
                    'Deployed' => (
                        AppColors.safeGreen,
                        AppColors.safeGreenSoft,
                      ),
                    'En Route' => (
                        AppColors.warningOrange,
                        AppColors.warningOrangeSoft,
                      ),
                    _ => (AppColors.primaryBlue, AppColors.primaryBlueSoft),
                  };

                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                CommandStatusBadge(
                                  label: '${unit.agency} • ${unit.status.toUpperCase()}',
                                  color: color,
                                  backgroundColor: soft,
                                ),
                                Text(unit.id),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Text(
                              unit.unitName,
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Sector: ${unit.assignedTaluka} • '
                              '${unit.personnelCount} personnel • '
                              '${unit.boatsCount} rescue boats',
                            ),
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 8,
                              children: ['Standby', 'En Route', 'Deployed']
                                  .map(
                                    (status) => ChoiceChip(
                                      label: Text(status),
                                      selected: unit.status == status,
                                      onSelected: (_) =>
                                          provider.updateRescueTeamStatus(
                                        unit.id,
                                        status,
                                      ),
                                    ),
                                  )
                                  .toList(),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
