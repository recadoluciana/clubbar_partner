import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:printing/printing.dart';

import '../../core/repositories/loja_repository.dart';
import '../../core/services/api_service.dart';
import '../../core/services/storage_service.dart';
import '../../core/utils/horario_brasil.dart';
import '../../core/widgets/clubbar_page_header.dart';
import '../../core/widgets/clubbar_app_bar.dart';
import '../../core/widgets/app_snackbar.dart';
import '../../models/loja.dart';
import '../cardapio/baixar_pdf.dart';
import 'extrato_mercado_pago_pdf.dart';

class ExtratoMercadoPagoPage extends StatefulWidget {
  const ExtratoMercadoPagoPage({super.key});

  @override
  State<ExtratoMercadoPagoPage> createState() => _ExtratoMercadoPagoPageState();
}

class _ExtratoMercadoPagoPageState extends State<ExtratoMercadoPagoPage> {
  final _moeda = NumberFormat.currency(locale: 'pt_BR', symbol: r'R$');
  final _data = DateFormat('dd/MM/yyyy HH:mm');
  List<Loja> _lojas = [];
  List<dynamic> _pagamentos = [];
  List<dynamic> _contas = [];
  List<Map<String, dynamic>> _titulares = [];
  int? _titularId;
  int? _contaId;
  Map<String, dynamic>? _contaAtual;
  int? _lojaId;
  int? _organizacaoId;
  int _offset = 0;
  bool _mais = false;
  bool _carregando = true;
  bool _exportando = false;
  bool _selecionandoLoja = false;
  String? _erro;
  String? _nomeTitularConta;
  Map<String, dynamic>? _resumo;
  late DateTime _inicio;
  late DateTime _fim;

  String _status(dynamic valor) => switch (valor?.toString()) {
    'approved' => 'Aprovado',
    'pending' => 'Pendente',
    'in_process' => 'Em processamento',
    'refunded' => 'Reembolsado',
    'charged_back' => 'Contestação',
    'cancelled' => 'Cancelado',
    'rejected' => 'Recusado',
    _ => 'Status: ${valor ?? 'indisponível'}',
  };

