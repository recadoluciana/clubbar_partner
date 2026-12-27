import '../core/utils/horario_brasil.dart';

enum SituacaoItemVenda {
  entregue('Entregue'),
  pendente('Aguardando entrega'),
  expirado('Expirado'),
  cancelado('Cancelado'),
  cancelamentoSolicitado('Cancelamento solicitado');

  const SituacaoItemVenda(this.rotulo);

  final String rotulo;

  static SituacaoItemVenda deApi(Object? valor) => switch (valor) {
    'ENTREGUE' => entregue,
    'EXPIRADO' => expirado,
    'CANCELADO' => cancelado,
    'CANCELAMENTO_SOLICITADO' => cancelamentoSolicitado,
    _ => pendente,
  };
}

class ItemVendaPeriodo {
  final String produto;
  final int quantidade;
  final double precoUnitario;
  final double total;
  final SituacaoItemVenda situacao;

  ItemVendaPeriodo.fromJson(Map<String, dynamic> json)
    : produto = json['produto'] as String,
      quantidade = (json['quantidade'] as num).toInt(),
      precoUnitario = (json['preco_unitario'] as num).toDouble(),
      total = (json['total'] as num).toDouble(),
      situacao = SituacaoItemVenda.deApi(json['situacao']);
}

class VendaProdutoPeriodo {
  final int id;
  final DateTime? data;
  final String cliente;
  final double total;
  final double? liquido;
  final List<ItemVendaPeriodo> itens;

  VendaProdutoPeriodo.fromJson(Map<String, dynamic> json)
    : id = (json['id'] as num).toInt(),
      data = HorarioBrasil.deTextoBrasil(json['data']),
      cliente = json['cliente'] as String,
      total = (json['total'] as num).toDouble(),
      liquido = (json['liquido'] as num?)?.toDouble(),
      itens = (json['itens'] as List)
          .map(
            (item) => ItemVendaPeriodo.fromJson(item as Map<String, dynamic>),
          )
          .toList(growable: false);
}

class VendasProdutosPeriodo {
  final List<VendaProdutoPeriodo> vendas;
  final int quantidade;
  final double bruto;
  final double? liquido;
  final int? vendasSemLiquido;
  final bool podeVerLiquido;
  final bool possuiMais;

  VendasProdutosPeriodo.fromJson(Map<String, dynamic> json)
    : this._(json, json['resumo'] as Map<String, dynamic>);

  VendasProdutosPeriodo._(
    Map<String, dynamic> json,
    Map<String, dynamic> resumo,
  ) : vendas = (json['vendas'] as List)
          .map(
            (venda) =>
                VendaProdutoPeriodo.fromJson(venda as Map<String, dynamic>),
          )
          .toList(growable: false),
      quantidade = (resumo['quantidade'] as num).toInt(),
      bruto = (resumo['bruto'] as num).toDouble(),
      liquido = (resumo['liquido'] as num?)?.toDouble(),
      vendasSemLiquido = (resumo['vendas_sem_liquido'] as num?)?.toInt(),
      podeVerLiquido = resumo['pode_ver_liquido'] == true,
      possuiMais = json['possui_mais'] == true;
}
