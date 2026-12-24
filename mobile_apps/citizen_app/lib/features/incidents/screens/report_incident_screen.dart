import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/camera/camera_capture_service.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/logging/app_logger.dart';
import '../../../core/offline/sync_queue_models.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/geo_utils.dart';
import '../../../core/utils/responsive_utils.dart';
import '../../../features/incidents/data/repositories/incident_repository.dart';
import '../models/incident_category_option.dart';
import '../widgets/incident_category_grid.dart';
import '../../../models/incident_report_model.dart';
import '../../../providers/citizen_app_provider.dart';
import '../../../services/location_service.dart';
import '../../../services/sahaay_api_service.dart';
import '../../../widgets/offline_sync_banner.dart';
import '../../../widgets/section_header.dart';
import '../../../widgets/status_badge.dart';

/// Incident reporting & private incident history screen backed by Supabase
/// (`public.incidents`, `public.incident_evidence`, and private `incident-evidence` bucket).
class ReportIncidentScreen extends StatefulWidget {
  const ReportIncidentScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  State<ReportIncidentScreen> createState() => _ReportIncidentScreenState();
}

class _ReportIncidentScreenState extends State<ReportIncidentScreen> {
  final _formKey = GlobalKey<FormState>();
  final _scrollController = ScrollController();
  final _titleController = TextEditingController();
  final _locationController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _supportingInfoController = TextEditingController();

  IncidentCategoryOption? _selectedOption;
  bool _showingDetails = false;
  String _category = SupabaseIncidentRepository.categories.first;
  String _severity = 'High';
  late String _taluka;

  CapturedEvidencePhoto? _capturedPhoto;
  bool _capturingPhoto = false;
  bool _acquiringGps = false;
  bool _allowWithoutGps = false;
  bool _submitting = false;
  int _photoOperationId = 0;
  String? _formError;
  String? _lastReferenceId;
  bool _lastQueuedOffline = false;
  String _lastSubmittedStatus = '';

