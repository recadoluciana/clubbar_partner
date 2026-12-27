import 'dart:convert';

import 'package:clubbar_partner/modules/dashboard/dashboard_page.dart';
import 'package:clubbar_partner/modules/financeiro_onboarding/terminal_point_loja_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('Integração Mercado Pago associa e desassocia a Point por loja', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 900);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await initializeDateFormatting('pt_BR');
    SharedPreferences.setMockInitialValues({
      'dscargo': 'ADMIN',
      'organizacao_id': 1,
    });
    const canal = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    final mensageiro = tester.binding.defaultBinaryMessenger;
    mensageiro.setMockMethodCallHandler(canal, (_) async => 'token-ficticio');
    addTearDown(() => mensageiro.setMockMethodCallHandler(canal, null));

    const point = 'POINT__TESTE3125';
    const novo = 'POINT__TESTE4218';
    String? vinculo = point;
    final alteracoes = <String>[];
    final cliente = MockClient((request) async {
      final path = request.url.path;
      if (request.method == 'DELETE') {
        expect(path, '/caixa/lojas/10/terminal-point');
        expect(request.url.queryParameters['terminal_id'], point);
        alteracoes.add(request.method);
        vinculo = null;
      } else if (request.method == 'PUT') {
        expect(path, '/caixa/lojas/10/terminal-point');
        expect(jsonDecode(request.body), {'terminal_id': novo});
        alteracoes.add(request.method);
        vinculo = novo;
      } else {
        expect(request.method, 'GET');
      }
      final Object dados = switch (path) {
        '/health' => {'api': 'online', 'database': 'online'},
        '/lojas/organizacoes/1/lojas_todas' => [
          {'loja_id': 10, 'organizacao_id': 1, 'nmloja': 'Oh! Madalena'},
          {'loja_id': 8, 'organizacao_id': 1, 'nmloja': 'Copo a Copo'},
        ],
        '/caixa/lojas/10/terminal-point' => {'terminal_id': vinculo},
        '/caixa/lojas/10/terminais-point' => [
          {'id': novo, 'operating_mode': 'PDV', 'store_id': '1', 'pos_id': '2'},
          {
            'id': 'POINT FORA DE PDV',
            'operating_mode': 'STANDALONE',
            'store_id': '1',
            'pos_id': '3',
          },
        ],
        _ => fail('Rota fora da simulação: $path'),
      };
      return http.Response(
        jsonEncode(dados),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });

    await http.runWithClient(() async {
      await tester.pumpWidget(const MaterialApp(home: DashboardPage()));
      await tester.pumpAndSettle();
      final menu = find.text('Integração Mercado Pago');
      await tester.ensureVisible(menu);
      await tester.pumpAndSettle();
      await tester.tap(menu);
      await tester.pumpAndSettle();
      final opcao = find.text('Terminal Point da loja');
      await tester.ensureVisible(opcao);
      await tester.pumpAndSettle();
      await tester.tap(opcao);
      await tester.pumpAndSettle();
      expect(find.byType(TerminalPointLojaPage), findsOneWidget);
      await tester.tap(find.byType(DropdownButtonFormField<int>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Oh! Madalena').last);
      await tester.pumpAndSettle();
      expect(find.text(point), findsOneWidget);

      await tester.tap(find.text('Desassociar terminal'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(alteracoes, isEmpty);
      expect(find.text(point), findsOneWidget);

      await tester.tap(find.text('Desassociar terminal'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Desassociar'));
      await tester.pumpAndSettle();
      expect(find.text('Nenhum terminal associado'), findsOneWidget);

      await tester.tap(find.text('Associar terminal'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('POINT FORA DE PDV'), findsNothing);
      await tester.tap(find.text(novo));
      await tester.pumpAndSettle();
      expect(find.text(novo), findsOneWidget);
      expect(alteracoes, ['DELETE', 'PUT']);
      expect(find.text('Estoque por produto'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    }, () => cliente);
  });
}
