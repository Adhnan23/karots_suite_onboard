import 'package:flutter_test/flutter_test.dart';
import 'package:karots_suite_onboard/shelf/connect_screen.dart';

void main() {
  test('APP-3 the Suite card\'s QR fills the shop address; a product barcode doesn\'t', () {
    expect(shopAddressCode('http://192.168.1.20:3000'), isTrue);
    expect(shopAddressCode(' https://shop.local '), isTrue);
    expect(shopAddressCode('4791234567890'), isFalse);
    expect(shopAddressCode('ftp://x'), isFalse);
  });
}
