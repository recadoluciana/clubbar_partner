import 'dart:convert';

import 'package:clubbar_partner/modules/beneficios_produtos/acompanhamento_campanhas_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('exibe somente campanhas ativas no horário', () {
    final agora = DateTime(2026, 12, 5, 12);
    final campanhas = <Map<String, dynamic>>[
      {
        'nmcampanha': 'Ativa',
        'situacao': 'ATIVA',
        'dthrinicio': '2026-12-01T10:00:00',
        'dthrfim': '2026-12-07T12:00:00',
      },
      {
        'nmcampanha': 'Encerrada',
        'situacao': 'ATIVA',
        'dthrinicio': '2026-12-01T10:00:00',
        'dthrfim': '2026-12-03T12:00:00',
      },
      {
        'nmcampanha': 'Agendada',
        'situacao': 'ATIVA',
        'dthrinicio': '2026-12-06T10:00:00',
      },
      {
        'nmcampanha': 'Inativa',
        'situacao': 'INATIVA',
        'dthrinicio': '2026-12-01T10:00:00',
      },
    ];
    expect(
      campanhasGerenciaisAtivas(campanhas, agora).map((c) => c['nmcampanha']),
      ['Ativa'],
    );
  });

  testWidgets('mostra produto, brinde, validade e limite da campanha', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: CampanhaGerencialCard(
            validadePadraoDias: 90,
            campanha: {
              'nmcampanha': 'Compre e ganhe',
              'validade_ticket_dias': 7,
              'tipo': 'COMPRE_GANHE',
              'nmproduto': 'Heineken',
              'nmproduto_brinde': 'Heineken grátis',
              'dthrinicio': '2026-12-01T18:45:00',
              'dthrfim': '2026-12-07T12:00:00',
              'qtlimite': 10,
              'restantes': 4,
              'utilizacoes_confirmadas': 3,
              'utilizacoes_pendentes': 3,
            },
          ),
        ),
      ),
    );
    expect(find.text('Produto: Heineken'), findsOneWidget);
    expect(find.text('Ganhe: Heineken grátis'), findsOneWidget);
    expect(find.text('Início: 01/12/2026 18:45'), findsOneWidget);
    expect(find.text('Fim: 07/12/2026 12:00'), findsOneWidget);
    expect(find.text('Validade das fichas: 7 dias'), findsOneWidget);
    expect(find.text('Disponíveis: 4'), findsOneWidget);
    expect(find.text('Utilizadas: 3'), findsOneWidget);
    expect(find.text('Em andamento: 3'), findsOneWidget);
    expect(find.text('Limite da campanha: 10'), findsOneWidget);
  });

  testWidgets(
    'usa a validade da loja selecionada quando a campanha não define prazo',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      const canal = MethodChannel(
        'plugins.it_nomads.com/flutter_secure_storage',
      );
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(canal, (_) async => null);
      addTearDown(() => messenger.setMockMethodCallHandler(canal, null));
      final client = MockClient((request) async {
        final dados = request.url.path.endsWith('/lojas_todas')
            ? [
                for (final id in [1, 2])
                  {
                    'loja_id': id,
                    'organizacao_id': 1,
                    'nmloja': 'Bar $id',
                    'nrdiavalidade': 90,
                    'idvalidadeprod': id == 1 ? 'S' : 'N',
                  },
              ]
            : [
                {
                  'tipo': 'CORTESIA',
                  'nmcampanha': 'Cortesia',
                  'validade_ticket_dias': null,
                },
              ];
        return http.Response(
          jsonEncode(dados),
          200,
          headers: {'content-type': 'application/json'},
        );
      });
      await http.runWithClient(() async {
        await tester.pumpWidget(
          const MaterialApp(
            home: AcompanhamentoCampanhasPage(organizacaoId: 1),
          ),
        );
        await tester.pumpAndSettle();
        final padrao = find.text(
          'Validade das fichas: 90 dias (padrão do estabelecimento)',
        );
        expect(padrao, findsOneWidget);
        await tester.tap(find.text('Bar 1').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Bar 2').last);
        await tester.pumpAndSettle();
        expect(padrao, findsNothing);
        expect(find.text('Fichas sem prazo de validade'), findsOneWidget);
        await tester.pumpWidget(const SizedBox.shrink());
      }, () => client);
    },
  );

  testWidgets('cartão compacto distingue campanha esgotada de sem limite', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [
                CampanhaGerencialCard(
                  validadePadraoDias: 90,
                  campanha: {
                    'nmcampanha':
                        'Oferta com nome comprido para o estabelecimento',
                    'tipo': 'CORTESIA',
                    'nmproduto': 'Produto',
                    'qtlimite': 10,
                    'restantes': 0,
                  },
                ),
                CampanhaGerencialCard(
                  campanha: {
                    'nmcampanha': 'Sem limite',
                    'tipo': 'CORTESIA',
                    'validade_ticket_dias': 1,
                    'nmproduto': 'Produto',
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
    expect(find.text('Esgotada'), findsOneWidget);
    expect(find.text('Disponíveis: 0'), findsOneWidget);
    expect(find.text('Sem limite de quantidade'), findsOneWidget);
    expect(find.text('Validade das fichas: 1 dia'), findsOneWidget);
    expect(
      find.text('Validade das fichas: 90 dias (padrão do estabelecimento)'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}
