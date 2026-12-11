import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/responsive_utils.dart';
import '../../../models/incident_report_model.dart';
import '../../../providers/citizen_app_provider.dart';
import '../../../widgets/section_header.dart';
import '../../../widgets/status_badge.dart';

/// Incident reporting screen for the SAHAAY Citizen App.
class ReportIncidentScreen extends StatefulWidget {
  const ReportIncidentScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  State<ReportIncidentScreen> createState() => _ReportIncidentScreenState();
}

class _ReportIncidentScreenState extends State<ReportIncidentScreen> {
  final _formKey = GlobalKey<FormState>();
  final _locationController = TextEditingController();
  final _descriptionController = TextEditingController();

  String _category = 'Waterlogging';
  String _severity = 'High';
  late String _taluka;

  static const _categories = [
    'Waterlogging',
    'Road Blocked',
    'Landslide',
    'Bridge Damage',
    'Power Outage',
  ];

  @override
  void initState() {
    super.initState();
    _taluka = context.read<CitizenAppProvider>().selectedTaluka;
  }

  @override
  void dispose() {
    _locationController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  void _submitDraft() {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final draft = IncidentReport(
      id: 'INC-${DateTime.now().millisecondsSinceEpoch % 1000}',
      category: _category,
      severity: _severity,
      taluka: _taluka,
      locationNote: _locationController.text.trim(),
      description: _descriptionController.text.trim(),
      reportedAtLabel: 'Just now',
      status: 'Logged locally',
    );

    context.read<CitizenAppProvider>().addTemplateIncident(draft);
    _locationController.clear();
    _descriptionController.clear();

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Incident saved to local citizen log'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final reports = context.watch<CitizenAppProvider>().incidents;

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: !widget.embedded,
        title: const Text('Report Incident'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: ResponsiveUtils.pagePadding(context),
          child: ResponsiveContentContainer(
            maxWidth: 760,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'New Incident Report',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 16),
                          DropdownButtonFormField<String>(
                            initialValue: _category,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Incident Type',
                              prefixIcon: Icon(
                                Icons.category_outlined,
                                size: 18,
                                color: AppColors.textMuted,
                              ),
                            ),
                            items: _categories
                                .map(
                                  (c) => DropdownMenuItem(
                                    value: c,
                                    child: Text(c),
                                  ),
                                )
                                .toList(),
                            onChanged: (v) {
                              if (v != null) setState(() => _category = v);
                            },
                          ),
                          const SizedBox(height: 16),
                          DropdownButtonFormField<String>(
                            initialValue: _taluka,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Taluka',
                              prefixIcon: Icon(
                                Icons.location_city_outlined,
                                size: 18,
                                color: AppColors.textMuted,
                              ),
                            ),
                            items: AppConstants.talukas
                                .map(
                                  (t) => DropdownMenuItem(
                                    value: t,
                                    child: Text(t),
                                  ),
                                )
                                .toList(),
                            onChanged: (v) {
                              if (v != null) setState(() => _taluka = v);
                            },
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'Severity Level',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: ['Low', 'Moderate', 'High', 'Critical']
                                .map(
                                  (s) => ChoiceChip(
                                    label: Text(s),
                                    selected: _severity == s,
                                    onSelected: (_) =>
                                        setState(() => _severity = s),
                                  ),
                                )
                                .toList(),
                          ),
                          const SizedBox(height: 16),
                          TextFormField(
                            controller: _locationController,
                            decoration: const InputDecoration(
                              labelText: 'Landmark or Ward',
                              prefixIcon: Icon(
                                Icons.place_outlined,
                                size: 18,
                                color: AppColors.textMuted,
                              ),
                            ),
                            validator: (v) => (v == null || v.trim().isEmpty)
                                ? 'Enter a landmark or ward'
                                : null,
                          ),
                          const SizedBox(height: 16),
                          TextFormField(
                            controller: _descriptionController,
                            maxLines: 3,
                            decoration: const InputDecoration(
                              labelText: 'Situation description',
                              alignLabelWithHint: true,
                            ),
                            validator: (v) => (v == null || v.trim().isEmpty)
                                ? 'Enter a short description'
                                : null,
                          ),
                          const SizedBox(height: 16),
                          OutlinedButton.icon(
                            onPressed: () {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Geo-tagged photo picker activates with storage integration',
                                  ),
                                ),
                              );
                            },
                            icon: const Icon(
                              Icons.add_a_photo_outlined,
                              size: 18,
                            ),
                            label: const Text('Attach Geo-Tagged Photo'),
                          ),
                          const SizedBox(height: 16),
                          FilledButton.icon(
                            onPressed: _submitDraft,
                            icon: const Icon(Icons.send_rounded, size: 18),
                            label: const Text('Submit Report'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                const SectionHeader(title: 'Recent Local Reports'),
                const SizedBox(height: 12),
                ...reports.map(
                  (item) => Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Card(
                      child: ListTile(
                        contentPadding: const EdgeInsets.all(16),
                        title: Text(
                          '${item.category} • ${item.taluka}',
                          style: Theme.of(context)
                              .textTheme
                              .titleSmall
                              ?.copyWith(color: AppColors.primaryNavy),
                        ),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            '${item.locationNote}\n${item.description}',
                          ),
                        ),
                        trailing: StatusBadge(
                          label: item.severity,
                          color: item.severity == 'Critical' ||
                                  item.severity == 'High'
                              ? AppColors.emergencyRed
                              : AppColors.warningOrange,
                          backgroundColor: item.severity == 'Critical' ||
                                  item.severity == 'High'
                              ? AppColors.emergencyRedSoft
                              : AppColors.warningOrangeSoft,
                          showDot: true,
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
