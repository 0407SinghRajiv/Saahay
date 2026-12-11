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
}
