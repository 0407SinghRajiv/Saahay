import '../models/authority_alert_model.dart';
import '../models/authority_profile_model.dart';
import '../models/incident_ticket_model.dart';
import '../models/monitoring_basin_model.dart';
import '../models/rescue_team_model.dart';
import '../models/safe_zone_admin_model.dart';
import '../models/sos_ticket_model.dart';

/// Template data service for Authority Command App UI previews.
///
/// Replace sample methods with authenticated FastAPI / Supabase gateways later.
class AuthorityDataService {
  AuthorityProfile getDefaultProfile() {
    return const AuthorityProfile(
      officerId: 'AUTH-DIST-001',
      name: 'Rajeshwar Patil, IAS',
      designation: 'District Disaster Management Officer (DDMO)',
      role: 'DISTRICT_AUTHORITY (DDMO)',
      jurisdiction: 'All District (Ratnagiri)',
      controlRoomPhone: '1077 / +91 2352 222233',
    );
  }

  List<MonitoringBasin> getSampleMonitoringBasins() {
    return const [
      MonitoringBasin(
        id: 'MON-01',
        taluka: 'Chiplun',
        riverBasin: 'Vashishti River Basin',
        riskLevel: 'Danger',
        dischargeLabel: '124 m³/s',
        rainfall24hLabel: '148 mm',
        statusNote: 'Above warning threshold • Continuous telemetry watch',
      ),
      MonitoringBasin(
        id: 'MON-02',
        taluka: 'Khed',
        riverBasin: 'Jagbudi River Basin',
        riskLevel: 'Warning',
        dischargeLabel: '62 m³/s',
        rainfall24hLabel: '112 mm',
        statusNote: 'Rising hydrograph trend (+12% in 3 hrs)',
      ),
      MonitoringBasin(
        id: 'MON-03',
        taluka: 'Sangameshwar',
        riverBasin: 'Shastri / Sonvi Basin',
        riskLevel: 'Watch',
        dischargeLabel: '38 m³/s',
        rainfall24hLabel: '76 mm',
        statusNote: 'Moderate catchment runoff',
      ),
      MonitoringBasin(
        id: 'MON-04',
        taluka: 'Ratnagiri',
        riverBasin: 'Bhatye / Kajali Basin',
        riskLevel: 'Normal',
        dischargeLabel: '18 m³/s',
        rainfall24hLabel: '44 mm',
        statusNote: 'Within normal operating limits',
      ),
    ];
  }

  List<SosTicket> getSampleSosTickets() {
    return const [
      SosTicket(
        id: 'SOS-401',
        citizenName: 'Sunita Joshi',
        phone: '+91 98230 11101',
        taluka: 'Chiplun',
        locationNote: 'Bazarpeth Ward 3 (Ground Floor Flooded)',
        emergencyType: 'Flood / Water Trapped',
        peopleCount: 4,
        receivedAtLabel: '6 mins ago',
        status: SosTicketStatus.pending,
      ),
      SosTicket(
        id: 'SOS-402',
        citizenName: 'Mahesh Naik',
        phone: '+91 98230 22204',
        taluka: 'Khed',
        locationNote: 'Bharne Bridge Approach',
        emergencyType: 'Medical Emergency',
        peopleCount: 2,
        receivedAtLabel: '19 mins ago',
        status: SosTicketStatus.dispatched,
      ),
      SosTicket(
        id: 'SOS-403',
        citizenName: 'Priya Sawant',
        phone: '+91 98230 33308',
        taluka: 'Sangameshwar',
        locationNote: 'Shastri Nagar Colony',
        emergencyType: 'Evacuation Needed',
        peopleCount: 5,
        receivedAtLabel: '52 mins ago',
        status: SosTicketStatus.resolved,
      ),
    ];
  }

