import 'dart:convert';

import 'package:clubbar_partner/models/loja.dart';
import 'package:clubbar_partner/modules/cardapio/cardapio_loja_editor_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('pesquisa em todas as categorias e preserva a ordem ao editar', (tester) async {
    tester.view.physicalSize = const Size(900, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    const canal = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, (_) async => null);
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, null));
    final categorias = [
      {'categoria_id': 1, 'nmcategoria': 'Bebidas', 'itens': [
        {'produto_id': 1, 'nmproduto': 'Água', 'vrpreco': 5, 'sititem': 'ATIVO'},
        {'produto_id': 2, 'nmproduto': 'São Francisco', 'vrpreco': 10, 'sititem': 'ATIVO'},
      ]},
      {'categoria_id': 2, 'nmcategoria': 'Outras bebidas', 'itens': [
        {'produto_id': 3, 'nmproduto': 'São João', 'vrpreco': 15, 'sititem': 'ATIVO'},
      ]},
    ];
    Map<String, dynamic>? salvo;
    final client = MockClient((request) async {
      Object body = [];
      if (request.url.path == '/cardapios/versoes/1/conteudo') {
        salvo = jsonDecode(request.body) as Map<String, dynamic>;
        body = {};
      } else if (request.url.path == '/cardapios/versoes/1') {
        body = {'nrversao': 1, 'statusversao': 'RASCUNHO', 'categorias': categorias};
      }
      return http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json; charset=utf-8'});
    });
    await http.runWithClient(() async {
      await tester.pumpWidget(MaterialApp(home: CardapioLojaEditorPage(
        loja: Loja(lojaId: 8, organizacaoId: 6, nmloja: 'Copo a Copo'),
        cardapioId: 5, versaoId: 1, nomeCardapio: 'Cardápio Copo a Copo',
      )));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'sao');
      await tester.pumpAndSettle();
      expect(find.text('São Francisco'), findsOneWidget);
      expect(find.text('São João'), findsOneWidget);
      expect(find.text('Água'), findsNothing);
      await tester.tap(find.byTooltip('Editar produto').first);
      await tester.pumpAndSettle();
      expect(find.text('Alterar preço'), findsOneWidget);
      expect(find.text('Desconto'), findsNothing);
      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(Switch).first);
      await tester.pumpAndSettle();
      final grupos = salvo!['categorias'] as List;
      final produtos = grupos.first['itens'] as List;
      expect(produtos.map((p) => p['produto_id']), [1, 2]);
      expect(produtos[0]['sititem'], 'ATIVO');
      expect(produtos[1]['sititem'], 'INATIVO');
      await tester.tap(find.byTooltip('Limpar pesquisa'));
      await tester.pumpAndSettle();
      expect(find.text('Água'), findsOneWidget);
      expect(find.text('São João'), findsNothing);
      await tester.enterText(find.byType(TextField), 'inexistente');
      await tester.pumpAndSettle();
      expect(find.text('Nenhum produto encontrado.'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    }, () => client);
  });
}
