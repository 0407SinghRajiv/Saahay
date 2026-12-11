import 'package:flutter/foundation.dart';

import '../models/authority_alert_model.dart';
import '../models/authority_profile_model.dart';
import '../models/incident_ticket_model.dart';
import '../models/monitoring_basin_model.dart';
import '../models/rescue_team_model.dart';
import '../models/safe_zone_admin_model.dart';
import '../models/sos_ticket_model.dart';
import '../services/authority_data_service.dart';

/// Holds UI template state for the SAHAAY Authority Command App.
class AuthorityAppProvider extends ChangeNotifier {
  AuthorityAppProvider({AuthorityDataService? dataService})
      : _dataService = dataService ?? AuthorityDataService() {
    _profile = _dataService.getDefaultProfile();
    _basins = _dataService.getSampleMonitoringBasins();
    _sosTickets = List<SosTicket>.from(_dataService.getSampleSosTickets());
    _incidents = List<IncidentTicket>.from(_dataService.getSampleIncidents());
    _alerts = List<AuthorityAlert>.from(_dataService.getSampleAlerts());
    _rescueTeams = List<RescueTeam>.from(_dataService.getSampleRescueTeams());
    _safeZones = List<SafeZoneAdmin>.from(_dataService.getSampleSafeZones());
  }

  final AuthorityDataService _dataService;

  int _currentTabIndex = 0;
  late AuthorityProfile _profile;
  late List<MonitoringBasin> _basins;
  late List<SosTicket> _sosTickets;
  late List<IncidentTicket> _incidents;
  late List<AuthorityAlert> _alerts;
  late List<RescueTeam> _rescueTeams;
  late List<SafeZoneAdmin> _safeZones;

  int get currentTabIndex => _currentTabIndex;
  AuthorityProfile get profile => _profile;
  List<MonitoringBasin> get basins => List.unmodifiable(_basins);
  List<SosTicket> get sosTickets => List.unmodifiable(_sosTickets);
  List<IncidentTicket> get incidents => List.unmodifiable(_incidents);
  List<AuthorityAlert> get alerts => List.unmodifiable(_alerts);
  List<RescueTeam> get rescueTeams => List.unmodifiable(_rescueTeams);
  List<SafeZoneAdmin> get safeZones => List.unmodifiable(_safeZones);

  int get pendingSosCount =>
      _sosTickets.where((s) => s.status == SosTicketStatus.pending).length;

  int get openIncidentsCount =>
      _incidents.where((i) => i.status != IncidentStatus.resolved).length;

  int get totalAvailableBeds =>
      _safeZones.fold<int>(0, (sum, z) => sum + z.availableBeds);

  void setTabIndex(int index) {
    if (_currentTabIndex == index) return;
    _currentTabIndex = index;
    notifyListeners();
  }

  void updateLoginTemplate({
    required String officerName,
    required String role,
    required String jurisdiction,
  }) {
    _profile = _profile.copyWith(
      name: officerName.trim().isEmpty ? _profile.name : officerName.trim(),
      role: role,
      jurisdiction: jurisdiction,
    );
    notifyListeners();
  }

  void setJurisdiction(String jurisdiction) {
    _profile = _profile.copyWith(jurisdiction: jurisdiction);
    notifyListeners();
  }

  void updateSosStatus(String id, SosTicketStatus newStatus) {
    _sosTickets = _sosTickets
        .map((t) => t.id == id ? t.copyWith(status: newStatus) : t)
        .toList();
    notifyListeners();
  }

  void updateIncidentStatus(String id, IncidentStatus newStatus) {
    _incidents = _incidents
        .map((t) => t.id == id ? t.copyWith(status: newStatus) : t)
        .toList();
    notifyListeners();
  }

  void addTemplateAlert(AuthorityAlert alert) {
    _alerts.insert(0, alert);
    notifyListeners();
  }

  void updateRescueTeamStatus(String id, String status) {
    _rescueTeams = _rescueTeams
        .map((u) => u.id == id ? u.copyWith(status: status) : u)
        .toList();
    notifyListeners();
  }

  void adjustSafeZoneOccupancy(String id, int delta) {
    _safeZones = _safeZones.map((zone) {
      if (zone.id != id) return zone;
      final updated = (zone.occupiedBeds + delta).clamp(0, zone.totalCapacity);
      return zone.copyWith(occupiedBeds: updated);
    }).toList();
    notifyListeners();
  }

  void toggleSafeZoneOperational(String id, bool operational) {
    _safeZones = _safeZones
        .map((z) => z.id == id ? z.copyWith(isOperational: operational) : z)
        .toList();
    notifyListeners();
  }
}
