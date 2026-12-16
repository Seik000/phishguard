/// "3 minutes ago" without pulling in a formatting package for one string.
String timeAgo(DateTime time, {DateTime? now}) {
  final DateTime reference = (now ?? DateTime.now()).toUtc();
  final Duration diff = reference.difference(time.toUtc());
  if (diff.inSeconds < 45) return 'just now';
  if (diff.inMinutes < 60) {
    final int m = diff.inMinutes;
    return '$m minute${m == 1 ? '' : 's'} ago';
  }
  if (diff.inHours < 24) {
    final int h = diff.inHours;
    return '$h hour${h == 1 ? '' : 's'} ago';
  }
  if (diff.inDays < 7) {
    final int d = diff.inDays;
    return '$d day${d == 1 ? '' : 's'} ago';
  }
  final int weeks = (diff.inDays / 7).floor();
  if (weeks < 5) return '$weeks week${weeks == 1 ? '' : 's'} ago';
  final int months = (diff.inDays / 30).floor();
  if (months < 12) return '$months month${months == 1 ? '' : 's'} ago';
  final int years = (diff.inDays / 365).floor();
  return '$years year${years == 1 ? '' : 's'} ago';
}
