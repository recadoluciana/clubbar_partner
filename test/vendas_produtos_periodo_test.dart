import 'dart:convert';

import 'package:clubbar_partner/modules/acompanhamento_vendas/vendas_produtos_periodo_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('exibe o cupom e o líquido do período em tela estreita', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(375, 850);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    SharedPreferences.setMockInitialValues({'loja_id': 10});
    const canal = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    final mensageiro = tester.binding.defaultBinaryMessenger;
    mensageiro.setMockMethodCallHandler(canal, (_) async => 'token-teste');
    addTearDown(() => mensageiro.setMockMethodCallHandler(canal, null));

    final cliente = MockClient((request) async {
      expect(request.method, 'GET');
      if (request.url.path == '/acompanhamento-vendas/vendas-produtos') {
        expect(request.url.queryParameters['loja_id'], '10');
      }
      final Object dados = switch (request.url.path) {
        '/lojas/organizacoes/1/lojas_todas' => [
          {'loja_id': 10, 'organizacao_id': 1, 'nmloja': 'Oh! Madalena'},
        ],
        '/acompanhamento-vendas/vendas-produtos' => {
          'resumo': {
            'quantidade': 5,
            'bruto': 63,
            'liquido': 61.86,
            'vendas_sem_liquido': 0,
            'pode_ver_liquido': true,
          },
          'possui_mais': true,
          'vendas': [
            {
              'id': 123,
              'data': '2026-12-26T23:24:00-03:00',
              'cliente': 'Consumidor não identificado',
              'total': 7,
              'liquido': 6.74,
              'itens': [
                {
                  'produto': 'Coca-Cola 200 ml',
                  'quantidade': 1,
                  'preco_unitario': 3.5,
                  'total': 3.5,
                  'situacao': 'ENTREGUE',
                },
                {
                  'produto': 'Coca-Cola 200 ml',
                  'quantidade': 1,
                  'preco_unitario': 3.5,
                  'total': 3.5,
                  'situacao': 'PENDENTE',
                },
              ],
            },
          ],
        },
        _ => fail('Rota fora da simulação: ${request.url.path}'),
      };
      return http.Response(
        jsonEncode(dados),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });

    await http.runWithClient(() async {
      await tester.pumpWidget(
        const MaterialApp(home: VendasProdutosPeriodoPage(organizacaoId: 1)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Vendas de produtos no período'), findsOneWidget);
      expect(find.text('Oh! Madalena'), findsOneWidget);
      expect(find.textContaining('61,86'), findsOneWidget);
      expect(find.text('Venda #123'), findsOneWidget);
      expect(find.text('Entrega parcial'), findsOneWidget);
      expect(find.text('Entregue'), findsOneWidget);
      expect(find.text('Aguardando entrega'), findsOneWidget);
      expect(find.textContaining('6,74'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    }, () => cliente);
  });
}
