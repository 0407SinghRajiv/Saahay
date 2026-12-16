import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/responsive_utils.dart';
import '../../../models/incident_ticket_model.dart';
import '../../../providers/authority_app_provider.dart';
import '../../../widgets/command_status_badge.dart';

/// Incident Management & Risk Verification Triage UI for SAHAAY Authority App.
class IncidentManagementScreen extends StatefulWidget {
  const IncidentManagementScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  State<IncidentManagementScreen> createState() =>
      _IncidentManagementScreenState();
}

class _IncidentManagementScreenState extends State<IncidentManagementScreen> {
  String _filter = 'all';

  (String, Color, Color) _statusBadgeStyle(IncidentStatus status) {
    return switch (status) {
      IncidentStatus.communityReported => (
          'CRITICAL • UNVERIFIED',
          AppColors.warningOrange,
          AppColors.warningOrangeSoft,
        ),
      IncidentStatus.pendingVerification || IncidentStatus.open => (
          'PENDING REVIEW',
          AppColors.primaryBlue,
          AppColors.primaryBlueSoft,
        ),
      IncidentStatus.verified => (
          'VERIFIED',
          AppColors.safeGreen,
          AppColors.safeGreenSoft,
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
      IncidentStatus.rejected => (
          'REJECTED',
          AppColors.emergencyRed,
          AppColors.emergencyRedSoft,
        ),
    };
  }

  Future<void> _openRulesDialog(
    BuildContext context,
    AuthorityAppProvider provider,
  ) async {
    await provider.loadClassificationRules();
    if (!context.mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final rules = provider.classificationRules;
          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.7,
            maxChildSize: 0.9,
            builder: (_, scrollCtrl) => Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Risk Classification Rules (Backend)',
                    style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Toggle immediate citizen map visibility for incident categories.',
                    style: Theme.of(ctx).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: rules.isEmpty
                        ? const Center(
                            child: Text(
                              'Connect to backend to manage classification rules.',
                            ),
                          )
                        : ListView.builder(
                            controller: scrollCtrl,
                            itemCount: rules.length,
                            itemBuilder: (_, idx) {
                              final r = rules[idx];
                              final instant = r['public_map_visible'] == true;
                              return SwitchListTile(
                                title: Text(
                                  '${r['category_pattern']} (${r['min_severity']}+)',
                                ),
                                subtitle: Text(
                                  '${r['risk_classification']} • ${instant ? 'Instant Citizen Map' : 'Requires Verification'}',
                                ),
                                value: instant,
                                onChanged: (val) async {
                                  await provider.saveClassificationRule({
                                    ...r,
                                    'public_map_visible': val,
                                    'initial_status': val
                                        ? 'community_reported'
                                        : 'pending_verification',
                                    'notify_authority_immediately': val,
                                  });
                                  setSheetState(() {});
                                },
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AuthorityAppProvider>();
    final incidents = provider.incidents.where((inc) {
      return switch (_filter) {
        'community_reported' => inc.status == IncidentStatus.communityReported,
        'pending_verification' => inc.isPendingReview,
        'stale' => inc.isStale,
        'verified' => inc.status == IncidentStatus.verified ||
            inc.status == IncidentStatus.inProgress,
        'resolved' => inc.status == IncidentStatus.resolved,
        _ => true,
      };
    }).toList();

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: !widget.embedded,
        title: const Text('Incident Management'),
        actions: [
          IconButton(
            tooltip: 'Classification Rules',
            onPressed: () => _openRulesDialog(context, provider),
            icon: const Icon(Icons.tune_rounded),
          ),
          IconButton(
            tooltip: 'Refresh Incidents',
            onPressed: provider.refreshCommandDashboard,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: ResponsiveUtils.pagePadding(context),
          child: ResponsiveContentContainer(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (provider.criticalUnverifiedCount > 0 ||
                    provider.staleIncidentsCount > 0)
                  Card(
                    color: AppColors.warningOrangeSoft,
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.notification_important_rounded,
                            color: AppColors.warningOrange,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              '${provider.criticalUnverifiedCount} live unverified critical reports on Citizen Map • '
                              '${provider.pendingVerificationCount} awaiting pre-publication review • '
                              '${provider.staleIncidentsCount} flagged stale.',
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final entry in [
                        ('all', 'All (${provider.incidents.length})'),
                        (
                          'community_reported',
                          'Critical Unverified (${provider.criticalUnverifiedCount})',
                        ),
                        (
                          'pending_verification',
                          'Pending Review (${provider.pendingVerificationCount})',
                        ),
                        ('stale', 'Stale (${provider.staleIncidentsCount})'),
                        ('verified', 'Verified / Active'),
                        ('resolved', 'Resolved'),
                      ])
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(entry.$2),
                            selected: _filter == entry.$1,
                            onSelected: (_) =>
                                setState(() => _filter = entry.$1),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                ...incidents.map((incident) {
                  final (label, color, soft) =
                      _statusBadgeStyle(incident.status);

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
                                  label:
                                      '$label • ${incident.severity.toUpperCase()}',
                                  color: color,
                                  backgroundColor: soft,
                                ),
                                if (incident.isStale)
                                  const CommandStatusBadge(
                                    label: 'STALE • REVALIDATE',
                                    color: AppColors.warningOrange,
                                    backgroundColor:
                                        AppColors.warningOrangeSoft,
                                  ),
                                if (incident.officialWarning)
                                  const CommandStatusBadge(
                                    label: 'OFFICIAL WARNING',
                                    color: AppColors.emergencyRed,
                                    backgroundColor: AppColors.emergencyRedSoft,
                                  ),
                                Text(
                                  '${incident.id} • ${incident.reportedAtLabel}',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Text(
                              incident.title.isNotEmpty
                                  ? '${incident.title} (${incident.category} — ${incident.taluka})'
                                  : '${incident.category} — ${incident.taluka}',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${incident.location} • Reported by ${incident.reportedBy} • '
                              'Confirm ${incident.confirmCount} / Inaccurate ${incident.inaccurateCount} / Worsened ${incident.worsenedCount}',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            const SizedBox(height: 8),
                            Text(incident.summary),
                            if (incident.photoUrl.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: Image.network(
                                  incident.photoUrl,
                                  height: 120,
                                  width: double.infinity,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) =>
                                      const SizedBox.shrink(),
                                ),
                              ),
                            ],
                            if (incident.verificationHistory.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Text(
                                'Last audit: ${incident.verificationHistory.first['action']} '
                                'by ${incident.verificationHistory.first['actor_name'] ?? 'System'}',
                                style: Theme.of(context)
                                    .textTheme
                                    .labelSmall
                                    ?.copyWith(color: AppColors.textMuted),
                              ),
                            ],
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                if (incident.status ==
                                        IncidentStatus.communityReported ||
                                    incident.isPendingReview)
                                  FilledButton(
                                    onPressed: () =>
                                        provider.verifyIncidentAction(
                                      incidentId: incident.id,
                                      action: 'verify',
                                      notes: 'Verified by Authority officer',
                                    ),
                                    child: const Text('Verify & Publish'),
                                  ),
                                if (incident.status ==
                                        IncidentStatus.communityReported ||
                                    incident.status == IncidentStatus.verified)
                                  FilledButton.tonal(
                                    onPressed: () =>
                                        provider.verifyIncidentAction(
                                      incidentId: incident.id,
                                      action: 'escalate',
                                      notes:
                                          'Escalated to official disaster warning',
                                    ),
                                    child: const Text('Escalate Alert'),
                                  ),
                                if (incident.status == IncidentStatus.open ||
                                    incident.status == IncidentStatus.verified)
                                  OutlinedButton(
                                    onPressed: () =>
                                        provider.verifyIncidentAction(
                                      incidentId: incident.id,
                                      action: 'in_progress',
                                    ),
                                    child: const Text('Assign Response'),
                                  ),
                                if (incident.isStale)
                                  OutlinedButton(
                                    onPressed: () =>
                                        provider.verifyIncidentAction(
                                      incidentId: incident.id,
                                      action: 'revalidate',
                                      notes: 'Revalidated active status',
                                    ),
                                    child: const Text('Revalidate'),
                                  ),
                                if (incident.status != IncidentStatus.rejected &&
                                    incident.status != IncidentStatus.resolved)
                                  OutlinedButton(
                                    onPressed: () =>
                                        provider.verifyIncidentAction(
                                      incidentId: incident.id,
                                      action: 'reject',
                                      notes: 'Rejected by Authority',
                                    ),
                                    child: const Text('Reject'),
                                  ),
                                if (incident.status != IncidentStatus.resolved &&
                                    incident.status != IncidentStatus.rejected)
                                  OutlinedButton(
                                    onPressed: () =>
                                        provider.verifyIncidentAction(
                                      incidentId: incident.id,
                                      action: 'resolve',
                                      notes: 'Incident resolved on ground',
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
