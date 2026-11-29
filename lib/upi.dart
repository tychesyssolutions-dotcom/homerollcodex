// UPI payment links (NPCI deep link spec). Opens any UPI app on the phone
// (GPay, PhonePe, Paytm, BHIM...) with the payee and amount filled in.
// The app never sees the payment result reliably, so the user confirms
// "Paid?" afterwards and we record the settlement.

final _vpa = RegExp(r'^[a-zA-Z0-9.\-_]{2,256}@[a-zA-Z][a-zA-Z0-9]{1,64}$');

bool isValidUpiId(String s) => _vpa.hasMatch(s.trim());

/// Builds `upi://pay?...`. [amount] is in rupees, sent with 2 decimals.
Uri upiPayUri({
  required String upiId,
  required String name,
  required double amount,
  String note = '',
}) {
  final params = <String, String>{
    'pa': upiId.trim(),
    'pn': name.trim(),
    'am': amount.toStringAsFixed(2),
    'cu': 'INR',
    if (note.isNotEmpty) 'tn': note.length > 50 ? note.substring(0, 50) : note,
  };
  final query = params.entries
      .map((e) => '${e.key}=${Uri.encodeComponent(e.value)}')
      .join('&');
  return Uri.parse('upi://pay?$query');
}
