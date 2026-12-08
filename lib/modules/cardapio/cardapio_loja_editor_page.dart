import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/config/api_config.dart';
import '../../core/repositories/cardapio_repository.dart';
import '../../core/theme/clubbar_colors.dart';
import '../../core/utils/horario_brasil.dart';
import '../../core/utils/categoria_icon_utils.dart';
import '../../core/utils/text_normalizer.dart';
import '../../core/widgets/app_snackbar.dart';
import '../../core/widgets/asaas_pendente_dialog.dart';
import '../../core/widgets/clubbar_action_bar.dart';
import '../../core/widgets/clubbar_page_header.dart';
import '../../core/widgets/clubbar_app_bar.dart';
import '../../models/loja.dart';

class CardapioLojaEditorPage extends StatefulWidget {
  final Loja loja;
  final int cardapioId;
  final int versaoId;
  final String nomeCardapio;

  const CardapioLojaEditorPage({
    super.key,
    required this.loja,
    required this.cardapioId,
    required this.versaoId,
    required this.nomeCardapio,
  });

  @override
  State<CardapioLojaEditorPage> createState() => _CardapioLojaEditorPageState();
}

class _CardapioLojaEditorPageState extends State<CardapioLojaEditorPage> {
  final _repo = CardapioRepository();
  final _moeda = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$');
  final _pesquisaController = TextEditingController();
  String _pesquisa = '';
  List<Map<String, dynamic>> _categorias = [];
  List<Map<String, dynamic>> _categoriasOrganizacao = [];
  List<Map<String, dynamic>> _produtosOrganizacao = [];
  bool _carregando = true;
  bool _salvando = false;
  bool _alterado = false;
  int _revisaoAlteracoes = 0;
  bool _salvamentoAutomaticoPendente = false;
  Timer? _temporizadorSalvamentoAutomatico;
  int? _numeroVersao;
  int? _categoriaSelecionadaId;
  final Set<int> _produtosExpandidos = {};
  final Map<int, double> _precosLojaPendentes = {};
  late int _versaoEdicaoId;
  bool _versaoEhRascunho = false;
  bool _rascunhoPossuiAlteracoes = false;

  int _id(Object? valor) => int.parse('$valor');
  int? get _lojaAssociadaId => widget.loja.lojaId > 0 ? widget.loja.lojaId : null;
  double _valor(Object? valor) => double.tryParse('$valor') ?? 0;
  double _precoDaLoja(Map<String, dynamic> item) =>
      _valor(item['vrpreco_loja'] ?? item['vrpreco']);

  double _precoPromocional(Map<String, dynamic> item) {
    final preco = _precoDaLoja(item);
    final desconto = _valor(item['vrdesconto']);
    switch ('${item['tipodesconto'] ?? 'NENHUM'}'.toUpperCase()) {
      case 'PERCENTUAL':
        return (preco * (1 - desconto / 100)).clamp(0, preco);
      case 'VALOR':
        return (preco - desconto).clamp(0, preco);
      default:
        return preco;
    }
  }

  bool _temDesconto(Map<String, dynamic> item) =>
      '${item['tipodesconto'] ?? 'NENHUM'}'.toUpperCase() != 'NENHUM' &&
      _valor(item['vrdesconto']) > 0;

  String _seloDesconto(Map<String, dynamic> item) {
    final desconto = _valor(item['vrdesconto']);
    return '${item['tipodesconto']}'.toString().toUpperCase() == 'PERCENTUAL'
        ? '${desconto.toStringAsFixed(0)}% OFF'
        : '${_moeda.format(desconto)} OFF';
  }

  @override
  void initState() {
    super.initState();
    _versaoEdicaoId = widget.versaoId;
    _carregar();
  }

  Future<void> _carregar() async {
    setState(() => _carregando = true);
    try {
      final resultados = await Future.wait([
        _repo.consultarVersao(_versaoEdicaoId, lojaId: _lojaAssociadaId),
        _repo.listarCategoriasOrganizacao(widget.loja.organizacaoId),
        _repo.listarProdutosPadraoOrganizacao(widget.loja.organizacaoId),
      ]);
      final conteudo = Map<String, dynamic>.from(resultados[0] as Map);
      final categorias = (conteudo['categorias'] as List? ?? const []).map((
        categoria,
      ) {
        final mapa = Map<String, dynamic>.from(categoria as Map);
        mapa['itens'] = (mapa['itens'] as List? ?? const [])
            .map((item) => Map<String, dynamic>.from(item as Map))
            .toList();
        return mapa;
      }).toList();
      if (!mounted) return;
      setState(() {
        _numeroVersao = (conteudo['nrversao'] as num?)?.toInt();
        _versaoEhRascunho = conteudo['statusversao'] == 'RASCUNHO';
        _rascunhoPossuiAlteracoes = conteudo['possui_alteracoes'] == true;
        _categorias = categorias;
        _categoriasOrganizacao = List<Map<String, dynamic>>.from(
          resultados[1] as List,
        );
        _produtosOrganizacao = List<Map<String, dynamic>>.from(
          resultados[2] as List,
        );
        final categoriaSelecionadaExiste =
            _categoriaSelecionadaId != null &&
            categorias.any(
              (categoria) =>
                  _id(categoria['categoria_id']) == _categoriaSelecionadaId,
            );
        if (!categoriaSelecionadaExiste) {
          _categoriaSelecionadaId = categorias.isEmpty
              ? null
              : _id(categorias.first['categoria_id']);
        }
        _alterado = false;
      });
    } catch (e) {
      if (mounted) {
        final texto = e.toString();
        if (erroIndicaPendenteAsaas(e)) {
          await mostrarDialogoAsaasPendente(context, recurso: 'este cardápio');
        } else {
          AppSnackBar.erro(
            context,
            texto.replaceFirst('Exception: ', ''),
            duration: const Duration(seconds: 10),
            mostrarFechar: true,
          );
        }
      }
    } finally {
      if (mounted) setState(() => _carregando = false);
    }
  }

  List<Map<String, dynamic>> _itens(Map<String, dynamic> categoria) =>
      List<Map<String, dynamic>>.from(categoria['itens'] as List? ?? const []);

  List<MapEntry<int, Map<String, dynamic>>> get _categoriasExibidas =>
      _categorias
          .asMap()
          .entries
          .where(
            (entrada) => _pesquisa.isNotEmpty
                ? _itens(entrada.value).any(_produtoCorrespondePesquisa)
                : _categoriaSelecionadaId == null ||
                    _id(entrada.value['categoria_id']) == _categoriaSelecionadaId,
          )
          .toList();

