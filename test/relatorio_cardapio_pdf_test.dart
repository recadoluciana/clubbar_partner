import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:clubbar_partner/modules/cardapio/relatorio_cardapio_page.dart';
import 'package:image/image.dart' as imagens;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('gera PDF com cardápio grande, preços da loja e promoções', () async {
    final categorias = [
      for (var c = 0; c < 20; c++)
        {
          'nmcategoria': 'Categoria $c',
          'itens': [
            for (var p = 0; p < 12; p++)
              {
                'produto_id': c * 12 + p,
                'nmproduto': 'Produto $c-$p',
                'dsproduto': p == 0
                    ? 'Descrição completa do produto para o cliente.'
                    : '',
                'sititem': 'ATIVO',
                'sitproduto': 'ATIVO',
                'vrpreco': 20,
                'vrpreco_loja': 25,
                'descontoativo': false,
                'urlfotoproduto': p == 0 ? '/foto.png' : '',
              },
          ],
        },
    ];
    final arquivo = await RelatorioCardapioPdf().gerar(
      'Copo a Copo',
      'Cardápio publicado',
      categorias,
      [
        {
          'produto_id': 1,
          'tipo': 'COMPRE_GANHE',
          'nmproduto_brinde': 'Produto de brinde',
        },
        {'produto_id': 2, 'tipo': 'PERCENTUAL', 'percentual_desconto': 10},
      ],
      {'/foto.png': Uint8List.fromList(imagens.encodePng(imagens.Image(width: 64, height: 64)))},
    );
    expect(String.fromCharCodes(arquivo.take(4)), '%PDF');
    expect(arquivo.length, greaterThan(1000));
  });

  test('não gera relatório vazio para cardápio sem produtos ativos', () async {
    Object? erro;
    try {
      await RelatorioCardapioPdf().gerar(
        'Loja',
        'Cardápio',
        [
          {
            'nmcategoria': 'Bebidas',
            'itens': [
              {'sititem': 'INATIVO', 'sitproduto': 'ATIVO'},
            ],
          },
        ],
        [],
        {},
      );
    } catch (e) {
      erro = e;
    }
    expect(erro, isA<Exception>());
  });
}