  List<IncidentTicket> getSampleIncidents() {
    return const [
      IncidentTicket(
        id: 'INC-801',
        category: 'Bridge Submergence',
        severity: 'Critical',
        taluka: 'Chiplun',
        location: 'Shivnadi Causeway',
        summary: 'Water flowing 1.5 ft above deck; barricading requested.',
        reportedBy: 'Local Ward Volunteer',
        reportedAtLabel: '15 mins ago',
        status: IncidentStatus.open,
      ),
      IncidentTicket(
        id: 'INC-802',
        category: 'Landslide Debris',
        severity: 'High',
        taluka: 'Khed',
        location: 'Kashedi Ghat Curve 4',
        summary: 'Boulders blocking southbound shoulder lane.',
        reportedBy: 'Highway Patrol',
        reportedAtLabel: '48 mins ago',
        status: IncidentStatus.inProgress,
      ),
      IncidentTicket(
        id: 'INC-803',
        category: 'Feeder Power Outage',
        severity: 'Moderate',
        taluka: 'Lanja',
        location: 'Substation Sector B',
        summary: 'MSEDCL crew restored backup line to shelter.',
        reportedBy: 'Taluka Control Room',
        reportedAtLabel: '2 hrs ago',
        status: IncidentStatus.resolved,
      ),
    ];
  }

  List<AuthorityAlert> getSampleAlerts() {
    return const [
      AuthorityAlert(
        id: 'PUB-901',
        title: 'Vashishti Basin Red Readiness Advisory',
        taluka: 'Chiplun',
        severity: 'Critical',
        channelSummary: 'App Banner + SMS + WhatsApp (Template)',
        message:
            'Residents in low-lying wards along Vashishti river are advised to shift to designated high-ground camps.',
        status: 'Broadcasted',
        timestampLabel: '12 mins ago',
      ),
      AuthorityAlert(
        id: 'PUB-902',
        title: 'Jagbudi Catchments Watch Bulletin',
        taluka: 'Khed',
        severity: 'Warning',
        channelSummary: 'App Banner',
        message: 'River levels approaching warning mark; avoid riverbank roads.',
        status: 'Draft',
        timestampLabel: '35 mins ago',
      ),
    ];
  }

  List<RescueTeam> getSampleRescueTeams() {
    return const [
      RescueTeam(
        id: 'UNIT-01',
        unitName: 'NDRF 5th Battalion Team Alpha',
        agency: 'NDRF',
        assignedTaluka: 'Chiplun',
        personnelCount: 28,
        boatsCount: 4,
        status: 'Deployed',
      ),
      RescueTeam(
        id: 'UNIT-02',
        unitName: 'SDRF Swift Water Unit 2',
        agency: 'SDRF',
        assignedTaluka: 'Khed',
        personnelCount: 18,
        boatsCount: 3,
        status: 'En Route',
      ),
      RescueTeam(
        id: 'UNIT-03',
        unitName: 'Coastal Rapid Medical Squad',
        agency: 'Medical',
        assignedTaluka: 'Ratnagiri',
        personnelCount: 12,
        boatsCount: 1,
        status: 'Standby',
      ),
    ];
  }

  List<SafeZoneAdmin> getSampleSafeZones() {
    return const [
      SafeZoneAdmin(
        id: 'SZ-A1',
        name: 'Parshuram High Ground Relief Camp',
        taluka: 'Chiplun',
        totalCapacity: 250,
        occupiedBeds: 96,
        isOperational: true,
        inChargeName: 'S. M. Deshpande',
      ),
      SafeZoneAdmin(
        id: 'SZ-A2',
        name: 'Khed Govt. Polytechnic Shelter',
        taluka: 'Khed',
        totalCapacity: 180,
        occupiedBeds: 64,
        isOperational: true,
        inChargeName: 'V. R. Kulkarni',
      ),
      SafeZoneAdmin(
        id: 'SZ-A3',
        name: 'Ratnagiri District Stadium Shelter',
        taluka: 'Ratnagiri',
        totalCapacity: 400,
        occupiedBeds: 120,
        isOperational: true,
        inChargeName: 'P. K. Jadhav',
      ),
    ];
  }
}
