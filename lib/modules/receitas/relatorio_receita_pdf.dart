import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'quantidade_receita.dart';

/// Gera fichas distintas para a cozinha e para a gestão de custos.
class RelatorioReceitaPdf {
  static String _moeda(double valor) =>
      'R\$ ${valor.toStringAsFixed(2).replaceAll('.', ',')}';

  static Future<Uint8List> gerar({
    required String nome,
    required String modoPreparo,
    required List<Map<String, dynamic>> ingredientes,
    required List<Map<String, dynamic>> produtos,
    required double? Function(Map<String, dynamic>) custoIngrediente,
    required bool custos,
    Uint8List? foto,
  }) async {
    final regular = pw.Font.ttf(
      await rootBundle.load('assets/fonts/Roboto-Regular.ttf'),
    );
    final negrito = pw.Font.ttf(
      await rootBundle.load('assets/fonts/Roboto-Medium.ttf'),
    );
    final documento = pw.Document(
      title: '${custos ? 'Custos' : 'Produção'} - $nome',
      theme: pw.ThemeData.withFont(base: regular, bold: negrito),
    );
    const verde = PdfColor.fromInt(0xff176d35);
    const fundo = PdfColor.fromInt(0xfff0f7f1);
    const escuro = PdfColor.fromInt(0xff192620);
    pw.Widget tituloSecao(String titulo, String detalhe) => pw.Padding(
      padding: const pw.EdgeInsets.only(top: 18, bottom: 9),
      child: pw.Row(
        children: [
          pw.Container(
            width: 4,
            height: 27,
            decoration: const pw.BoxDecoration(color: verde),
          ),
          pw.SizedBox(width: 9),
          pw.Expanded(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  titulo,
                  style: pw.TextStyle(
                    fontSize: 15,
                    color: escuro,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.Text(
                  detalhe,
                  style: const pw.TextStyle(
                    fontSize: 9,
                    color: PdfColors.grey700,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    final incompleto =
        ingredientes.isEmpty ||
        ingredientes.any((i) => custoIngrediente(i) == null);
    final total = ingredientes.fold<double>(
      0,
      (s, i) => s + (custoIngrediente(i) ?? 0),
    );
    final conteudo = <pw.Widget>[
      pw.Container(
        width: double.infinity,
        padding: const pw.EdgeInsets.all(20),
        decoration: pw.BoxDecoration(
          color: verde,
          borderRadius: pw.BorderRadius.circular(12),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(
              custos ? 'FICHA DE CUSTOS' : 'FICHA DE PRODUÇÃO',
              style: const pw.TextStyle(fontSize: 9, color: PdfColors.white),
            ),
            pw.SizedBox(height: 7),
            pw.Text(
              nome,
              style: pw.TextStyle(
                fontSize: 25,
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.white,
              ),
            ),
            pw.SizedBox(height: 5),
            pw.Text(
              custos
                  ? 'Ingredientes e valores da receita'
                  : 'Ingredientes e modo de preparo',
              style: const pw.TextStyle(fontSize: 10, color: PdfColors.white),
            ),
          ],
        ),
      ),
      if (!custos && foto != null) ...[
        pw.SizedBox(height: 14),
        pw.ClipRRect(
          horizontalRadius: 10,
          verticalRadius: 10,
          child: pw.Container(
            height: 180,
            width: double.infinity,
            color: PdfColors.grey100,
            child: pw.Image(pw.MemoryImage(foto), fit: pw.BoxFit.contain),
          ),
        ),
      ],
      if (custos) ...[
        pw.SizedBox(height: 14),
        pw.Container(
          padding: const pw.EdgeInsets.all(15),
          decoration: pw.BoxDecoration(
            color: fundo,
            borderRadius: pw.BorderRadius.circular(10),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      incompleto ? 'CUSTO PARCIAL' : 'CUSTO TOTAL',
                      style: pw.TextStyle(
                        fontSize: 10,
                        color: verde,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                    if (incompleto)
                      pw.Text(
                        'Itens sem custo calculado não estão incluídos.',
                        style: const pw.TextStyle(
                          fontSize: 9,
                          color: PdfColors.grey700,
                        ),
                      ),
                  ],
                ),
              ),
              pw.Text(
                _moeda(total),
                style: pw.TextStyle(
                  fontSize: 20,
                  color: verde,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      ],
      tituloSecao(
        'Ingredientes',
        custos
            ? 'Quantidades e custo de cada item'
            : 'Separe os itens antes de começar',
      ),
      if (ingredientes.isEmpty)
        pw.Text(
          'Nenhum ingrediente cadastrado.',
          style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700),
        ),
      for (final item in ingredientes)
        pw.Container(
          margin: const pw.EdgeInsets.only(bottom: 6),
          padding: const pw.EdgeInsets.symmetric(horizontal: 11, vertical: 9),
          decoration: pw.BoxDecoration(
            color: PdfColors.grey100,
            borderRadius: pw.BorderRadius.circular(7),
          ),
          child: pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      '${item['nome'] ?? 'Ingrediente'}',
                      style: pw.TextStyle(
                        fontSize: 11,
                        fontWeight: pw.FontWeight.bold,
                        color: escuro,
                      ),
                    ),
                    pw.SizedBox(height: 3),
                    pw.Text(
                      '${formatarQuantidadeComUnidade(item['quantidade'], '${item['unidade'] ?? ''}')}${item['subreceita_id'] != null ? '  •  Subreceita' : ''}',
                      style: const pw.TextStyle(
                        fontSize: 9,
                        color: PdfColors.grey700,
                      ),
                    ),
                    if (custos && item['produto_id'] != null)
                      ...produtos
                          .where((p) => p['produto_id'] == item['produto_id'])
                          .take(1)
                          .map((p) {
                            final preco = double.tryParse(
                              '${p['vrprecopadrao'] ?? ''}'.replaceAll(
                                ',',
                                '.',
                              ),
                            );
                            return pw.Text(
                              preco == null
                                  ? 'Preço de referência indisponível'
                                  : 'Preço: ${_moeda(preco)} / ${p['unidade_medida'] ?? 'unidade'}',
                              style: const pw.TextStyle(
                                fontSize: 8,
                                color: PdfColors.grey700,
                              ),
                            );
                          }),
                  ],
                ),
              ),
              if (custos)
                pw.Padding(
                  padding: const pw.EdgeInsets.only(left: 8),
                  child: pw.Text(
                    custoIngrediente(item) == null
                        ? 'Não calculado'
                        : _moeda(custoIngrediente(item)!),
                    style: pw.TextStyle(
                      fontSize: 10,
                      fontWeight: pw.FontWeight.bold,
                      color: custoIngrediente(item) == null
                          ? PdfColors.grey700
                          : verde,
                    ),
                  ),
                ),
            ],
          ),
        ),
      if (!custos) ...[
        tituloSecao('Modo de preparo', 'Siga as orientações da receita'),
        if (modoPreparo.trim().isEmpty)
          pw.Text(
            'Modo de preparo não informado.',
            style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700),
          )
        else
          for (final trecho in _trechos(modoPreparo.trim()))
            pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 8),
              child: pw.Paragraph(
                text: trecho,
                style: const pw.TextStyle(
                  fontSize: 11,
                  lineSpacing: 3,
                  color: escuro,
                ),
              ),
            ),
      ],
    ];
    documento.addPage(
      pw.MultiPage(
        maxPages: 200,
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(38, 38, 38, 38),
        footer: (context) => pw.Container(
          padding: const pw.EdgeInsets.only(top: 8),
          decoration: const pw.BoxDecoration(
            border: pw.Border(top: pw.BorderSide(color: PdfColors.grey300)),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                'CLUBBAR  •  ${custos ? 'GESTÃO' : 'COZINHA'}',
                style: const pw.TextStyle(
                  fontSize: 8,
                  color: PdfColors.grey700,
                ),
              ),
              pw.Text(
                '${context.pageNumber} / ${context.pagesCount}',
                style: const pw.TextStyle(
                  fontSize: 8,
                  color: PdfColors.grey700,
                ),
              ),
            ],
          ),
        ),
        build: (_) => conteudo,
      ),
    );
    return documento.save();
  }

  static List<String> _trechos(String texto) {
    // Mantém parágrafos curtos o suficiente para quebrar em várias páginas.
    final resultado = <String>[];
    for (final linha in texto.split('\n')) {
      if (linha.trim().isEmpty) {
        resultado.add(' ');
        continue;
      }
      var restante = linha.trim();
      while (restante.length > 700) {
        var corte = restante.lastIndexOf(' ', 700);
        if (corte < 1) corte = 700;
        resultado.add(restante.substring(0, corte));
        restante = restante.substring(corte).trimLeft();
      }
      if (restante.isNotEmpty) resultado.add(restante);
    }
    return resultado;
  }
}
