import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/responsive_utils.dart';
import '../../../models/lost_found_model.dart';
import '../../../providers/citizen_app_provider.dart';
import '../../../widgets/status_badge.dart';

/// Lost and Found community board for the SAHAAY Citizen App.
class LostFoundScreen extends StatefulWidget {
  const LostFoundScreen({super.key});

  @override
  State<LostFoundScreen> createState() => _LostFoundScreenState();
}

class _LostFoundScreenState extends State<LostFoundScreen> {
  LostFoundType _activeType = LostFoundType.missing;
  String _searchQuery = '';

  void _openCreateModal() {
    final nameController = TextEditingController();
    final locationController = TextEditingController();
    final phoneController = TextEditingController();
    final taluka = context.read<CitizenAppProvider>().selectedTaluka;
    LostFoundType type = _activeType;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setModalState) => Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 20,
            bottom: MediaQuery.viewInsetsOf(context).bottom + 20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Post Lost or Found Notice',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              SegmentedButton<LostFoundType>(
                segments: const [
                  ButtonSegment(
                    value: LostFoundType.missing,
                    label: Text('Missing Person'),
                  ),
                  ButtonSegment(
                    value: LostFoundType.found,
                    label: Text('Found Safe'),
                  ),
                ],
                selected: {type},
                onSelectionChanged: (v) => setModalState(() => type = v.first),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: nameController,
                decoration: const InputDecoration(labelText: 'Person Name'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: locationController,
                decoration: const InputDecoration(
                  labelText: 'Last Seen or Relief Camp Location',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: phoneController,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(labelText: 'Contact Phone'),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () {
                  if (nameController.text.trim().isEmpty) return;
                  this.context.read<CitizenAppProvider>().addTemplateLostFound(
                        LostFoundEntry(
                          id: 'LF-${DateTime.now().millisecondsSinceEpoch % 1000}',
                          personName: nameController.text.trim(),
                          ageLabel: 'Age N/A',
                          taluka: AppConstants.talukas.contains(taluka)
                              ? taluka
                              : AppConstants.talukas.first,
                          lastSeenLocation:
                              locationController.text.trim().isEmpty
                                  ? '$taluka Relief Desk'
                                  : locationController.text.trim(),
                          reportedAtLabel: 'Just now',
                          description: 'Submitted from SAHAAY Citizen App',
                          contactPhone: phoneController.text.trim().isEmpty
                              ? '+91 98200 00000'
                              : phoneController.text.trim(),
                          type: type,
                        ),
                      );
                  Navigator.of(sheetContext).pop();
                },
                child: const Text('Submit Notice'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final entries = context
        .watch<CitizenAppProvider>()
        .lostFoundEntries
        .where((e) => e.type == _activeType)
        .where((e) {
      if (_searchQuery.trim().isEmpty) return true;
      final q = _searchQuery.toLowerCase();
      return e.personName.toLowerCase().contains(q) ||
          e.taluka.toLowerCase().contains(q) ||
          e.lastSeenLocation.toLowerCase().contains(q);
    }).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Lost & Found')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openCreateModal,
        backgroundColor: AppColors.primaryBlue,
        foregroundColor: Colors.white,
        elevation: 1,
        icon: const Icon(Icons.add_rounded, size: 20),
        label: const Text('New Notice'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: ResponsiveUtils.pagePadding(context),
          child: ResponsiveContentContainer(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SegmentedButton<LostFoundType>(
                  segments: const [
                    ButtonSegment(
                      value: LostFoundType.missing,
                      label: Text('Missing'),
                      icon: Icon(Icons.person_search_outlined, size: 18),
                    ),
                    ButtonSegment(
                      value: LostFoundType.found,
                      label: Text('Found Safe'),
                      icon: Icon(Icons.verified_user_outlined, size: 18),
                    ),
                  ],
                  selected: {_activeType},
                  onSelectionChanged: (v) =>
                      setState(() => _activeType = v.first),
                ),
                const SizedBox(height: 12),
                TextField(
                  decoration: const InputDecoration(
                    hintText: 'Search by name, taluka, or location',
                    prefixIcon: Icon(
                      Icons.search_rounded,
                      size: 18,
                      color: AppColors.textMuted,
                    ),
                  ),
                  onChanged: (v) => setState(() => _searchQuery = v),
                ),
                const SizedBox(height: 16),
                if (entries.isEmpty)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        children: [
                          const Icon(
                            Icons.person_search_outlined,
                            size: 28,
                            color: AppColors.textMuted,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'No matching records found',
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  ...entries.map(
                    (entry) => Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Card(
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(
                                width: double.infinity,
                                child: Wrap(
                                  spacing: 8,
                                  runSpacing: 6,
                                  alignment: WrapAlignment.spaceBetween,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    StatusBadge(
                                      label: entry.type == LostFoundType.missing
                                          ? 'Missing'
                                          : 'Found safe',
                                      color: entry.type == LostFoundType.missing
                                          ? AppColors.emergencyRed
                                          : AppColors.safeGreen,
                                      backgroundColor:
                                          entry.type == LostFoundType.missing
                                              ? AppColors.emergencyRedSoft
                                              : AppColors.safeGreenSoft,
                                      showDot: true,
                                    ),
                                    Text(
                                      entry.reportedAtLabel,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(color: AppColors.textMuted),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                '${entry.personName} (${entry.ageLabel})',
                                style: Theme.of(context)
                                    .textTheme
                                    .titleMedium
                                    ?.copyWith(color: AppColors.primaryNavy),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${entry.taluka} • ${entry.lastSeenLocation}',
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(color: AppColors.primaryBlue),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                entry.description,
                                style: Theme.of(context).textTheme.bodyMedium,
                              ),
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  const Icon(
                                    Icons.phone_outlined,
                                    size: 16,
                                    color: AppColors.textMuted,
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    entry.contactPhone,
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
