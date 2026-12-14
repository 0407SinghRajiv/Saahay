/// Returns the time-appropriate citizen greeting for a local [DateTime].
///
/// - 5:00 AM – 11:59 AM: Good Morning
/// - 12:00 PM – 4:59 PM: Good Afternoon
/// - 5:00 PM – 8:59 PM: Good Evening
/// - 9:00 PM – 4:59 AM: Good Night
String greetingForTime(DateTime localTime) {
  final hour = localTime.hour;
  if (hour >= 5 && hour < 12) return 'Good Morning';
  if (hour >= 12 && hour < 17) return 'Good Afternoon';
  if (hour >= 17 && hour < 21) return 'Good Evening';
  return 'Good Night';
}

/// Returns true when [timestamp] is missing or older than [threshold].
bool isDataStale(
  DateTime? timestamp, {
  DateTime? now,
  Duration threshold = const Duration(minutes: 30),
}) {
  if (timestamp == null) return true;
  final current = now ?? DateTime.now();
  return current.difference(timestamp) >= threshold;
}

/// Formats a timestamp into a compact relative or clock label without fabricating
/// missing timestamps.
String formatUpdatedLabel(DateTime? timestamp, {DateTime? now}) {
  if (timestamp == null) return 'Timestamp unavailable';
  final current = now ?? DateTime.now();
  final diff = current.difference(timestamp);
  if (diff.isNegative || diff.inSeconds < 45) return 'Updated just now';
  if (diff.inMinutes < 60) return 'Updated ${diff.inMinutes}m ago';
  if (diff.inHours < 24 &&
      timestamp.day == current.day &&
      timestamp.month == current.month &&
      timestamp.year == current.year) {
    final h = timestamp.hour % 12 == 0 ? 12 : timestamp.hour % 12;
    final m = timestamp.minute.toString().padLeft(2, '0');
    final period = timestamp.hour >= 12 ? 'PM' : 'AM';
    return 'Updated $h:$m $period';
  }
  final m = timestamp.minute.toString().padLeft(2, '0');
  final h = timestamp.hour % 12 == 0 ? 12 : timestamp.hour % 12;
  final period = timestamp.hour >= 12 ? 'PM' : 'AM';
  return 'Updated ${timestamp.day}/${timestamp.month} $h:$m $period';
}
