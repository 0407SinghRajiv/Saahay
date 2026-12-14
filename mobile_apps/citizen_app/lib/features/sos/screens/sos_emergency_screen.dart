import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/responsive_utils.dart';
import '../../../models/sos_request_model.dart';
import '../../../providers/citizen_app_provider.dart';
import '../../../widgets/status_badge.dart';

/// Emergency SOS interface for the SAHAAY Citizen App.
class SosEmergencyScreen extends StatefulWidget {
  const SosEmergencyScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  State<SosEmergencyScreen> createState() => _SosEmergencyScreenState();
}

class _SosEmergencyScreenState extends State<SosEmergencyScreen> {
  final _notesController = TextEditingController();
  String _selectedType = 'Flood / Water Trapped';
  int _peopleCount = 2;

  static const List<String> _emergencyTypes = [
    'Flood / Water Trapped',
    'Medical Emergency',
    'Evacuation Needed',
    'Building / Road Collapse',
  ];

  @override
  void dispose() {
    _notesController.dispose();
    super.dispose();
  }

  void _showSosPreview(String taluka, {required bool isRatnagiriDistrict}) {
    final draft = SosRequestDraft(
      emergencyType: _selectedType,
      peopleCount: _peopleCount,
      taluka: taluka,
      locationLabel: '$taluka Ward • GPS ready',
      notes: _notesController.text.trim(),
    );
    final eocLabel = isRatnagiriDistrict
        ? '$taluka / District EOC backend'
        : 'Emergency Operations backend';

    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            const Icon(
              Icons.sos_rounded,
              color: AppColors.emergencyRed,
              size: 22,
            ),
            const SizedBox(width: 8),
            const Expanded(child: Text('SOS Dispatch Preview')),
          ],
        ),
        content: Text(
          'Live SOS dispatch activates once connected to the $eocLabel.\n\n'
          'Prepared request:\n'
          '• Category: ${draft.emergencyType}\n'
          '• People needing rescue: ${draft.peopleCount}\n'
          '• Jurisdiction: ${draft.taluka}\n'
          '• Location: ${draft.locationLabel}'
          '${draft.notes.isNotEmpty ? '\n• Notes: ${draft.notes}' : ''}',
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
    final provider = context.watch<CitizenAppProvider>();
    final taluka = provider.selectedTaluka;
    final helplines = provider.jurisdictionHelplines;

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: !widget.embedded,
        title: const Text('Emergency SOS'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: ResponsiveUtils.pagePadding(context),
          child: ResponsiveContentContainer(
            maxWidth: 680,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(AppTheme.radiusInner),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.info_outline_rounded,
                        size: 18,
                        color: AppColors.textSecondary,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Offline preview: SOS payload preparation works locally; live GPS transmission requires active EOC connectivity',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      children: [
                        const StatusBadge(
                          label: 'Emergency distress beacon',
                          color: AppColors.emergencyRed,
                          backgroundColor: AppColors.emergencyRedSoft,
                          showDot: true,
                        ),
                        const SizedBox(height: 20),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: AppColors.emergencyRedSoft,
                            border: Border.all(
                              color: AppColors.emergencyRed
                                  .withValues(alpha: 0.25),
                            ),
                          ),
                          child: FilledButton(
                            onPressed: () => _showSosPreview(
                              taluka,
                              isRatnagiriDistrict: provider.isRatnagiriDistrict,
                            ),
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.emergencyRed,
                              foregroundColor: Colors.white,
                              fixedSize: const Size(144, 144),
                              minimumSize: const Size(144, 144),
                              padding: EdgeInsets.zero,
                              shape: const CircleBorder(),
                              elevation: 0,
                            ),
                            child: const Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.sos_rounded,
                                  color: Colors.white,
                                  size: 48,
                                ),
                                SizedBox(height: 4),
                                Text(
                                  'Send SOS',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Target jurisdiction: $taluka Taluka',
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                color: AppColors.primaryNavy,
                                fontWeight: FontWeight.w500,
                              ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Situation details',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: _emergencyTypes
                              .map(
                                (type) => ChoiceChip(
                                  label: Text(type),
                                  selected: _selectedType == type,
                                  onSelected: (_) =>
                                      setState(() => _selectedType = type),
                                ),
                              )
                              .toList(),
                        ),
                        const SizedBox(height: 16),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Expanded(
                              child: Text(
                                'People needing assistance',
                                style: TextStyle(
                                  color: AppColors.primaryNavy,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton.outlined(
                                  constraints: const BoxConstraints(
                                    minWidth: 40,
                                    minHeight: 40,
                                  ),
                                  onPressed: _peopleCount > 1
                                      ? () => setState(() => _peopleCount--)
                                      : null,
                                  icon: const Icon(Icons.remove, size: 18),
                                ),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                  ),
                                  child: Text(
                                    '$_peopleCount',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium
                                        ?.copyWith(
                                          fontFeatures: const [
                                            FontFeature.tabularFigures(),
                                          ],
                                        ),
                                  ),
                                ),
                                IconButton.outlined(
                                  constraints: const BoxConstraints(
                                    minWidth: 40,
                                    minHeight: 40,
                                  ),
                                  onPressed: () =>
                                      setState(() => _peopleCount++),
                                  icon: const Icon(Icons.add, size: 18),
                                ),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        TextField(
                          controller: _notesController,
                          maxLines: 2,
                          decoration: const InputDecoration(
                            labelText: 'Landmark or water level notes',
                            hintText: '2nd floor near primary school',
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Emergency helplines',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 12),
                        ...helplines.entries.map(
                          (entry) => Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(
                                    entry.key,
                                    style:
                                        Theme.of(context).textTheme.bodyMedium,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Text(
                                  entry.value,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.primaryNavy,
                                    fontFeatures: [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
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
