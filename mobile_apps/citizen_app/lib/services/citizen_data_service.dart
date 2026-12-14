import '../models/alert_model.dart';
import '../models/citizen_profile_model.dart';
import '../models/incident_report_model.dart';
import '../models/lost_found_model.dart';
import '../models/safe_zone_model.dart';

/// Template data service for Citizen App UI previews.
///
/// Replace sample lists with FastAPI / Supabase client calls during integration.
class CitizenDataService {
  CitizenProfile getDefaultProfile() {
    return const CitizenProfile(
      id: 'CIT-TEMPLATE-01',
      fullName: 'Aarav Kulkarni',
      phone: '+91 98200 11223',
      email: 'aarav.kulkarni@example.org',
      role: 'Resident',
      taluka: 'Chiplun',
      emergencyContact: '+91 98200 44556',
    );
  }

  List<DisasterAlert> getSampleAlerts() {
    return const [
      DisasterAlert(
        id: 'ALT-101',
        title: 'Vashishti River Basin Warning Level',
        description:
            'Upstream rainfall has elevated river discharge. Low-lying market wards should prepare for precautionary evacuation.',
        taluka: 'Chiplun',
        basin: 'Vashishti River Basin',
        severity: AlertSeverity.critical,
        issuedAtLabel: '10 mins ago',
        guidance:
            'Move essential documents to upper floors and proceed to nearest safe zone if water enters street level.',
      ),
      DisasterAlert(
        id: 'ALT-102',
        title: 'Heavy Rainfall & Coastal Squall Advisory',
        description:
            'IMD forecast indicates 110 mm rainfall over the next 24 hours across coastal and ghat belts.',
        taluka: 'Khed',
        basin: 'Jagbudi River Basin',
        severity: AlertSeverity.warning,
        issuedAtLabel: '42 mins ago',
        guidance:
            'Avoid crossing submerged bridges and monitor official SAHAAY alerts.',
      ),
      DisasterAlert(
        id: 'ALT-103',
        title: 'Drainage Clearance & Traffic Diversion',
        description:
            'Routine waterlogging clearance underway near highway underpass; alternate route advised.',
        taluka: 'Ratnagiri',
        basin: 'Bhatye / Kajali Basin',
        severity: AlertSeverity.advisory,
        issuedAtLabel: '2 hrs ago',
        guidance: 'Follow local traffic authority signage during peak tide.',
      ),
    ];
  }

  List<SafeZone> getSampleSafeZones() {
    return const [
      SafeZone(
        id: 'SZ-01',
        name: 'Parshuram High Ground Relief Camp',
        taluka: 'Chiplun',
        address: 'Parshuram Hill Road, Ward 4, Chiplun',
        latitude: 17.5326,
        longitude: 73.5082,
        distanceKm: 1.4,
        elevationMeters: 42,
        totalCapacity: 250,
        occupiedBeds: 96,
        facilities: ['Medical Aid', 'Clean Water', 'Food Kitchen', 'Power Backup'],
        contactNumber: '+91 2355 252100',
      ),
      SafeZone(
        id: 'SZ-02',
        name: 'Khed Govt. Polytechnic Shelter',
        taluka: 'Khed',
        address: 'Bharne Naka Ridge, Khed',
        latitude: 17.7185,
        longitude: 73.3976,
        distanceKm: 3.1,
        elevationMeters: 36,
        totalCapacity: 180,
        occupiedBeds: 64,
        facilities: ['Medical Aid', 'Food Kitchen', 'Charging Point'],
        contactNumber: '+91 2356 263410',
      ),
      SafeZone(
        id: 'SZ-03',
        name: 'Ratnagiri District Stadium Shelter',
        taluka: 'Ratnagiri',
        address: 'Marutikatta High Ground, Ratnagiri',
        latitude: 16.9902,
        longitude: 73.3120,
        distanceKm: 4.8,
        elevationMeters: 51,
        totalCapacity: 400,
        occupiedBeds: 120,
        facilities: ['Medical Aid', 'Clean Water', 'Power Backup', 'Ambulance Bay'],
        contactNumber: '+91 2352 222300',
      ),
    ];
  }

  List<IncidentReport> getSampleIncidentReports() {
    return const [
      IncidentReport(
        id: 'INC-201',
        category: 'Waterlogging',
        severity: 'High',
        taluka: 'Chiplun',
        locationNote: 'Near ST Depot Access Road',
        description: 'Knee-deep water accumulation blocking two-wheeler traffic.',
        reportedAtLabel: 'Today, 09:15 AM',
        status: 'Logged (Template)',
      ),
      IncidentReport(
        id: 'INC-202',
        category: 'Fallen Tree / Road Block',
        severity: 'Moderate',
        taluka: 'Sangameshwar',
        locationNote: 'State Highway Km 14',
        description: 'One lane obstructed due to uprooted tree branch.',
        reportedAtLabel: 'Today, 08:05 AM',
        status: 'Logged (Template)',
      ),
    ];
  }

  List<LostFoundEntry> getSampleLostFoundEntries() {
    return const [
      LostFoundEntry(
        id: 'LF-01',
        userId: 'sample-user',
        type: LostFoundType.lost,
        title: 'Brown Leather Shoulder Bag',
        description: 'Carried near Markandi Market Bridge during evacuation.',
        category: 'Bag',
        location: 'Markandi Market Bridge',
        incidentDate: '2026-07-18',
        taluka: 'Chiplun',
        status: 'open',
        contactName: 'Ramesh Deshmukh',
        contactPhone: '+91 98220 12345',
      ),
      LostFoundEntry(
        id: 'LF-02',
        userId: 'sample-user',
        type: LostFoundType.found,
        title: 'Aadhaar & Ration Card Pouch',
        description: 'Deposited at Khed Bus Stand Relief Desk.',
        category: 'Document',
        location: 'Khed Bus Stand Relief Desk',
        incidentDate: '2026-07-18',
        taluka: 'Khed',
        status: 'open',
        contactName: 'Volunteer Desk',
        contactPhone: '+91 98220 67890',
      ),
    ];
  }
}