  @override
  void initState() {
    super.initState();
    _taluka = context.read<CitizenAppProvider>().selectedTaluka;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final provider = context.read<CitizenAppProvider>();
      if (provider.incidentsState == DataLoadState.idle &&
          provider.enableAutoInit) {
        provider.loadIncidents();
      }
      _recoverLostCameraPhoto();
    });
  }

  Future<void> _recoverLostCameraPhoto() async {
    try {
      final camera = context.read<CitizenAppProvider>().cameraService;
      final recovered = await camera.recoverLostIncidentPhoto();
      if (!mounted || recovered == null || _capturedPhoto != null) return;
      final opId = ++_photoOperationId;
      setState(() {
        _capturedPhoto = recovered;
        _allowWithoutGps = false;
      });
      if (!recovered.isGeoVerified && recovered.locationWarning == null) {
        await _acquireGpsForPhoto(recovered, opId);
      } else if (!recovered.isGeoVerified && mounted) {
        setState(() {
          _formError = recovered.locationWarning ??
              'Photo recovered, but GPS location was unavailable. Tap Retry GPS.';
        });
      }
    } catch (err) {
      AppLogger.warn('CAM', 'lost_photo_recovery_failed', {
        'errorType': err.runtimeType.toString(),
      });
    }
  }

  String _formatIncidentError(Object err) {
    if (err is StateError) return err.message.toString();
    if (err is CameraCaptureException) return err.message;
    if (err is SahaayApiException) return err.message;
    if (err is AuthException) {
      return 'Session expired. Please sign in again before submitting.';
    }
    if (err is StorageException) {
      return 'Photo upload failed: ${err.message}. Please retry.';
    }
    if (err is PostgrestException) {
      return 'Unable to save incident report right now (${err.code ?? 'DB'}). Please retry.';
    }
    if (err is TimeoutException) {
      return 'Request timed out. Check your internet connection and retry.';
    }
    if (err is SocketException) {
      return 'No internet connection. Your report can be saved offline when you retry.';
    }
    return 'Failed to submit incident. Please verify fields and retry.';
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _titleController.dispose();
    _locationController.dispose();
    _descriptionController.dispose();
    _supportingInfoController.dispose();
    super.dispose();
  }

  Future<void> _captureGeoTaggedPhoto() async {
    if (_capturingPhoto || _submitting) return;
    final opId = ++_photoOperationId;
    setState(() {
      _capturingPhoto = true;
      _acquiringGps = false;
      _allowWithoutGps = false;
      _formError = null;
    });

    try {
      final camera = context.read<CitizenAppProvider>().cameraService;
      // Step 1: Capture and validate image bytes independently of GPS.
      final photo = await camera.captureIncidentPhotoWithoutLocation();
      if (!mounted || opId != _photoOperationId) return;
      if (photo == null) {
        setState(() => _capturingPhoto = false);
        return;
      }

      setState(() {
        _capturedPhoto = photo;
        _capturingPhoto = false;
        if (photo.isGeoVerified && photo.locationWarning != null) {
          _formError = photo.locationWarning;
        } else if (!photo.isGeoVerified && photo.locationWarning != null) {
          _formError = photo.locationWarning;
        }
      });

      // Step 2: Only start background GPS tagging if the returned photo hasn't
      // already been tagged (or explicitly failed GPS in a test fake).
      final needsGpsLookup = !photo.isGeoVerified &&
          photo.locationWarning == null &&
          photo.locationStatus == null;
      if (needsGpsLookup) {
        await _acquireGpsForPhoto(photo, opId);
      }
    } on CameraCaptureException catch (err) {
      AppLogger.warn('CAM', 'incident_capture_failed', {
        'errorType': err.runtimeType.toString(),
      });
      if (!mounted || opId != _photoOperationId) return;
      setState(() {
        _capturingPhoto = false;
        _acquiringGps = false;
        _formError = err.message;
      });
    } catch (err, st) {
      AppLogger.error('CAM', 'incident_capture_unexpected', error: err, stackTrace: st);
      if (!mounted || opId != _photoOperationId) return;
      setState(() {
        _capturingPhoto = false;
        _acquiringGps = false;
        _formError = 'Unable to open camera right now. Check camera permissions.';
      });
    }
  }

  Future<void> _acquireGpsForPhoto(
    CapturedEvidencePhoto photo,
    int opId,
  ) async {
    if (!mounted || opId != _photoOperationId) return;
    setState(() {
      _acquiringGps = true;
      _formError = null;
    });

    try {
      final camera = context.read<CitizenAppProvider>().cameraService;
      final updated = await camera.refreshGeoTag(photo);
      if (!mounted || opId != _photoOperationId) return;
      setState(() {
        _capturedPhoto = updated;
        _acquiringGps = false;
        if (updated.isGeoVerified) {
          _allowWithoutGps = false;
          _formError = updated.locationWarning;
        } else {
          _formError = updated.locationWarning ??
              'Location could not be captured automatically. You can retry GPS, pick on the map, or continue without GPS.';
        }
      });
    } catch (err, st) {
      AppLogger.error('GPS', 'incident_geotag_failed', error: err, stackTrace: st);
      if (!mounted || opId != _photoOperationId) return;
      setState(() {
        _acquiringGps = false;
        _formError =
            'Location could not be captured automatically. Photo is preserved — retry GPS, pick on map, or continue without GPS.';
      });
    }
  }

  Future<void> _retryGpsForCurrentPhoto() async {
    final current = _capturedPhoto;
    if (current == null || _acquiringGps || _capturingPhoto || _submitting) {
      return;
    }
    final opId = ++_photoOperationId;
    await _acquireGpsForPhoto(current, opId);
  }

  Future<void> _openManualMapPicker() async {
    final current = _capturedPhoto;
    if (current == null || _submitting) return;
    final provider = context.read<CitizenAppProvider>();
    final fallbackCoord = GeoUtils.findTaluka(_taluka);
    final initialLat = (current.hasValidCoordinates
            ? current.latitude
            : provider.currentLat) ??
        fallbackCoord.lat;
    final initialLng = (current.hasValidCoordinates
            ? current.longitude
            : provider.currentLong) ??
        fallbackCoord.long;
    final safeInitial = LatLng(
      initialLat.isFinite ? initialLat : fallbackCoord.lat,
      initialLng.isFinite ? initialLng : fallbackCoord.long,
    );

    final picked = await showDialog<LatLng>(
      context: context,
      builder: (ctx) => _ManualLocationPickerDialog(
        initialCenter: safeInitial,
        talukaName: _taluka,
      ),
    );
    if (!mounted || picked == null) return;
    if (!picked.latitude.isFinite || !picked.longitude.isFinite) return;

    ++_photoOperationId;
    setState(() {
      _acquiringGps = false;
      _allowWithoutGps = true;
      _capturedPhoto = current.withManualLocation(
        latitude: picked.latitude,
        longitude: picked.longitude,
      );
      _formError = null;
    });
  }

  void _selectCategoryOption(IncidentCategoryOption option) {
    final isSame = _selectedOption?.id == option.id;
    setState(() {
      _selectedOption = option;
      if (!isSame ||
          (option.subCategories.isNotEmpty &&
              !option.subCategories.contains(_category))) {
        _category = option.defaultBackendCategory;
      } else if (option.subCategories.isEmpty) {
        _category = option.defaultBackendCategory;
      }
      _formError = null;
    });
  }

  void _resetScrollToTop() {
    if (!_scrollController.hasClients) return;
    _scrollController.jumpTo(0);
  }

  void _openDetailsStep() {
    if (_selectedOption == null) return;
    setState(() {
      _showingDetails = true;
      _formError = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _resetScrollToTop();
    });
  }

  void _returnToCategorySelection() {
    setState(() {
      _showingDetails = false;
      _formError = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _resetScrollToTop();
    });
  }

  Future<void> _submitIncident({bool bypassGeoRequirement = false}) async {
    if (_submitting) return;
    setState(() {
      _formError = null;
      _lastReferenceId = null;
      _lastQueuedOffline = false;
    });

    if (!(_formKey.currentState?.validate() ?? false)) return;

    final photo = _capturedPhoto;
    if (photo == null) {
      setState(() {
        _formError =
            'Please capture a live camera photograph before submitting your report.';
      });
      return;
    }

    final allowWithoutGeo = bypassGeoRequirement ||
        _allowWithoutGps ||
        photo.isManualLocation;
    if (!allowWithoutGeo &&
        (!photo.isGeoVerified ||
            photo.latitude == null ||
            photo.longitude == null)) {
      setState(() {
        _formError =
            'Verified GPS coordinates are required with your captured photo. Please enable GPS and retake the photo, or continue without GPS.';
      });
      return;
    }

    setState(() => _submitting = true);

    try {
      final provider = context.read<CitizenAppProvider>();
      final lat = photo.latitude;
      final lng = photo.longitude;
      if (lat != null && lng != null && photo.hasValidCoordinates) {
        final duplicates = await provider.checkPotentialDuplicates(
          category: _category,
          lat: lat,
          long: lng,
        );
        if (duplicates.isNotEmpty && mounted) {
          final proceed = await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: const Text('Similar Nearby Report Found'),
              content: Text(
                'A nearby "$_category" report (${duplicates.first.title}) was already filed recently. '
                'You can confirm/update it on the Disaster Map or continue filing a new report if this is distinct or worsening.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(false),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(ctx).pop(true),
                  child: const Text('Submit Anyway'),
                ),
              ],
            ),
          );
          if (proceed != true) {
            if (mounted) setState(() => _submitting = false);
            return;
          }
        }
      }

      final supportingInfo =
          _selectedOption?.formatSupportingInfo(_supportingInfoController.text) ??
              _supportingInfoController.text.trim();
      final created = await provider.submitIncident(
        category: _category,
        title: _titleController.text.trim().isEmpty
            ? '$_category in $_taluka'
            : _titleController.text.trim(),
        description: _descriptionController.text.trim(),
        severity: _severity,
        taluka: _taluka,
        location: _locationController.text.trim(),
        supportingInfo: supportingInfo,
        evidencePhoto: photo,
        allowWithoutGeoVerification: allowWithoutGeo,
      );

      if (!mounted) return;
      _titleController.clear();
      _locationController.clear();
      _descriptionController.clear();
      _supportingInfoController.clear();
      final queuedOffline = created.status == 'pending_sync';
      ++_photoOperationId;
      setState(() {
        _capturedPhoto = null;
        _acquiringGps = false;
        _allowWithoutGps = false;
        _submitting = false;
        _lastReferenceId = created.displayReference;
        _lastQueuedOffline = queuedOffline;
        _lastSubmittedStatus = created.status;
      });

      final statusSnack = queuedOffline
          ? 'Saved offline! Your incident & photo will auto-sync when online.'
          : (created.status == 'community_reported'
              ? 'Published to Citizen Map immediately (${created.displayReference}) as Unverified Community Report. Authorities alerted!'
              : 'Submitted (${created.displayReference}) for Authority review before public map display.');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(statusSnack),
          action: (!queuedOffline && created.isPublicMapVisible)
              ? SnackBarAction(
                  label: 'View Map',
                  onPressed: () {
                    provider.focusIncidentOnMap(created.id, switchToMapTab: true);
                    if (!widget.embedded && mounted && Navigator.of(context).canPop()) {
                      Navigator.of(context).pop();
                    }
                  },
                )
              : null,
        ),
      );
    } catch (err) {
      AppLogger.error('API', 'incident_submit_failed', error: err);
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _formError = _formatIncidentError(err);
      });
    }
  }

  void _showPhotoDialog(String imageUrl, String title) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: Theme.of(ctx).textTheme.titleSmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 420),
              child: Image.network(
                imageUrl,
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => const Padding(
                  padding: EdgeInsets.all(32),
                  child: Icon(Icons.broken_image_outlined, size: 48),
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<CitizenAppProvider>();
    final reports = provider.incidents;
    final pendingOps = provider.pendingIncidentOps;

    return PopScope(
      canPop: !_showingDetails,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _showingDetails && mounted) {
          _returnToCategorySelection();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: !widget.embedded && !_showingDetails,
          leading: _showingDetails
              ? IconButton(
                  tooltip: 'Change incident type',
                  onPressed: _returnToCategorySelection,
                  icon: const Icon(Icons.arrow_back_rounded),
                )
              : null,
          title: Text(_showingDetails ? 'Incident Details' : 'Report Incident'),
          actions: [
            IconButton(
              tooltip: 'Refresh History',
              onPressed: () => provider.loadIncidents(force: true),
              icon: const Icon(Icons.refresh_rounded, size: 20),
            ),
          ],
        ),
        body: SafeArea(
          child: RefreshIndicator(
            onRefresh: () => provider.loadIncidents(force: true),
            child: SingleChildScrollView(
              controller: _scrollController,
              physics: const AlwaysScrollableScrollPhysics(),
              padding: ResponsiveUtils.pagePadding(context),
              child: ResponsiveContentContainer(
                maxWidth: 760,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    OfflineSyncBanner(
                      networkStatus: provider.networkStatus,
                      backendAvailability: provider.backendAvailability,
                      isSyncing: provider.isBackgroundSyncing,
                      pendingCount: provider.pendingSyncCount,
                      failedCount: provider.failedSyncCount,
                      lastSyncAt: provider.incidentsSyncedAt,
                      isShowingCachedData: false,
                      onRetrySync: provider.syncPendingNow,
                    ),
                    AnimatedSwitcher(
                      duration: AppMotion.medium,
                      switchInCurve: AppMotion.easeOut,
                      switchOutCurve: AppMotion.easeOut,
                      child: _showingDetails && _selectedOption != null
                          ? _buildDetailsFormStep(context, provider)
                          : _buildCategorySelectionStep(context),
                    ),
                    if (!_showingDetails) ...[
                      const SizedBox(height: 24),
                      SectionHeader(
                        title: 'My Incident History',
                        actionLabel:
                            provider.incidentsState == DataLoadState.loading
                                ? 'Syncing...'
                                : 'Refresh',
                        onActionTap: () => provider.loadIncidents(force: true),
                      ),
                      const SizedBox(height: 8),
                      SyncTimestampChip(
                        syncedAt: provider.incidentsSyncedAt,
                        isCached: provider.isIncidentsCached,
                        isSyncing:
                            provider.incidentsState == DataLoadState.loading,
                      ),
                      const SizedBox(height: 4),
                      if (pendingOps.isNotEmpty) ...[
                        ...pendingOps.map(
                          (op) => _PendingIncidentCard(
                            op: op,
                            onRetry: () =>
                                provider.retryQueuedOperation(op.requestId),
                            onRemove: () =>
                                provider.removeQueuedOperation(op.requestId),
                          ),
                        ),
                      ],
                      if (provider.incidentsState == DataLoadState.loading &&
                          reports.isEmpty &&
                          pendingOps.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 28),
                          child: Center(child: CircularProgressIndicator()),
                        )
                      else if (provider.incidentsState == DataLoadState.error &&
                          reports.isEmpty &&
                          pendingOps.isEmpty)
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(20),
                            child: Column(
                              children: [
                                Text(
                                  provider.incidentsError ??
                                      'Unable to load incident history.',
                                  textAlign: TextAlign.center,
                                ),
                                const SizedBox(height: 10),
                                OutlinedButton(
                                  onPressed: () =>
                                      provider.loadIncidents(force: true),
                                  child: const Text('Retry'),
                                ),
                              ],
                            ),
                          ),
                        )
                      else if (reports.isEmpty && pendingOps.isEmpty)
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              children: [
                                const Icon(
                                  Icons.assignment_outlined,
                                  size: 28,
                                  color: AppColors.textMuted,
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'You have not submitted any incident reports yet.',
                                  textAlign: TextAlign.center,
                                  style: Theme.of(context).textTheme.bodyMedium,
                                ),
                              ],
                            ),
                          ),
                        )
                      else
                        ...reports.map(
                          (item) => _IncidentHistoryCard(
                            item: item,
                            onOpenPhoto: item.photoSignedUrl.isNotEmpty
                                ? () => _showPhotoDialog(
                                      item.photoSignedUrl,
                                      item.title.isNotEmpty
                                          ? item.title
                                          : item.category,
                                    )
                                : null,
                          ),
                        ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCategorySelectionStep(BuildContext context) {
    final selected = _selectedOption;
    return KeyedSubtree(
      key: const ValueKey('incident_category_selection_step'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Select Incident Type',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  color: AppColors.primaryNavy,
                ),
          ),
          const SizedBox(height: 4),
          Text(
            'Choose the category that best describes the situation to continue.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 16),
          IncidentCategoryGrid(
            selectedId: selected?.id,
            onSelected: _selectCategoryOption,
          ),
          if (selected != null) ...[
            const SizedBox(height: 14),
            AnimatedContainer(
              duration: AppMotion.fast,
              curve: AppMotion.easeOut,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: selected.isDirectEmergencyWorkflow
                    ? AppColors.primaryBlueSoft
                    : AppColors.surfaceSubtle,
                borderRadius: BorderRadius.circular(AppTheme.radiusControl),
                border: Border.all(
                  color: selected.isDirectEmergencyWorkflow
                      ? AppColors.primaryBlue.withValues(alpha: 0.35)
                      : AppColors.border,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    selected.isDirectEmergencyWorkflow
                        ? Icons.bolt_rounded
                        : Icons.info_outline_rounded,
                    size: 18,
                    color: selected.isDirectEmergencyWorkflow
                        ? AppColors.primaryBlue
                        : AppColors.textSecondary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      selected.isDirectEmergencyWorkflow
                          ? 'Flood and waterlogging reports publish directly to the Citizen Map and alert local authorities.'
                          : 'This report will be submitted for authority review before appearing on the public map.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: AppColors.primaryNavy,
                            fontWeight: FontWeight.w500,
                          ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: selected != null ? _openDetailsStep : null,
            icon: const Icon(Icons.arrow_forward_rounded, size: 18),
            label: Text(
              selected != null ? 'Continue' : 'Select a Category to Continue',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailsFormStep(
    BuildContext context,
    CitizenAppProvider provider,
  ) {
    final option = _selectedOption!;
    final subCategories = option.subCategories;
    final dropdownValue = subCategories.contains(_category)
        ? _category
        : option.defaultBackendCategory;

    return KeyedSubtree(
      key: const ValueKey('incident_details_step'),
      child: Card(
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
                const SizedBox(height: 4),
                Text(
                  'Submit ground-truth incident evidence directly to Taluka & District Authorities.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.primaryBlueSoft,
                    borderRadius: BorderRadius.circular(AppTheme.radiusControl),
                    border: Border.all(
                      color: AppColors.primaryBlue.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: const BoxDecoration(
                          color: AppColors.primaryBlue,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          option.icon,
                          color: Colors.white,
                          size: 19,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              option.label,
                              style: Theme.of(context)
                                  .textTheme
                                  .titleSmall
                                  ?.copyWith(color: AppColors.primaryNavy),
                            ),
                            Text(
                              option.isDirectEmergencyWorkflow
                                  ? 'Direct emergency map workflow'
                                  : 'Authority review workflow',
                              style: Theme.of(context)
                                  .textTheme
                                  .labelSmall
                                  ?.copyWith(color: AppColors.textSecondary),
                            ),
                          ],
                        ),
                      ),
                      TextButton(
                        onPressed:
                            _submitting ? null : _returnToCategorySelection,
                        child: const Text('Change'),
                      ),
                    ],
                  ),
                ),
                if (_lastReferenceId != null) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: _lastQueuedOffline
                          ? AppColors.warningOrangeSoft
                          : AppColors.safeGreenSoft,
                      borderRadius: BorderRadius.circular(
                        AppTheme.radiusControl,
                      ),
                      border: Border.all(
                        color: (_lastQueuedOffline
                                ? AppColors.warningOrange
                                : AppColors.safeGreen)
                            .withValues(alpha: 0.35),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          _lastQueuedOffline
                              ? Icons.schedule_send_rounded
                              : Icons.check_circle_outline_rounded,
                          color: _lastQueuedOffline
                              ? AppColors.warningOrange
                              : AppColors.safeGreen,
                          size: 20,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _lastQueuedOffline
                                ? 'Saved offline ($_lastReferenceId). Photo & GPS preserved locally and queued for auto-sync.'
                                : (_lastSubmittedStatus == 'community_reported'
                                    ? 'Live on Citizen Map ($_lastReferenceId) as Community Report (Unverified). Authorities have been alerted.'
                                    : 'Report submitted ($_lastReferenceId) — awaiting Authority review before public map display.'),
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall
                                ?.copyWith(
                                  color: AppColors.primaryNavy,
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                if (_formError != null) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.emergencyRedSoft,
                      borderRadius: BorderRadius.circular(
                        AppTheme.radiusControl,
                      ),
                      border: Border.all(
                        color: AppColors.emergencyRed.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.error_outline_rounded,
                              color: AppColors.emergencyRed,
                              size: 18,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                _formError!,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(
                                      color: AppColors.emergencyRed,
                                      fontWeight: FontWeight.w500,
                                    ),
                              ),
                            ),
                          ],
                        ),
                        if (_capturedPhoto != null &&
                            !_capturedPhoto!.isGeoVerified &&
                            !_acquiringGps) ...[
                          const SizedBox(height: 8),
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton(
                              onPressed: _submitting
                                  ? null
                                  : () {
                                      setState(() {
                                        _allowWithoutGps = true;
                                      });
                                      _submitIncident(
                                        bypassGeoRequirement: true,
                                      );
                                    },
                              style: TextButton.styleFrom(
                                minimumSize: const Size(0, 32),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                ),
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              child: const Text('Submit Without GPS'),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
                if (subCategories.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    key: ValueKey('subtype_${option.id.name}'),
                    initialValue: dropdownValue,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: option.subCategoryLabel,
                      prefixIcon: const Icon(
                        Icons.category_outlined,
                        size: 18,
                        color: AppColors.textMuted,
                      ),
                    ),
                    items: subCategories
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
                ],
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  initialValue: AppConstants.talukas.contains(_taluka)
                      ? _taluka
                      : AppConstants.talukas.first,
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
                TextFormField(
                  controller: _titleController,
                  decoration: const InputDecoration(
                    labelText: 'Incident Title',
                    hintText: 'e.g. Submerged bypass road near ST depot',
                    prefixIcon: Icon(
                      Icons.title_rounded,
                      size: 18,
                      color: AppColors.textMuted,
                    ),
                  ),
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? 'Enter a concise incident title'
                      : null,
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
                          onSelected: (_) => setState(() => _severity = s),
                        ),
                      )
                      .toList(),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _locationController,
                  decoration: const InputDecoration(
                    labelText: 'Incident Location / Landmark',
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
                    labelText: 'Situation Description',
                    alignLabelWithHint: true,
                  ),
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? 'Enter a short description'
                      : null,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _supportingInfoController,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Supporting Information (Optional)',
                    hintText: 'Traffic impact, blocked lanes, or safety notes',
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: 16),
                _CameraEvidenceBox(
                  photo: _capturedPhoto,
                  capturing: _capturingPhoto,
                  acquiringGps: _acquiringGps,
                  onCapture: _captureGeoTaggedPhoto,
                  onRetryGps: _retryGpsForCurrentPhoto,
                  onPickManualLocation: _openManualMapPicker,
                  onOpenSettings: () {
                    final status = _capturedPhoto?.locationStatus;
                    if (status == LocationStateStatus.serviceDisabled) {
                      provider.openDeviceLocationSettings();
                    } else {
                      provider.openLocationAppSettings();
                    }
                  },
                  onClear: () {
                    ++_photoOperationId;
                    setState(() {
                      _capturedPhoto = null;
                      _acquiringGps = false;
                      _allowWithoutGps = false;
                      _formError = null;
                    });
                  },
                ),
                const SizedBox(height: 18),
                FilledButton.icon(
                  onPressed: (_submitting || provider.isSubmittingIncident)
                      ? null
                      : _submitIncident,
                  icon: (_submitting || provider.isSubmittingIncident)
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.send_rounded, size: 18),
                  label: Text(
                    _submitting ? 'Uploading & Submitting...' : 'Submit Report',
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

class _CameraEvidenceBox extends StatelessWidget {
  const _CameraEvidenceBox({
    required this.photo,
    required this.capturing,
    required this.acquiringGps,
    required this.onCapture,
    required this.onRetryGps,
    required this.onPickManualLocation,
    required this.onOpenSettings,
    required this.onClear,
  });

  final CapturedEvidencePhoto? photo;
  final bool capturing;
  final bool acquiringGps;
  final VoidCallback onCapture;
  final VoidCallback onRetryGps;
  final VoidCallback onPickManualLocation;
  final VoidCallback onOpenSettings;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    if (photo == null) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.surfaceSubtle,
          borderRadius: BorderRadius.circular(AppTheme.radiusControl),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.camera_alt_outlined,
                  size: 18,
                  color: AppColors.primaryBlue,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Live Camera Geo-Tagged Photo (Required)',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          color: AppColors.primaryNavy,
                        ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Captures a fresh photograph directly from your camera with UTC timestamp and GPS coordinates.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: capturing ? null : onCapture,
              icon: capturing
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.add_a_photo_outlined, size: 18),
              label: Text(capturing ? 'Capturing...' : 'Capture Photo'),
            ),
          ],
        ),
      );
    }

    final current = photo!;
    final showSettingsShortcut =
        current.locationStatus == LocationStateStatus.deniedForever ||
            current.locationStatus == LocationStateStatus.serviceDisabled;
    final badgeLabel = acquiringGps
        ? 'Acquiring GPS...'
        : current.isGeoVerified
            ? 'Geo-Verified Evidence'
            : current.isManualLocation
                ? 'Manual Map Location'
                : 'Not Geo-Verified';
    final badgeColor = acquiringGps
        ? AppColors.primaryBlue
        : current.isGeoVerified
            ? AppColors.safeGreen
            : AppColors.warningOrange;
    final badgeBg = acquiringGps
        ? AppColors.primaryBlueSoft
        : current.isGeoVerified
            ? AppColors.safeGreenSoft
            : AppColors.warningOrangeSoft;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppTheme.radiusControl),
        border: Border.all(
          color: current.isGeoVerified
              ? AppColors.safeGreen.withValues(alpha: 0.5)
              : AppColors.warningOrange.withValues(alpha: 0.6),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(AppTheme.radiusInner),
            child: Image.memory(
              current.bytes,
              height: 170,
              cacheWidth: 960,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => Container(
                height: 170,
                color: AppColors.surfaceSubtle,
                alignment: Alignment.center,
                child: const Icon(
                  Icons.broken_image_outlined,
                  size: 40,
                  color: AppColors.textMuted,
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            alignment: WrapAlignment.spaceBetween,
            children: [
              StatusBadge(
                label: badgeLabel,
                color: badgeColor,
                backgroundColor: badgeBg,
                showDot: true,
              ),
              Text(
                '${current.capturedAtUtc.toIso8601String().substring(0, 19)}Z',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: AppColors.textMuted,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (acquiringGps)
            Row(
              children: [
                const SizedBox(
                  width: 13,
                  height: 13,
                  child: CircularProgressIndicator(strokeWidth: 1.8),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Photo captured safely. Retrieving GPS location...',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AppColors.primaryNavy,
                        ),
                  ),
                ),
              ],
            )
          else if (current.isGeoVerified &&
              current.latitude != null &&
              current.longitude != null)
            Text(
              'GPS: ${current.latitude!.toStringAsFixed(5)}, ${current.longitude!.toStringAsFixed(5)}'
              '${current.accuracyMeters != null ? ' (±${current.accuracyMeters!.round()} m)' : ''}',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.primaryNavy,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
            )
          else if (current.isManualLocation &&
              current.latitude != null &&
              current.longitude != null)
            Text(
              'Manual pin: ${current.latitude!.toStringAsFixed(5)}, ${current.longitude!.toStringAsFixed(5)} (not GPS-verified)',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.primaryNavy,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
            )
          else
            Text(
              current.locationWarning ??
                  'Location could not be captured automatically. Photo is preserved.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.emergencyRed,
                  ),
            ),
          if (!acquiringGps && !current.isGeoVerified) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                OutlinedButton.icon(
                  onPressed: onRetryGps,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 34),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                  icon: const Icon(Icons.my_location_rounded, size: 15),
                  label: const Text('Retry GPS'),
                ),
                OutlinedButton.icon(
                  onPressed: onPickManualLocation,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 34),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                  icon: const Icon(Icons.map_outlined, size: 15),
                  label: const Text('Pick on Map'),
                ),
                if (showSettingsShortcut)
                  TextButton.icon(
                    onPressed: onOpenSettings,
                    style: TextButton.styleFrom(
                      minimumSize: const Size(0, 34),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                    icon: const Icon(Icons.settings_outlined, size: 15),
                    label: const Text('Settings'),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: capturing ? null : onCapture,
                  icon: const Icon(Icons.camera_alt_outlined, size: 16),
                  label: const Text('Retake'),
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                tooltip: 'Remove photo',
                onPressed: onClear,
                icon: const Icon(
                  Icons.delete_outline_rounded,
                  color: AppColors.emergencyRed,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ManualLocationPickerDialog extends StatefulWidget {
  const _ManualLocationPickerDialog({
    required this.initialCenter,
    required this.talukaName,
  });

  final LatLng initialCenter;
  final String talukaName;

  @override
  State<_ManualLocationPickerDialog> createState() =>
      _ManualLocationPickerDialogState();
}

class _ManualLocationPickerDialogState
    extends State<_ManualLocationPickerDialog> {
  final MapController _pickerMapController = MapController();
  late LatLng _selected;

  @override
  void initState() {
    super.initState();
    _selected = widget.initialCenter;
  }

  @override
  void dispose() {
    _pickerMapController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 8, 8),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Select Incident Location',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text(
                        'Tap the map to place a manual pin (${widget.talukaName})',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
          ),
          SizedBox(
            height: 300,
            child: FlutterMap(
              mapController: _pickerMapController,
              options: MapOptions(
                initialCenter: _selected,
                initialZoom: 13.0,
                onTap: (_, point) {
                  if (!point.latitude.isFinite || !point.longitude.isFinite) {
                    return;
                  }
                  setState(() => _selected = point);
                },
              ),
              children: [
                TileLayer(
                  urlTemplate:
                      'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.sahaay.citizen',
                ),
                MarkerLayer(
                  markers: [
                    Marker(
                      point: _selected,
                      width: 38,
                      height: 38,
                      child: const Icon(
                        Icons.location_on_rounded,
                        color: AppColors.emergencyRed,
                        size: 36,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Selected: ${_selected.latitude.toStringAsFixed(5)}, ${_selected.longitude.toStringAsFixed(5)}',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                ),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Cancel'),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: () => Navigator.of(context).pop(_selected),
                      child: const Text('Use Location'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _IncidentHistoryCard extends StatelessWidget {
  const _IncidentHistoryCard({
    required this.item,
    this.onOpenPhoto,
  });

  final IncidentReport item;
  final VoidCallback? onOpenPhoto;

  @override
  Widget build(BuildContext context) {
    final statusStyle = switch (item.status.toLowerCase()) {
      'community_reported' || 'unverified' => (
        AppColors.warningOrange,
        AppColors.warningOrangeSoft,
      ),
      'verified' => (AppColors.safeGreen, AppColors.safeGreenSoft),
      'resolved' => (AppColors.safeGreen, AppColors.safeGreenSoft),
      'in_progress' => (AppColors.primaryBlue, AppColors.primaryBlueSoft),
      'rejected' => (AppColors.emergencyRed, AppColors.emergencyRedSoft),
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
                  StatusBadge(
                    label: item.statusDisplayLabel,
                    color: statusStyle.$1,
                    backgroundColor: statusStyle.$2,
                    showDot: true,
                  ),
                  if (item.isStale)
                    const StatusBadge(
                      label: 'Needs Revalidation',
                      color: AppColors.warningOrange,
                      backgroundColor: AppColors.warningOrangeSoft,
                    ),
                  Text(
                    item.displayReference,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: AppColors.textMuted,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (item.photoSignedUrl.isNotEmpty) ...[
                GestureDetector(
                  onTap: onOpenPhoto,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(AppTheme.radiusInner),
                    child: Image.network(
                      item.photoSignedUrl,
                      height: 150,
                      width: double.infinity,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              Text(
                item.title.isNotEmpty
                    ? item.title
                    : '${item.category} • ${item.taluka}',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      color: AppColors.primaryNavy,
                    ),
              ),
              const SizedBox(height: 4),
              Text(
                '${item.category} • ${item.severity} • ${item.taluka}',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppColors.primaryBlue,
                      fontWeight: FontWeight.w500,
                    ),
              ),
              const SizedBox(height: 4),
              Text(
                item.locationNote,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              if (item.latitude != null && item.longitude != null) ...[
                const SizedBox(height: 2),
                Text(
                  'GPS: ${item.latitude!.toStringAsFixed(5)}, ${item.longitude!.toStringAsFixed(5)}'
                  '${item.isGeoVerified ? ' • Geo-Verified' : ''}',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.textMuted,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                ),
              ],
              const SizedBox(height: 8),
              Text(item.description),
              const SizedBox(height: 8),
              Text(
                'Submitted: ${item.reportedAtLabel}',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppColors.textMuted,
                    ),
              ),
              if ((item.authorityNotes != null &&
                      item.authorityNotes!.trim().isNotEmpty) ||
                  (item.verifiedBy != null &&
                      item.verifiedBy!.trim().isNotEmpty)) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.primaryBlueSoft,
                    borderRadius: BorderRadius.circular(AppTheme.radiusControl),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (item.verifiedBy != null &&
                          item.verifiedBy!.trim().isNotEmpty)
                        Text(
                          'Authority Update (${item.verifiedBy})',
                          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                color: AppColors.primaryNavy,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                      if (item.authorityNotes != null &&
                          item.authorityNotes!.trim().isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          item.authorityNotes!,
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: AppColors.primaryNavy,
                              ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _PendingIncidentCard extends StatelessWidget {
  const _PendingIncidentCard({
    required this.op,
    required this.onRetry,
    required this.onRemove,
  });

  final QueuedSyncOperation op;
  final VoidCallback onRetry;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final p = op.payload;
    final isSyncing = op.status == QueuedOperationStatus.syncing;
    final isFailed = op.status == QueuedOperationStatus.failed;
    final badgeLabel = isSyncing
        ? 'Syncing...'
        : (isFailed ? 'Sync Failed' : 'Saved Offline • Pending Sync');
    final badgeColor = isFailed
        ? AppColors.emergencyRed
        : (isSyncing ? AppColors.primaryBlue : AppColors.warningOrange);
    final badgeBg = isFailed
        ? AppColors.emergencyRedSoft
        : (isSyncing ? AppColors.primaryBlueSoft : AppColors.warningOrangeSoft);

    final lat = (p['latitude'] as num?)?.toDouble();
    final lng = (p['longitude'] as num?)?.toDouble();

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  StatusBadge(
                    label: badgeLabel,
                    color: badgeColor,
                    backgroundColor: badgeBg,
                    showDot: true,
                  ),
                  const Spacer(),
                  if (!isSyncing)
                    IconButton(
                      tooltip: 'Discard queued report',
                      onPressed: onRemove,
                      icon: const Icon(Icons.delete_outline_rounded, size: 18),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                (p['title'] ?? p['category'] ?? 'Incident Report').toString(),
                style: Theme.of(context)
                    .textTheme
                    .titleSmall
                    ?.copyWith(color: AppColors.primaryNavy),
              ),
              const SizedBox(height: 2),
              Text(
                '${p['category'] ?? ''} • ${p['severity'] ?? ''} • ${p['taluka'] ?? ''}',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppColors.primaryBlue,
                      fontWeight: FontWeight.w500,
                    ),
              ),
              if (lat != null && lng != null) ...[
                const SizedBox(height: 2),
                Text(
                  'GPS preserved: ${lat.toStringAsFixed(5)}, ${lng.toStringAsFixed(5)}',
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: AppColors.textMuted),
                ),
              ],
              if ((p['description'] ?? '').toString().isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(p['description'].toString()),
              ],
              if (op.lastError != null && op.lastError!.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  op.lastError!,
                  style: Theme.of(context)
                      .textTheme
                      .labelSmall
                      ?.copyWith(color: AppColors.emergencyRed),
                ),
              ],
              if (!isSyncing) ...[
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: onRetry,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 34),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  icon: const Icon(Icons.sync_rounded, size: 16),
                  label: const Text('Retry Sync'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
