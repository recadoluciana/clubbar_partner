import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as imagens;
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../core/config/api_config.dart';
import '../../core/repositories/cardapio_repository.dart';
import '../../core/repositories/loja_repository.dart';
import '../../core/services/api_service.dart';
import '../../core/theme/clubbar_colors.dart';
import '../../core/utils/horario_brasil.dart';
import '../../core/widgets/app_snackbar.dart';
import '../../core/widgets/clubbar_app_bar.dart';
import '../../core/widgets/clubbar_page_header.dart';
import '../../models/loja.dart';
import 'baixar_pdf.dart';

class RelatorioCardapioPage extends StatefulWidget {
  final int organizacaoId;
  const RelatorioCardapioPage({super.key, required this.organizacaoId});

  @override
  State<RelatorioCardapioPage> createState() => _RelatorioCardapioPageState();
}

class _RelatorioCardapioPageState extends State<RelatorioCardapioPage> {
  final _lojaRepo = LojaRepository();
  final _cardapioRepo = CardapioRepository();
  List<Loja> _lojas = [];
  List<Map<String, dynamic>> _cardapios = [];
  int? _lojaId;
  int? _cardapioId;
  int? _versaoId;
  bool _carregando = true;
  bool _gerando = false;
  Uint8List? _pdfPronto;
  String? _nomePdf;

  @override
  void initState() {
    super.initState();
    _carregarLojas();
  }

  Future<void> _carregarLojas() async {
    try {
      final lojas = await _lojaRepo.listar(widget.organizacaoId);
      if (!mounted) return;
      setState(() {
        _lojas = lojas;
        _carregando = false;
      });
      if (lojas.length == 1) await _selecionarLoja(lojas.first.lojaId);
    } catch (erro) {
      if (!mounted) return;
      setState(() => _carregando = false);
      AppSnackBar.erro(
        context,
        erro.toString().replaceFirst('Exception: ', ''),
      );
    }
  }

  Future<void> _selecionarLoja(int? lojaId) async {
    setState(() {
      _lojaId = lojaId;
      _cardapioId = null;
      _versaoId = null;
      _pdfPronto = null;
      _nomePdf = null;
      _cardapios = [];
      _carregando = true;
    });
    if (lojaId == null) {
      setState(() => _carregando = false);
      return;
    }
    try {
      final cardapios = await _cardapioRepo.listar(lojaId);
      if (!mounted || _lojaId != lojaId) return;
      setState(() {
        _cardapios = cardapios;
        if (_cardapios.length == 1) {
          _cardapioId = int.tryParse('${_cardapios.first['cardapio_id']}');
          _selecionarVersaoInicial(_cardapios.first);
        }
      });
    } catch (erro) {
      if (mounted && _lojaId == lojaId) {
        AppSnackBar.erro(
          context,
          erro.toString().replaceFirst('Exception: ', ''),
        );
      }
    } finally {
      if (mounted && _lojaId == lojaId) setState(() => _carregando = false);
    }
  }

  List<Map<String, dynamic>> _versoes(Map<String, dynamic> cardapio) =>
      (cardapio['versoes'] as List? ?? const [])
          .map((v) => Map<String, dynamic>.from(v as Map))
          .toList();

  void _selecionarVersaoInicial(Map<String, dynamic> cardapio) {
    final versoes = _versoes(cardapio);
    final versao =
        _versaoPublicada(cardapio) ?? (versoes.isEmpty ? null : versoes.first);
    _versaoId = int.tryParse('${versao?['cardapioversao_id']}');
  }

  String _nomeVersao(Map<String, dynamic> versao) {
    final status = switch ('${versao['statusversao']}') {
      'RASCUNHO' => 'Rascunho',
      'PUBLICADA' => 'Publicada',
      'PROGRAMADA' => 'Programada',
      'SUBSTITUIDA' => 'Substituída',
      'CANCELADA' => 'Cancelada',
      _ => '${versao['statusversao']}',
    };
    return 'Versão ${versao['nrversao']} — $status';
  }

