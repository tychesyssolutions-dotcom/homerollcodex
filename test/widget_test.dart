// Placeholder so `flutter create .` does not add its default counter test,
// which would not compile against this app. Real tests: billing_test.dart.
import 'package:flutter_test/flutter_test.dart';
import 'package:ghar_hisab/billing.dart';

void main() {
  test('daysInMonth', () {
    expect(daysInMonth(2026, 2), 28);
    expect(daysInMonth(2028, 2), 29);
    expect(daysInMonth(2026, 11), 30);
  });
}
