import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/repositories/cardapio_repository.dart';
import '../../core/repositories/produto_repository.dart';
import '../../core/theme/clubbar_colors.dart';
import '../../core/widgets/app_snackbar.dart';
import '../../core/widgets/clubbar_app_bar.dart';
import '../../core/widgets/clubbar_action_bar.dart';
import '../../core/widgets/clubbar_page_header.dart';

class ProdutoPadraoFormPage extends StatefulWidget {
  final int organizacaoId;
  final String nomeOrganizacao;
  final Map<String, dynamic>? item;
  final CardapioRepository? repository;
  final ProdutoRepository? traducaoRepository;

  const ProdutoPadraoFormPage({
    super.key,
    required this.organizacaoId,
    required this.nomeOrganizacao,
    this.item,
    this.repository,
    this.traducaoRepository,
  });

  @override
  State<ProdutoPadraoFormPage> createState() => _ProdutoPadraoFormPageState();
}

class _ProdutoPadraoFormPageState extends State<ProdutoPadraoFormPage> {
  late final CardapioRepository _repo;
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nome;
  late final TextEditingController _descricao;
  late final TextEditingController _nomeEn;
  late final TextEditingController _descricaoEn;
  late final ProdutoRepository _traducaoRepo;
  bool _traduzindo = false;
  bool _inglesRevisado = false;
  bool _originalAlterado = false;
  late final TextEditingController _precoPadrao;
  String _situacao = 'ATIVO';
  bool _produtoVenda = true;
  bool _carregando = true;
  bool _salvando = false;

  @override
  void initState() {
    super.initState();
    _repo = widget.repository ?? CardapioRepository();
    _traducaoRepo = widget.traducaoRepository ?? ProdutoRepository();
    final item = widget.item ?? const <String, dynamic>{};
    _nome = TextEditingController(text: '${item['nmproduto'] ?? ''}');
    _descricao = TextEditingController(text: '${item['dsproduto'] ?? ''}');
    _nomeEn = TextEditingController(text: '${item['nmproduto_en'] ?? ''}');
    _descricaoEn = TextEditingController(text: '${item['dsproduto_en'] ?? ''}');
    _precoPadrao = TextEditingController(
      text: widget.item == null
          ? ''
          : _formatarPreco(_numeroPreco(item['vrprecopadrao']) ?? 0),
    );
    _situacao = '${item['sitproduto'] ?? 'ATIVO'}';
    _produtoVenda = item['produto_venda'] != false;
    _carregando = false;
  }

  @override
  void dispose() {
    for (final controller in [_nome, _descricao, _nomeEn, _descricaoEn, _precoPadrao]) {
      controller.dispose();
    }
    super.dispose();
  }

  String _dataRegistro(Object? valor) {
    final data = DateTime.tryParse('${valor ?? ''}');
    return data == null ? '—' : DateFormat('dd/MM/yyyy HH:mm').format(data);
  }

  double? _numeroPreco(Object? valor) {
    final texto = '${valor ?? ''}'
        .replaceAll('R\$', '')
        .replaceAll(' ', '')
        .trim();
    if (texto.isEmpty) return null;
    return double.tryParse(
      texto.contains(',')
          ? texto.replaceAll('.', '').replaceAll(',', '.')
          : texto,
    );
  }

  String _formatarPreco(double valor) =>
      NumberFormat('0.00', 'pt_BR').format(valor);

