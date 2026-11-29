// Reads the total from a photo of a shop bill. The text is read on the
// phone (ML Kit, offline); this file only picks the total from the lines,
// so it is pure Dart and unit tested.

final _amount = RegExp(r'(?:₹|rs\.?|inr)?\s*(\d{1,3}(?:,\d{2,3})+|\d+)(?:\.(\d{1,2}))?',
    caseSensitive: false);

/// Words that mark the total line, in English, Telugu and Hindi.
const _totalWords = [
  'grand total', 'net total', 'net amount', 'net amt', 'total amount', 'bill amount',
  'bill amt', 'amount payable', 'payable', 'total', 'tot amt', 'net',
  'మొత్తం', 'కుల్', 'कुल', 'योग', 'टोटल',
];

List<double> _numbers(String line) => [
      for (final m in _amount.allMatches(line))
        double.parse('${m.group(1)!.replaceAll(',', '')}.${m.group(2) ?? '0'}')
    ];

/// The bill total from the lines read off the photo, or null if unsure.
/// Prefers the last line with a "total" word (grand total beats sub total);
/// else the biggest amount that looks like money.
double? scanTotal(List<String> lines) {
  double? best;
  for (var i = 0; i < lines.length; i++) {
    final low = lines[i].toLowerCase();
    if (low.contains('sub total') || low.contains('subtotal')) continue;
    if (!_totalWords.any(low.contains)) continue;
    var nums = _numbers(lines[i]);
    // The amount is often printed on the next line.
    if (nums.isEmpty && i + 1 < lines.length) nums = _numbers(lines[i + 1]);
    final good = nums.where((n) => n > 0 && n < 200000);
    if (good.isNotEmpty) best = good.reduce((a, b) => a > b ? a : b);
  }
  if (best != null) return best;
  // No total line: the biggest amount with paise (e.g. 1480.00).
  final withPaise = [
    for (final l in lines)
      for (final m in RegExp(r'(\d{1,3}(?:,\d{2,3})+|\d+)\.(\d{2})\b').allMatches(l))
        double.parse('${m.group(1)!.replaceAll(',', '')}.${m.group(2)}')
  ].where((n) => n < 200000);
  return withPaise.isEmpty ? null : withPaise.reduce((a, b) => a > b ? a : b);
}
