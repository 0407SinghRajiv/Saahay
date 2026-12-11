import '../core/utils/geo_utils.dart';

enum AlertSeverity { critical, warning, advisory }

/// Model representing an official disaster alert broadcast for citizens.
class DisasterAlert {
  const DisasterAlert({
    required this.id,
    required this.title,
    required this.description,
    required this.taluka,
    required this.basin,
    required this.severity,
    required this.issuedAtLabel,
    required this.guidance,
    this.disasterType = 'Flood Alert',
    this.issuedAt,
    this.shelterDestination = '',
    this.helpline = '02352-222233',
    this.triggerSource = '',
    this.status = 'broadcasted',
  });

  final String id;
  final String title;
  final String description;
  final String taluka;
  final String basin;
  final AlertSeverity severity;
  final String issuedAtLabel;
  final String guidance;
  final String disasterType;
  final DateTime? issuedAt;
  final String shelterDestination;
  final String helpline;
  final String triggerSource;
  final String status;

  factory DisasterAlert.fromJson(Map<String, dynamic> json) {
    final talukaName = (json['taluka'] ?? 'Ratnagiri').toString();
    final rawSeverity = (json['severity'] ?? 'WARNING').toString().toUpperCase();
    final severity = switch (rawSeverity) {
      'CRITICAL' || 'DANGER' || 'HIGH' => AlertSeverity.critical,
      'WARNING' || 'MEDIUM' || 'MODERATE' => AlertSeverity.warning,
      _ => AlertSeverity.advisory,
    };

    final rawTime =
        (json['broadcast_at'] ?? json['created_at'] ?? '').toString();
    final parsedTime = DateTime.tryParse(rawTime);
    final shelter = (json['shelter_destination'] ?? '').toString();
    final helpline = (json['helpline'] ?? '02352-222233').toString();
    final basin = (json['river_basin'] ?? '').toString().isNotEmpty
        ? (json['river_basin']).toString()
        : GeoUtils.findTaluka(talukaName).riverBasin;

    final title = (json['title'] ?? 'Disaster Alert').toString();
    final lowerTitle = title.toLowerCase();
    final disasterType = lowerTitle.contains('landslide')
        ? 'Landslide Warning'
        : lowerTitle.contains('cyclone')
            ? 'Cyclone Alert'
            : lowerTitle.contains('rain')
                ? 'Heavy Rainfall Alert'
                : 'Flood Warning';

    final guidance = shelter.isNotEmpty
        ? 'Proceed to $shelter if water rises. Emergency helpline: $helpline'
        : 'Follow official SAHAAY advisories. Emergency helpline: $helpline';

    return DisasterAlert(
      id: (json['id'] ?? '').toString(),
      title: title,
      description: (json['message'] ?? json['description'] ?? '').toString(),
      taluka: talukaName,
      basin: basin,
      severity: severity,
      issuedAtLabel: _formatAlertTime(parsedTime),
      guidance: guidance,
      disasterType: disasterType,
      issuedAt: parsedTime,
      shelterDestination: shelter,
      helpline: helpline,
      triggerSource: (json['trigger_source'] ?? '').toString(),
      status: (json['status'] ?? 'broadcasted').toString(),
    );
  }

  static String _formatAlertTime(DateTime? dt) {
    if (dt == null) return 'Recently issued';
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes} mins ago';
    if (diff.inHours < 24) return '${diff.inHours} hrs ago';
    return '${dt.day}/${dt.month}/${dt.year}';
  }
}