  Map<String, dynamic>? _versaoPublicada(Map<String, dynamic> cardapio) {
    final agora = HorarioBrasil.agora();
    for (final valor in (cardapio['versoes'] as List? ?? const [])) {
      final v = Map<String, dynamic>.from(valor as Map);
      if (!const ['PUBLICADA', 'PROGRAMADA'].contains('${v['statusversao']}')) {
        continue;
      }
      final inicio = HorarioBrasil.deTextoBrasil(v['dtiniciovigencia']);
      final fim = HorarioBrasil.deTextoBrasil(v['dtfimvigencia']);
      if ((inicio == null || !inicio.isAfter(agora)) &&
          (fim == null || !fim.isBefore(agora))) {
        return v;
      }
    }
    return null;
  }

  Future<void> _gerarPdf() async {
    if (_lojaId == null || _cardapioId == null || _versaoId == null || _gerando)
      return;
    setState(() {
      _gerando = true;
      _pdfPronto = null;
      _nomePdf = null;
    });
    try {
      final loja = _lojas.firstWhere((l) => l.lojaId == _lojaId);
      final cardapiosAtualizados = await _cardapioRepo.listar(loja.lojaId);
      final cardapio = cardapiosAtualizados.firstWhere(
        (c) => int.tryParse('${c['cardapio_id']}') == _cardapioId,
        orElse: () =>
            throw Exception('O cardápio não está mais disponível nesta loja.'),
      );
      final versao = _versoes(cardapio).firstWhere(
        (v) => int.tryParse('${v['cardapioversao_id']}') == _versaoId,
        orElse: () =>
            throw Exception('A versão selecionada não está mais disponível.'),
      );
      final conteudo = await _cardapioRepo.consultarVersao(
        int.parse('${versao['cardapioversao_id']}'),
        lojaId: loja.lojaId,
      );
      if ('${conteudo['statusversao']}' != '${versao['statusversao']}') {
        throw Exception(
          'O cardápio foi atualizado. Atualize a tela e tente novamente.',
        );
      }
      final resposta = await ApiService.get(
        '/beneficios-produtos/lojas/${loja.lojaId}/ofertas',
      );
      if (resposta.statusCode != 200) {
        throw Exception(
          'Não foi possível consultar as promoções. Tente novamente.',
        );
      }
      final ofertas = (jsonDecode(resposta.body) as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      final categorias = (conteudo['categorias'] as List? ?? const [])
          .map((c) => Map<String, dynamic>.from(c as Map))
          .toList();
      final fotos = <String>{};
      for (final categoria in categorias) {
        for (final produto in (categoria['itens'] as List? ?? const [])) {
          final url = '${produto['urlfotoproduto'] ?? ''}'.trim();
          if (url.isNotEmpty &&
              '${produto['sititem']}' == 'ATIVO' &&
              '${produto['sitproduto']}' == 'ATIVO') {
            fotos.add(url);
          }
        }
      }
      final imagensBaixadas = <String, Uint8List>{};
      final lista = fotos.toList();
      for (var inicio = 0; inicio < lista.length; inicio += 6) {
        final lote = lista.skip(inicio).take(6);
        await Future.wait(
          lote.map((url) async {
            try {
              final resposta = await http
                  .get(Uri.parse(ApiConfig.buildUrl(url)))
                  .timeout(const Duration(seconds: 15));
              if (resposta.statusCode != 200) return;
              final imagem = imagens.decodeImage(resposta.bodyBytes);
              if (imagem == null) return;
              final reduzida = imagem.width > 400
                  ? imagens.copyResize(imagem, width: 400)
                  : imagem;
              imagensBaixadas[url] = Uint8List.fromList(
                imagens.encodeJpg(reduzida, quality: 80),
              );
            } catch (_) {
              /* O PDF sinaliza o produto cuja foto não pôde ser carregada. */
            }
          }),
        );
      }
      final pdf = await RelatorioCardapioPdf().gerar(
        loja.nmloja,
        '${cardapio['nmcardapio']} | ${_nomeVersao(versao)}',
        categorias,
        ofertas,
        imagensBaixadas,
      );
      if (!mounted) return;
      setState(() {
        _pdfPronto = pdf;
        _nomePdf = 'Cardapio - ${loja.nmloja}.pdf';
      });
    } catch (erro) {
      if (mounted) {
        AppSnackBar.erro(
          context,
          erro.toString().replaceFirst('Exception: ', ''),
        );
      }
    } finally {
      if (mounted) setState(() => _gerando = false);
    }
  }

  Future<void> _baixarPdf() async {
    final pdf = _pdfPronto;
    final nome = _nomePdf;
    if (pdf == null || nome == null) return;
    try {
      if (kIsWeb) {
        baixarPdf(pdf, nome);
        if (mounted)
          AppSnackBar.info(
            context,
            'Download solicitado. Confira os downloads do navegador.',
          );
      } else {
        await Printing.sharePdf(bytes: pdf, filename: nome);
      }
    } catch (_) {
      if (mounted)
        AppSnackBar.erro(
          context,
          'Não foi possível baixar o PDF. Tente novamente.',
        );
    }
  }

  Future<void> _imprimirPdf() async {
    final pdf = _pdfPronto;
    if (pdf == null) return;
    try {
      final abriu = await Printing.layoutPdf(
        name: _nomePdf ?? 'Cardapio.pdf',
        onLayout: (_) async => pdf,
      );
      if (!abriu && mounted) {
        AppSnackBar.info(
          context,
          'A impressão não foi concluída. Você também pode baixar o PDF.',
        );
      }
    } catch (_) {
      if (mounted)
        AppSnackBar.erro(
          context,
          'Não foi possível abrir a impressão. Baixe o PDF e tente novamente.',
        );
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: ClubbarColors.fundo,
    appBar: const ClubbarAppBar(mostrarVoltar: true),
    body: Column(
      children: [
        const ClubbarPageHeader(
          titulo: 'Imprimir cardápio',
          subtitulo: 'Escolha a loja, o cardápio e a versão',
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text(
                'O PDF apresenta fotos, descrições, preços e promoções disponíveis no momento da geração.',
              ),
              const SizedBox(height: 20),
              DropdownButtonFormField<int>(
                key: ValueKey('loja-$_lojaId'),
                initialValue: _lojaId,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Loja',
                  border: OutlineInputBorder(),
                ),
                items: _lojas
                    .map(
                      (loja) => DropdownMenuItem(
                        value: loja.lojaId,
                        child: Text(
                          loja.nmloja,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    )
                    .toList(),
                onChanged: _carregando || _gerando ? null : _selecionarLoja,
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<int>(
                key: ValueKey('cardapio-$_lojaId-$_cardapioId'),
                initialValue: _cardapioId,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Cardápio',
                  border: OutlineInputBorder(),
                ),
                items: _cardapios
                    .map(
                      (c) => DropdownMenuItem(
                        value: int.parse('${c['cardapio_id']}'),
                        child: Text(
                          '${c['nmcardapio']}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    )
                    .toList(),
                onChanged: _carregando || _gerando
                    ? null
                    : (id) => setState(() {
                        _cardapioId = id;
                        _versaoId = null;
                        if (id != null) {
                          _selecionarVersaoInicial(
                            _cardapios.firstWhere(
                              (c) => int.tryParse('${c['cardapio_id']}') == id,
                            ),
                          );
                        }
                        _pdfPronto = null;
                        _nomePdf = null;
                      }),
              ),
              if (!_carregando && _lojaId != null && _cardapios.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: 12),
                  child: Text('Esta loja não possui cardápios.'),
                ),
              if (_cardapioId != null) ...[
                const SizedBox(height: 16),
                Builder(
                  builder: (context) {
                    final cardapio = _cardapios.firstWhere(
                      (c) => int.tryParse('${c['cardapio_id']}') == _cardapioId,
                    );
                    final versoes = _versoes(cardapio);
                    if (versoes.isEmpty) {
                      return const Text(
                        'Este cardápio não possui versões para imprimir.',
                      );
                    }
                    return DropdownButtonFormField<int>(
                      key: ValueKey('versao-$_cardapioId-$_versaoId'),
                      initialValue: _versaoId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Versão do cardápio',
                        border: OutlineInputBorder(),
                      ),
                      items: versoes
                          .map(
                            (versao) => DropdownMenuItem<int>(
                              value: int.parse(
                                '${versao['cardapioversao_id']}',
                              ),
                              child: Text(
                                _nomeVersao(versao),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: _carregando || _gerando
                          ? null
                          : (id) => setState(() {
                              _versaoId = id;
                              _pdfPronto = null;
                              _nomePdf = null;
                            }),
                    );
                  },
                ),
              ],
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed:
                    _carregando ||
                        _gerando ||
                        _cardapioId == null ||
                        _versaoId == null
                    ? null
                    : _gerarPdf,
                icon: _gerando
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.picture_as_pdf_outlined),
                label: Text(_gerando ? 'Preparando PDF...' : 'Gerar PDF'),
              ),
              if (_pdfPronto != null) ...[
                const SizedBox(height: 20),
                const Text(
                  'PDF pronto para baixar ou imprimir.',
                  style: TextStyle(
                    color: Colors.green,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(_nomePdf!),
                const SizedBox(height: 8),
                FilledButton.icon(
                  onPressed: _baixarPdf,
                  icon: const Icon(Icons.download),
                  label: Text(
                    kIsWeb ? 'Baixar PDF' : 'Salvar ou compartilhar PDF',
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: _imprimirPdf,
                  icon: const Icon(Icons.print_outlined),
                  label: const Text('Imprimir PDF'),
                ),
                if (kIsWeb)
                  const Text(
                    'O navegador define onde o arquivo será salvo. Confira seus downloads.',
                  ),
              ],
            ],
          ),
        ),
      ],
    ),
  );
}

class RelatorioCardapioPdf {
  final _moeda = NumberFormat.currency(locale: 'pt_BR', symbol: r'R$');
  double _numero(Object? valor) => double.tryParse('$valor') ?? 0;

  Future<Uint8List> gerar(
    String loja,
    String cardapio,
    List<Map<String, dynamic>> categorias,
    List<Map<String, dynamic>> ofertas,
    Map<String, Uint8List> fotos,
  ) async {
    final corpo = <pw.Widget>[];
    for (final categoria in categorias) {
      final itens = (categoria['itens'] as List? ?? const [])
          .map((i) => Map<String, dynamic>.from(i as Map))
          .where(
            (i) =>
                '${i['sititem']}' == 'ATIVO' && '${i['sitproduto']}' == 'ATIVO',
          )
          .toList();
      if (itens.isEmpty) continue;
      corpo.add(
        pw.Padding(
          padding: const pw.EdgeInsets.only(top: 12, bottom: 6),
          child: pw.Container(
            width: double.infinity,
            padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: const pw.BoxDecoration(
              color: PdfColors.red900,
              borderRadius: pw.BorderRadius.all(pw.Radius.circular(4)),
            ),
            child: pw.Text(
              '${categoria['nmcategoria']}',
              style: pw.TextStyle(
                fontSize: 14,
                color: PdfColors.white,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
          ),
        ),
      );
      for (var indice = 0; indice < itens.length; indice += 2) {
        corpo.add(
          pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 6),
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Expanded(child: _produtoPdf(itens[indice], ofertas, fotos)),
                pw.SizedBox(width: 8),
                pw.Expanded(
                  child: indice + 1 < itens.length
                      ? _produtoPdf(itens[indice + 1], ofertas, fotos)
                      : pw.SizedBox(),
                ),
              ],
            ),
          ),
        );
      }
    }
    if (corpo.isEmpty) {
      throw Exception(
        'Este cardápio não possui produtos ativos para imprimir.',
      );
    }
    final regular = pw.Font.ttf(
      await rootBundle.load('assets/fonts/Roboto-Regular.ttf'),
    );
    final negrito = pw.Font.ttf(
      await rootBundle.load('assets/fonts/Roboto-Medium.ttf'),
    );
    final doc = pw.Document(
      title: 'Cardápio - $loja',
      theme: pw.ThemeData.withFont(base: regular, bold: negrito),
    );
    final data = DateFormat('dd/MM/yyyy HH:mm').format(HorarioBrasil.agora());
    doc.addPage(
      pw.MultiPage(
        maxPages: 200,
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(38, 42, 38, 38),
        header: (_) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(
              loja,
              style: pw.TextStyle(
                fontSize: 17,
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.red900,
              ),
            ),
            pw.Text(
              '$cardapio | Gerado em $data',
              style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
            ),
            pw.Divider(color: PdfColors.grey300),
          ],
        ),
        footer: (context) => pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(
              'Valores e promoções sujeitos a alterações',
              style: const pw.TextStyle(fontSize: 7, color: PdfColors.grey700),
            ),
            pw.Text(
              '${context.pageNumber}',
              style: const pw.TextStyle(fontSize: 7, color: PdfColors.grey700),
            ),
          ],
        ),
        build: (_) => corpo,
      ),
    );
    return doc.save();
  }

