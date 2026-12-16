/// Model representing live hydrological / disaster monitoring status per taluka.
class MonitoringBasin {
  const MonitoringBasin({
    required this.id,
    required this.taluka,
    required this.riverBasin,
    required this.riskLevel,
    required this.dischargeLabel,
    required this.rainfall24hLabel,
    required this.statusNote,
  });

  final String id;
  final String taluka;
  final String riverBasin;
  final String riskLevel; // Normal, Watch, Warning, Danger
  final String dischargeLabel;
  final String rainfall24hLabel;
  final String statusNote;

  Map<String, dynamic> toJson() => {
        'id': id,
        'taluka': taluka,
        'riverBasin': riverBasin,
        'riskLevel': riskLevel,
        'dischargeLabel': dischargeLabel,
        'rainfall24hLabel': rainfall24hLabel,
        'statusNote': statusNote,
      };

  factory MonitoringBasin.fromJson(Map<String, dynamic> json) {
    return MonitoringBasin(
      id: (json['id'] ?? json['taluka'] ?? '').toString(),
      taluka: (json['taluka'] ?? 'Chiplun').toString(),
      riverBasin:
          (json['riverBasin'] ?? json['river_basin'] ?? 'Basin Telemetry')
              .toString(),
      riskLevel: (json['riskLevel'] ?? json['risk_level'] ?? 'Normal').toString(),
      dischargeLabel: (json['dischargeLabel'] ?? '--').toString(),
      rainfall24hLabel: (json['rainfall24hLabel'] ?? '--').toString(),
      statusNote: (json['statusNote'] ?? '').toString(),
    );
  }
}
