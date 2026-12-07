import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/utils/horario_brasil.dart';

/// Reúne todas as páginas e impede a exportação de um extrato inconsistente.
Future<Map<String, dynamic>> coletarExtratoCompleto(
  Future<Map<String, dynamic>> Function(int offset) buscar,
) async {
  final primeiro = await buscar(0);
  final total = primeiro['total'];
  if (total is! int || total < 0 || primeiro['pagamentos'] is! List) {
    throw Exception(
      'Não foi possível conferir todas as movimentações do extrato.',
    );
  }
  final itens = <Map<String, dynamic>>[];
  final ids = <String>{};
  final resumo = jsonEncode(primeiro['resumo']);
  final conta = (primeiro['conta_extrato'] as Map?)?['id'];
  var pagina = primeiro;
  while (true) {
    if (pagina['total'] != total ||
        jsonEncode(pagina['resumo']) != resumo ||
        (pagina['conta_extrato'] as Map?)?['id'] != conta ||
        pagina['pagamentos'] is! List) {
      throw Exception(
        'O extrato mudou durante a exportação. Atualize e tente novamente.',
      );
    }
    final pagamentos = pagina['pagamentos'] as List;
    for (final pagamento in pagamentos) {
      if (pagamento is! Map ||
          pagamento['id'] == null ||
          pagamento['id'].toString().isEmpty ||
          !ids.add(pagamento['id'].toString())) {
        throw Exception(
          'Não foi possível conferir todas as movimentações do extrato.',
        );
      }
      itens.add(Map<String, dynamic>.from(pagamento));
    }
    if (pagina['possui_mais'] != true) break;
    if (pagamentos.isEmpty || itens.length >= total || itens.length > 10000) {
      throw Exception(
        'Não foi possível consultar todas as páginas do extrato.',
      );
    }
    pagina = await buscar(itens.length);
  }
  if (itens.length != total) {
    throw Exception(
      'O extrato mudou durante a exportação. Atualize e tente novamente.',
    );
  }
  return {...primeiro, 'pagamentos': itens};
}

class ExtratoMercadoPagoPdf {
  final _moeda = NumberFormat.currency(locale: 'pt_BR', symbol: r'R$');
  final _dataHora = DateFormat('dd/MM/yyyy HH:mm');

  String _valor(dynamic valor) =>
      valor is num ? _moeda.format(valor) : 'Não informado';
  String _status(dynamic valor) => switch (valor?.toString()) {
    'approved' => 'Aprovado',
    'pending' => 'Pendente',
    'in_process' => 'Em processamento',
    'refunded' => 'Reembolsado',
    'charged_back' => 'Contestação',
    'cancelled' => 'Cancelado',
    'rejected' => 'Recusado',
    _ => 'Não informado',
  };

  String _tarifa(String tipo) => switch (tipo.toLowerCase()) {
    'mercadopago_fee' => 'Taxa Mercado Pago',
    'application_fee' || 'marketplace_fee' => 'Comissão do marketplace',
    'financing_fee' => 'Taxa de financiamento',
    'financed_advance_fee' => 'Taxa de antecipação',
    'shipping_fee' => 'Taxa de envio',
    'coupon_fee' => 'Taxa de cupom',
    _ => 'Outra tarifa ($tipo)',
  };

  String _pagamento(dynamic tipo, dynamic metodo) {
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
    return nome ?? (codigo.isEmpty ? 'Não informado' : codigo);
  }

