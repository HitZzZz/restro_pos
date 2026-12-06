/// Indian format with lakh grouping: `₹950.00`, `₹1,23,456.50`.
String rupees(double value) {
  final fixed = value.abs().toStringAsFixed(2);
  final dot = fixed.indexOf('.');
  var whole = fixed.substring(0, dot);
  final paise = fixed.substring(dot);
  if (whole.length > 3) {
    final last3 = whole.substring(whole.length - 3);
    var rest = whole.substring(0, whole.length - 3);
    final groups = <String>[];
    while (rest.length > 2) {
      groups.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) groups.insert(0, rest);
    whole = '${groups.join(',')},$last3';
  }
  return '${value < 0 ? '-' : ''}₹$whole$paise';
}

String hhmm(DateTime t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// e.g. `6 Dec 2026`.
String shortDate(DateTime t) => '${t.day} ${_months[t.month - 1]} ${t.year}';

/// `1 visit`, `3 visits`.
String visitsLabel(int n) => '$n visit${n == 1 ? '' : 's'}';

/// e.g. `6 Dec`.
String dayMonth(DateTime t) => '${t.day} ${_months[t.month - 1]}';

const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

/// e.g. `Sat, 6 Dec 2026`.
String longDate(DateTime t) => '${_weekdays[t.weekday - 1]}, ${shortDate(t)}';

/// e.g. `1 Dec – 6 Dec 2026`, or one date when [first] and [last] match.
String dateSpan(DateTime first, DateTime last) {
  if (first.year == last.year &&
      first.month == last.month &&
      first.day == last.day) {
    return shortDate(first);
  }
  final left = first.year == last.year ? dayMonth(first) : shortDate(first);
  return '$left – ${shortDate(last)}';
}

/// Short amounts for charts: `₹950`, `₹12.5k`, `₹1.2L`.
String rupeesShort(double v) {
  if (v >= 100000) return '₹${(v / 100000).toStringAsFixed(1)}L';
  if (v >= 1000) return '₹${(v / 1000).toStringAsFixed(1)}k';
  return '₹${v.toStringAsFixed(0)}';
}

/// e.g. `7 PM`, `12 PM`.
String hourLabel(int h) {
  final h12 = h % 12 == 0 ? 12 : h % 12;
  return '$h12 ${h < 12 ? 'AM' : 'PM'}';
}

/// e.g. `42%`.
String percent(double part, double whole) =>
    whole == 0 ? '0%' : '${(part * 100 / whole).toStringAsFixed(0)}%';
