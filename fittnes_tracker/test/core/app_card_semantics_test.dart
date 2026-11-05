import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/core/widgets/app_widgets.dart';

/// An InkWell gives a node a tap action but not the button role, so a
/// tappable AppCard (the roster grid's client cards) was read as plain text.
void main() {
  Widget host(VoidCallback? onTap) => MaterialApp(
        home: Scaffold(
          body: AppCard(onTap: onTap, child: const Text('Lena Hoffmann')),
        ),
      );

  testWidgets('a tappable card is announced as a button', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(host(() {}));

    expect(
      tester.getSemantics(find.byType(AppCard)),
      containsSemantics(
        label: 'Lena Hoffmann',
        isButton: true,
        hasTapAction: true,
      ),
    );
    handle.dispose();
  });

  testWidgets('a card without onTap is not a button', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(host(null));

    expect(
      tester.getSemantics(find.text('Lena Hoffmann')),
      containsSemantics(isButton: false, hasTapAction: false),
    );
    handle.dispose();
  });
}
