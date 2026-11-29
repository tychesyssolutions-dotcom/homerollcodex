/// Reads a number typed in any digits: 12, ౧౨ (Telugu), १२ (Hindi),
/// "1,200", "₹ 450". Null if it isn't a number.
double? parseNum(String? text) {
  if (text == null) return null;
  final b = StringBuffer();
  for (final r in text.runes) {
    if (r >= 0x0C66 && r <= 0x0C6F) {
      b.writeCharCode(0x30 + r - 0x0C66); // Telugu ౦-౯
    } else if (r >= 0x0966 && r <= 0x096F) {
      b.writeCharCode(0x30 + r - 0x0966); // Devanagari ०-९
    } else if (r == 0x2C || r == 0x20 || r == 0x20B9 || r == 0xA0) {
      // comma, space, ₹: skip
    } else {
      b.writeCharCode(r);
    }
  }
  final n = double.tryParse(b.toString().trim());
  // "NaN", "Infinity", "1e400" are not amounts anyone means.
  if (n == null || !n.isFinite) return null;
  return n;
}

/// The biggest amount or quantity the app accepts (₹1 crore). Anything above
/// is almost surely a typing slip (an extra 0 or two).
const maxAmount = 10000000.0;

int? parseIntAny(String? text) {
  final n = parseNum(text);
  return n == null || n != n.roundToDouble() ? null : n.toInt();
}

/// An amount or quantity someone typed: 0 to [maxAmount], else null.
double? parseAmount(String? text) {
  final n = parseNum(text?.trim());
  return n == null || n < 0 || n > maxAmount ? null : n;
}