  bool _produtoCorrespondePesquisa(Map<String, dynamic> item) =>
      normalizarTextoBusca('${item['nmproduto'] ?? ''}').contains(_pesquisa);

  void _registrarAlteracao() {
    _alterado = true;
    _rascunhoPossuiAlteracoes = true;
    _revisaoAlteracoes++;
    _agendarSalvamentoAutomatico();
  }

  void _marcarAlterado() => setState(_registrarAlteracao);

  void _agendarSalvamentoAutomatico() {
    _temporizadorSalvamentoAutomatico?.cancel();
    _temporizadorSalvamentoAutomatico = Timer(
      const Duration(milliseconds: 100),
      () {
        if (_salvando) {
          _salvamentoAutomaticoPendente = true;
          return;
        }
        unawaited(_salvar(avisar: false));
      },
    );
  }

  @override
  void dispose() {
    _temporizadorSalvamentoAutomatico?.cancel();
    _pesquisaController.dispose();
    super.dispose();
  }

  Future<void> _adicionarCategoria() async {
    final usadas = _categorias.map((e) => _id(e['categoria_id'])).toSet();
    final disponiveis = _categoriasOrganizacao
        .where((e) => !usadas.contains(_id(e['categoria_id'])))
        .toList();
    if (disponiveis.isEmpty) {
      AppSnackBar.aviso(
        context,
        'Todas as categorias ativas da empresa já estão neste cardápio.',
      );
      return;
    }
    final selecionada = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: const Text('Adicionar categoria'),
        children: [
          for (final categoria in disponiveis)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(dialogContext, categoria),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    Builder(
                      builder: (_) {
                        final nome = '${categoria['nmcategoria']}';
                        final cor = CategoriaIconUtils.corPorNome(nome);
                        return CircleAvatar(
                          radius: 18,
                          backgroundColor: cor.withValues(alpha: 0.14),
                          child: Icon(
                            CategoriaIconUtils.porCategoria(
                              nome,
                              categoria['dsicone']?.toString(),
                            ),
                            color: cor,
                            size: 20,
                          ),
                        );
                      },
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        '${categoria['nmcategoria']}',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
    if (selecionada == null || !mounted) return;
    setState(() {
      _categorias.add({
        'categoria_id': selecionada['categoria_id'],
        'nmcategoria': selecionada['nmcategoria'],
        'dsicone': selecionada['dsicone'],
        'itens': <Map<String, dynamic>>[],
      });
      _categoriaSelecionadaId = _id(selecionada['categoria_id']);
      _registrarAlteracao();
    });
  }

  Future<List<Map<String, dynamic>>> _escolherProdutos(
    Map<String, dynamic> categoria,
  ) async {
    final idsUsados = _itens(
      categoria,
    ).map((item) => _id(item['produto_id'])).toSet();
    var filtro = '';
    var atualizando = false;
    final produtosSelecionados = <int>{};
    return await showDialog<List<Map<String, dynamic>>>(
          context: context,
          builder: (dialogContext) => StatefulBuilder(
            builder: (context, atualizar) {
              final disponiveis = _produtosOrganizacao
                  .where(
                    (produto) =>
                        '${produto['sitproduto']}' == 'ATIVO' &&
                        !idsUsados.contains(_id(produto['produto_id'])),
                  )
                  .toList();
              final filtrados = disponiveis
                  .where(
                    (produto) => normalizarTextoBusca(
                      '${produto['nmproduto']}',
                    ).contains(normalizarTextoBusca(filtro)),
                  )
                  .toList();
              return AlertDialog(
                title: Row(
                  children: [
                    const Expanded(child: Text('Adicionar produto')),
                    IconButton(
                      tooltip: 'Atualizar produtos',
                      onPressed: atualizando
                          ? null
                          : () async {
                              atualizar(() => atualizando = true);
                              try {
                                final produtos = await _repo
                                    .listarProdutosPadraoOrganizacao(
                                      widget.loja.organizacaoId,
                                    );
                                if (!dialogContext.mounted) return;
                                atualizar(() {
                                  _produtosOrganizacao = produtos;
                                  final idsAtivos = produtos
                                      .where(
                                        (item) =>
                                            '${item['sitproduto']}' == 'ATIVO',
                                      )
                                      .map((item) => _id(item['produto_id']))
                                      .toSet();
                                  produtosSelecionados.removeWhere(
                                    (id) => !idsAtivos.contains(id),
                                  );
                                });
                              } catch (erro) {
                                if (dialogContext.mounted) {
                                  AppSnackBar.erro(
                                    dialogContext,
                                    erro.toString().replaceFirst(
                                      'Exception: ',
                                      '',
                                    ),
                                  );
                                }
                              } finally {
                                if (dialogContext.mounted) {
                                  atualizar(() => atualizando = false);
                                }
                              }
                            },
                      icon: atualizando
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.refresh),
                    ),
                  ],
                ),
                content: SizedBox(
                  width: 440,
                  height: 420,
                  child: Column(
                    children: [
                      TextField(
                        autofocus: true,
                        decoration: const InputDecoration(
                          prefixIcon: Icon(Icons.search),
                          labelText: 'Buscar produto',
                          border: OutlineInputBorder(),
                        ),
                        onChanged: (valor) => atualizar(() => filtro = valor),
                      ),
                      const SizedBox(height: 8),
                      const Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'Os produtos serão incluídos com o preço padrão. Você poderá ajustar cada preço depois.',
                          style: TextStyle(
                            color: ClubbarColors.textoSecundario,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Expanded(
                        child: filtrados.isEmpty
                            ? Center(
                                child: Text(
                                  disponiveis.isEmpty
                                      ? 'Não há outros produtos ativos disponíveis para esta categoria.'
                                      : 'Nenhum produto encontrado.',
                                ),
                              )
                            : ListView.builder(
                                itemCount: filtrados.length,
                                itemBuilder: (_, indice) {
                                  final produto = filtrados[indice];
                                  final produtoId = _id(produto['produto_id']);
                                  final selecionado = produtosSelecionados
                                      .contains(produtoId);
                                  return ListTile(
                                    title: Text('${produto['nmproduto']}'),
                                    subtitle: Text(
                                      'Preço padrão: ${_moeda.format(_valor(produto['vrprecopadrao']))}',
                                    ),
                                    trailing: Checkbox(
                                      value: selecionado,
                                      onChanged: (_) => atualizar(() {
                                        if (selecionado) {
                                          produtosSelecionados.remove(
                                            produtoId,
                                          );
                                        } else {
                                          produtosSelecionados.add(produtoId);
                                        }
                                      }),
                                    ),
                                    onTap: () => atualizar(() {
                                      if (selecionado) {
                                        produtosSelecionados.remove(produtoId);
                                      } else {
                                        produtosSelecionados.add(produtoId);
                                      }
                                    }),
                                  );
                                },
                              ),
                      ),
                    ],
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(dialogContext),
                    child: const Text('Cancelar'),
                  ),
                  FilledButton.icon(
                    onPressed: atualizando || produtosSelecionados.isEmpty
                        ? null
                        : () => Navigator.pop(
                            dialogContext,
                            disponiveis
                                .where(
                                  (produto) => produtosSelecionados.contains(
                                    _id(produto['produto_id']),
                                  ),
                                )
                                .toList(),
                          ),
                    icon: const Icon(Icons.add_shopping_cart_outlined),
                    label: Text(
                      produtosSelecionados.length == 1
                          ? 'Adicionar 1 produto'
                          : 'Adicionar ${produtosSelecionados.length} produtos',
                    ),
                  ),
                ],
              );
            },
          ),
        ) ??
        const [];
  }

  Future<void> _adicionarProduto(Map<String, dynamic> categoria) async {
    final produtos = await _escolherProdutos(categoria);
    if (produtos.isEmpty || !mounted) return;
    if (produtos.any((produto) => _valor(produto['vrprecopadrao']) <= 0)) {
      AppSnackBar.aviso(
        context,
        'Um dos produtos selecionados não possui preço padrão válido. Atualize-o antes de adicionar.',
      );
      return;
    }
    setState(() {
      final itens = _itens(categoria);
      itens.addAll(
        produtos.map(
          (produto) => <String, dynamic>{
            ...produto,
            // Produto é cadastro mestre. Os valores comerciais pertencem
            // exclusivamente a este item do cardápio.
            'vrpreco': _valor(produto['vrprecopadrao']),
            'tipodesconto': 'NENHUM',
            'vrdesconto': 0.0,
            'dtinidesconto': null,
            'dtfimdesconto': null,
            'pccashback': null,
            'sititem': 'ATIVO',
          },
        ),
      );
      categoria['itens'] = itens;
    });

    _marcarAlterado();
    if (mounted) {
      AppSnackBar.sucesso(
        context,
        produtos.length == 1
            ? 'Produto adicionado ao cardápio.'
            : '${produtos.length} produtos adicionados ao cardápio.',
      );
    }
  }

  Future<void> _editarPreco(Map<String, dynamic> item) async {
    final controller = TextEditingController(
      text: _precoDaLoja(item).toStringAsFixed(2).replaceAll('.', ','),
    );
    final valor = await showDialog<double>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('${item['nmproduto']}'),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: 'Preço no cardápio',
            prefixText: 'R\$ ',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () {
              final numero = double.tryParse(
                controller.text.trim().replaceAll(',', '.'),
              );
              if (numero != null && numero > 0) {
                Navigator.pop(dialogContext, numero);
              } else {
                AppSnackBar.aviso(context, 'Informe um preço maior que zero.');
              }
            },
            child: const Text('Confirmar'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (valor == null || !mounted) return;
    if (valor == _precoDaLoja(item)) return;
    setState(() => _definirPrecoLoja(_id(item['produto_id']), valor));
    _marcarAlterado();
  }

  void _definirPrecoLoja(int produtoId, double valor) {
    if (_lojaAssociadaId != null) _precosLojaPendentes[produtoId] = valor;
    for (final categoria in _categorias) {
      for (final item in _itens(categoria)) {
        if (_id(item['produto_id']) == produtoId) {
          item['vrpreco_loja'] = valor;
          if (_lojaAssociadaId == null) item['vrpreco'] = valor;
        }
      }
    }
  }

  Future<void> _editarDesconto(Map<String, dynamic> item) async {
    var tipo = '${item['tipodesconto'] ?? 'NENHUM'}'.toUpperCase();
    var inicio = DateTime.tryParse('${item['dtinidesconto'] ?? ''}');
    var fim = DateTime.tryParse('${item['dtfimdesconto'] ?? ''}');
    final valorController = TextEditingController(
      text: _valor(item['vrdesconto']).toStringAsFixed(2).replaceAll('.', ','),
    );
    final resultado = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, atualizar) {
          final porPercentual = tipo == 'PERCENTUAL';
          final semDesconto = tipo == 'NENHUM';
          return AlertDialog(
            title: Text('Desconto • ${item['nmproduto']}'),
            content: SizedBox(
              width: 380,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: tipo,
                    decoration: const InputDecoration(
                      labelText: 'Tipo de desconto',
                      border: OutlineInputBorder(),
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'NENHUM',
                        child: Text('Sem desconto'),
                      ),
                      DropdownMenuItem(
                        value: 'PERCENTUAL',
                        child: Text('Percentual (%)'),
                      ),
                      DropdownMenuItem(
                        value: 'VALOR',
                        child: Text('Valor fixo (R\$)'),
                      ),
                    ],
                    onChanged: (valor) =>
                        atualizar(() => tipo = valor ?? 'NENHUM'),
                  ),
                  if (!semDesconto) ...[
                    const SizedBox(height: 14),
                    TextField(
                      controller: valorController,
                      autofocus: true,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText: porPercentual
                            ? 'Percentual de desconto'
                            : 'Valor do desconto',
                        prefixText: porPercentual ? null : 'R\$ ',
                        suffixText: porPercentual ? '%' : null,
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Preço atual: ${_moeda.format(_valor(item['vrpreco']))}',
                      style: const TextStyle(
                        color: ClubbarColors.textoSecundario,
                      ),
                    ),
                    const SizedBox(height: 8),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Início da promoção'),
                      subtitle: Text(
                        inicio == null
                            ? 'Imediato'
                            : DateFormat('dd/MM/yyyy HH:mm').format(inicio!),
                      ),
                      trailing: const Icon(Icons.calendar_month_outlined),
                      onTap: () async {
                        final data = await showDatePicker(
                          context: context,
                          initialDate: inicio ?? HorarioBrasil.agora(),
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2100),
                        );
                        if (data == null || !context.mounted) return;
                        final hora = await showTimePicker(
                          context: context,
                          initialTime: TimeOfDay.fromDateTime(
                            inicio ?? HorarioBrasil.agora(),
                          ),
                        );
                        if (hora != null) {
                          atualizar(
                            () => inicio = DateTime(
                              data.year,
                              data.month,
                              data.day,
                              hora.hour,
                              hora.minute,
                            ),
                          );
                        }
                      },
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Fim da promoção'),
                      subtitle: Text(
                        fim == null
                            ? 'Sem data final'
                            : DateFormat('dd/MM/yyyy HH:mm').format(fim!),
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (fim != null)
                            IconButton(
                              tooltip: 'Limpar fim',
                              onPressed: () => atualizar(() => fim = null),
                              icon: const Icon(Icons.close),
                            ),
                          IconButton(
                            tooltip: 'Escolher data e hora',
                            onPressed: () async {
                              final data = await showDatePicker(
                                context: context,
                                initialDate:
                                    fim ?? inicio ?? HorarioBrasil.agora(),
                                firstDate: DateTime(2020),
                                lastDate: DateTime(2100),
                              );
                              if (data == null || !context.mounted) return;
                              final hora = await showTimePicker(
                                context: context,
                                initialTime: TimeOfDay.fromDateTime(
                                  fim ?? inicio ?? HorarioBrasil.agora(),
                                ),
                              );
                              if (hora != null) {
                                atualizar(
                                  () => fim = DateTime(
                                    data.year,
                                    data.month,
                                    data.day,
                                    hora.hour,
                                    hora.minute,
                                  ),
                                );
                              }
                            },
                            icon: const Icon(Icons.calendar_month_outlined),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: () {
                  final desconto = semDesconto
                      ? 0.0
                      : double.tryParse(
                          valorController.text.replaceAll(',', '.'),
                        );
                  if (desconto == null ||
                      desconto < 0 ||
                      (porPercentual && desconto >= 100) ||
                      (!porPercentual && desconto >= _valor(item['vrpreco']))) {
                    AppSnackBar.aviso(
                      context,
                      porPercentual
                          ? 'Informe um percentual entre 0 e menor que 100.'
                          : 'O desconto deve ser menor que o preço.',
                    );
                    return;
                  }
                  if (inicio != null && fim != null && !fim!.isAfter(inicio!)) {
                    AppSnackBar.aviso(
                      context,
                      'O fim da promoção deve ser posterior ao início.',
                    );
                    return;
                  }
                  Navigator.pop(dialogContext, {
                    'tipodesconto': tipo,
                    'vrdesconto': desconto,
                    'dtinidesconto': inicio?.toIso8601String(),
                    'dtfimdesconto': fim?.toIso8601String(),
                  });
                },
                child: const Text('Aplicar desconto'),
              ),
            ],
          );
        },
      ),
    );
    valorController.dispose();
    if (resultado == null || !mounted) return;
    setState(() {
      item['tipodesconto'] = resultado['tipodesconto'];
      item['vrdesconto'] = resultado['vrdesconto'];
      item['dtinidesconto'] = resultado['tipodesconto'] == 'NENHUM'
          ? null
          : resultado['dtinidesconto'];
      item['dtfimdesconto'] = resultado['tipodesconto'] == 'NENHUM'
          ? null
          : resultado['dtfimdesconto'];
    });
    _marcarAlterado();
  }

  Future<void> _editarCashback(Map<String, dynamic> item) async {
    final controller = TextEditingController(
      text: item['pccashback'] == null
          ? ''
          : _valor(item['pccashback']).toStringAsFixed(2).replaceAll('.', ','),
    );
    final valor = await showDialog<double?>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Cashback • ${item['nmproduto']}'),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: 'Cashback do item (%)',
            hintText: 'Deixe vazio para usar a regra da loja',
            suffixText: '%',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () {
              final texto = controller.text.trim();
              if (texto.isEmpty) return Navigator.pop(dialogContext, null);
              final numero = double.tryParse(texto.replaceAll(',', '.'));
              if (numero == null || numero < 0 || numero > 100) {
                AppSnackBar.aviso(
                  context,
                  'Informe um percentual entre 0 e 100.',
                );
                return;
              }
              Navigator.pop(dialogContext, numero);
            },
            child: const Text('Salvar'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (!mounted) return;
    setState(() {
      item['pccashback'] = valor;
      _registrarAlteracao();
    });
  }

  Future<void> _removerCategoria(int indice) async {
    final categoria = _categorias[indice];
    final categoriaId = _id(categoria['categoria_id']);
    final quantidade = _itens(categoria).length;
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Retirar ${categoria['nmcategoria']}?'),
        content: Text(
          quantidade == 0
              ? 'A categoria será retirada somente deste cardápio.'
              : 'A categoria e seus $quantidade produtos serão retirados somente deste cardápio. Os cadastros da empresa permanecerão intactos.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: ClubbarColors.erro),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Retirar'),
          ),
        ],
      ),
    );
    if (confirmar != true || !mounted) return;
    setState(() {
      _categorias.removeAt(indice);
      if (_categoriaSelecionadaId == categoriaId) {
        _categoriaSelecionadaId = _categorias.isEmpty
            ? null
            : _id(_categorias.first['categoria_id']);
      }
      _registrarAlteracao();
    });
  }

  void _moverCategoria(int indice, int deslocamento) {
    final destino = indice + deslocamento;
    if (destino < 0 || destino >= _categorias.length) return;
    setState(() {
      final item = _categorias.removeAt(indice);
      _categorias.insert(destino, item);
      _registrarAlteracao();
    });
  }

  Future<void> _escolherPosicaoCategoria(Map<String, dynamic> categoria) async {
    final categoriaId = _id(categoria['categoria_id']);
    final indiceAtual = _categorias.indexWhere(
      (item) => _id(item['categoria_id']) == categoriaId,
    );
    if (indiceAtual < 0 || _categorias.length < 2) return;

    final destino = await _escolherPosicao(
      titulo: 'Mover categoria',
      nome: '${categoria['nmcategoria']}',
      nomes: _categorias.map((item) => '${item['nmcategoria']}').toList(),
      indiceAtual: indiceAtual,
    );
    if (!mounted || destino == null || destino >= _categorias.length) return;
    final origem = _categorias.indexWhere(
      (item) => _id(item['categoria_id']) == categoriaId,
    );
    if (origem < 0 || origem == destino) return;
    _moverCategoria(origem, destino - origem);
  }

  Future<int?> _escolherPosicao({
    required String titulo,
    required String nome,
    required List<String> nomes,
    required int indiceAtual,
  }) {
    var posicao = indiceAtual;
    return showDialog<int>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, atualizarDialogo) => AlertDialog(
          title: Text(titulo),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Escolha a posição de $nome no cardápio.'),
              const SizedBox(height: 16),
              DropdownButtonFormField<int>(
                initialValue: posicao,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Nova posição'),
                items: [
                  for (var i = 0; i < nomes.length; i++)
                    DropdownMenuItem(
                      value: i,
                      child: Text(
                        '${i + 1} — ${nomes[i]}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (valor) {
                  if (valor != null) atualizarDialogo(() => posicao = valor);
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, posicao),
              child: const Text('Mover'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _filtroCategorias() => LayoutBuilder(
    builder: (context, constraints) {
      final categorias = [
        for (final categoria in _categorias)
          ChoiceChip(
            avatar: Icon(
              CategoriaIconUtils.porCategoria(
                '${categoria['nmcategoria']}',
                categoria['dsicone']?.toString(),
              ),
              size: 18,
              color: CategoriaIconUtils.corPorNome(
                '${categoria['nmcategoria']}',
              ),
            ),
            label: Text('${categoria['nmcategoria']}'),
            selected: _categoriaSelecionadaId == _id(categoria['categoria_id']),
            onSelected: (_) => setState(
              () => _categoriaSelecionadaId = _id(categoria['categoria_id']),
            ),
          ),
      ];
      if (constraints.maxWidth >= 700) {
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Wrap(spacing: 8, runSpacing: 4, children: categorias),
        );
      }
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            for (final categoria in categorias) ...[
              categoria,
              const SizedBox(width: 8),
            ],
          ],
        ),
      );
    },
  );

  void _moverProduto(
    Map<String, dynamic> categoria,
    int indice,
    int deslocamento,
  ) {
    final itens = _itens(categoria);
    final destino = indice + deslocamento;
    if (destino < 0 || destino >= itens.length) return;
    setState(() {
      final item = itens.removeAt(indice);
      itens.insert(destino, item);
      categoria['itens'] = itens;
      _registrarAlteracao();
    });
  }

  Future<void> _escolherPosicaoProduto(
    Map<String, dynamic> categoria,
    Map<String, dynamic> produto,
  ) async {
    final produtoId = _id(produto['produto_id']);
    final itens = _itens(categoria);
    final indiceAtual = itens.indexWhere(
      (item) => _id(item['produto_id']) == produtoId,
    );
    if (indiceAtual < 0 || itens.length < 2) return;
    final destino = await _escolherPosicao(
      titulo: 'Mover produto',
      nome: '${produto['nmproduto']}',
      nomes: itens.map((item) => '${item['nmproduto']}').toList(),
      indiceAtual: indiceAtual,
    );
    if (!mounted || destino == null) return;
    final itensAtuais = _itens(categoria);
    final origem = itensAtuais.indexWhere(
      (item) => _id(item['produto_id']) == produtoId,
    );
    if (origem < 0 || destino >= itensAtuais.length || origem == destino) {
      return;
    }
    _moverProduto(categoria, origem, destino - origem);
  }

  Future<void> _reajustarPrecos(
    Map<String, dynamic> categoriaSelecionada,
  ) async {
    final nomeCategoria = '${categoriaSelecionada['nmcategoria']}';
    final controlador = TextEditingController();
    final percentual = await showDialog<double>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Reajustar preços'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Categoria que será reajustada: $nomeCategoria'),
            const SizedBox(height: 16),
            TextField(
              controller: controlador,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
                signed: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Percentual (use - para reduzir)',
                suffixText: '%',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(
              dialogContext,
              double.tryParse(controlador.text.replaceAll(',', '.')),
            ),
            child: const Text('Aplicar'),
          ),
        ],
      ),
    );
    controlador.dispose();
    if (percentual == null || percentual == 0 || !mounted) return;
    if (percentual <= -100) {
      AppSnackBar.aviso(context, 'Informe uma redução menor que 100%.');
      return;
    }

    var quantidade = 0;
    setState(() {
      final itens = _itens(categoriaSelecionada);
      for (final item in itens) {
        final reajustado = (_precoDaLoja(item) * (1 + percentual / 100)).clamp(
          0,
          double.infinity,
        );
        _definirPrecoLoja(
          _id(item['produto_id']),
          double.parse(reajustado.toStringAsFixed(2)),
        );
        quantidade++;
      }
      categoriaSelecionada['itens'] = itens;
      _registrarAlteracao();
    });
    AppSnackBar.sucesso(
      context,
      '$quantidade ${quantidade == 1 ? 'preço reajustado' : 'preços reajustados'} na categoria $nomeCategoria. As alterações foram salvas automaticamente; publique quando estiver pronto.',
    );
  }

  List<Map<String, dynamic>> _payload() => [
    for (
      var categoriaIndice = 0;
      categoriaIndice < _categorias.length;
      categoriaIndice++
    )
      {
        'categoria_id': _id(_categorias[categoriaIndice]['categoria_id']),
        'idordcategoria': categoriaIndice + 1,
        'itens': [
          for (
            var itemIndice = 0;
            itemIndice < _itens(_categorias[categoriaIndice]).length;
            itemIndice++
          )
            {
              'produto_id': _id(
                _itens(_categorias[categoriaIndice])[itemIndice]['produto_id'],
              ),
              'vrpreco': _valor(
                _itens(_categorias[categoriaIndice])[itemIndice]['vrpreco'],
              ),
              'tipodesconto':
                  '${_itens(_categorias[categoriaIndice])[itemIndice]['tipodesconto'] ?? 'NENHUM'}',
              'vrdesconto': _valor(
                _itens(_categorias[categoriaIndice])[itemIndice]['vrdesconto'],
              ),
              'dtinidesconto': _itens(
                _categorias[categoriaIndice],
              )[itemIndice]['dtinidesconto'],
              'dtfimdesconto': _itens(
                _categorias[categoriaIndice],
              )[itemIndice]['dtfimdesconto'],
              'pccashback': _itens(
                _categorias[categoriaIndice],
              )[itemIndice]['pccashback'],
              'sititem':
                  '${_itens(_categorias[categoriaIndice])[itemIndice]['sititem'] ?? 'ATIVO'}',
              'idorditem': itemIndice + 1,
            },
        ],
      },
  ];

  Future<bool> _garantirRascunho() async {
    if (_versaoEhRascunho) return true;
    try {
      final nova = await _repo.novaVersao(widget.cardapioId);
      if (!mounted) return false;
      setState(() {
        _versaoEdicaoId = int.parse('${nova['cardapioversao_id']}');
        _numeroVersao = (nova['nrversao'] as num?)?.toInt();
        _versaoEhRascunho = true;
        _rascunhoPossuiAlteracoes = false;
      });
      return true;
    } catch (e) {
      if (mounted) {
        AppSnackBar.erro(context, e.toString().replaceFirst('Exception: ', ''));
      }
      return false;
    }
  }

  Future<bool> _salvar({bool avisar = true}) async {
    if (_salvando) {
      _salvamentoAutomaticoPendente = true;
      return false;
    }
    if (!_alterado && !_versaoEhRascunho) return true;
    final revisaoSalva = _revisaoAlteracoes;
    var salvoComSucesso = false;
    setState(() => _salvando = true);
    try {
      if (!await _garantirRascunho()) return false;
      final idsNoCardapio = _categorias
          .expand(_itens)
          .map((item) => _id(item['produto_id']))
          .toSet();
      _precosLojaPendentes.removeWhere((id, _) => !idsNoCardapio.contains(id));
      final precosSalvos = Map<int, double>.from(_precosLojaPendentes);
      final conteudo = await _repo.salvarConteudo(
        _versaoEdicaoId,
        _payload(),
        lojaId: _lojaAssociadaId,
        precosLoja: precosSalvos,
      );
      for (final entry in precosSalvos.entries) {
        if (_precosLojaPendentes[entry.key] == entry.value) {
          _precosLojaPendentes.remove(entry.key);
        }
      }
      salvoComSucesso = true;
      if (!mounted) return true;
      Map<String, dynamic>? conteudoLoja;
      try {
        conteudoLoja = await _repo.consultarVersao(
          _versaoEdicaoId,
          lojaId: _lojaAssociadaId,
        );
      } catch (_) {
        if (mounted) {
          AppSnackBar.aviso(
            context,
            'Rascunho salvo. Atualize a tela para conferir os preços da loja.',
          );
        }
      }
      if (!mounted) return true;
      setState(() {
        final houveNovaAlteracao = _revisaoAlteracoes != revisaoSalva;
        if (!houveNovaAlteracao && conteudoLoja != null) {
          final categoriasAtualizadas =
              conteudoLoja['categorias'] as List? ?? const [];
          for (final categoria in _categorias) {
            for (final atualizada in categoriasAtualizadas) {
              if ('${atualizada['categoria_id']}' !=
                  '${categoria['categoria_id']}')
                continue;
              final itensAtualizados = atualizada['itens'] as List? ?? const [];
              for (final item in _itens(categoria)) {
                for (final atualizado in itensAtualizados) {
                  if ('${atualizado['produto_id']}' ==
                      '${item['produto_id']}') {
                    item['vrpreco_loja'] = atualizado['vrpreco_loja'];
                    break;
                  }
                }
              }
              break;
            }
          }
        }
        _alterado = houveNovaAlteracao;
        _rascunhoPossuiAlteracoes =
            houveNovaAlteracao || conteudo['possui_alteracoes'] == true;
      });
      if (avisar) {
        AppSnackBar.sucesso(
          context,
          'Rascunho salvo. O cardápio publicado não foi alterado.',
        );
      }
      return true;
    } catch (e) {
      if (mounted) {
        final texto = e.toString();
        if (erroIndicaPendenteAsaas(e)) {
          await mostrarDialogoAsaasPendente(context, recurso: 'este cardápio');
        } else {
          AppSnackBar.erro(
            context,
            texto.replaceFirst('Exception: ', ''),
            duration: const Duration(seconds: 10),
            mostrarFechar: true,
          );
        }
      }
      return false;
    } finally {
      if (mounted) {
        setState(() => _salvando = false);
        if ((salvoComSucesso && _alterado) || _salvamentoAutomaticoPendente) {
          _salvamentoAutomaticoPendente = false;
          _agendarSalvamentoAutomatico();
        }
      }
    }
  }

  Future<void> _publicar() async {
    if (!_alterado && !_rascunhoPossuiAlteracoes) {
      AppSnackBar.aviso(context, 'Faça uma alteração antes de publicar.');
      return;
    }
    final ativos = _categorias.fold<int>(
      0,
      (total, categoria) =>
          total +
          _itens(
            categoria,
          ).where((item) => '${item['sititem']}' == 'ATIVO').length,
    );
    if (ativos == 0) {
      AppSnackBar.aviso(
        context,
        'Mantenha pelo menos um produto disponível antes de publicar.',
      );
      return;
    }
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Publicar alterações?'),
        content: Text(
          'A versão atual de ${widget.nomeCardapio} será substituída por este rascunho somente no estabelecimento ${widget.loja.nmloja}.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Publicar'),
          ),
        ],
      ),
    );
    if (confirmar != true || !mounted) return;
    if (!await _salvar(avisar: false)) return;
    setState(() => _salvando = true);
    try {
      final mensagem = await _repo.publicar(_versaoEdicaoId);
      if (!mounted) return;
      AppSnackBar.sucesso(context, mensagem);
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        if (erroIndicaPendenteAsaas(e)) {
          await mostrarDialogoAsaasPendente(context, recurso: 'este cardápio');
        } else {
          AppSnackBar.erro(
            context,
            e.toString().replaceFirst('Exception: ', ''),
          );
        }
      }
    } finally {
      if (mounted) setState(() => _salvando = false);
    }
  }

  Widget _produtoCard(
    Map<String, dynamic> categoria,
    Map<String, dynamic> item,
    int indice,
  ) {
    final ativo = '${item['sititem'] ?? 'ATIVO'}' == 'ATIVO';
    final itens = _itens(categoria);
    final temDesconto = _temDesconto(item);
    final foto = '${item['urlfotoproduto'] ?? ''}'.trim();
    final urlFoto = foto.isEmpty ? '' : ApiConfig.buildUrl(foto);
    final produtoId = _id(item['produto_id']);
    final expandido = _produtosExpandidos.contains(produtoId);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 124,
                height: 132,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    urlFoto.isEmpty
                        ? Container(
                            color: ClubbarColors.fundo,
                            child: const Icon(
                              Icons.fastfood_outlined,
                              size: 38,
                            ),
                          )
                        : Image.network(
                            urlFoto,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => Container(
                              color: ClubbarColors.fundo,
                              child: const Icon(
                                Icons.image_not_supported_outlined,
                              ),
                            ),
                          ),
                    if (temDesconto)
                      Positioned(
                        left: 8,
                        top: 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: ClubbarColors.erro,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            _seloDesconto(item),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${item['nmproduto']}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          PopupMenuButton<String>(
                            tooltip: 'Editar produto',
                            onSelected: (acao) {
                              if (acao == 'preco') {
                                _editarPreco(item);
                              }
                              if (acao == 'desconto') {
                                _editarDesconto(item);
                              }
                              if (acao == 'cashback') {
                                _editarCashback(item);
                              }
                              if (acao == 'subir') {
                                _moverProduto(categoria, indice, -1);
                              }
                              if (acao == 'descer') {
                                _moverProduto(categoria, indice, 1);
                              }
                              if (acao == 'posicao') {
                                _escolherPosicaoProduto(categoria, item);
                              }
                              if (acao == 'remover') {
                                setState(() {
                                  itens.removeAt(indice);
                                  categoria['itens'] = itens;
                                  _registrarAlteracao();
                                });
                              }
                            },
                            itemBuilder: (_) => [
                              const PopupMenuItem(
                                value: 'preco',
                                child: ListTile(
                                  leading: Icon(
                                    Icons.price_change,
                                    color: Colors.blue,
                                  ),
                                  title: Text('Alterar preço'),
                                ),
                              ),
                              const PopupMenuItem(
                                value: 'desconto',
                                child: ListTile(
                                  leading: Icon(
                                    Icons.sell_outlined,
                                    color: ClubbarColors.erro,
                                  ),
                                  title: Text('Desconto'),
                                ),
                              ),
                              const PopupMenuItem(
                                value: 'cashback',
                                child: ListTile(
                                  leading: Icon(
                                    Icons.savings_outlined,
                                    color: Colors.green,
                                  ),
                                  title: Text('Cashback'),
                                ),
                              ),
                              if (indice > 0)
                                const PopupMenuItem(
                                  value: 'subir',
                                  child: ListTile(
                                    leading: Icon(Icons.arrow_upward),
                                    title: Text('Mover para cima'),
                                  ),
                                ),
                              if (indice < itens.length - 1)
                                const PopupMenuItem(
                                  value: 'descer',
                                  child: ListTile(
                                    leading: Icon(Icons.arrow_downward),
                                    title: Text('Mover para baixo'),
                                  ),
                                ),
                              if (itens.length > 1)
                                const PopupMenuItem(
                                  value: 'posicao',
                                  child: ListTile(
                                    leading: Icon(Icons.swap_vert),
                                    title: Text('Mover para posição...'),
                                  ),
                                ),
                              const PopupMenuItem(
                                value: 'remover',
                                child: ListTile(
                                  leading: Icon(
                                    Icons.delete_outline,
                                    color: Colors.red,
                                  ),
                                  title: Text('Retirar do cardápio'),
                                ),
                              ),
                            ],
                          ),
                          IconButton(
                            tooltip: expandido
                                ? 'Recolher informações'
                                : 'Ver informações completas',
                            onPressed: () => setState(() {
                              if (expandido) {
                                _produtosExpandidos.remove(produtoId);
                              } else {
                                _produtosExpandidos.add(produtoId);
                              }
                            }),
                            icon: Icon(
                              expandido
                                  ? Icons.expand_less_rounded
                                  : Icons.expand_more_rounded,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (temDesconto)
                        Text(
                          _moeda.format(_precoDaLoja(item)),
                          style: const TextStyle(
                            color: ClubbarColors.textoSecundario,
                            decoration: TextDecoration.lineThrough,
                            fontSize: 12,
                          ),
                        ),
                      Text(
                        _moeda.format(_precoPromocional(item)),
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                          color: temDesconto
                              ? ClubbarColors.erro
                              : ClubbarColors.textoPrincipal,
                        ),
                      ),
                      Row(
                        children: [
                          Icon(
                            ativo
                                ? Icons.check_circle_outline
                                : Icons.remove_circle_outline,
                            size: 16,
                            color: ativo
                                ? ClubbarColors.sucesso
                                : ClubbarColors.erro,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            ativo ? 'Disponível' : 'Indisponível',
                            style: TextStyle(
                              color: ativo
                                  ? ClubbarColors.sucesso
                                  : ClubbarColors.erro,
                              fontSize: 12,
                            ),
                          ),
                          const Spacer(),
                          Switch.adaptive(
                            value: ativo,
                            onChanged: (valor) {
                              item['sititem'] = valor ? 'ATIVO' : 'INATIVO';
                              _marcarAlterado();
                            },
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          if (expandido) _detalhesProduto(item, temDesconto),
        ],
      ),
    );
  }

  Widget _detalhesProduto(
    Map<String, dynamic> item,
    bool temDesconto,
  ) => Container(
    width: double.infinity,
    padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
    decoration: BoxDecoration(
      color: ClubbarColors.fundo,
      border: Border(top: BorderSide(color: Colors.grey.shade200)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if ('${item['dsproduto'] ?? ''}'.trim().isNotEmpty) ...[
          Text(
            '${item['dsproduto']}',
            style: const TextStyle(color: ClubbarColors.textoSecundario),
          ),
          const SizedBox(height: 8),
        ],
        if (temDesconto) ...[
          Text(
            'Desconto: ${_seloDesconto(item)}',
            style: const TextStyle(
              color: ClubbarColors.erro,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
        ],
        if (item['pccashback'] != null)
          Text(
            'Cashback: ${_valor(item['pccashback']).toStringAsFixed(2).replaceAll('.', ',')}%',
            style: const TextStyle(color: Colors.green),
          ),
      ],
    ),
  );

  Widget _categoriaCard(Map<String, dynamic> categoria, int indice) {
    final itens = _itens(categoria);
    return Card(
      key: ValueKey('categoria-${categoria['categoria_id']}-${_pesquisa.isNotEmpty}'),
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        initiallyExpanded: true,
        leading: CircleAvatar(
          backgroundColor: ClubbarColors.primariaClaro,
          child: Icon(
            CategoriaIconUtils.porCategoria(
              '${categoria['nmcategoria']}',
              categoria['dsicone']?.toString(),
            ),
            color: CategoriaIconUtils.corPorNome('${categoria['nmcategoria']}'),
          ),
        ),
        title: Text('${categoria['nmcategoria']}'),
        subtitle: Text(
          '${itens.length} ${itens.length == 1 ? 'produto' : 'produtos'}',
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextButton.icon(
              onPressed: () => _adicionarProduto(categoria),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Produto'),
              style: TextButton.styleFrom(
                foregroundColor: ClubbarColors.primaria,
                padding: const EdgeInsets.symmetric(horizontal: 8),
              ),
            ),
            PopupMenuButton<String>(
              tooltip: 'Ações da categoria',
              onSelected: (acao) {
                if (acao == 'adicionar') _adicionarProduto(categoria);
                if (acao == 'subir') _moverCategoria(indice, -1);
                if (acao == 'descer') _moverCategoria(indice, 1);
                if (acao == 'posicao') _escolherPosicaoCategoria(categoria);
                if (acao == 'remover') _removerCategoria(indice);
                if (acao == 'reajustar') _reajustarPrecos(categoria);
              },
              itemBuilder: (_) => [
                const PopupMenuItem(
                  value: 'adicionar',
                  child: ListTile(
                    leading: Icon(Icons.add, color: ClubbarColors.primaria),
                    title: Text('Adicionar produto'),
                  ),
                ),
                if (indice > 0)
                  const PopupMenuItem(
                    value: 'subir',
                    child: ListTile(
                      leading: Icon(Icons.arrow_back),
                      title: Text('Mover para a esquerda'),
                    ),
                  ),
                if (indice < _categorias.length - 1)
                  const PopupMenuItem(
                    value: 'descer',
                    child: ListTile(
                      leading: Icon(Icons.arrow_forward),
                      title: Text('Mover para a direita'),
                    ),
                  ),
                if (_categorias.length > 1)
                  const PopupMenuItem(
                    value: 'posicao',
                    child: ListTile(
                      leading: Icon(Icons.swap_vert),
                      title: Text('Mover para posição...'),
                    ),
                  ),
                const PopupMenuItem(
                  value: 'remover',
                  child: ListTile(
                    leading: Icon(Icons.delete_outline, color: Colors.red),
                    title: Text('Retirar categoria'),
                  ),
                ),
                const PopupMenuItem(
                  value: 'reajustar',
                  child: ListTile(
                    leading: Icon(
                      Icons.price_change_outlined,
                      color: ClubbarColors.primaria,
                    ),
                    title: Text('Reajustar preços'),
                  ),
                ),
              ],
            ),
          ],
        ),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: Column(
              children: [
                if (itens.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 18),
                    child: Text('Nenhum produto nesta categoria.'),
                  ),
                for (var i = 0; i < itens.length; i++)
                  if (_pesquisa.isEmpty || _produtoCorrespondePesquisa(itens[i]))
                    _produtoCard(categoria, itens[i], i),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_alterado,
    onPopInvokedWithResult: (didPop, _) async {
      if (didPop || !_alterado) return;
      _temporizadorSalvamentoAutomatico?.cancel();
      if (_salvando) {
        AppSnackBar.aviso(context, 'Aguardando o salvamento automático.');
        return;
      }
      final salvo = await _salvar(avisar: false);
      if (!mounted || !salvo) return;
      Navigator.of(this.context).pop(true);
    },
    child: Scaffold(
      backgroundColor: ClubbarColors.fundo,
      appBar: const ClubbarAppBar(mostrarVoltar: true),
      bottomNavigationBar: ClubbarActionBar(
        singleLine: true,
        actions: [
          ClubbarAddButton(
            label: 'Categoria',
            icon: Icons.add_rounded,
            primary: false,
            onPressed: _salvando ? null : _adicionarCategoria,
          ),
          ClubbarAddButton(
            label: 'Publicar alterações',
            icon: Icons.publish,
            onPressed: _salvando || (!_alterado && !_rascunhoPossuiAlteracoes)
                ? null
                : _publicar,
          ),
        ],
      ),
      body: Column(
        children: [
          ClubbarPageHeader(
            titulo: widget.nomeCardapio,
            subtitulo:
                'Versão ${_numeroVersao ?? '—'}${_versaoEhRascunho ? ' em rascunho' : ''}',
          ),
          Expanded(
            child: _carregando
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(
                    onRefresh: _carregar,
                    child: ListView(
                      padding: const EdgeInsets.all(14),
                      children: [
                        const Card(
                          color: ClubbarColors.infoClaro,
                          child: Padding(
                            padding: EdgeInsets.all(14),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  Icons.info_outline,
                                  color: ClubbarColors.info,
                                ),
                                SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    'As alterações deste rascunho são salvas automaticamente. O cardápio publicado só muda quando elas forem publicadas.',
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _pesquisaController,
                          onChanged: (texto) => setState(() => _pesquisa = normalizarTextoBusca(texto)),
                          decoration: InputDecoration(
                            hintText: 'Pesquisar produto por nome',
                            prefixIcon: const Icon(Icons.search),
                            suffixIcon: _pesquisaController.text.isEmpty
                                ? null
                                : IconButton(
                                    tooltip: 'Limpar pesquisa',
                                    onPressed: () => setState(() {
                                      _pesquisaController.clear();
                                      _pesquisa = '';
                                    }),
                                    icon: const Icon(Icons.close),
                                  ),
                            border: const OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 8),
                        if (_categorias.isNotEmpty && _pesquisa.isEmpty) ...[
                          _filtroCategorias(),
                          const SizedBox(height: 8),
                        ],
                        if (_categorias.isEmpty)
                          const Card(
                            child: Padding(
                              padding: EdgeInsets.all(24),
                              child: Text(
                                'Este cardápio ainda não possui categorias.',
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ),
                        if (_categorias.isNotEmpty && _pesquisa.isNotEmpty && _categoriasExibidas.isEmpty)
                          const Card(child: Padding(
                            padding: EdgeInsets.all(24),
                            child: Text('Nenhum produto encontrado.', textAlign: TextAlign.center),
                          )),
                        for (final entrada in _categoriasExibidas)
                          _categoriaCard(entrada.value, entrada.key),
                        const SizedBox(height: 16),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    ),
  );
}
