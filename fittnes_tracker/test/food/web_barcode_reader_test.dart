import 'dart:io';

import 'package:ForgeForm/feature/food_tracking/presentation/view/barcode_scanner_view.dart';
import 'package:flutter_test/flutter_test.dart';

/// The web scanner loads its barcode reader from our own origin instead of
/// unpkg.com. If the file is renamed or dropped, scanning fails only in a phone's
/// browser, where no test runs. docs/iphone-web-app.md.
void main() {
  test('the barcode reader the web build loads is in web/', () {
    expect(
      Uri.parse(kWebBarcodeReader).hasScheme,
      isFalse,
      reason: 'a full address would load it from another host',
    );
    expect(File('web/$kWebBarcodeReader').existsSync(), isTrue);
  });
}
