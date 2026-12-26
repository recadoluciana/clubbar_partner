import 'dart:convert';

import 'package:clubbar_partner/modules/extrato_mercado_pago/extrato_mercado_pago_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('exibe o comprador sem substituir o título da venda', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'organizacao_id': 1});
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1000, 1400);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    const canal = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    final mensageiro = tester.binding.defaultBinaryMessenger;
    mensageiro.setMockMethodCallHandler(canal, (_) async => 'token-ficticio');
    addTearDown(() => mensageiro.setMockMethodCallHandler(canal, null));

    final cliente = MockClient((requisicao) async {
      final Object dados = switch (requisicao.url.path) {
        '/lojas/organizacoes/1/lojas_todas' => [
          {'loja_id': 2, 'titularfinanceiro_id': 3, 'nmloja': 'Loja de teste'},
        ],
        '/titular-financeiro/organizacao/1/todos' => [
          {'titularfinanceiro_id': 3, 'nmrazaosocial': 'Titular de teste'},
        ],
        '/titular-financeiro/organizacao/1/contas-extrato-mercado-pago' => [],
        '/titular-financeiro/organizacao/1/extrato-mercado-pago' => {
          'pagamentos': [
            {
              'id': '111',
              'descricao': 'Coca-Cola 200 ml',
              'nome_cliente_cadastrado': 'Pessoa Cadastrada',
              'nome_cliente': 'Outro Nome',
              'loja_id': 2,
            },
            {
              'id': '222',
              'descricao': 'Água com gás',
              'nome_cliente': 'Pessoa Pagadora',
              'loja_id': 2,
            },
            {'id': '333', 'descricao': 'Café', 'loja_id': 2},
          ],
        },
        _ => throw StateError('Rota inesperada: ${requisicao.url.path}'),
      };
      return http.Response(
        jsonEncode(dados),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });

    await http.runWithClient(() async {
      await tester.pumpWidget(
        const MaterialApp(home: ExtratoMercadoPagoPage()),
      );
      await tester.pumpAndSettle();
      expect(find.text('Coca-Cola 200 ml'), findsOneWidget);
      expect(find.text('Cliente: Pessoa Cadastrada'), findsOneWidget);
      expect(find.textContaining('Outro Nome'), findsNothing);
      expect(find.text('Cliente: Pessoa Pagadora'), findsOneWidget);
      expect(find.text('Cliente não identificado'), findsOneWidget);
    }, () => cliente);
  });
}
