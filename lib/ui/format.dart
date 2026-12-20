const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

String shortDate(DateTime? d) => d == null ? '' : '${d.day} ${_months[d.month - 1]} ${d.year}';

String formatBytes(int bytes) {
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
  if (bytes < 1024 * 1024 * 1024) return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
}

String formatDuration(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
  final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  return h > 0 ? '$h:$m:$s' : '$m:$s';
}

const _longMonths = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];

/// "14/12/2026", as the website shows dates in media lists.
String slashDate(DateTime? d) => d == null ? '' : '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

/// "14 DEC 2026"
String upperDate(DateTime? d) => shortDate(d).toUpperCase();

/// "NOV 2026"
String monthYear(DateTime? d) => d == null ? '' : '${_months[d.month - 1].toUpperCase()} ${d.year}';

String longDate(DateTime? d) => d == null ? '' : '${d.day} ${_longMonths[d.month - 1]} ${d.year}';

({String day, String month}) dayMonth(DateTime? d) =>
    d == null ? (day: '01', month: 'JAN') : (day: '${d.day}', month: _months[d.month - 1].toUpperCase());
