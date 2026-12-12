import 'dart:convert';

import 'package:clubbar_partner/modules/beneficios_produtos/beneficios_produtos_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('cadastra destaque com dois produtos pelo preço do cardápio', (tester) async {
    tester.view.physicalSize = const Size(1000, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    const canal = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, (_) async => null);
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, null));
    Map<String, dynamic>? enviado;
    final client = MockClient((request) async {
      Object resposta = [];
      final path = request.url.path;
      if (path.endsWith('/lojas_todas')) {
        resposta = [{'loja_id': 1, 'organizacao_id': 1, 'nmloja': 'Loja'}];
      } else if (path.endsWith('/produtos')) {
        resposta = [{'produto_id': 1, 'nmproduto': 'Pastel'}, {'produto_id': 2, 'nmproduto': 'Coxinha'}];
      } else if (path == '/beneficios-produtos/grupos' && request.method == 'POST') {
        enviado = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response('{}', 201);
      }
      return http.Response(jsonEncode(resposta), 200, headers: {'content-type': 'application/json'});
    });
    await http.runWithClient(() async {
      await tester.pumpWidget(const MaterialApp(home: BeneficiosProdutosPage(organizacaoId: 1)));
      await tester.pumpAndSettle();
      expect(find.text('Campanha com vários produtos'), findsNothing);
      await tester.tap(find.text('Nova campanha'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cortesia').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Destaque de produtos (preço do cardápio)').last);
      await tester.pumpAndSettle();
      expect(find.text('Selecionar imagem da campanha'), findsOneWidget);
      await tester.enterText(find.widgetWithText(TextField, 'Nome da campanha'), 'Mini porções');
      await tester.tap(find.text('Pastel'));
      await tester.pumpAndSettle();
      expect(find.text('Preço promocional (opcional)'), findsNothing);
      await tester.tap(find.text('Coxinha'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Salvar'));
      await tester.pumpAndSettle();
      expect(enviado?['nome'], 'Mini porções');
      expect(enviado?['itens'], [
        {'produto_id': 1, 'preco_promocional': null},
        {'produto_id': 2, 'preco_promocional': null},
      ]);
    }, () => client);
  });
}
