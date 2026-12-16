/// Disaster categories for citizen preparedness tips.
enum SafetyDisasterCategory {
  flood('Flood'),
  landslide('Landslide'),
  cyclone('Cyclone'),
  heavyRain('Heavy Rain'),
  heatwave('Heatwave');

  const SafetyDisasterCategory(this.label);
  final String label;
}

/// Concise citizen safety instruction ("What to Do" or "What Not to Do").
class SafetyTipItem {
  const SafetyTipItem({
    required this.id,
    required this.category,
    required this.isDo,
    required this.text,
  });

  final String id;
  final SafetyDisasterCategory category;
  final bool isDo;
  final String text;
}
