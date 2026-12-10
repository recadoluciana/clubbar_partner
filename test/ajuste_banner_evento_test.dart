import 'dart:ui' as ui;

import 'package:clubbar_partner/modules/eventos/ajuste_banner_evento.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';

void main() {
  testWidgets('imagem horizontal não recebe fundo sombreado', (tester) async {
    final bytes = await tester.runAsync(() async {
      final recorder = ui.PictureRecorder();
      Canvas(recorder).drawRect(const Rect.fromLTWH(0, 0, 120, 80), Paint()..color = const Color(0xFFFF0000));
      final picture = recorder.endRecording();
      final imagem = await picture.toImage(120, 80);
      final data = await imagem.toByteData(format: ui.ImageByteFormat.png);
      imagem.dispose();
      picture.dispose();
      return data!.buffer.asUint8List();
    });
    XFile? resultado;
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (context) => Scaffold(
      body: TextButton(onPressed: () async {
        resultado = await ajustarBannerEvento(context, XFile.fromData(bytes!, name: 'horizontal.png'));
      }, child: const Text('Abrir')),
    ))));
    await tester.tap(find.text('Abrir'));
    await tester.runAsync(() async => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Usar banner'));
    await tester.runAsync(() async => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pumpAndSettle();
    expect(resultado, isNotNull);
    await tester.runAsync(() async {
      final codec = await ui.instantiateImageCodec(await resultado!.readAsBytes());
      final imagem = (await codec.getNextFrame()).image;
      final pixels = await imagem.toByteData(format: ui.ImageByteFormat.rawRgba);
      expect(pixels!.getUint8((450 * 1600 + 50) * 4), 24);
      expect(pixels.getUint8((450 * 1600 + 800) * 4), 255);
      imagem.dispose();
      codec.dispose();
    });
  });

  testWidgets('imagem vertical preserva centro e preenche laterais com fundo sombreado', (tester) async {
    final bytes = await tester.runAsync(() async {
      final recorder = ui.PictureRecorder();
      Canvas(recorder).drawRect(const Rect.fromLTWH(0, 0, 80, 120), Paint()..color = const Color(0xFFFF0000));
      final picture = recorder.endRecording();
      final imagem = await picture.toImage(80, 120);
      final data = await imagem.toByteData(format: ui.ImageByteFormat.png);
      imagem.dispose();
      picture.dispose();
      return data!.buffer.asUint8List();
    });
    XFile? resultado;
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (context) => Scaffold(
      body: TextButton(onPressed: () async {
        resultado = await ajustarBannerEvento(context, XFile.fromData(bytes!, name: 'vertical.png'));
      }, child: const Text('Abrir')),
    ))));
    await tester.tap(find.text('Abrir'));
    await tester.runAsync(() async => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Usar banner'));
    await tester.runAsync(() async => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pumpAndSettle();
    expect(resultado, isNotNull);
    await tester.runAsync(() async {
      final codec = await ui.instantiateImageCodec(await resultado!.readAsBytes());
      final imagem = (await codec.getNextFrame()).image;
      final pixels = await imagem.toByteData(format: ui.ImageByteFormat.rawRgba);
      final lateral = (450 * 1600 + 100) * 4;
      final centro = (450 * 1600 + 800) * 4;
      expect(pixels!.getUint8(lateral), inInclusiveRange(50, 70));
      expect(pixels.getUint8(lateral + 1), 0);
      expect(pixels.getUint8(centro), 255);
      imagem.dispose();
      codec.dispose();
    });
  });

  testWidgets('prévia gera banner 16:9 e permite ajustar o corte', (tester) async {
    final bytes = await tester.runAsync(() async {
      final recorder = ui.PictureRecorder();
      Canvas(recorder).drawRect(const Rect.fromLTWH(0, 0, 80, 120), Paint()..color = Colors.red);
      final picture = recorder.endRecording();
      final original = await picture.toImage(80, 120);
      final data = await original.toByteData(format: ui.ImageByteFormat.png);
      original.dispose();
      picture.dispose();
      return data;
    });
    XFile? resultado;
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (context) => Scaffold(body: TextButton(onPressed: () async {
      resultado = await ajustarBannerEvento(context, XFile.fromData(bytes!.buffer.asUint8List(), name: 'original.png'));
    }, child: const Text('Abrir'))))));
    await tester.tap(find.text('Abrir'));
    await tester.runAsync(() async => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pumpAndSettle();
    expect(find.text('Mostrar imagem inteira'), findsOneWidget);
    await tester.ensureVisible(find.byType(Switch));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(find.text('Ajuste vertical'), findsOneWidget);
    await tester.tap(find.text('Usar banner'));
    await tester.runAsync(() async => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pumpAndSettle();
    expect(resultado, isNotNull);
    await tester.runAsync(() async {
      final codec = await ui.instantiateImageCodec(await resultado!.readAsBytes());
      final frame = await codec.getNextFrame();
      expect(frame.image.width, 1600);
      expect(frame.image.height, 900);
      frame.image.dispose();
      codec.dispose();
    });
  });
}