  Future<List<int>?> _escolherCardapios(double novoPreco) async {
    final cardapios = await _repo.listarCardapiosDoProduto(
      widget.organizacaoId,
      int.parse('${widget.item!['produto_id']}'),
    );
    if (!mounted) return null;
    if (cardapios.isEmpty) return <int>[];
    final selecionados = <int>{};
    return showDialog<List<int>>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, atualizar) => AlertDialog(
          title: const Text('Atualizar preços nos cardápios'),
          content: SizedBox(
            width: 520,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Novo preço: R\$ ${_formatarPreco(novoPreco)}. Selecione os cardápios que também devem receber esse preço.',
                ),
                const SizedBox(height: 8),
                const Text('Você pode manter os preços das demais lojas.'),
                const SizedBox(height: 8),
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      children: cardapios.map((cardapio) {
                        final id = int.parse('${cardapio['cardapioloja_id']}');
                        final versoes =
                            (cardapio['versoes'] as List? ?? const []);
                        final precos = versoes
                            .map((v) => _numeroPreco((v as Map)['preco']))
                            .whereType<double>()
                            .map(_formatarPreco)
                            .toSet()
                            .join(', R\$ ');
                        return CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          value: selecionados.contains(id),
                          title: Text(
                            '${cardapio['nmloja']} • ${cardapio['nmcardapio']}',
                          ),
                          subtitle: precos.isEmpty
                              ? null
                              : Text('Preço atual: R\$ $precos'),
                          onChanged: (marcado) => atualizar(() {
                            if (marcado == true) {
                              selecionados.add(id);
                            } else {
                              selecionados.remove(id);
                            }
                          }),
                        );
                      }).toList(),
                    ),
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
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, <int>[]),
              child: const Text('Somente preço padrão'),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.pop(dialogContext, selecionados.toList()),
              child: const Text('Salvar'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _traduzir() async {
    final nome = _nome.text.trim();
    final descricao = _descricao.text.trim();
    if (nome.isEmpty) throw Exception('Informe o nome do produto antes de traduzir.');
    final resultado = await _traducaoRepo.traduzir(organizacaoId: widget.organizacaoId, nome: nome, descricao: descricao);
    if (!mounted) return;
    if (_nome.text.trim() != nome || _descricao.text.trim() != descricao) {
      throw Exception('O produto mudou durante a tradução. Tente novamente.');
    }
    _nomeEn.text = '${resultado['nmproduto_en'] ?? ''}';
    _descricaoEn.text = '${resultado['dsproduto_en'] ?? ''}';
    _inglesRevisado = true;
    _originalAlterado = false;
  }

  Future<void> _traduzirAgora() async {
    setState(() => _traduzindo = true);
    try {
      await _traduzir();
    } catch (e) {
      if (mounted) AppSnackBar.erro(context, e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _traduzindo = false);
    }
  }

  Future<void> _salvar() async {
    if (_salvando || !_formKey.currentState!.validate()) return;
    final precoPadrao = _numeroPreco(_precoPadrao.text) ?? 0;
    if (precoPadrao < 0 || (_produtoVenda && precoPadrao <= 0)) {
      AppSnackBar.aviso(context, 'Informe um preço padrão maior que zero.');
      return;
    }
    setState(() => _salvando = true);
    try {
      var cardapiosSelecionados = <int>[];
      if (widget.item != null &&
          precoPadrao > 0 &&
          (_numeroPreco(widget.item!['vrprecopadrao']) ?? 0).toStringAsFixed(
                2,
              ) !=
              precoPadrao.toStringAsFixed(2)) {
        final selecionados = await _escolherCardapios(precoPadrao);
        if (selecionados == null) return;
        cardapiosSelecionados = selecionados;
      }
      var traducaoFalhou = false;
      if (_produtoVenda && (_nomeEn.text.trim().isEmpty || (_originalAlterado && !_inglesRevisado))) {
        try {
          await _traduzir();
        } catch (_) {
          traducaoFalhou = true;
          if (_originalAlterado) { _nomeEn.clear(); _descricaoEn.clear(); }
        }
      }
      if (!mounted) return;
      final dados = <String, dynamic>{
        'nmproduto': _nome.text.trim(),
        'dsproduto': _descricao.text.trim().isEmpty
            ? null
            : _descricao.text.trim(),
        'vrprecopadrao': precoPadrao,
        'sitproduto': _situacao,
        'produto_venda': _produtoVenda,
        'nmproduto_en': _nomeEn.text.trim().isEmpty ? null : _nomeEn.text.trim(),
        'dsproduto_en': _descricaoEn.text.trim().isEmpty ? null : _descricaoEn.text.trim(),
        if (widget.item != null) 'cardapioloja_ids': cardapiosSelecionados,
      };
      if (widget.item == null) {
        await _repo.criarProdutoPadraoOrganizacao(widget.organizacaoId, dados);
      } else {
        await _repo.alterarDadosProdutoPadraoOrganizacao(
          widget.organizacaoId,
          int.parse('${widget.item!['produto_id']}'),
          dados,
        );
      }
      if (mounted) {
        if (traducaoFalhou) AppSnackBar.aviso(context, 'Produto salvo, mas a tradução não ficou disponível. Tente novamente.');
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) {
        AppSnackBar.erro(context, e.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _salvando = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: ClubbarColors.fundo,
    appBar: const ClubbarAppBar(mostrarVoltar: true),
    body: Column(
      children: [
        ClubbarPageHeader(
          titulo: widget.item == null ? 'Novo produto' : 'Editar produto',
          subtitulo: widget.nomeOrganizacao,
        ),
        if (widget.item != null)
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Text(
              'Este produto pode ser usado em outros cardápios. Alterações nos dados do produto também aparecerão neles.',
            ),
          ),
        Expanded(
          child: _carregando
              ? const Center(child: CircularProgressIndicator())
              : Form(
                  key: _formKey,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      TextFormField(
                        controller: _nome,
                        onChanged: (_) { _originalAlterado = true; _inglesRevisado = false; },
                        maxLength: 100,
                        decoration: const InputDecoration(
                          labelText: 'Nome do produto',
                          border: OutlineInputBorder(),
                        ),
                        validator: (v) => (v ?? '').trim().length < 2
                            ? 'Informe o nome do produto.'
                            : null,
                      ),
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: _descricao,
                        onChanged: (_) { _originalAlterado = true; _inglesRevisado = false; },
                        maxLength: 255,
                        maxLines: 2,
                        decoration: const InputDecoration(
                          labelText: 'Descrição',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      if (_produtoVenda) ...[
                        const Text('Inglês', style: TextStyle(fontWeight: FontWeight.bold)),
                        const Text('A tradução é gerada ao salvar e pode ser revisada.'),
                        TextButton.icon(
                          onPressed: _traduzindo || _salvando ? null : _traduzirAgora,
                          icon: const Icon(Icons.translate),
                          label: Text(_traduzindo ? 'Traduzindo...' : 'Traduzir automaticamente'),
                        ),
                        TextFormField(
                          controller: _nomeEn, maxLength: 200,
                          onChanged: (_) => _inglesRevisado = true,
                          decoration: const InputDecoration(labelText: 'Nome em inglês', border: OutlineInputBorder()),
                        ),
                        TextFormField(
                          controller: _descricaoEn, maxLength: 500, maxLines: 2,
                          onChanged: (_) => _inglesRevisado = true,
                          decoration: const InputDecoration(labelText: 'Descrição em inglês', border: OutlineInputBorder()),
                        ),
                      ],
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: _precoPadrao,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(
                          labelText: 'Preço padrão',
                          prefixText: 'R\$ ',
                          helperText: _produtoVenda
                              ? 'Obrigatório e maior que zero.'
                              : 'Opcional para ingredientes que não são vendidos.',
                          border: const OutlineInputBorder(),
                        ),
                        validator: (valor) {
                          final preco = _numeroPreco(valor);
                          return (preco != null && preco < 0) ||
                                  (_produtoVenda &&
                                      (preco == null || preco <= 0))
                              ? 'Informe um preço maior que zero.'
                              : null;
                        },
                      ),
                      const SizedBox(height: 8),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Produto de venda'),
                        subtitle: const Text(
                          'Indique se este produto é vendido ao cliente.',
                        ),
                        value: _produtoVenda,
                        onChanged: (valor) =>
                            setState(() => _produtoVenda = valor),
                      ),
                      const SizedBox(height: 8),
                      DropdownButtonFormField<String>(
                        initialValue: _situacao,
                        decoration: const InputDecoration(
                          labelText: 'Situação',
                          border: OutlineInputBorder(),
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: 'ATIVO',
                            child: Text('Ativo'),
                          ),
                          DropdownMenuItem(
                            value: 'INATIVO',
                            child: Text('Inativo'),
                          ),
                        ],
                        onChanged: (v) =>
                            setState(() => _situacao = v ?? 'ATIVO'),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'O preço padrão é apenas uma sugestão. O preço, a promoção e o cashback definidos no cardápio são os que valem para venda.',
                        style: TextStyle(color: ClubbarColors.textoSecundario),
                      ),
                      if (widget.item != null) ...[
                        const SizedBox(height: 16),
                        Text(
                          'Produto #${widget.item!['produto_id']} • Organização #${widget.organizacaoId}',
                          style: const TextStyle(
                            color: ClubbarColors.textoSecundario,
                          ),
                        ),
                        Text(
                          'Criado em: ${_dataRegistro(widget.item!['dtcriacao'])}',
                          style: const TextStyle(
                            color: ClubbarColors.textoSecundario,
                          ),
                        ),
                        Text(
                          'Atualizado em: ${_dataRegistro(widget.item!['dtultatu'])}',
                          style: const TextStyle(
                            color: ClubbarColors.textoSecundario,
                          ),
                        ),
                      ],
                      const SizedBox(height: 80),
                    ],
                  ),
                ),
        ),
      ],
    ),
    bottomNavigationBar: ClubbarActionBar(
      actions: [
        FilledButton.icon(
          onPressed: _salvando || _carregando ? null : _salvar,
          icon: _salvando
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.save_outlined),
          label: Text(
            widget.item == null ? 'Adicionar produto' : 'Salvar alterações',
          ),
        ),
      ],
    ),
  );
}
