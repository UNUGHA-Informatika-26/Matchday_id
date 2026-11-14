import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matchday_id/features/competition/presentation/tournament_form_screen.dart';

void main() {
  testWidgets('tournament form remains visible above its bottom save button', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const MaterialApp(home: TournamentFormScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Informasi turnamen'), findsOneWidget);
    expect(find.text('Nama turnamen *'), findsOneWidget);
    expect(find.text('Deskripsi'), findsOneWidget);
    expect(find.text('Lokasi'), findsOneWidget);

    final nameField = tester.getRect(find.byType(TextFormField).first);
    final saveButton = tester.getRect(find.text('Simpan turnamen'));
    expect(nameField.height, greaterThan(0));
    expect(nameField.top, lessThan(220));
    expect(saveButton.top, greaterThan(nameField.bottom));
  });
}
