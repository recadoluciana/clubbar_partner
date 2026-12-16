import 'dart:convert';

import 'package:clubbar_partner/modules/beneficios_produtos/beneficios_produtos_page.dart';
import 'package:clubbar_partner/modules/beneficios_produtos/destaque_produtos_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('filtra no celular e mantém preços e itens ao adicionar uma categoria', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    DadosDestaque? enviado;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                enviado = await showDialog<DadosDestaque>(
                  context: context,
                  builder: (_) => DestaqueProdutosDialog(
                    inicial: const {
                      'grupo_id': 9,
                      'nome': 'Baldes de 5 unidades',
                      'cardapio_id': 21,
                      'inicio': '2026-12-16T12:00:00',
                      'fim': '2026-12-20T23:30:00',
                      'itens': [
                        {'produto_id': 80, 'preco_promocional': 59.90},
                      ],
                    },
                    produtos: [
                      for (var id = 1; id < 80; id++)
                        {'produto_id': id, 'nmproduto': 'Produto $id'},
                      {'produto_id': 80, 'nmproduto': 'Balde de cerveja'},
                    ],
                    cardapios: const [
                      {
                        'cardapio_id': 21,
                        'nmcardapio': 'Principal',
                        'versoes': [
                          {'statusversao': 'PUBLICADA', 'cardapioversao_id': 7},
                        ],
                      },
                    ],
                    consultarVersao: (id) async {
                      expect(id, 7);
                      return {
                        'categorias': [
                          {
                            'nmcategoria': 'Bebidas',
                            'itens': [
                              {'produto_id': 80},
                              {'produto_id': 1},
                            ],
                          },
                        ],
                      };
                    },
                  ),
                );
              },
              child: const Text('Abrir'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(find.text('Balde de cerveja'), findsOneWidget);
    await tester.tap(find.text('Incluir produto'));
    await tester.pumpAndSettle();
    final busca = find.widgetWithText(TextField, 'Pesquisar produto');
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -400));
    await tester.pumpAndSettle();
    await tester.tap(busca);
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();
    await tester.enterText(busca, 'BALDE');
    await tester.pumpAndSettle();
    final preco = find.widgetWithText(TextField, 'Preço promocional (opcional)');
    expect(find.text('Balde de cerveja').hitTestable(), findsOneWidget);
    expect(find.text('Salvar').hitTestable(), findsOneWidget);
    await tester.enterText(preco, '49,50');
    await tester.enterText(busca, 'produto 3');
    await tester.pumpAndSettle();
    expect(preco, findsNothing);
    await tester.tap(find.text('Produto 3'));
    await tester.pumpAndSettle();
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Limpar pesquisa'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(CustomScrollView), const Offset(0, 600));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Selecionar categoria'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Principal').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bebidas'));
    await tester.pumpAndSettle();
    expect(find.text('3 selecionados'), findsOneWidget);
    await tester.tap(find.text('Salvar'));
    await tester.pumpAndSettle();
    expect(enviado?.campanha['cardapio_id'], 21);
    expect(enviado?.campanha['fim'], '2026-12-20T23:30:00.000');
    expect(enviado?.campanha['itens'], [
      {'produto_id': 80, 'preco_promocional': 49.5},
      {'produto_id': 3, 'preco_promocional': null},
      {'produto_id': 1, 'preco_promocional': null},
    ]);
  });

  testWidgets('cadastra destaque com dois produtos pelo preço do cardápio', (tester) async {
    tester.view.physicalSize = const Size(1000, 1400);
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
      final path = request.url.path;
      if (path.endsWith('/lojas_todas')) {
        resposta = [
          {'loja_id': 1, 'organizacao_id': 1, 'nmloja': 'Loja'},
        ];
      } else if (path.endsWith('/produtos')) {
        resposta = [
          {'produto_id': 1, 'nmproduto': 'Pastel'},
          {'produto_id': 2, 'nmproduto': 'Coxinha'},
          {'produto_id': 310, 'nmproduto': 'Água com gás'},
        ];
      } else if (path == '/beneficios-produtos/grupos' && request.method == 'POST') {
        enviado = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response('{}', 201);
      }
      return http.Response(
        jsonEncode(resposta),
        200,
        headers: {'content-type': 'application/json'},
      );
    });
    await http.runWithClient(() async {
      await tester.pumpWidget(const MaterialApp(home: BeneficiosProdutosPage(organizacaoId: 1)));
      await tester.pumpAndSettle();
      expect(find.text('Campanha com vários produtos'), findsNothing);
      await tester.tap(find.text('Nova campanha'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cortesia').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Produtos em promoção (preço do cardápio)').last);
      await tester.pumpAndSettle();
      expect(find.text('Selecionar imagem da campanha'), findsOneWidget);
      await tester.enterText(find.widgetWithText(TextField, 'Nome da campanha'), 'Mini porções');
      expect(find.text('Nenhum produto incluído. Toque em Incluir produto.'), findsOneWidget);
      await tester.tap(find.text('Incluir produto'));
      await tester.pumpAndSettle();
      final busca = find.widgetWithText(TextField, 'Pesquisar produto');
      expect(
        tester.getTopLeft(busca).dx,
        greaterThan(tester.getTopRight(find.widgetWithText(TextField, 'Nome da campanha')).dx),
      );
      await tester.enterText(busca, ' AGUA com GAS ');
      await tester.pumpAndSettle();
      expect(find.text('Água com gás'), findsOneWidget);
      expect(find.text('Coxinha'), findsNothing);
      await tester.enterText(busca, 'pastel');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pastel'));
      await tester.pumpAndSettle();
      expect(find.text('Preço promocional (opcional)'), findsNothing);
      await tester.enterText(busca, 'sem resultado');
      await tester.pumpAndSettle();
      expect(find.text('Nenhum produto encontrado.'), findsOneWidget);
      expect(find.text('1 selecionado'), findsOneWidget);
      await tester.tap(find.byTooltip('Limpar pesquisa'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<CheckboxListTile>(find.widgetWithText(CheckboxListTile, 'Pastel')).value,
        isTrue,
      );
      await tester.enterText(busca, '2');
      await tester.pumpAndSettle();
      expect(find.text('Pastel'), findsNothing);
      await tester.tap(find.text('Coxinha'));
      await tester.pumpAndSettle();
      expect(find.text('2 selecionados'), findsOneWidget);
      await tester.tap(find.text('Salvar'));
      await tester.pumpAndSettle();
      expect(enviado?['nome'], 'Mini porções');
      expect(enviado?['itens'], [
        {'produto_id': 1, 'preco_promocional': null},
        {'produto_id': 2, 'preco_promocional': null},
      ]);
    }, () => client);
  });
}
