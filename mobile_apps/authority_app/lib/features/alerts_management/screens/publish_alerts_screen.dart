import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/responsive_utils.dart';
import '../../../models/authority_alert_model.dart';
import '../../../providers/authority_app_provider.dart';
import '../../../widgets/command_status_badge.dart';

/// Publish Disaster Alerts UI template for SAHAAY Authority App.
class PublishAlertsScreen extends StatefulWidget {
  const PublishAlertsScreen({super.key});

  @override
  State<PublishAlertsScreen> createState() => _PublishAlertsScreenState();
}

class _PublishAlertsScreenState extends State<PublishAlertsScreen> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _messageController = TextEditingController();

  String _selectedTaluka = 'Chiplun';
  String _selectedSeverity = 'Warning';
  bool _includeSmsPreview = true;

  @override
  void dispose() {
    _titleController.dispose();
    _messageController.dispose();
    super.dispose();
  }

  void _saveAlertTemplate() {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final draft = AuthorityAlert(
      id: 'PUB-${DateTime.now().millisecondsSinceEpoch % 1000}',
      title: _titleController.text.trim(),
      taluka: _selectedTaluka,
      severity: _selectedSeverity,
      channelSummary: _includeSmsPreview
          ? 'App Banner + SMS Preview (Template)'
          : 'App Banner (Template)',
      message: _messageController.text.trim(),
      status: 'Template Draft',
      timestampLabel: 'Just now',
    );

    context.read<AuthorityAppProvider>().addTemplateAlert(draft);
    _titleController.clear();
    _messageController.clear();

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Alert saved to local template list (no live broadcast).'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final alerts = context.watch<AuthorityAppProvider>().alerts;

    return Scaffold(
      appBar: AppBar(title: const Text('Publish Disaster Alerts')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: ResponsiveUtils.pagePadding(context),
          child: ResponsiveContentContainer(
            maxWidth: 780,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Compose Advisory / Alert',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 14),
                          TextFormField(
                            controller: _titleController,
                            decoration: const InputDecoration(
                              labelText: 'Alert Headline',
                              prefixIcon: Icon(Icons.campaign_outlined),
                            ),
                            validator: (v) => (v == null || v.trim().isEmpty)
                                ? 'Enter an alert headline'
                                : null,
                          ),
                          const SizedBox(height: 14),
                          DropdownButtonFormField<String>(
                            initialValue: _selectedTaluka,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Target Taluka',
                              prefixIcon: Icon(Icons.location_on_outlined),
                            ),
                            items: AppConstants.jurisdictions
                                .skip(1)
                                .map(
                                  (t) => DropdownMenuItem(
                                    value: t,
                                    child: Text(t),
                                  ),
                                )
                                .toList(),
                            onChanged: (v) {
                              if (v != null) setState(() => _selectedTaluka = v);
                            },
                          ),
                          const SizedBox(height: 14),
                          Wrap(
                            spacing: 8,
                            children: ['Advisory', 'Warning', 'Critical']
                                .map(
                                  (sev) => ChoiceChip(
                                    label: Text(sev),
                                    selected: _selectedSeverity == sev,
                                    onSelected: (_) =>
                                        setState(() => _selectedSeverity = sev),
                                  ),
                                )
                                .toList(),
                          ),
                          const SizedBox(height: 14),
                          TextFormField(
                            controller: _messageController,
                            maxLines: 3,
                            decoration: const InputDecoration(
                              labelText: 'Citizen Safety Instructions',
                              alignLabelWithHint: true,
                            ),
                            validator: (v) => (v == null || v.trim().isEmpty)
                                ? 'Enter instructions for citizens'
                                : null,
                          ),
                          const SizedBox(height: 8),
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Include SMS / WhatsApp Channel'),
                            subtitle: const Text('Future broadcast gateway hook'),
                            value: _includeSmsPreview,
                            onChanged: (v) =>
                                setState(() => _includeSmsPreview = v),
                          ),
                          const SizedBox(height: 12),
                          FilledButton.icon(
                            onPressed: _saveAlertTemplate,
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.emergencyRed,
                            ),
                            icon: const Icon(Icons.publish_rounded),
                            label: const Text('Save Alert Draft (Template)'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  'Alert Feed (Sample)',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 10),
                ...alerts.map(
                  (a) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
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
                                  label: '${a.severity.toUpperCase()} • ${a.status.toUpperCase()}',
                                  color: a.severity == 'Critical'
                                      ? AppColors.emergencyRed
                                      : AppColors.warningOrange,
                                  backgroundColor: a.severity == 'Critical'
                                      ? AppColors.emergencyRedSoft
                                      : AppColors.warningOrangeSoft,
                                ),
                                Text(
                                  a.timestampLabel,
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              a.title,
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 4),
                            Text('${a.taluka} • ${a.channelSummary}'),
                            const SizedBox(height: 6),
                            Text(a.message),
                          ],
                        ),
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
