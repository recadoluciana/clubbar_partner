import 'dart:convert';

import 'package:clubbar_partner/modules/acompanhamento_vendas/compras_produtos_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('mostra preço e filtra produtos expirados no celular', (tester) async {
    await initializeDateFormatting('pt_BR');
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({'organizacao_id': 6});
    const canal = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, (_) async => null);
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, null));
    final itens = [
      {'itvenda_id': 1, 'venda_id': 1, 'nmloja': 'Copo a Copo', 'nmproduto': 'Água', 'nmcliente': 'Ana', 'quantidade': 2, 'preco_unitario': 5, 'valor_total': 10, 'dtcompra': '2026-12-01T12:00:00-03:00', 'retirado': false, 'expirado': true, 'data_validade': '2026-12-06'},
      {'itvenda_id': 2, 'venda_id': 2, 'nmloja': 'Copo a Copo', 'nmproduto': 'Cerveja', 'nmcliente': 'Bia', 'quantidade': 1, 'preco_unitario': 8, 'valor_total': 8, 'dtcompra': '2026-12-01T12:00:00-03:00', 'retirado': false, 'expirado': false},
      {'itvenda_id': 3, 'venda_id': 3, 'nmloja': 'Copo a Copo', 'nmproduto': 'Suco', 'nmcliente': 'Caio', 'quantidade': 1, 'preco_unitario': 0, 'valor_total': 0, 'dtcompra': '2026-12-01T12:00:00-03:00', 'retirado': true, 'expirado': false, 'cortesia': true},
    ];
    final cliente = MockClient((request) async {
      Object resposta;
      if (request.url.path.endsWith('/lojas_todas')) {
        resposta = [{'loja_id': 8, 'organizacao_id': 6, 'nmloja': 'Copo a Copo'}];
      } else if (request.url.path.endsWith('/acompanhamento-vendas/produtos')) {
        final situacao = request.url.queryParameters['situacao'];
        resposta = {'itens': situacao == 'EXPIRADOS' ? [itens.first] : itens};
      } else {
        return http.Response('Não encontrado', 404);
      }
      return http.Response(jsonEncode(resposta), 200, headers: {'content-type': 'application/json; charset=utf-8'});
    });
    await http.runWithClient(() async {
      await tester.pumpWidget(const MaterialApp(home: ComprasProdutosPage()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Copo a Copo'));
      await tester.pumpAndSettle();
      expect(find.text('Unidades expiradas'), findsOneWidget);
      for (final resumo in {'Unidades vendidas': '4', 'Unidades a entregar': '1', 'Unidades entregues': '1', 'Unidades expiradas': '2'}.entries) {
        final card = find.ancestor(of: find.text(resumo.key), matching: find.byType(Material)).first;
        expect(find.descendant(of: card, matching: find.text(resumo.value)), findsOneWidget);
      }
      expect(find.textContaining('Valor unitário: R\$'), findsWidgets);
      expect(find.text('Expirado'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Unidades expiradas'));
      await tester.pumpAndSettle();
      expect(find.text('Água'), findsOneWidget);
      expect(find.text('Cerveja'), findsNothing);
      expect(find.text('Válido até 06/12/2026'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }, () => cliente);
  });
}
