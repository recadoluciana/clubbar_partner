import 'dart:convert';

import 'package:clubbar_partner/core/widgets/clubbar_card.dart';
import 'package:clubbar_partner/modules/lojas/loja_list_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final cargo in ['ADMIN', 'MANAGER']) {
    testWidgets('menu da Frente de caixa respeita o escopo de $cargo', (
      tester,
    ) async {
      final podeVincular = cargo == 'ADMIN';
      SharedPreferences.setMockInitialValues({
        'dscargo': cargo,
        if (!podeVincular) 'loja_id': 8,
      });
      const canal = MethodChannel(
        'plugins.it_nomads.com/flutter_secure_storage',
      );
      final mensageiro = tester.binding.defaultBinaryMessenger;
      mensageiro.setMockMethodCallHandler(canal, (_) async => 'token-ficticio');
      addTearDown(() => mensageiro.setMockMethodCallHandler(canal, null));

      const terminalOriginal = 'NEWLAND_N950__TESTE3125';
      const novoTerminal = 'NEWLAND_N950__TESTE4218';
      var terminalVinculado = terminalOriginal;
      var vinculos = 0;
      var consultasAoCaixa = 0;
      final cliente = MockClient((request) async {
        final path = request.url.path;
        if (path.startsWith('/caixa/')) {
          expect(podeVincular, isTrue);
          expect(path, startsWith('/caixa/lojas/10/'));
          consultasAoCaixa++;
        }
        if (path == '/caixa/lojas/10/terminal-point') {
          expect(request.method, 'PUT');
          expect(jsonDecode(request.body), {'terminal_id': novoTerminal});
          terminalVinculado = novoTerminal;
          vinculos++;
        } else {
          expect(request.method, 'GET');
        }
        final Object dados = switch (path) {
          '/lojas/organizacoes/1/lojas_todas' => [
            {'loja_id': 10, 'organizacao_id': 1, 'nmloja': 'Oh! Madalena'},
            {'loja_id': 8, 'organizacao_id': 1, 'nmloja': 'Copo a Copo'},
          ],
          '/lojas/10/cancelamento-parceria' ||
          '/lojas/8/cancelamento-parceria' => {},
          '/caixa/lojas/10/configuracao' => {
            'terminal_id': terminalVinculado,
            'produtos': [],
          },
          '/caixa/lojas/10/terminais-point' => [
            {
              'id': novoTerminal,
              'operating_mode': 'PDV',
              'store_id': 'loja-teste',
              'pos_id': 'caixa-teste',
            },
          ],
          '/caixa/lojas/10/terminal-point' => {
            'terminal_id': terminalVinculado,
          },
          _ => fail('Rota fora da simulação: $path'),
        };
        return http.Response(
          jsonEncode(dados),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });

      await http.runWithClient(() async {
        await tester.pumpWidget(
          const MaterialApp(home: LojaListPage(organizacaoId: 1)),
        );
        await tester.pumpAndSettle();
        final card = find.ancestor(
          of: find.text('Oh! Madalena'),
          matching: find.byType(ClubbarCard),
        );
        await tester.tap(
          find.descendant(
            of: card,
            matching: find.byTooltip('Ações do estabelecimento'),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Frente de caixa'));
        await tester.pumpAndSettle();

        if (podeVincular) {
          expect(find.text(terminalOriginal), findsOneWidget);
          await tester.tap(find.text('Maquininha Point'));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));
          await tester.tap(find.text(novoTerminal));
          await tester.pumpAndSettle();
          expect(find.text(novoTerminal), findsOneWidget);
          expect(consultasAoCaixa, 4);
          expect(vinculos, 1);
        } else {
          expect(
            find.textContaining('Seu acesso permite apenas consultá-lo'),
            findsOneWidget,
          );
          expect(consultasAoCaixa, 0);
          expect(vinculos, 0);
        }
      }, () => cliente);
    });
  }
}
