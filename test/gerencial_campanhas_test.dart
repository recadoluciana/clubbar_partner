import 'package:clubbar_partner/modules/beneficios_produtos/acompanhamento_campanhas_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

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
            campanha: {
              'nmcampanha': 'Compre e ganhe',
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
    expect(find.text('Disponíveis: 4'), findsOneWidget);
    expect(find.text('Utilizadas: 3'), findsOneWidget);
    expect(find.text('Em andamento: 3'), findsOneWidget);
    expect(find.text('Limite da campanha: 10'), findsOneWidget);
  });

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
    expect(tester.takeException(), isNull);
  });
}
