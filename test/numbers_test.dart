import 'package:flutter_test/flutter_test.dart';
import 'package:ghar_hisab/numbers.dart';

void main() {
  test('numbers in any digits', () {
    expect(parseNum('12'), 12);
    expect(parseNum('౧౨'), 12);
    expect(parseNum('१२'), 12);
    expect(parseNum('1,200'), 1200);
    expect(parseNum('₹ 4,500.50'), 4500.5);
    expect(parseNum('౨.౫'), 2.5);
    expect(parseNum('abc'), isNull);
    expect(parseIntAny('౩'), 3);
  });
}
