import 'package:flutter_test/flutter_test.dart';
import 'package:ghar_hisab/bill_scan.dart';

void main() {
  test('reads the grand total, not the sub total or an item', () {
    expect(
        scanTotal([
          'SRI LAKSHMI KIRANA',
          'Toor Dal 1kg      160.00',
          'Sunflower Oil     145.00',
          'Sub Total         1,380.00',
          'GST                100.00',
          'Grand Total       1,480.00',
          'Thank you visit again',
        ]),
        1480);
  });

  test('total on the next line; rupee sign; Telugu and Hindi words', () {
    expect(scanTotal(['TOTAL', '₹ 960']), 960);
    expect(scanTotal(['మొత్తం: 725']), 725);
    expect(scanTotal(['कुल राशि Rs. 2,350.50']), 2350.5);
  });

  test('no total word: biggest amount with paise; nothing found: null', () {
    expect(scanTotal(['dal 160.00', 'oil 145.00', '305.00']), 305);
    expect(scanTotal(['hello', 'phone 9848012345']), isNull);
  });
}
