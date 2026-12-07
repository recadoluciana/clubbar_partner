import 'package:clubbar_partner/models/acompanhamento_vendas.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('interpreta o preço da compra e a validade de um item expirado', () {
    final compra = CompraProduto.fromJson({
      'itvenda_id': 1,
      'venda_id': 2,
      'quantidade': 2,
      'preco_unitario': 12.5,
      'valor_total': 25.0,
      'retirado': false,
      'expirado': true,
      'data_validade': '2026-12-07',
      'dtcompra': '2026-12-01T20:00:00-03:00',
    });
    expect(compra.precoUnitario, 12.5);
    expect(compra.valorTotal, 25.0);
    expect(compra.expirado, isTrue);
    expect(compra.dataValidade, DateTime(2026, 12, 7));
  });

  test('ausência de validade não transforma item em expirado', () {
    final compra = CompraProduto.fromJson({'itvenda_id': 1, 'venda_id': 2});
    expect(compra.expirado, isFalse);
    expect(compra.dataValidade, isNull);
  });

  test('mostra a compra UTC no dia e horário de Brasília', () {
    final compra = CompraProduto.fromJson({
      'itvenda_id': 1,
      'venda_id': 34,
      'quantidade': 1,
      'dtcompra': '2026-11-16T00:53:57Z',
    });
    expect(compra.dataCompra, DateTime(2026, 11, 15, 21, 53, 57));
  });

  test('mantém o horário de retirada informado em Brasília', () {
    final compra = CompraProduto.fromJson({
      'itvenda_id': 108,
      'venda_id': 89,
      'quantidade': 1,
      'dtcompra': '2026-11-29T02:11:35-03:00',
      'retirado': true,
      'dtretirada': '2026-11-29T20:32:05-03:00',
    });
    expect(compra.dataRetirada, DateTime(2026, 11, 29, 20, 32, 5));
  });

  test('a data do banco não muda ao virar o dia', () {
    final compra = CompraProduto.fromJson({
      'itvenda_id': 1,
      'venda_id': 1,
      'quantidade': 1,
      'dtcompra': '2026-11-30T00:05:00-03:00',
    });
    expect(compra.dataCompra, DateTime(2026, 11, 30, 0, 5));
  });
}