  Widget _resumoVendas() {
    final resumo = _resumo;
    Widget total(String titulo, dynamic valor, Color cor) => Expanded(
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: cor.withValues(alpha: 0.08),
          border: Border.all(color: cor.withValues(alpha: 0.3)),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(titulo, style: const TextStyle(fontSize: 12)),
            const SizedBox(height: 4),
            Text(
              valor is num ? _moeda.format(valor) : 'Indisponível',
              style: TextStyle(
                color: cor,
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
            ),
          ],
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            total('Total bruto', resumo?['bruto'], Colors.blue.shade700),
            const SizedBox(width: 8),
            total('Total líquido', resumo?['liquido'], Colors.green.shade700),
          ],
        ),
        const SizedBox(height: 8),
        const Text(
          'Vendas aprovadas no período. O bruto é o valor pago pelos clientes; o líquido é informado pelo Mercado Pago e inclui valores já liberados e a liberar. Cancelamentos, recusas e reembolsos integrais não entram nos totais.',
          style: TextStyle(fontSize: 12),
        ),
        if (resumo?['reembolso_parcial'] == true)
          const Text(
            'Há reembolso parcial: o bruto não o desconta e o líquido está indisponível para conciliação.',
            style: TextStyle(fontSize: 12, color: Colors.deepOrange),
          )
        else if (resumo?['liquido'] == null)
          const Text(
            'O líquido está indisponível porque faltam dados financeiros para uma ou mais vendas.',
            style: TextStyle(fontSize: 12, color: Colors.deepOrange),
          ),
        const SizedBox(height: 12),
      ],
    );
  }

  Widget _badgeStatus(dynamic status) {
    final cor = switch (status?.toString()) {
      'approved' => Colors.green.shade700,
      'cancelled' => Colors.red.shade700,
      'refunded' => Colors.blue.shade700,
      _ => Colors.grey.shade700,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: cor.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        _status(status),
        style: TextStyle(color: cor, fontSize: 12, fontWeight: FontWeight.w600),
      ),
    );
  }

  String _nomeTarifa(String tipo) => switch (tipo.toLowerCase()) {
    'mercadopago_fee' => 'Taxa Mercado Pago',
    'application_fee' || 'marketplace_fee' => 'Comissão do marketplace',
    'financing_fee' => 'Taxa de financiamento',
    'financed_advance_fee' => 'Taxa de antecipação',
    'shipping_fee' => 'Taxa de envio',
    'coupon_fee' => 'Taxa de cupom',
    _ => 'Outra tarifa ($tipo)',
  };

  String _nomePagamento(dynamic tipo, dynamic metodo) {
    final nome = switch (tipo?.toString()) {
      'credit_card' => 'Cartão de crédito',
      'debit_card' => 'Cartão de débito',
      'bank_transfer' => 'Transferência',
      'account_money' => 'Saldo Mercado Pago',
      'ticket' => 'Boleto',
      _ => null,
    };
    final codigo = metodo?.toString().trim() ?? '';
    if (codigo.toLowerCase() == 'pix') return 'Pix';
    if (nome != null && codigo.isNotEmpty) return '$nome ($codigo)';
    return nome ?? (codigo.isNotEmpty ? codigo : 'Não informado');
  }

  Widget _detalhesFinanceiros(Map item) {
    final liquido = item['liquido_recebido'];
    final totalPago = item['total_pago'];
    final valorIngressos = item['valor_ingressos'];
    final diferencaRepasse = item['diferenca_repasse'];
    final taxas = item['taxas'] is List ? item['taxas'] as List : const [];
    final liberacao = HorarioBrasil.deTextoBrasil(item['data_liberacao']);
    final situacaoLiberacao = switch (item['situacao_liberacao']?.toString()) {
      'released' => 'Liberado',
      'pending' => 'Pendente',
      'in_process' => 'Em processamento',
      _ => null,
    };
    Widget linha(String titulo, String valor) => Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: Text(titulo)),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              valor,
              textAlign: TextAlign.end,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
    return ExpansionTile(
      title: const Text(
        'Detalhes financeiros',
        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      ),
      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      children: [
        linha(
          'Pagamento',
          _nomePagamento(item['tipo_pagamento'], item['metodo']),
        ),
        if (item['parcelas'] is int) linha('Parcelas', '${item['parcelas']}'),
        linha(
          'Total pago pelo cliente',
          totalPago is num ? _moeda.format(totalPago) : 'Não informado',
        ),
        linha(
          'Valor líquido informado',
          liquido is num ? _moeda.format(liquido) : 'Não informado',
        ),
        if (valorIngressos is num && diferencaRepasse is num) ...[
          linha('Valor dos ingressos', _moeda.format(valorIngressos)),
          linha('Diferença para conciliação', _moeda.format(diferencaRepasse)),
          if (diferencaRepasse.abs() >= 0.005)
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: Text(
                'O líquido informado difere do valor dos ingressos. Confira a operação e concilie a diferença.',
                style: TextStyle(color: Colors.deepOrange, fontSize: 12),
              ),
            ),
        ] else if (item['tipo_venda'] == 'INGRESSO')
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: Text(
              'A comparação fica disponível para pagamentos aprovados e liberados, sem reembolso, quando houver dados suficientes.',
              style: TextStyle(fontSize: 12),
            ),
          ),
        if (taxas.isEmpty)
          linha('Tarifas', 'Não informadas')
        else
          ...taxas.whereType<Map>().map((taxa) {
            final valor = taxa['valor'];
            final responsavel = switch (taxa['responsavel']?.toString()) {
              'collector' => 'vendedor',
              'payer' => 'comprador',
              _ => null,
            };
            final nome = _nomeTarifa(taxa['tipo']?.toString() ?? 'outra');
            return linha(
              responsavel == null ? nome : '$nome ($responsavel)',
              valor is num ? _moeda.format(valor) : 'Não informado',
            );
          }),
        if (situacaoLiberacao != null)
          linha('Situação da liberação', situacaoLiberacao),
        if (liberacao != null)
          linha('Data de liberação informada', _data.format(liberacao)),
        if (item['id']?.toString().isNotEmpty == true)
          linha('ID do pagamento', item['id'].toString()),
        const Padding(
          padding: EdgeInsets.only(top: 4),
          child: Text(
            'Valores informados pelo Mercado Pago; o valor líquido pode mudar em caso de reembolso ou contestação.',
            style: TextStyle(fontSize: 12),
          ),
        ),
      ],
    );
  }

  Widget _valoresVenda(Map item) {
    final pago = item['total_pago'] is num ? item['total_pago'] : item['valor'];
    final liquido = item['liquido_recebido'];
    final reembolso = item['estornado'];
    final liquidoConfiavel =
        item['status'] == 'approved' &&
        reembolso is num &&
        reembolso == 0 &&
        liquido is num;

    Widget valor(String titulo, String texto) => Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(
          titulo,
          style: const TextStyle(fontSize: 10, color: Colors.black54),
        ),
        Text(
          texto,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
      ],
    );

    return Container(
      width: 112,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.grey.shade100,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          valor(
            'Valor da venda',
            pago is num ? _moeda.format(pago) : 'Indisponível',
          ),
          const SizedBox(height: 4),
          valor(
            'Líquido informado',
            liquidoConfiavel ? _moeda.format(liquido) : 'Ver detalhes',
          ),
        ],
      ),
    );
  }

  String _descricaoLancamento(Map<String, dynamic> item) {
    final descricao = item['descricao']?.toString() ?? 'Pagamento';
    return descricao.replaceFirst(
      RegExp(r'\s-\s\d{2}/\d{2}/\d{4}\s\d{2}:\d{2}$'),
      '',
    );
  }

  @override
  void initState() {
    super.initState();
    final agora = DateTime.now();
    _inicio = DateTime(agora.year, agora.month, 1);
    _fim = agora;
    _iniciar();
  }

  Future<void> _iniciar() async {
    try {
      _organizacaoId = await StorageService.getOrganizacaoId();
      if (_organizacaoId == null) throw Exception('Empresa não identificada.');
      _lojas = await LojaRepository().listar(_organizacaoId!);
      final resposta = await ApiService.get(
        '/titular-financeiro/organizacao/$_organizacaoId/todos',
      );
      if (resposta.statusCode != 200) {
        throw Exception('Não foi possível carregar os titulares financeiros.');
      }
      _titulares = (jsonDecode(resposta.body) as List)
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .where(
            (item) => _lojas.any(
              (loja) =>
                  loja.titularFinanceiroId == item['titularfinanceiro_id'],
            ),
          )
          .toList();
      if (_titulares.isEmpty) {
        throw Exception(
          'Nenhum titular financeiro com estabelecimento associado.',
        );
      }
      if (_titulares.length == 1) {
        await _selecionarTitular(
          _titulares.first['titularfinanceiro_id'] as int,
        );
      } else if (mounted) {
        setState(() {
          _selecionandoLoja = true;
          _carregando = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _erro = e.toString().replaceFirst('Exception: ', '');
          _carregando = false;
        });
      }
    }
  }

  Future<void> _carregarContas() async {
    final uri = Uri(
      path:
          '/titular-financeiro/organizacao/$_organizacaoId/contas-extrato-mercado-pago',
      queryParameters: {'loja_id': '$_lojaId'},
    );
    final resposta = await ApiService.get(uri.toString());
    if (resposta.statusCode != 200) {
      throw Exception('Não foi possível carregar as contas Mercado Pago.');
    }
    final contas = jsonDecode(resposta.body) as List;
    _contas = contas;
    _contaId = null;
  }

  Widget _informacoesConta() {
    final conta = _contaAtual;
    final nomeConta = conta?['nome'] ?? conta?['conta'] ?? 'Não disponível';
    final outrasContas = _contas.any((item) => item['id'] != _contaId);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InputDecorator(
          decoration: const InputDecoration(
            labelText: 'Conta Mercado Pago',
            border: OutlineInputBorder(),
          ),
          child: Text('$nomeConta • Atual'),
        ),
        const SizedBox(height: 12),
        Text(
          'Titular da conta: ${_nomeTitularConta?.trim().isNotEmpty == true ? _nomeTitularConta : 'Não disponível'}',
        ),
        const SizedBox(height: 8),
        const Text(
          'Vendas do Clubbar dos estabelecimentos atualmente associados a este titular, na conta indicada.',
          style: TextStyle(fontSize: 12),
        ),
        if (outrasContas) ...[
          const SizedBox(height: 8),
          const Text(
            'Este extrato apresenta apenas as vendas da conta atual; movimentações de contas anteriores não estão incluídas.',
            style: TextStyle(fontSize: 12),
          ),
        ],
        const SizedBox(height: 12),
      ],
    );
  }

  Future<void> _carregar() async {
    setState(() {
      _carregando = true;
      _erro = null;
      _nomeTitularConta = null;
    });
    try {
      final data = DateFormat('yyyy-MM-dd');
      final uri = Uri(
        path:
            '/titular-financeiro/organizacao/$_organizacaoId/extrato-mercado-pago',
        queryParameters: {
          'loja_id': '$_lojaId',
          'titularfinanceiro_id': '$_titularId',
          'data_inicio': data.format(_inicio),
          'data_fim': data.format(_fim),
          'offset': '$_offset',
        },
      );
      final resposta = await ApiService.get(uri.toString());
      final dados = jsonDecode(resposta.body) as Map<String, dynamic>;
      if (resposta.statusCode != 200) {
        throw Exception(
          dados['detail'] ?? 'Não foi possível consultar o Mercado Pago.',
        );
      }
      if (mounted) {
        setState(() {
          _pagamentos = dados['pagamentos'] as List? ?? [];
          _mais = dados['possui_mais'] == true;
          _nomeTitularConta = dados['nome_titular_conta']?.toString();
          _contaAtual = dados['conta_extrato'] is Map
              ? Map<String, dynamic>.from(dados['conta_extrato'] as Map)
              : null;
          _contaId = (_contaAtual?['id'] as num?)?.toInt();
          _resumo = dados['resumo'] is Map
              ? Map<String, dynamic>.from(dados['resumo'] as Map)
              : null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _pagamentos = [];
          _resumo = null;
          _contaAtual = null;
          _contaId = null;
          _mais = false;
          _erro = e.toString().replaceFirst('Exception: ', '');
        });
      }
    } finally {
      if (mounted) setState(() => _carregando = false);
    }
  }

  Future<void> _selecionarTitular(int titularId) async {
    final loja = _lojas.firstWhere(
      (item) => item.titularFinanceiroId == titularId,
    );
    setState(() {
      _titularId = titularId;
      _lojaId = loja.lojaId;
      _offset = 0;
      _selecionandoLoja = false;
      _carregando = true;
      _erro = null;
      _contas = [];
      _contaId = null;
      _contaAtual = null;
      _pagamentos = [];
      _resumo = null;
    });
    try {
      await _carregarContas();
      if (!mounted) return;
      await _carregar();
    } catch (e) {
      if (mounted) {
        setState(() {
          _erro = e.toString().replaceFirst('Exception: ', '');
          _carregando = false;
        });
      }
    }
  }

  Future<void> _periodo() async {
    final intervalo = await showDateRangePicker(
      context: context,
      firstDate: DateTime(
        DateTime.now().year - 1,
        DateTime.now().month,
        DateTime.now().day,
      ),
      lastDate: DateTime.now(),
      initialDateRange: DateTimeRange(start: _inicio, end: _fim),
      locale: const Locale('pt', 'BR'),
      helpText: 'Selecione o período do extrato',
      cancelText: 'Cancelar',
      confirmText: 'Aplicar',
    );
    if (intervalo == null || !mounted) return;
    setState(() {
      _inicio = intervalo.start;
      _fim = intervalo.end;
      _offset = 0;
    });
    if (!_selecionandoLoja && _lojaId != null) await _carregar();
  }

  Future<void> _exportarPdf() async {
    if (_exportando || _organizacaoId == null || _lojaId == null ||
        _titularId == null || _contaId == null) {
      return;
    }
    final organizacao = _organizacaoId!;
    final loja = _lojaId!;
    final titularId = _titularId!;
    final conta = _contaId!;
    final inicio = _inicio;
    final fim = _fim;
    final titular = _titulares.where((t) => t['titularfinanceiro_id'] == titularId)
        .firstOrNull?['nmrazaosocial']?.toString() ?? 'Titular financeiro';
    final lojas = {for (final item in _lojas) item.lojaId: item.nmloja};
    setState(() => _exportando = true);
    try {
      final dataApi = DateFormat('yyyy-MM-dd');
      final extrato = await coletarExtratoCompleto((offset) async {
        final uri = Uri(path: '/titular-financeiro/organizacao/$organizacao/extrato-mercado-pago', queryParameters: {
          'loja_id': '$loja', 'titularfinanceiro_id': '$titularId', 'conta_id': '$conta',
          'data_inicio': dataApi.format(inicio), 'data_fim': dataApi.format(fim), 'offset': '$offset',
        });
        final resposta = await ApiService.get(uri.toString());
        final dados = jsonDecode(resposta.body);
        if (resposta.statusCode != 200 || dados is! Map<String, dynamic>) {
          throw Exception(dados is Map ? (dados['detail'] ?? 'Não foi possível consultar o extrato.') : 'Não foi possível consultar o extrato.');
        }
        if ((dados['conta_extrato'] as Map?)?['id'] != conta) {
          throw Exception('A conta selecionada mudou. Atualize o extrato e tente novamente.');
        }
        return dados;
      });
      final periodo = '${DateFormat('dd/MM/yyyy').format(inicio)} a ${DateFormat('dd/MM/yyyy').format(fim)}';
      final pdf = await ExtratoMercadoPagoPdf().gerar(extrato: extrato, titular: titular, periodo: periodo, lojas: lojas);
      final nome = 'extrato-mercado-pago-${dataApi.format(inicio)}-${dataApi.format(fim)}.pdf';
      if (kIsWeb) {
        baixarPdf(pdf, nome);
        if (mounted) AppSnackBar.info(context, 'Download solicitado. Confira os downloads do navegador.');
      } else {
        await Printing.sharePdf(bytes: pdf, filename: nome);
      }
    } catch (erro) {
      if (mounted) AppSnackBar.erro(context, erro.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _exportando = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: ClubbarAppBar(
      mostrarVoltar: true,
      actions: [
        IconButton(
          tooltip: 'Atualizar extrato',
          onPressed: _carregando
              ? null
              : (_selecionandoLoja
                    ? _iniciar
                    : (_lojaId == null ? null : _carregar)),
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
      onVoltar: () {
        if (!_selecionandoLoja && _titulares.length > 1) {
          setState(() => _selecionandoLoja = true);
        } else {
          Navigator.maybePop(context);
        }
      },
    ),
    body: SafeArea(
      child: Column(
        children: [
          ClubbarPageHeader(
            mostrarVoltar: false,
            titulo: 'Extrato Mercado Pago',
            subtitulo: _selecionandoLoja
                ? 'Selecione o titular financeiro'
                : _titulares
                          .where(
                            (item) =>
                                item['titularfinanceiro_id'] == _titularId,
                          )
                          .firstOrNull?['nmrazaosocial']
                          ?.toString() ??
                      'Pagamentos por titular financeiro',
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [OutlinedButton.icon(
                onPressed: _carregando ? null : _periodo,
                icon: const Icon(Icons.calendar_month_outlined, size: 18),
                label: Text(
                  'Período: ${DateFormat('dd/MM/yyyy').format(_inicio)} a ${DateFormat('dd/MM/yyyy').format(_fim)}',
                ),
              ),
              OutlinedButton.icon(
                onPressed: _carregando || _exportando || _selecionandoLoja || _erro != null || _contaId == null ? null : _exportarPdf,
                icon: _exportando
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.picture_as_pdf_outlined, size: 18),
                label: Text(_exportando ? 'Gerando PDF...' : 'Exportar PDF'),
              )],
            ),
          ),
          Expanded(
            child: _carregando
                ? const Center(child: CircularProgressIndicator())
                : _titulares.isEmpty
                ? Center(
                    child: Text(
                      _erro ?? 'Nenhum titular financeiro disponível.',
                    ),
                  )
                : _selecionandoLoja
                ? ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      const Text(
                        'Selecione o titular financeiro',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Consulte as vendas dos estabelecimentos associados à conta do titular.',
                      ),
                      const SizedBox(height: 16),
                      ..._titulares.map((titular) {
                        final id = titular['titularfinanceiro_id'] as int;
                        final lojas = _lojas
                            .where((loja) => loja.titularFinanceiroId == id)
                            .map((loja) => loja.nmloja)
                            .join(', ');
                        return Card(
                          child: ListTile(
                            leading: const CircleAvatar(
                              child: Icon(Icons.person_outline),
                            ),
                            title: Text(
                              titular['nmrazaosocial']?.toString() ??
                                  'Titular financeiro',
                            ),
                            subtitle: Text(lojas),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => _selecionarTitular(id),
                          ),
                        );
                      }),
                    ],
                  )
                : ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      if (_contaAtual != null) _informacoesConta(),
                      if (_erro == null && _resumo != null) _resumoVendas(),
                      if (_erro != null)
                        Text(_erro!, style: const TextStyle(color: Colors.red))
                      else if (_pagamentos.isEmpty)
                        const Text('Nenhum pagamento encontrado no período.')
                      else
                        ..._pagamentos.map((item) {
                          final nomeCadastrado =
                              item['nome_cliente_cadastrado']?.toString().trim() ??
                              '';
                          final nomePagador =
                              item['nome_cliente']?.toString().trim() ?? '';
                          final nomeCliente = nomeCadastrado.isNotEmpty
                              ? nomeCadastrado
                              : nomePagador;
                          final data = HorarioBrasil.deTextoBrasil(
                            item['data'],
                          );
                          final estornado =
                              (item['estornado'] as num?)?.toDouble() ?? 0;
                          final tipo = switch (item['tipo_venda']) {
                            'INGRESSO' => 'Ingresso',
                            'PRODUTO' => 'Produto',
                            _ => 'Tipo não identificado',
                          };
                          final itens = (item['itens'] as List? ?? [])
                              .whereType<Map>()
                              .map((i) => '${i['quantidade']} × ${i['nome']}')
                              .join(', ');
                          return Card(
                            child: Column(
                              children: [
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 12,
                                  ),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(_descricaoLancamento(item)),
                                            if (_lojas
                                                    .where(
                                                      (loja) =>
                                                          loja.lojaId ==
                                                          item['loja_id'],
                                                    )
                                                    .firstOrNull
                                                case final loja?)
                                              Text(
                                                'Estabelecimento: ${loja.nmloja}',
                                                style: const TextStyle(
                                                  fontSize: 12,
                                                ),
                                              ),
                                            Text(
                                              nomeCliente.isEmpty
                                                  ? 'Cliente não identificado'
                                                  : 'Cliente: $nomeCliente',
                                              style: const TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                            Wrap(
                                              crossAxisAlignment:
                                                  WrapCrossAlignment.center,
                                              spacing: 6,
                                              runSpacing: 4,
                                              children: [
                                                Text(
                                                  '$tipo • ${data == null ? 'Data indisponível' : _data.format(data)}',
                                                ),
                                                _badgeStatus(item['status']),
                                              ],
                                            ),
                                            Text(
                                              itens.isEmpty
                                                  ? 'Detalhes não disponíveis'
                                                  : itens,
                                            ),
                                            if (estornado > 0)
                                              Text(
                                                'Reembolsado: ${_moeda.format(estornado)}',
                                              ),
                                            if (item['diferenca_repasse']
                                                    is num &&
                                                (item['diferenca_repasse']
                                                            as num)
                                                        .abs() >=
                                                    0.005)
                                              const Text(
                                                'Diferença para conciliar',
                                                style: TextStyle(
                                                  color: Colors.deepOrange,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      _valoresVenda(item as Map),
                                    ],
                                  ),
                                ),
                                _detalhesFinanceiros(item),
                              ],
                            ),
                          );
                        }),
                      Row(
                        children: [
                          TextButton(
                            onPressed: _offset == 0
                                ? null
                                : () {
                                    _offset = (_offset - 50).clamp(0, 10000);
                                    _carregar();
                                  },
                            child: const Text('Anterior'),
                          ),
                          TextButton(
                            onPressed: !_mais || _offset >= 10000
                                ? null
                                : () {
                                    _offset += 50;
                                    _carregar();
                                  },
                            child: const Text('Próxima'),
                          ),
                        ],
                      ),
                    ],
                  ),
          ),
        ],
      ),
    ),
  );
}
