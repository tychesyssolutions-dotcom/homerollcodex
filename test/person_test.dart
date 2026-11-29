import 'package:flutter_test/flutter_test.dart';
import 'package:ghar_hisab/db.dart';
import 'package:ghar_hisab/models.dart';
import 'package:ghar_hisab/theme.dart';
import 'package:ghar_hisab/voice_parse.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  const ramesh = Vendor(id: 1, name: 'పాలు', presetKey: 'milk', person: 'రమేష్',
      kind: VendorKind.delivery, startDate: '2026-11-01');
  const suresh = Vendor(id: 2, name: 'పాలు', presetKey: 'milk', person: 'సురేష్',
      kind: VendorKind.delivery, startDate: '2026-11-01');

  test('work in big letters, person beside it; follows the language', () {
    expect(ramesh.displayName('en'), 'Milk');
    expect(ramesh.fullName('te'), 'పాలు · రమేష్');
    expect(const Vendor(name: 'Gardener', kind: VendorKind.staff, startDate: '2026-11-01')
        .fullName('te'), 'Gardener');
  });

  test('person name is saved and read back', () async {
    final db = await AppDb.openAt(inMemoryDatabasePath, databaseFactoryFfiNoIsolate,
        singleInstance: false);
    await db.insertVendor(ramesh.copyWith(id: null));
    final v = (await db.vendors()).single;
    expect(v.person, 'రమేష్');
    expect(v.presetKey, 'milk');
  });

  test('voice: the person name picks the right milkman', () {
    expect(matchVendor('సురేష్ ఈరోజు రాలేదు', [ramesh, suresh])?.id, 2);
    expect(matchVendor('రమేష్ రెండు లీటర్లు', [ramesh, suresh])?.id, 1);
  });

  test('each kind of work has a picture', () {
    expect(workPicture('milk', VendorKind.delivery), '🥛');
    expect(workPicture('', VendorKind.staff), '🧑');
  });
}
