import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novafetch/main.dart';

void main() {
  testWidgets('NovaFetch renders cleanly on mobile and desktop sizes', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(const NovaFetchApp());
    await tester.pump();

    expect(find.text('NovaFetch'), findsOneWidget);
    expect(find.text('ادعم المطور'), findsOneWidget);

    tester.view.physicalSize = const Size(1024, 768);
    await tester.pump();
    expect(find.text('NovaFetch'), findsOneWidget);
  });
}
