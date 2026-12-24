import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/camera/camera_capture_service.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/responsive_utils.dart';
import '../../../models/lost_found_model.dart';
import '../../../providers/citizen_app_provider.dart';
import '../../../widgets/offline_sync_banner.dart';
import '../../../widgets/status_badge.dart';

/// Community Lost & Found screen replicating the SAHAAY website module
/// (`LostAndFoundNearby.jsx` + `lostFoundService.js` + `public.lost_found`).
class LostFoundScreen extends StatefulWidget {
  const LostFoundScreen({super.key});

  @override
  State<LostFoundScreen> createState() => _LostFoundScreenState();
}

class _LostFoundScreenState extends State<LostFoundScreen> {
  bool _showOnlyMine = false;
  String _typeFilter = 'all'; // 'all' | 'LOST' | 'FOUND'
  String _categoryFilter = 'all';
  String _statusFilter = 'all';
  bool _filterBySelectedTaluka = false;
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final provider = context.read<CitizenAppProvider>();
      if (provider.lostFoundState == DataLoadState.idle &&
          provider.enableAutoInit) {
        provider.loadLostFound();
      }
    });
  }

  Future<void> _refresh() async {
    final provider = context.read<CitizenAppProvider>();
    await provider.loadLostFound(force: true);
  }

  Future<void> _contactReporter(
    BuildContext context,
    LostFoundEntry item,
  ) async {
    final phone = item.contactPhone.trim();
    if (phone.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No contact phone provided for this report.')),
      );
      return;
    }

    final digits = phone.replaceAll(RegExp(r'\D'), '');
    final pref = item.contactPreference.toLowerCase();
    Uri uri;
    if (pref.contains('whatsapp') && digits.isNotEmpty) {
      final waPhone = digits.length == 10 ? '91$digits' : digits;
      final text = Uri.encodeComponent(
        'Hello ${item.contactName.isNotEmpty ? item.contactName : ''}, regarding your SAHAAY ${item.typeDbValue} report "${item.title}" in ${item.taluka}.',
      );
      uri = Uri.parse('https://wa.me/$waPhone?text=$text');
    } else if (pref.contains('sms')) {
      uri = Uri(scheme: 'sms', path: phone.replaceAll(RegExp(r'[^0-9+]'), ''));
    } else {
      uri = Uri(scheme: 'tel', path: phone.replaceAll(RegExp(r'[^0-9+]'), ''));
    }

    final launched = await launchUrl(
      uri,
      mode: pref.contains('whatsapp')
          ? LaunchMode.externalApplication
          : LaunchMode.platformDefault,
    );
    if (!launched && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Contact ${item.contactName.isNotEmpty ? item.contactName : 'Reporter'} via ${item.contactPreference}: $phone',
          ),
        ),
      );
    }
  }

  Future<void> _confirmDelete(
    BuildContext context,
    CitizenAppProvider provider,
    LostFoundEntry item,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Report?'),
        content: Text(
          'Permanently delete "${item.title}"? This removes the record and uploaded photo.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.emergencyRed,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    try {
      await provider.deleteLostFoundReport(item);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Report deleted successfully.')),
      );
    } catch (err) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not delete report: $err')),
      );
    }
  }

  void _showItemDetailSheet(
    BuildContext context,
    CitizenAppProvider provider,
    LostFoundEntry item,
    String currentUserId,
  ) {
    final isOwner = currentUserId.isNotEmpty && item.userId == currentUserId;
    final isLost = item.type == LostFoundType.lost;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.72,
          minChildSize: 0.45,
          maxChildSize: 0.92,
          builder: (_, scrollController) => SingleChildScrollView(
            controller: scrollController,
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    StatusBadge(
                      label: '${item.typeDbValue} • ${item.status}',
                      color: isLost
                          ? AppColors.emergencyRed
                          : AppColors.safeGreen,
                      backgroundColor: isLost
                          ? AppColors.emergencyRedSoft
                          : AppColors.safeGreenSoft,
                      showDot: true,
                    ),
                    const Spacer(),
                    IconButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                if (item.imageUrl.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(AppTheme.radiusInner),
                    child: Image.network(
                      item.imageUrl,
                      height: 220,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Text(
                  item.title,
                  style: Theme.of(ctx).textTheme.titleLarge,
                ),
                const SizedBox(height: 6),
                Text(
                  '${item.category} • ${item.taluka} • ${item.incidentDate}',
                  style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                        color: AppColors.primaryBlue,
                        fontWeight: FontWeight.w500,
                      ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Location: ${item.location}',
                  style: Theme.of(ctx).textTheme.bodyMedium?.copyWith(
                        color: AppColors.primaryNavy,
                      ),
                ),
                const SizedBox(height: 10),
                Text(item.description, style: Theme.of(ctx).textTheme.bodyMedium),
                if (item.remarks.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.primaryBlueSoft,
                      borderRadius: BorderRadius.circular(AppTheme.radiusControl),
                    ),
                    child: Text(
                      'Authority Note: ${item.remarks}',
                      style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                            color: AppColors.primaryNavy,
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceSubtle,
                    borderRadius: BorderRadius.circular(AppTheme.radiusControl),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Claim / Contact Information',
                        style: Theme.of(ctx).textTheme.titleSmall?.copyWith(
                              color: AppColors.primaryNavy,
                            ),
                      ),
                      const SizedBox(height: 4),
                      if (item.contactName.isNotEmpty)
                        Text('Reported by: ${item.contactName}'),
                      Text('Preferred mode: ${item.contactPreference}'),
                      if (item.contactPhone.isNotEmpty)
                        Text('Phone: ${item.maskedContactPhone}'),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    if (isOwner) ...[
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () {
                            Navigator.of(ctx).pop();
                            _confirmDelete(context, provider, item);
                          },
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.emergencyRed,
                          ),
                          icon: const Icon(Icons.delete_outline_rounded, size: 18),
                          label: const Text('Delete'),
                        ),
                      ),
                      const SizedBox(width: 12),
                    ],
                    if (item.contactPhone.isNotEmpty)
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () => _contactReporter(context, item),
                          icon: const Icon(Icons.phone_outlined, size: 18),
                          label: Text(
                            isLost ? 'Report Sighting' : 'Claim / Contact',
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openCreateModal(BuildContext context) async {
    final provider = context.read<CitizenAppProvider>();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _CreateLostFoundSheet(
        provider: provider,
        initialTypeFilter: _typeFilter,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<CitizenAppProvider>();
    final currentUserId = provider.profile.id;
    final allEntries = provider.lostFoundEntries;

    final myCount = currentUserId.isEmpty
        ? 0
        : allEntries.where((e) => e.userId == currentUserId).length;

    final entries = allEntries.where((e) {
      if (_showOnlyMine && e.userId != currentUserId) return false;
      if (_typeFilter != 'all' && e.typeDbValue != _typeFilter) return false;
      if (_categoryFilter != 'all' && e.category != _categoryFilter) {
        return false;
      }
      if (_statusFilter != 'all' && e.status != _statusFilter) return false;
      if (_filterBySelectedTaluka &&
          e.taluka.toLowerCase() != provider.selectedTaluka.toLowerCase()) {
        return false;
      }
      if (_searchQuery.trim().isNotEmpty) {
        final q = _searchQuery.trim().toLowerCase();
        return e.title.toLowerCase().contains(q) ||
            e.description.toLowerCase().contains(q) ||
            e.location.toLowerCase().contains(q) ||
            e.category.toLowerCase().contains(q) ||
            e.taluka.toLowerCase().contains(q);
      }
      return true;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Lost & Found'),
        actions: [
          IconButton(
            tooltip: 'Refresh Reports',
            onPressed: _refresh,
            icon: const Icon(Icons.refresh_rounded, size: 20),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openCreateModal(context),
        backgroundColor: AppColors.primaryBlue,
        foregroundColor: Colors.white,
        elevation: 1,
        icon: const Icon(Icons.add_rounded, size: 20),
        label: const Text('Report Item'),
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _refresh,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: ResponsiveUtils.pagePadding(context),
            child: ResponsiveContentContainer(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  OfflineSyncBanner(
                    networkStatus: provider.networkStatus,
                    backendAvailability: provider.backendAvailability,
                    isSyncing: provider.isBackgroundSyncing,
                    pendingCount: provider.pendingSyncCount,
                    failedCount: provider.failedSyncCount,
                    lastSyncAt: provider.lostFoundSyncedAt,
                    isShowingCachedData: false,
                    onRetrySync: _refresh,
                  ),
                  SyncTimestampChip(
                    syncedAt: provider.lostFoundSyncedAt,
                    isCached: provider.isLostFoundCached,
                    isSyncing: provider.lostFoundState == DataLoadState.loading,
                  ),
                  SegmentedButton<bool>(
                    segments: [
                      ButtonSegment(
                        value: false,
                        label: Text('Community (${allEntries.length})'),
                        icon: const Icon(Icons.public_outlined, size: 18),
                      ),
                      ButtonSegment(
                        value: true,
                        label: Text('My Reports ($myCount)'),
                        icon: const Icon(Icons.person_outline_rounded, size: 18),
                      ),
                    ],
                    selected: {_showOnlyMine},
                    onSelectionChanged: (v) =>
                        setState(() => _showOnlyMine = v.first),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    decoration: const InputDecoration(
                      hintText: 'Search item, description, location, category',
                      prefixIcon: Icon(
                        Icons.search_rounded,
                        size: 18,
                        color: AppColors.textMuted,
                      ),
                    ),
                    onChanged: (v) => setState(() => _searchQuery = v),
                  ),
                  const SizedBox(height: 10),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        ChoiceChip(
                          label: const Text('All'),
                          selected: _typeFilter == 'all',
                          onSelected: (_) =>
                              setState(() => _typeFilter = 'all'),
                        ),
                        const SizedBox(width: 6),
                        ChoiceChip(
                          label: const Text('Lost'),
                          selected: _typeFilter == 'LOST',
                          onSelected: (_) =>
                              setState(() => _typeFilter = 'LOST'),
                        ),
                        const SizedBox(width: 6),
                        ChoiceChip(
                          label: const Text('Found'),
                          selected: _typeFilter == 'FOUND',
                          onSelected: (_) =>
                              setState(() => _typeFilter = 'FOUND'),
                        ),
                        const SizedBox(width: 6),
                        FilterChip(
                          label: Text(provider.selectedTaluka),
                          selected: _filterBySelectedTaluka,
                          onSelected: (v) =>
                              setState(() => _filterBySelectedTaluka = v),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: _categoryFilter,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Category',
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                          ),
                          items: [
                            const DropdownMenuItem(
                              value: 'all',
                              child: Text('All Categories'),
                            ),
                            ...LostFoundEntry.categories.map(
                              (c) => DropdownMenuItem(value: c, child: Text(c)),
                            ),
                          ],
                          onChanged: (v) {
                            if (v != null) setState(() => _categoryFilter = v);
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: _statusFilter,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Status',
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                          ),
                          items: const [
                            DropdownMenuItem(
                              value: 'all',
                              child: Text('All Statuses'),
                            ),
                            DropdownMenuItem(value: 'OPEN', child: Text('OPEN')),
                            DropdownMenuItem(
                              value: 'RESOLVED',
                              child: Text('RESOLVED'),
                            ),
                            DropdownMenuItem(
                              value: 'CLOSED',
                              child: Text('CLOSED'),
                            ),
                          ],
                          onChanged: (v) {
                            if (v != null) setState(() => _statusFilter = v);
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  if (provider.lostFoundState == DataLoadState.loading &&
                      allEntries.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 40),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (provider.lostFoundState == DataLoadState.error &&
                      allEntries.isEmpty)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          children: [
                            const Icon(
                              Icons.cloud_off_outlined,
                              size: 28,
                              color: AppColors.emergencyRed,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              provider.lostFoundError ??
                                  'Unable to load Lost & Found records.',
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 10),
                            OutlinedButton(
                              onPressed: _refresh,
                              child: const Text('Retry'),
                            ),
                          ],
                        ),
                      ),
                    )
                  else if (entries.isEmpty)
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
                              _showOnlyMine
                                  ? 'You have not submitted any Lost & Found reports yet.'
                                  : 'No matching Lost & Found records found.',
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    ...entries.map(
                      (entry) => _LostFoundCard(
                        entry: entry,
                        isOwner: currentUserId.isNotEmpty &&
                            entry.userId == currentUserId,
                        onTap: () => _showItemDetailSheet(
                          context,
                          provider,
                          entry,
                          currentUserId,
                        ),
                        onContact: () => _contactReporter(context, entry),
                        onDelete: () =>
                            _confirmDelete(context, provider, entry),
                      ),
                    ),
                  const SizedBox(height: 72),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LostFoundCard extends StatelessWidget {
  const _LostFoundCard({
    required this.entry,
    required this.isOwner,
    required this.onTap,
    required this.onContact,
    required this.onDelete,
  });

  final LostFoundEntry entry;
  final bool isOwner;
  final VoidCallback onTap;
  final VoidCallback onContact;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final isLost = entry.type == LostFoundType.lost;
    final statusStyle = switch (entry.status) {
      'RESOLVED' => (AppColors.safeGreen, AppColors.safeGreenSoft),
      'CLOSED' => (AppColors.textSecondary, AppColors.surfaceSubtle),
      _ => (AppColors.warningOrange, AppColors.warningOrangeSoft),
    };

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Card(
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppTheme.radiusCard),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (entry.imageUrl.isNotEmpty) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(AppTheme.radiusInner),
                    child: Image.network(
                      entry.imageUrl,
                      height: 160,
                      width: double.infinity,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    StatusBadge(
                      label: entry.typeDbValue,
                      color: isLost
                          ? AppColors.emergencyRed
                          : AppColors.safeGreen,
                      backgroundColor: isLost
                          ? AppColors.emergencyRedSoft
                          : AppColors.safeGreenSoft,
                      showDot: true,
                    ),
                    StatusBadge(
                      label: entry.status,
                      color: statusStyle.$1,
                      backgroundColor: statusStyle.$2,
                    ),
                    StatusBadge(
                      label: entry.category,
                      color: AppColors.primaryNavy,
                      backgroundColor: AppColors.surfaceSubtle,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  entry.title,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: AppColors.primaryNavy,
                      ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${entry.taluka} • ${entry.location} • ${entry.incidentDate}',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.primaryBlue,
                      ),
                ),
                const SizedBox(height: 8),
                Text(
                  entry.description,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                if (entry.remarks.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.primaryBlueSoft,
                      borderRadius: BorderRadius.circular(AppTheme.radiusTag),
                    ),
                    child: Text(
                      'Authority Note: ${entry.remarks}',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: AppColors.primaryNavy,
                            fontWeight: FontWeight.w500,
                          ),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        entry.contactName.isNotEmpty
                            ? 'By ${entry.contactName} • ${entry.reportedAtLabel}'
                            : entry.reportedAtLabel,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: AppColors.textMuted,
                            ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (isOwner)
                      IconButton(
                        tooltip: 'Delete report',
                        onPressed: onDelete,
                        icon: const Icon(
                          Icons.delete_outline_rounded,
                          size: 20,
                          color: AppColors.emergencyRed,
                        ),
                      ),
                    if (entry.contactPhone.isNotEmpty)
                      OutlinedButton.icon(
                        onPressed: onContact,
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 36),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                        ),
                        icon: const Icon(Icons.phone_outlined, size: 16),
                        label: Text(isLost ? 'Sighting' : 'Claim'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CreateLostFoundSheet extends StatefulWidget {
  const _CreateLostFoundSheet({
    required this.provider,
    required this.initialTypeFilter,
  });

  final CitizenAppProvider provider;
  final String initialTypeFilter;

  @override
  State<_CreateLostFoundSheet> createState() => _CreateLostFoundSheetState();
}

class _CreateLostFoundSheetState extends State<_CreateLostFoundSheet> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _locationController = TextEditingController();
  final _descController = TextEditingController();
  late final TextEditingController _contactNameController;
  late final TextEditingController _phoneController;

  late LostFoundType _reportType;
  String _category = 'Mobile';
  String _contactPref = 'Phone Call';
  late String _taluka;
  String _incidentDate = DateTime.now().toIso8601String().split('T').first;
  CapturedEvidencePhoto? _pickedImage;
  bool _submitting = false;
  String? _formError;

  @override
  void initState() {
    super.initState();
    final profile = widget.provider.profile;
    _contactNameController = TextEditingController(text: profile.fullName);
    _phoneController = TextEditingController(
      text: profile.phone == 'Not provided' ? '' : profile.phone,
    );
    _reportType = widget.initialTypeFilter == 'FOUND'
        ? LostFoundType.found
        : LostFoundType.lost;
    _taluka = AppConstants.talukas.contains(widget.provider.selectedTaluka)
        ? widget.provider.selectedTaluka
        : AppConstants.talukas.first;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _locationController.dispose();
    _descController.dispose();
    _contactNameController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto({required bool fromCamera}) async {
    try {
      final img = await widget.provider.cameraService
          .pickLostFoundPhoto(fromCamera: fromCamera);
      if (mounted && img != null) {
        setState(() => _pickedImage = img);
      }
    } on CameraCaptureException catch (err) {
      if (mounted) setState(() => _formError = err.message);
    }
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _submitting = true;
      _formError = null;
    });
    try {
      final created = await widget.provider.createLostFoundReport(
        type: _reportType,
        title: _titleController.text,
        category: _category,
        location: _locationController.text,
        incidentDate: _incidentDate,
        description: _descController.text,
        contactName: _contactNameController.text,
        contactPhone: _phoneController.text,
        contactPreference: _contactPref,
        taluka: _taluka,
        imageBytes: _pickedImage?.bytes,
        imageFileName: _pickedImage?.fileName,
        imageMimeType: _pickedImage?.mimeType,
      );
      if (!mounted) return;
      final messenger = ScaffoldMessenger.maybeOf(context);
      Navigator.of(context).pop();
      final isQueued = created.status == 'PENDING_SYNC';
      messenger?.showSnackBar(
        SnackBar(
          content: Text(
            isQueued
                ? 'Saved offline! Report queued for automatic upload when online.'
                : 'Lost & Found report published to SAHAAY!',
          ),
        ),
      );
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _formError = 'Failed to submit report: $err';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          16,
          20,
          MediaQuery.viewInsetsOf(context).bottom + 20,
        ),
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Report Lost / Found',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                    IconButton(
                      onPressed:
                          _submitting ? null : () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (_formError != null) ...[
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.emergencyRedSoft,
                      borderRadius:
                          BorderRadius.circular(AppTheme.radiusControl),
                    ),
                    child: Text(
                      _formError!,
                      style: const TextStyle(
                        color: AppColors.emergencyRed,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                SegmentedButton<LostFoundType>(
                  segments: const [
                    ButtonSegment(
                      value: LostFoundType.lost,
                      label: Text('I Lost Item'),
                    ),
                    ButtonSegment(
                      value: LostFoundType.found,
                      label: Text('I Found Item'),
                    ),
                  ],
                  selected: {_reportType},
                  onSelectionChanged: (v) =>
                      setState(() => _reportType = v.first),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _titleController,
                  decoration: const InputDecoration(
                    labelText: 'Title / Item Name *',
                    hintText: 'e.g. Black Leather Wallet, Aadhaar Card',
                  ),
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? 'Item name is required'
                      : null,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _category,
                        isExpanded: true,
                        decoration:
                            const InputDecoration(labelText: 'Category'),
                        items: LostFoundEntry.categories
                            .map(
                              (c) => DropdownMenuItem(value: c, child: Text(c)),
                            )
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setState(() => _category = v);
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _taluka,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'Taluka'),
                        items: AppConstants.talukas
                            .map(
                              (t) => DropdownMenuItem(value: t, child: Text(t)),
                            )
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setState(() => _taluka = v);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _locationController,
                  decoration: InputDecoration(
                    labelText: _reportType == LostFoundType.lost
                        ? 'Last-Seen Location *'
                        : 'Found Location *',
                  ),
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? 'Location is required'
                      : null,
                ),
                const SizedBox(height: 12),
                InkWell(
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate:
                          DateTime.tryParse(_incidentDate) ?? DateTime.now(),
                      firstDate: DateTime(2020),
                      lastDate: DateTime.now(),
                    );
                    if (picked != null && mounted) {
                      setState(() {
                        _incidentDate =
                            picked.toIso8601String().split('T').first;
                      });
                    }
                  },
                  child: InputDecorator(
                    decoration: const InputDecoration(
                      labelText: 'Incident Date',
                      prefixIcon: Icon(Icons.calendar_today_outlined, size: 18),
                    ),
                    child: Text(_incidentDate),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _descController,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Description & Identifying Marks *',
                    alignLabelWithHint: true,
                  ),
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? 'Description is required'
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _contactNameController,
                  decoration: const InputDecoration(labelText: 'Contact Name'),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _phoneController,
                        keyboardType: TextInputType.phone,
                        decoration:
                            const InputDecoration(labelText: 'Contact Phone *'),
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'Phone required'
                            : null,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _contactPref,
                        isExpanded: true,
                        decoration:
                            const InputDecoration(labelText: 'Contact Mode'),
                        items: LostFoundEntry.contactPreferences
                            .map(
                              (m) => DropdownMenuItem(value: m, child: Text(m)),
                            )
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setState(() => _contactPref = v);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (_pickedImage != null) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(AppTheme.radiusInner),
                    child: Image.memory(
                      _pickedImage!.bytes,
                      height: 140,
                      fit: BoxFit.cover,
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () => setState(() => _pickedImage = null),
                    icon: const Icon(Icons.close_rounded, size: 16),
                    label: const Text('Remove Photo'),
                  ),
                ] else
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => _pickPhoto(fromCamera: true),
                          icon: const Icon(Icons.camera_alt_outlined, size: 18),
                          label: const Text('Camera'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => _pickPhoto(fromCamera: false),
                          icon: const Icon(
                            Icons.photo_library_outlined,
                            size: 18,
                          ),
                          label: const Text('Gallery'),
                        ),
                      ),
                    ],
                  ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: _submitting ? null : _submit,
                  child: _submitting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('Publish Report'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
