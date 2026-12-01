import 'dart:convert';

import 'package:clubbar_partner/modules/beneficios_produtos/beneficios_produtos_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('cadastra compre e ganhe com brinde selecionado', (tester) async {
    tester.view.physicalSize = const Size(1000, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    const canal = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, (_) async => null);
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, null));
    Map<String, dynamic>? enviado;
    final client = MockClient((request) async {
      final path = request.url.path;
      Object resultado = [];
      if (path.endsWith('/lojas_todas')) {
        resultado = [{'loja_id': 1, 'organizacao_id': 1, 'nmloja': 'Loja'}];
      } else if (path.endsWith('/produtos')) {
        resultado = [{'produto_id': 1, 'nmproduto': 'Heineken'}, {'produto_id': 2, 'nmproduto': 'Chaveiro'}];
      } else if (path == '/beneficios-produtos' && request.method == 'POST') {
        enviado = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response('{}', 201);
      }
      return http.Response(jsonEncode(resultado), 200, headers: {'content-type': 'application/json'});
    });
    await http.runWithClient(() async {
      await tester.pumpWidget(const MaterialApp(home: BeneficiosProdutosPage(organizacaoId: 1)));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Nova campanha'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cortesia').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Compre e ganhe').last);
      await tester.pumpAndSettle();
      expect(find.textContaining('entrega do brinde serão disponibilizadas posteriormente'), findsOneWidget);
      await tester.tap(find.text('Selecione o brinde'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Chaveiro'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Salvar'));
      await tester.pumpAndSettle();
      expect(enviado?['tipo'], 'COMPRE_GANHE');
      expect(enviado?['produto_id'], 1);
      expect(enviado?['produto_brinde_id'], 2);
    }, () => client);
  });
}