  Future<Uint8List> gerar({
    required Map<String, dynamic> extrato,
    required String titular,
    required String periodo,
    required Map<int, String> lojas,
  }) async {
    final regular = pw.Font.ttf(
      await rootBundle.load('assets/fonts/Roboto-Regular.ttf'),
    );
    final negrito = pw.Font.ttf(
      await rootBundle.load('assets/fonts/Roboto-Medium.ttf'),
    );
    final doc = pw.Document(
      title: 'Extrato Mercado Pago',
      theme: pw.ThemeData.withFont(base: regular, bold: negrito),
    );
    final conta = extrato['conta_extrato'] as Map? ?? {};
    final resumo = extrato['resumo'] as Map? ?? {};
    final pagamentos = (extrato['pagamentos'] as List)
        .cast<Map<String, dynamic>>();
    final gerado = _dataHora.format(HorarioBrasil.agora());
    pw.Widget linha(String rotulo, String valor) => pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 3),
      child: pw.Text('$rotulo: $valor', style: const pw.TextStyle(fontSize: 9)),
    );
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        maxPages: 1000,
        margin: const pw.EdgeInsets.fromLTRB(36, 38, 36, 38),
        header: (_) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(
              'Clubbar Partner',
              style: pw.TextStyle(
                fontSize: 11,
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.green800,
              ),
            ),
            pw.Text(
              'Extrato Mercado Pago',
              style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 4),
            pw.Divider(color: PdfColors.grey300),
          ],
        ),
        footer: (ctx) => pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(
              'Gerado em $gerado (horário de Brasília)',
              style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
            ),
            pw.Text(
              'Página ${ctx.pageNumber} de ${ctx.pagesCount}',
              style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
            ),
          ],
        ),
        build: (_) => [
          linha('Titular financeiro', titular),
          linha(
            'Titular da conta',
            extrato['nome_titular_conta']?.toString() ?? 'Não disponível',
          ),
          linha(
            'Conta Mercado Pago',
            '${conta['nome'] ?? conta['conta'] ?? 'Não disponível'} • Atual',
          ),
          linha('Período', periodo),
          pw.SizedBox(height: 8),
          pw.Container(
            padding: const pw.EdgeInsets.all(10),
            color: PdfColors.green50,
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(
                  'Total bruto: ${_valor(resumo['bruto'])}',
                  style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                ),
                pw.Text(
                  'Total líquido: ${_valor(resumo['liquido'])}',
                  style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 6),
          pw.Text(
            'Vendas aprovadas no período. O líquido é informado pelo Mercado Pago e inclui valores liberados e a liberar. Cancelamentos, recusas e reembolsos integrais não entram nos totais.',
            style: const pw.TextStyle(fontSize: 8),
          ),
          if (resumo['reembolso_parcial'] == true)
            pw.Text(
              'Há reembolso parcial: o bruto não o desconta e o líquido está indisponível para conciliação.',
              style: const pw.TextStyle(
                fontSize: 8,
                color: PdfColors.deepOrange,
              ),
            ),
          if (resumo['liquido'] == null && resumo['reembolso_parcial'] != true)
            pw.Text(
              'O líquido está indisponível porque faltam dados financeiros para uma ou mais vendas.',
              style: const pw.TextStyle(
                fontSize: 8,
                color: PdfColors.deepOrange,
              ),
            ),
          pw.SizedBox(height: 12),
          pw.Text(
            'Movimentações (${pagamentos.length})',
            style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
          ),
          if (pagamentos.isEmpty)
            pw.Padding(
              padding: const pw.EdgeInsets.only(top: 10),
              child: pw.Text('Nenhum pagamento encontrado no período.'),
            ),
          ...pagamentos.map((item) {
            final data = HorarioBrasil.deTextoBrasil(item['data']);
            final itens =
                (item['itens'] is List ? item['itens'] as List : const [])
                    .whereType<Map>()
                    .map((i) => '${i['quantidade']} x ${i['nome']}')
                    .join(', ');
            final taxas =
                (item['taxas'] is List ? item['taxas'] as List : const [])
                    .whereType<Map>()
                    .toList();
            final estorno = item['estornado'];
            final liquidoConfiavel =
                item['status'] == 'approved' &&
                estorno is num &&
                estorno == 0 &&
                item['liquido_recebido'] is num;
            final descricao =
                (item['nome_cliente']?.toString().trim().isNotEmpty == true
                        ? item['nome_cliente']
                        : item['descricao'])
                    ?.toString() ??
                'Pagamento';
            final liberacao = HorarioBrasil.deTextoBrasil(
              item['data_liberacao'],
            );
            return pw.Container(
              width: double.infinity,
              margin: const pw.EdgeInsets.only(top: 8),
              padding: const pw.EdgeInsets.all(10),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: PdfColors.grey300),
                borderRadius: pw.BorderRadius.circular(6),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    descricao,
                    style: pw.TextStyle(
                      fontSize: 10,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  linha(
                    'Estabelecimento',
                    lojas[item['loja_id']] ?? 'Não informado',
                  ),
                  linha(
                    'Data',
                    data == null ? 'Não informada' : _dataHora.format(data),
                  ),
                  linha(
                    'Tipo',
                    item['tipo_venda'] == 'PRODUTO'
                        ? 'Produto'
                        : item['tipo_venda'] == 'INGRESSO'
                        ? 'Ingresso'
                        : 'Não informado',
                  ),
                  linha('Status', _status(item['status'])),
                  linha(
                    'Itens',
                    itens.isEmpty ? 'Detalhes não disponíveis' : itens,
                  ),
                  linha(
                    'Valor da venda',
                    _valor(item['total_pago'] ?? item['valor']),
                  ),
                  linha(
                    'Líquido informado',
                    liquidoConfiavel
                        ? _valor(item['liquido_recebido'])
                        : 'Não disponível para conciliação',
                  ),
                  if (estorno is num && estorno > 0)
                    linha('Reembolsado', _valor(estorno)),
                  linha(
                    'Pagamento',
                    _pagamento(item['tipo_pagamento'], item['metodo']),
                  ),
                  linha('Total pago pelo cliente', _valor(item['total_pago'])),
                  linha(
                    'Valor líquido informado pelo Mercado Pago',
                    _valor(item['liquido_recebido']),
                  ),
                  if (item['parcelas'] is int)
                    linha('Parcelas', '${item['parcelas']}'),
                  if (item['valor_ingressos'] is num)
                    linha(
                      'Valor dos ingressos',
                      _valor(item['valor_ingressos']),
                    ),
                  if (item['diferenca_repasse'] is num)
                    linha(
                      'Diferença para conciliação',
                      _valor(item['diferenca_repasse']),
                    ),
                  if (taxas.isEmpty)
                    linha('Tarifas', 'Não informadas')
                  else
                    ...taxas.map((t) {
                      final responsavel = switch (t['responsavel']) {
                        'collector' => ' (vendedor)',
                        'payer' => ' (comprador)',
                        _ => '',
                      };
                      return linha(
                        '${_tarifa('${t['tipo'] ?? 'outra'}')}$responsavel',
                        _valor(t['valor']),
                      );
                    }),
                  if (item['situacao_liberacao'] != null)
                    linha(
                      'Situação da liberação',
                      switch (item['situacao_liberacao']) {
                        'released' => 'Liberado',
                        'pending' => 'Pendente',
                        'in_process' => 'Em processamento',
                        _ => 'Não informada',
                      },
                    ),
                  if (liberacao != null)
                    linha('Data de liberação', _dataHora.format(liberacao)),
                  if (item['id'] != null)
                    linha('ID do pagamento', '${item['id']}'),
                ],
              ),
            );
          }),
          pw.SizedBox(height: 10),
          pw.Text(
            'Extrato das vendas Clubbar dos estabelecimentos atualmente associados ao titular, na conta atual. Movimentações de contas anteriores não estão incluídas. Valores sujeitos a alterações por reembolso ou contestação.',
            style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
          ),
        ],
      ),
    );
    return doc.save();
  }
}
