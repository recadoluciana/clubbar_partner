import 'dart:convert';
import 'package:clubbar_partner/modules/beneficios_produtos/beneficios_produtos_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('cadastra promoção com desconto em reais', (tester) async {
    tester.view.physicalSize = const Size(1000, 1300);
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
      if (request.url.path.endsWith('/lojas_todas')) {
        resposta = [{'loja_id': 1, 'organizacao_id': 1, 'nmloja': 'Loja'}];
      } else if (request.url.path.endsWith('/produtos')) {
        resposta = [{'produto_id': 1, 'nmproduto': 'Calabresa'}];
      } else if (request.url.path == '/beneficios-produtos' && request.method == 'POST') {
        enviado = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response('{}', 201);
      }
      return http.Response(jsonEncode(resposta), 200, headers: {'content-type': 'application/json'});
    });
    await http.runWithClient(() async {
      await tester.pumpWidget(const MaterialApp(home: BeneficiosProdutosPage(organizacaoId: 1)));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Nova campanha'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cortesia').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Promoção por valor').last);
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Valor do desconto'), '5,00');
      await tester.ensureVisible(find.text('Salvar'));
      await tester.tap(find.text('Salvar'));
      await tester.pumpAndSettle();
      expect(enviado?['tipo'], 'VALOR');
      expect(enviado?['valor_desconto'], 5);
      expect(enviado?['percentual_desconto'], isNull);
    }, () => client);
  });
}
