import 'dart:convert';

import 'package:clubbar_partner/modules/cardapio/relatorio_cardapio_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('informa que o PDF está pronto e oferece ações', (tester) async {
    tester.view.physicalSize = const Size(500, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    const canal = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      canal,
      (_) async => null,
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        canal,
        null,
      ),
    );
    final cliente = MockClient((request) async {
      final path = request.url.path;
      Object dados;
      if (path.endsWith('/lojas_todas')) {
        dados = [
          {'loja_id': 8, 'organizacao_id': 6, 'nmloja': 'Copo a Copo'},
        ];
      } else if (path == '/lojas/8/cardapios') {
        dados = [
          {
            'cardapio_id': 5,
            'nmcardapio': 'Cardápio Copo a Copo',
            'sitcardapio': 'ATIVO',
            'versoes': [
              {
                'cardapioversao_id': 2,
                'nrversao': 2,
                'statusversao': 'RASCUNHO',
              },
              {
                'cardapioversao_id': 1,
                'nrversao': 1,
                'statusversao': 'PUBLICADA',
              },
            ],
          },
        ];
      } else if (path == '/cardapios/versoes/1' ||
          path == '/cardapios/versoes/2') {
        dados = {
          'statusversao': path.endsWith('/1') ? 'PUBLICADA' : 'RASCUNHO',
          'categorias': [
            {
              'nmcategoria': 'Bebidas',
              'itens': [
                {
                  'produto_id': 1,
                  'nmproduto': 'Água',
                  'sititem': 'ATIVO',
                  'sitproduto': 'ATIVO',
                  'vrpreco': 5,
                },
              ],
            },
          ],
        };
      } else if (path.endsWith('/ofertas')) {
        dados = [];
      } else {
        return http.Response('Não encontrado', 404);
      }
      return http.Response(
        jsonEncode(dados),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });
    await http.runWithClient(() async {
      await tester.pumpWidget(
        const MaterialApp(home: RelatorioCardapioPage(organizacaoId: 6)),
      );
      await tester.pumpAndSettle();
      expect(find.text('PDF pronto para baixar ou imprimir.'), findsNothing);
      await tester.tap(find.text('Gerar PDF'));
      await tester.pumpAndSettle();
      expect(find.text('PDF pronto para baixar ou imprimir.'), findsOneWidget);
      expect(find.text('Cardapio - Copo a Copo.pdf'), findsOneWidget);
      expect(find.text('Salvar ou compartilhar PDF'), findsOneWidget);
      expect(find.text('Imprimir PDF'), findsOneWidget);
      await tester.tap(find.text('Versão 1 — Publicada'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Versão 2 — Rascunho').last);
      await tester.pumpAndSettle();
      expect(find.text('PDF pronto para baixar ou imprimir.'), findsNothing);
      await tester.tap(find.text('Gerar PDF'));
      await tester.pumpAndSettle();
      expect(find.text('PDF pronto para baixar ou imprimir.'), findsOneWidget);
    }, () => cliente);
  });
}
