import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matchday_id/features/competition/presentation/poster_crop_screen.dart';

Future<Uint8List> _samplePng() async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawRect(
    const Rect.fromLTWH(0, 0, 640, 480),
    Paint()..color = Colors.teal,
  );
  final picture = recorder.endRecording();
  final image = await picture.toImage(640, 480);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  picture.dispose();
  image.dispose();
  return data!.buffer.asUint8List();
}

void main() {
  testWidgets('crop screen offers a draggable and zoomable 16:9 viewport', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final source = await tester.runAsync(_samplePng);
    expect(source, isNotNull);
    await tester.pumpWidget(
      MaterialApp(home: PosterCropScreen(imageBytes: source!)),
    );
    await tester.pump();
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pump();

    expect(
      find.text(
        'Geser foto untuk memilih bagian terbaik. Cubit untuk memperbesar atau memperkecil.',
      ),
      findsOneWidget,
    );
    expect(find.text('Atur potongan poster'), findsOneWidget);
    expect(find.text('Gunakan foto ini'), findsOneWidget);
    expect(find.byType(InteractiveViewer), findsOneWidget);
  });
}
