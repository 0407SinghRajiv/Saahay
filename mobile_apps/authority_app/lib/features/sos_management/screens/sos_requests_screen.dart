import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/responsive_utils.dart';
import '../../../models/sos_ticket_model.dart';
import '../../../providers/authority_app_provider.dart';
import '../../../widgets/command_status_badge.dart';

/// SOS Requests triage queue template for SAHAAY Authority App.
class SosRequestsScreen extends StatefulWidget {
  const SosRequestsScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  State<SosRequestsScreen> createState() => _SosRequestsScreenState();
}

class _SosRequestsScreenState extends State<SosRequestsScreen> {
  SosTicketStatus? _statusFilter;

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AuthorityAppProvider>();
    final tickets = _statusFilter == null
        ? provider.sosTickets
        : provider.sosTickets.where((t) => t.status == _statusFilter).toList();

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: !widget.embedded,
        title: const Text('SOS Requests'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: ResponsiveUtils.pagePadding(context),
          child: ResponsiveContentContainer(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      FilterChip(
                        label: const Text('All'),
                        selected: _statusFilter == null,
                        onSelected: (_) => setState(() => _statusFilter = null),
                      ),
                      const SizedBox(width: 8),
                      FilterChip(
                        label: const Text('Pending'),
                        selected: _statusFilter == SosTicketStatus.pending,
                        onSelected: (_) => setState(
                          () => _statusFilter = SosTicketStatus.pending,
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilterChip(
                        label: const Text('Dispatched'),
                        selected: _statusFilter == SosTicketStatus.dispatched,
                        onSelected: (_) => setState(
                          () => _statusFilter = SosTicketStatus.dispatched,
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilterChip(
                        label: const Text('Resolved'),
                        selected: _statusFilter == SosTicketStatus.resolved,
                        onSelected: (_) => setState(
                          () => _statusFilter = SosTicketStatus.resolved,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                ...tickets.map((ticket) {
                  final (label, color, soft) = switch (ticket.status) {
                    SosTicketStatus.pending => (
                        'PENDING',
                        AppColors.emergencyRed,
                        AppColors.emergencyRedSoft,
                      ),
                    SosTicketStatus.dispatched => (
                        'DISPATCHED',
                        AppColors.warningOrange,
                        AppColors.warningOrangeSoft,
                      ),
                    SosTicketStatus.resolved => (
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
                                  label: label,
                                  color: color,
                                  backgroundColor: soft,
                                ),
                                Text(
                                  '${ticket.id} • ${ticket.receivedAtLabel}',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Text(
                              '${ticket.citizenName} (${ticket.peopleCount} people)',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${ticket.taluka} • ${ticket.emergencyType}',
                              style: const TextStyle(
                                color: AppColors.primaryBlue,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(ticket.locationNote),
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                if (ticket.status == SosTicketStatus.pending)
                                  FilledButton.icon(
                                    onPressed: () => provider.updateSosStatus(
                                      ticket.id,
                                      SosTicketStatus.dispatched,
                                    ),
                                    icon: const Icon(Icons.send_rounded),
                                    label: const Text('Dispatch Unit (UI)'),
                                  ),
                                if (ticket.status != SosTicketStatus.resolved)
                                  OutlinedButton.icon(
                                    onPressed: () => provider.updateSosStatus(
                                      ticket.id,
                                      SosTicketStatus.resolved,
                                    ),
                                    icon: const Icon(Icons.check_circle_outline),
                                    label: const Text('Mark Resolved'),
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
