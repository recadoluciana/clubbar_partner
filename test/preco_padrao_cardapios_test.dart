import 'package:clubbar_partner/core/repositories/cardapio_repository.dart';
import 'package:clubbar_partner/core/repositories/produto_repository.dart';
import 'package:clubbar_partner/modules/cardapio/produto_padrao_form_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class RepositorioTeste extends CardapioRepository {
  Map<String, dynamic>? dadosSalvos;
  int consultas = 0;
  @override
  Future<List<Map<String, dynamic>>> listarCardapiosDoProduto(int organizacaoId, int produtoId) async {
    consultas++;
    return [
      {'nmloja': 'Loja A', 'nmcardapio': 'Compartilhado', 'cardapioloja_id': 11, 'versoes': [{'preco': 5.0}]},
      {'nmloja': 'Loja B', 'nmcardapio': 'Compartilhado', 'cardapioloja_id': 12, 'versoes': [{'preco': 5.0}]},
    ];
  }
  @override
  Future<Map<String, dynamic>> alterarDadosProdutoPadraoOrganizacao(int organizacaoId, int produtoId, Map<String, dynamic> dados) async {
    dadosSalvos = dados;
    return {'ok': true};
  }
}

class TraducaoTeste extends ProdutoRepository {
  @override
  Future<Map<String, dynamic>> traduzir({required int organizacaoId, required String nome, required String descricao}) async =>
      {'nmproduto_en': 'Water', 'dsproduto_en': descricao.isEmpty ? '' : 'Cold water'};
}

void main() {
  testWidgets('seleciona somente o cardápio da loja desejada', (tester) async {
    tester.view.physicalSize = const Size(700, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final repo = RepositorioTeste();
    await tester.pumpWidget(MaterialApp(home: ProdutoPadraoFormPage(
      organizacaoId: 1, nomeOrganizacao: 'Empresa', repository: repo, traducaoRepository: TraducaoTeste(),
      item: const {'produto_id': 3, 'nmproduto': 'Água', 'vrprecopadrao': 5, 'sitproduto': 'ATIVO'},
    )));
    await tester.enterText(find.widgetWithText(TextFormField, 'Preço padrão'), '7,00');
    await tester.tap(find.text('Salvar alterações'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Loja A • Compartilhado'), findsOneWidget);
    expect(find.text('Loja B • Compartilhado'), findsOneWidget);
    await tester.tap(find.text('Loja A • Compartilhado'));
    await tester.tap(find.text('Salvar').last);
    await tester.pumpAndSettle();
    expect(repo.dadosSalvos?['cardapioloja_ids'], [11]);
    expect(repo.dadosSalvos?['vrprecopadrao'], 7);
    expect(repo.dadosSalvos?['nmproduto_en'], 'Water');
  });

  testWidgets('sem alteração de preço não pergunta sobre cardápios', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final repo = RepositorioTeste();
    await tester.pumpWidget(MaterialApp(home: ProdutoPadraoFormPage(
      organizacaoId: 1, nomeOrganizacao: 'Empresa', repository: repo, traducaoRepository: TraducaoTeste(),
      item: const {'produto_id': 3, 'nmproduto': 'Água', 'vrprecopadrao': 5, 'sitproduto': 'ATIVO'},
    )));
    await tester.tap(find.text('Salvar alterações'));
    await tester.pumpAndSettle();
    expect(repo.consultas, 0);
    expect(repo.dadosSalvos?['cardapioloja_ids'], isEmpty);
  });

  testWidgets('cancelar a escolha não salva o produto', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final repo = RepositorioTeste();
    await tester.pumpWidget(MaterialApp(home: ProdutoPadraoFormPage(
      organizacaoId: 1, nomeOrganizacao: 'Empresa', repository: repo, traducaoRepository: TraducaoTeste(),
      item: const {'produto_id': 3, 'nmproduto': 'Água', 'vrprecopadrao': 5, 'sitproduto': 'ATIVO'},
    )));
    await tester.scrollUntilVisible(find.widgetWithText(TextFormField, 'Preço padrão'), 200,
      scrollable: find.descendant(of: find.byType(ListView), matching: find.byType(Scrollable)).first);
    await tester.enterText(find.widgetWithText(TextFormField, 'Preço padrão'), '7,00');
    await tester.tap(find.text('Salvar alterações'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(repo.dadosSalvos, isNull);
  });
}
