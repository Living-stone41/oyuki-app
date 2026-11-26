/// Formatting helpers: Naira amounts, units, dates and times.
library;

/// `12500` → `₦12,500`, `1500.5` → `₦1,500.50`.
String naira(num value) {
  final negative = value < 0;
  final absolute = value.abs();
  var whole = absolute.truncate();
  var kobo = ((absolute - whole) * 100).round();
  if (kobo == 100) {
    whole += 1;
    kobo = 0;
  }
  final digits = whole.toString();
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(',');
    buffer.write(digits[i]);
  }
  final decimals = kobo == 0 ? '' : '.${kobo.toString().padLeft(2, '0')}';
  return '${negative ? '-' : ''}₦$buffer$decimals';
}

/// Backend units: KG, CUP, PIECE, BAG.
String unitLabel(String unit, {int quantity = 1}) {
  final single = switch (unit) {
    'KG' => 'kg',
    'CUP' => 'cup',
    'PIECE' => 'piece',
    'BAG' => 'bag',
    _ => unit.toLowerCase(),
  };
  if (quantity == 1 || single == 'kg') return single;
  return '${single}s';
}

const unitOptions = ['KG', 'CUP', 'PIECE', 'BAG'];

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

String formatDate(DateTime? date) =>
    date == null ? '' : '${date.day} ${_months[date.month - 1]} ${date.year}';

String formatTime(DateTime? date) {
  if (date == null) return '';
  final hour = date.hour % 12 == 0 ? 12 : date.hour % 12;
  final minute = date.minute.toString().padLeft(2, '0');
  return '$hour:$minute ${date.hour < 12 ? 'AM' : 'PM'}';
}

String formatDateTime(DateTime? date) =>
    date == null ? '' : '${formatDate(date)}, ${formatTime(date)}';

bool isToday(DateTime? date) {
  if (date == null) return false;
  final now = DateTime.now();
  return date.year == now.year && date.month == now.month && date.day == now.day;
}

String greeting() {
  final hour = DateTime.now().hour;
  if (hour < 12) return 'Good morning';
  if (hour < 17) return 'Good afternoon';
  return 'Good evening';
}

String timeAgo(DateTime? date) {
  if (date == null) return '';
  final diff = DateTime.now().difference(date);
  if (diff.inMinutes < 1) return 'Just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
  if (diff.inHours < 24) return '${diff.inHours} h ago';
  if (diff.inDays < 7) return '${diff.inDays} d ago';
  return formatDate(date);
}

/// (hour: 8, minute: 0) -> "8am", (hour: 22, minute: 30) -> "10:30pm".
String formatClock(({int hour, int minute}) time) {
  final suffix = time.hour < 12 ? 'am' : 'pm';
  final h = time.hour % 12 == 0 ? 12 : time.hour % 12;
  return time.minute == 0 ? '$h$suffix' : '$h:${time.minute.toString().padLeft(2, '0')}$suffix';
}

/// "8am - 10pm", or null when the hours aren't set.
String? hoursLabel(({int hour, int minute})? opens, ({int hour, int minute})? closes) {
  if (opens == null || closes == null) return null;
  return '${formatClock(opens)} - ${formatClock(closes)}';
}

/// 20 -> "20 min", 90 -> "1 hr 30 min".
String minutesLabel(int minutes) {
  if (minutes < 60) return '$minutes min';
  final h = minutes ~/ 60;
  final m = minutes % 60;
  return m == 0 ? '$h hr' : '$h hr $m min';
}
