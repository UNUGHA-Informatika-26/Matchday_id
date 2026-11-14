import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matchday_id/features/auth/presentation/auth_screens.dart';

void main() {
  testWidgets('MATCHDAY_ID splash offers the login entry point', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: SplashScreen()));
    await tester.pumpAndSettle();
    expect(find.text('MATCHDAY_ID'), findsOneWidget);
    expect(find.text('Mulai'), findsOneWidget);
  });
}
