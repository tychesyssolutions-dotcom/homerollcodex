import 'package:flutter_test/flutter_test.dart';
import 'package:ghar_hisab/backup_crypto.dart';

void main() {
  test('locked backup: right password opens it, wrong one does not', () async {
    const text = '{"app":"ghar_hisab","version":3,"vendors":[{"name":"Sita","phone":"9848012345"}]}';
    final locked = await lockBackup(text, 'amma123');
    expect(isLockedBackup(locked), isTrue);
    expect(isLockedBackup(text), isFalse);
    expect(locked.contains('9848012345'), isFalse); // nothing readable inside
    expect(locked.contains('Sita'), isFalse);
    expect(await unlockBackup(locked, 'amma123'), text);
    expect(() => unlockBackup(locked, 'wrong'), throwsA(isA<WrongPasswordException>()));
  });
}
