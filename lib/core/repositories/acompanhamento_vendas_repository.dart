import 'dart:convert';

import '../../models/acompanhamento_vendas.dart';
import '../../models/cliente_compras.dart';
import '../../models/vendas_produtos_periodo.dart';
import '../services/api_service.dart';
import '../utils/text_normalizer.dart';

class AcompanhamentoVendasRepository {
  String _erro(String body, String padrao) {
    try {
      final data = jsonDecode(body);
      if (data is Map && data['detail'] != null) {
        return data['detail'].toString();
      }
    } catch (_) {}
    return padrao;
  }

  Future<ProdutosPendentesResumo> produtosPendentes({int? lojaId}) async {
    final query = lojaId == null ? '' : '?loja_id=$lojaId';
    final response = await ApiService.get(
      '/acompanhamento-vendas/produtos-pendentes$query',
    );
    if (response.statusCode != 200) {
      throw Exception(
        _erro(
          response.body,
          'Não foi possível consultar os produtos pendentes.',
        ),
      );
    }
    return ProdutosPendentesResumo.fromJson(
      Map<String, dynamic>.from(jsonDecode(response.body) as Map),
    );
  }

  Future<List<CompraProduto>> comprasProdutos({
    String situacao = 'TODOS',
    int? lojaId,
    DateTime? inicio,
    DateTime? fim,
  }) async {
    final parametros = <String, String>{'situacao': situacao};
    if (lojaId != null) {
      parametros['loja_id'] = '$lojaId';
    }
    if (inicio != null) {
      parametros['inicio'] = inicio.toIso8601String().split('T').first;
    }
    if (fim != null) {
      parametros['fim'] = fim.toIso8601String().split('T').first;
    }
    const tamanhoPagina = 500;
    final compras = <CompraProduto>[];
    while (true) {
      parametros['limite'] = '$tamanhoPagina';
      parametros['offset'] = '${compras.length}';
      final response = await ApiService.get(
        '/acompanhamento-vendas/produtos?${Uri(queryParameters: parametros).query}',
      );
      if (response.statusCode != 200) {
        throw Exception(
          _erro(
            response.body,
            'Não foi possível consultar as compras de produtos.',
          ),
        );
      }
      final dados = Map<String, dynamic>.from(jsonDecode(response.body) as Map);
      final pagina = ((dados['itens'] as List?) ?? const [])
          .map(
            (item) =>
                CompraProduto.fromJson(Map<String, dynamic>.from(item as Map)),
          )
          .toList();
      // Detecta um servidor antigo que ignora o offset, evitando somas duplicadas.
      if (compras.isNotEmpty &&
          pagina.isNotEmpty &&
          pagina.first.itemVendaId == compras.first.itemVendaId) {
        throw Exception(
          'Não foi possível consultar todos os produtos. Atualize a API e tente novamente.',
        );
      }
      compras.addAll(pagina);
      if (pagina.length < tamanhoPagina) return compras;
    }
  }

  Future<VendasProdutosPeriodo> vendasProdutosNoPeriodo({
    required int lojaId,
    required DateTime inicio,
    required DateTime fim,
    int offset = 0,
    bool somenteContaAtual = false,
  }) async {
    final uri = Uri(
      path: '/acompanhamento-vendas/vendas-produtos',
      queryParameters: {
        'loja_id': '$lojaId',
        'inicio': inicio.toIso8601String().split('T').first,
        'fim': fim.toIso8601String().split('T').first,
        'offset': '$offset',
        if (somenteContaAtual) 'somente_conta_atual': 'true',
      },
    );
    final resposta = await ApiService.get(uri.toString());
    if (resposta.statusCode != 200) {
      throw Exception(
        _erro(
          resposta.body,
          'Não foi possível consultar as vendas de produtos.',
        ),
      );
    }
    return VendasProdutosPeriodo.fromJson(
      jsonDecode(resposta.body) as Map<String, dynamic>,
    );
  }

  Future<List<ClienteComCompras>> clientesComCompras({String? busca}) async {
    final termo = normalizarTextoBusca(busca ?? '');
    final query = termo.isEmpty
        ? ''
        : '?busca=${Uri.encodeQueryComponent(termo)}';
    final response = await ApiService.get(
      '/acompanhamento-vendas/clientes$query',
    );
    if (response.statusCode != 200) {
      throw Exception(
        _erro(response.body, 'Não foi possível consultar os clientes.'),
      );
    }
    final dados = Map<String, dynamic>.from(jsonDecode(response.body) as Map);
    return ((dados['clientes'] as List?) ?? const [])
        .whereType<Map>()
        .map(
          (item) => ClienteComCompras.fromJson(Map<String, dynamic>.from(item)),
        )
        .toList(growable: false);
  }

  Future<List<EventoVendaResumo>> eventos(String periodo, {int? lojaId}) async {
    final query = lojaId == null ? '' : '&loja_id=$lojaId';
    final response = await ApiService.get(
      '/acompanhamento-vendas/eventos?periodo=$periodo$query',
    );
    if (response.statusCode != 200) {
      throw Exception(
        _erro(
          response.body,
          'Não foi possível consultar as vendas dos eventos.',
        ),
      );
    }
    return (jsonDecode(response.body) as List)
        .map(
          (item) => EventoVendaResumo.fromJson(
            Map<String, dynamic>.from(item as Map),
          ),
        )
        .toList();
  }

  Future<EventoVendaDetalhe> detalheEvento(int eventoId) async {
    final response = await ApiService.get(
      '/acompanhamento-vendas/eventos/$eventoId',
    );
    if (response.statusCode != 200) {
      throw Exception(
        _erro(response.body, 'Não foi possível detalhar o evento.'),
      );
    }
    return EventoVendaDetalhe.fromJson(
      Map<String, dynamic>.from(jsonDecode(response.body) as Map),
    );
  }

  Future<List<IngressoVendido>> ingressosVendidosEvento(int eventoId) async {
    final response = await ApiService.get(
      '/acompanhamento-vendas/eventos/$eventoId/ingressos',
    );
    if (response.statusCode != 200) {
      throw Exception(
        _erro(
          response.body,
          'Não foi possível consultar os ingressos vendidos.',
        ),
      );
    }
    return (jsonDecode(response.body) as List)
        .map(
          (item) =>
              IngressoVendido.fromJson(Map<String, dynamic>.from(item as Map)),
        )
        .toList();
  }
}
