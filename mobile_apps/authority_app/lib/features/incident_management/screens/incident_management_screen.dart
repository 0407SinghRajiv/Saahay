import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/responsive_utils.dart';
import '../../../models/incident_ticket_model.dart';
import '../../../providers/authority_app_provider.dart';
import '../../../widgets/command_status_badge.dart';

/// Incident Management UI template for SAHAAY Authority App.
class IncidentManagementScreen extends StatelessWidget {
  const IncidentManagementScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AuthorityAppProvider>();

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: !embedded,
        title: const Text('Incident Management'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: ResponsiveUtils.pagePadding(context),
          child: ResponsiveContentContainer(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ...provider.incidents.map((incident) {
                  final (label, color, soft) = switch (incident.status) {
                    IncidentStatus.open => (
                        'OPEN',
                        AppColors.emergencyRed,
                        AppColors.emergencyRedSoft,
                      ),
                    IncidentStatus.inProgress => (
                        'IN PROGRESS',
                        AppColors.warningOrange,
                        AppColors.warningOrangeSoft,
                      ),
                    IncidentStatus.resolved => (
                        'RESOLVED',
                        AppColors.safeGreen,
                        AppColors.safeGreenSoft,
                      ),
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
                                  label: '$label • ${incident.severity.toUpperCase()}',
                                  color: color,
                                  backgroundColor: soft,
                                ),
                                Text(
                                  '${incident.id} • ${incident.reportedAtLabel}',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Text(
                              '${incident.category} — ${incident.taluka}',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${incident.location} • Reported by ${incident.reportedBy}',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            const SizedBox(height: 8),
                            Text(incident.summary),
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 8,
                              children: [
                                if (incident.status == IncidentStatus.open)
                                  FilledButton(
                                    onPressed: () =>
                                        provider.updateIncidentStatus(
                                      incident.id,
                                      IncidentStatus.inProgress,
                                    ),
                                    child: const Text('Assign Response'),
                                  ),
                                if (incident.status != IncidentStatus.resolved)
                                  OutlinedButton(
                                    onPressed: () =>
                                        provider.updateIncidentStatus(
                                      incident.id,
                                      IncidentStatus.resolved,
                                    ),
                                    child: const Text('Resolve Ticket'),
                                  ),
                              ],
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
