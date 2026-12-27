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
      final podeConfigurar = cargo == 'ADMIN';
      SharedPreferences.setMockInitialValues({
        'dscargo': cargo,
        if (!podeConfigurar) 'loja_id': 8,
      });
      const canal = MethodChannel(
        'plugins.it_nomads.com/flutter_secure_storage',
      );
      final mensageiro = tester.binding.defaultBinaryMessenger;
      mensageiro.setMockMethodCallHandler(canal, (_) async => 'token-ficticio');
      addTearDown(() => mensageiro.setMockMethodCallHandler(canal, null));

      var consultasAoCaixa = 0;
      final cliente = MockClient((request) async {
        final path = request.url.path;
        if (path.startsWith('/caixa/')) {
          expect(podeConfigurar, isTrue);
          expect(path, '/caixa/lojas/10/configuracao');
          consultasAoCaixa++;
        }
        expect(request.method, 'GET');
        final Object dados = switch (path) {
          '/lojas/organizacoes/1/lojas_todas' => [
            {'loja_id': 10, 'organizacao_id': 1, 'nmloja': 'Oh! Madalena'},
            {'loja_id': 8, 'organizacao_id': 1, 'nmloja': 'Copo a Copo'},
          ],
          '/lojas/10/cancelamento-parceria' ||
          '/lojas/8/cancelamento-parceria' => {},
          '/caixa/lojas/10/configuracao' => {'produtos': []},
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

        if (podeConfigurar) {
          expect(find.text('Estoque por produto'), findsOneWidget);
          expect(find.text('Maquininha Point'), findsNothing);
          expect(consultasAoCaixa, 1);
        } else {
          expect(
            find.textContaining('Seu acesso permite apenas consultá-lo'),
            findsOneWidget,
          );
          expect(consultasAoCaixa, 0);
        }
      }, () => cliente);
    });
  }
}
