import 'dart:convert';

import 'package:clubbar_partner/modules/beneficios_produtos/beneficios_produtos_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('inativa e reativa sem alterar as datas', (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    const canal = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, (_) async => null);
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, null));
    final campanha = <String, dynamic>{'campanha_id': 7, 'situacao': 'ATIVA', 'tipo': 'CORTESIA',
      'nmcampanha': 'Cortesia teste', 'nmproduto': 'Produto', 'dthrinicio': '2020-01-01T00:00:00', 'dthrfim': null};
    final solicitacoes = <Map<String, dynamic>>[];
    final client = MockClient((request) async {
      Object resultado = [];
      if (request.url.path.endsWith('/lojas_todas')) {
        resultado = [{'loja_id': 1, 'organizacao_id': 1, 'nmloja': 'Loja'}];
      } else if (request.url.path.endsWith('/produtos')) {
        resultado = [{'produto_id': 1, 'nmproduto': 'Produto'}];
      } else if (request.url.path == '/beneficios-produtos/lojas/1') {
        expect(request.url.queryParameters['incluir_inativas'], 'true');
        resultado = [campanha];
      } else if (request.method == 'PATCH') {
        solicitacoes.add(jsonDecode(request.body) as Map<String, dynamic>);
        campanha['situacao'] = solicitacoes.last['situacao'];
        resultado = campanha;
      }
      return http.Response(jsonEncode(resultado), 200, headers: {'content-type': 'application/json'});
    });
    await http.runWithClient(() async {
      await tester.pumpWidget(const MaterialApp(home: BeneficiosProdutosPage(organizacaoId: 1)));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byTooltip('Inativar campanha'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Inativar campanha'));
      await tester.pumpAndSettle();
      expect(find.text('Cortesia teste'), findsNothing);
      await tester.tap(find.text('Ativas').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Inativas').last);
      await tester.pumpAndSettle();
      expect(find.text('Cortesia teste'), findsOneWidget);
      await tester.ensureVisible(find.byTooltip('Ativar campanha'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Ativar campanha'));
      await tester.pumpAndSettle();
      expect(solicitacoes, [{'situacao': 'INATIVA'}, {'situacao': 'ATIVA'}]);
      expect(campanha['dthrinicio'], '2020-01-01T00:00:00');
      expect(campanha['dthrfim'], isNull);
    }, () => client);
  });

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
      } else if (path.endsWith('/cardapios')) {
        resultado = [{'cardapio_id': 10, 'nmcardapio': 'Cardápio principal'}];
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
      expect(find.textContaining('O conjunto permanece vinculado no carrinho'), findsOneWidget);
      await tester.tap(find.text('Selecione o brinde'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Chaveiro'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Todos os cardápios'));
      await tester.tap(find.text('Todos os cardápios'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cardápio principal').last);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Restringir dias de consumo'));
      await tester.tap(find.text('Restringir dias de consumo'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Qui'));
      await tester.tap(find.text('Qui'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Exibir e vender apenas nos dias de consumo'));
      await tester.tap(find.text('Exibir e vender apenas nos dias de consumo'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Salvar'));
      await tester.pumpAndSettle();
      expect(enviado?['tipo'], 'COMPRE_GANHE');
      expect(enviado?['produto_id'], 1);
      expect(enviado?['produto_brinde_id'], 2);
      expect(enviado?['cardapio_id'], 10);
      expect(enviado?['consumo_dias'], [4]);
      expect(enviado?['exibir_apenas_dias_consumo'], isTrue);
    }, () => client);
  });
}
