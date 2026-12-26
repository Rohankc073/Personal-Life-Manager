/// All money is integer paise, so no floating-point rounding.
String formatPaise(int paise) {
  final sign = paise < 0 ? '-' : '';
  final abs = paise.abs();
  final rupees = (abs ~/ 100).toString();
  final rest = (abs % 100).toString().padLeft(2, '0');
  // Indian grouping: 12,34,567
  var grouped = rupees;
  if (rupees.length > 3) {
    final head = rupees.substring(0, rupees.length - 3);
    final tail = rupees.substring(rupees.length - 3);
    grouped = '${head.replaceAll(RegExp(r'\B(?=(\d{2})+$)'), ',')},$tail';
  }
  return '$sign₹$grouped.$rest';
}

/// Parses "1500", "1,500.50" or Devanagari digits. Returns null if invalid.
int? parsePaise(String input) {
  const devanagari = '०१२३४५६७८९';
  var text = input.replaceAll(',', '').replaceAll('₹', '').trim();
  for (var i = 0; i < 10; i++) {
    text = text.replaceAll(devanagari[i], '$i');
  }
  final match = RegExp(r'^(\d{1,12})(?:\.(\d{1,2}))?$').firstMatch(text);
  if (match == null) return null;
  return int.parse(match[1]!) * 100 +
      int.parse((match[2] ?? '').padRight(2, '0'));
}
