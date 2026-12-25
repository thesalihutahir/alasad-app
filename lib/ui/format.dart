import '../l10n/lang.dart';

const _monthsEn = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const _monthsHa = ['Jan', 'Fab', 'Mar', 'Afr', 'May', 'Yun', 'Yul', 'Agu', 'Sat', 'Okt', 'Nuw', 'Dis'];
const _monthsAr = ['يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو', 'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر'];
List<String> get _months => switch (Lang.current.value) { AppLang.en => _monthsEn, AppLang.ha => _monthsHa, AppLang.ar => _monthsAr };

String shortDate(DateTime? d) => d == null ? '' : '${d.day} ${_months[d.month - 1]} ${d.year}';

String formatBytes(int bytes) {
  final ar = Lang.rtl;
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} ${ar ? 'ك.ب' : 'KB'}';
  if (bytes < 1024 * 1024 * 1024) return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} ${ar ? 'م.ب' : 'MB'}';
  return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} ${ar ? 'ج.ب' : 'GB'}';
}

String formatDuration(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
  final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  return h > 0 ? '$h:$m:$s' : '$m:$s';
}

const _longEn = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
const _longHa = ['Janairu', 'Faburairu', 'Maris', 'Afrilu', 'Mayu', 'Yuni', 'Yuli', 'Agusta', 'Satumba', 'Oktoba', 'Nuwamba', 'Disamba'];
List<String> get _longMonths => switch (Lang.current.value) { AppLang.en => _longEn, AppLang.ha => _longHa, AppLang.ar => _monthsAr };

/// "14/12/2026", as the website shows dates in media lists.
String slashDate(DateTime? d) => d == null ? '' : '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

/// "14 DEC 2026"
String upperDate(DateTime? d) => Lang.rtl ? shortDate(d) : shortDate(d).toUpperCase();

/// "NOV 2026"
String monthYear(DateTime? d) => d == null ? '' : '${_months[d.month - 1].toUpperCase()} ${d.year}';

String longDate(DateTime? d) => d == null ? '' : '${d.day} ${_longMonths[d.month - 1]} ${d.year}';

({String day, String month}) dayMonth(DateTime? d) => d == null ? (day: '01', month: 'JAN') : (day: '${d.day}', month: _months[d.month - 1].toUpperCase());