  pw.Widget _produtoPdf(
    Map<String, dynamic> item,
    List<Map<String, dynamic>> ofertas,
    Map<String, Uint8List> fotos,
  ) {
    final valor = _numero(item['vrpreco_loja'] ?? item['vrpreco']);
    var precoAtual = valor;
    if (item['descontoativo'] == true) {
      final desconto = _numero(item['vrdesconto']);
      if (item['tipodesconto'] == 'PERCENTUAL') {
        precoAtual = valor * (1 - desconto / 100);
      }
      if (item['tipodesconto'] == 'VALOR') precoAtual = valor - desconto;
      precoAtual = precoAtual.clamp(0, valor);
    }
    final linhas = <String>[];
    for (final oferta in ofertas.where(
      (o) => '${o['produto_id']}' == '${item['produto_id']}',
    )) {
      final tipo = '${oferta['tipo']}';
      String? texto;
      if (tipo == 'CORTESIA') texto = 'Cortesia disponível';
      if (tipo == 'COMPRE_GANHE') {
        texto =
            'Compre 1 e ganhe ${oferta['nmproduto_brinde'] ?? 'outro produto'}';
      }
      if (tipo == 'PACOTE') {
        texto =
            '${oferta['qtitenspacote']} unidades por ${_moeda.format(_numero(oferta['vrpacote']))}';
      }
      if (tipo == 'PERCENTUAL') {
        final pct = _numero(oferta['percentual_desconto']);
        if (pct > 0 && pct < 100) {
          texto =
              '${pct.toStringAsFixed(pct == pct.roundToDouble() ? 0 : 2)}% de desconto - ${_moeda.format(precoAtual * (1 - pct / 100))}';
        }
      }
      if (tipo == 'ROLETA') texto = 'Promoção: roleta de desconto';
      if (texto != null && oferta['mostrar_fim_cardapio'] == true) {
        final fim = HorarioBrasil.deTextoBrasil(oferta['dthrfim']);
        if (fim != null) {
          texto += ' - até ${DateFormat('dd/MM/yyyy HH:mm').format(fim)}';
        }
      }
      if (texto != null) linhas.add(texto);
    }
    final bytes = fotos['${item['urlfotoproduto'] ?? ''}'];
    final descricao = '${item['dsproduto'] ?? ''}'.trim();
    return pw.Container(
      padding: const pw.EdgeInsets.all(6),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: PdfColors.grey300, width: .5),
      ),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.SizedBox(
            width: 52,
            height: 52,
            child: bytes == null
                ? pw.Center(
                    child: pw.Text(
                      '${item['urlfotoproduto'] ?? ''}'.trim().isEmpty
                          ? 'Sem foto'
                          : 'Foto indisponível',
                      style: const pw.TextStyle(
                        fontSize: 7,
                        color: PdfColors.grey600,
                      ),
                    ),
                  )
                : pw.ClipRRect(
                    horizontalRadius: 8,
                    verticalRadius: 8,
                    child: pw.Image(
                      pw.MemoryImage(bytes),
                      fit: pw.BoxFit.contain,
                    ),
                  ),
          ),
          pw.SizedBox(width: 6),
          pw.Expanded(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  '${item['nmproduto']}',
                  style: pw.TextStyle(
                    fontSize: 9,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                if (descricao.isNotEmpty)
                  pw.Padding(
                    padding: const pw.EdgeInsets.only(top: 3),
                    child: pw.Text(
                      descricao,
                      style: const pw.TextStyle(
                        fontSize: 8,
                        color: PdfColors.grey700,
                      ),
                    ),
                  ),
                pw.Padding(
                  padding: const pw.EdgeInsets.only(top: 3),
                  child: pw.Text(
                    item['descontoativo'] == true && precoAtual < valor
                        ? '${_moeda.format(valor)} | ${_moeda.format(precoAtual)} - promoção'
                        : _moeda.format(valor),
                    style: pw.TextStyle(
                      fontSize: 9,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.red900,
                    ),
                  ),
                ),
                for (final texto in linhas)
                  pw.Padding(
                    padding: const pw.EdgeInsets.only(top: 3),
                    child: pw.Text(
                      texto,
                      style: pw.TextStyle(
                        fontSize: 8,
                        color: PdfColors.orange900,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
