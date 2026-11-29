// The household's own contacts: plumber, electrician, gas agency, doctor.
// Kept on the phone; tap to call opens the phone's dialler.

class HomeContact {
  HomeContact({this.id, required this.name, this.role = '', required this.phone, this.group = 'repairs'});
  int? id;
  String name;
  String role; // "Plumber", "Gas booking"
  String phone;

  /// 'repairs', 'health', 'emergency' or 'other'.
  String group;

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'name': name,
        'role': role,
        'phone': phone,
        'grp': group,
      };

  factory HomeContact.fromMap(Map<String, Object?> m) => HomeContact(
        id: m['id'] as int?,
        name: m['name'] as String,
        role: (m['role'] as String?) ?? '',
        phone: m['phone'] as String,
        group: (m['grp'] as String?) ?? 'other',
      );
}

const contactGroups = ['repairs', 'health', 'emergency', 'other'];
const contactGroupEmoji = {'repairs': '🔧', 'health': '🩺', 'emergency': '🚑', 'other': '📇'};

/// India's emergency numbers, always there (not stored).
const emergencyNumbers = [
  ('🆘', 'emAll', '112'),
  ('🚑', 'emAmbulance', '108'),
  ('👮', 'emPolice', '100'),
  ('🚒', 'emFire', '101'),
];

/// Digits (and a leading +) only, for dialling. Null when there is nothing
/// to dial.
String? dialable(String phone) {
  final t = phone.trim();
  final digits = t.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.length < 3 || digits.length > 15) return null;
  return t.startsWith('+') ? '+$digits' : digits;
}
