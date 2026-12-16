import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

import '../../core/config/api_config.dart';
import '../../core/theme/clubbar_colors.dart';
import '../../core/utils/horario_brasil.dart';
import '../../core/utils/text_normalizer.dart';

typedef DadosDestaque = ({Map<String, dynamic> campanha, String? arquivo, Uint8List? bytes});

class DestaqueProdutosDialog extends StatefulWidget {
  const DestaqueProdutosDialog({
    super.key,
    required this.inicial,
    required this.produtos,
    required this.cardapios,
    required this.consultarVersao,
  });

  final Map<String, dynamic> inicial;
  final List<Map<String, dynamic>> produtos;
  final List<Map<String, dynamic>> cardapios;
  final Future<Map<String, dynamic>> Function(int id) consultarVersao;

  @override
  State<DestaqueProdutosDialog> createState() => _DestaqueProdutosDialogState();
}

class _DestaqueProdutosDialogState extends State<DestaqueProdutosDialog> {
  final _busca = TextEditingController();
  final _focoBusca = FocusNode();
  final _topoBusca = GlobalKey();
  final _nome = TextEditingController();
  final _validade = TextEditingController();
  final _selecionados = <int>{};
  final _precos = <int, String>{};
  late final bool _temPrecosProprios;
  late DateTime _inicio;
  DateTime? _fim;
  int? _cardapio;
  String? _url;
  String? _arquivo;
  Uint8List? _bytes;
  String? _aviso;
  bool _carregandoCategoria = false;
  bool _incluindoProdutos = false;

  @override
  void initState() {
    super.initState();
    final dados = widget.inicial;
    _nome.text = '${dados['nome'] ?? ''}';
    _validade.text = '${dados['validade_ticket_dias'] ?? ''}';
    _inicio = HorarioBrasil.deTextoBrasil(dados['inicio']) ?? HorarioBrasil.agora();
    _fim = HorarioBrasil.deTextoBrasil(dados['fim']);
    _cardapio = int.tryParse('${dados['cardapio_id']}');
    _url = dados['urlimagem']?.toString();
    _arquivo = (dados['imagem'] as XFile?)?.name;
    _bytes = dados['imagem_bytes'] as Uint8List?;
    for (final item in dados['itens'] as List? ?? const []) {
      final id = int.parse('${item['produto_id']}');
      _selecionados.add(id);
      if (item['preco_promocional'] != null) {
        _precos[id] = '${item['preco_promocional']}';
      }
    }
    _temPrecosProprios = _precos.isNotEmpty;
  }

  @override
  void dispose() {
    _nome.dispose();
    _validade.dispose();
    _busca.dispose();
    _focoBusca.dispose();
    super.dispose();
  }

  void _avisar(String texto) => setState(() => _aviso = texto);

  void _mostrarResultados() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final topo = _topoBusca.currentContext;
      if (topo != null) Scrollable.ensureVisible(topo);
    });
  }

  void _salvar() {
    final textoValidade = _validade.text.trim();
    final diasValidade = int.tryParse(textoValidade);
    if (textoValidade.isNotEmpty && (diasValidade == null || diasValidade < 1 || diasValidade > 36500)) {
      return _avisar('Informe uma validade entre 1 e 36500 dias.');
    }
    if (_nome.text.trim().length < 2) {
      return _avisar('Informe o nome da campanha.');
    }
    if (_fim != null && !_fim!.isAfter(_inicio)) {
      return _avisar('O término deve ser posterior ao início.');
    }
    if (_selecionados.isEmpty) {
      return _avisar('Selecione pelo menos um produto.');
    }
    final itens = <Map<String, dynamic>>[];
    for (final id in _selecionados) {
      final texto = (_precos[id] ?? '').trim().replaceAll(',', '.');
      final valor = double.tryParse(texto);
      if (texto.isNotEmpty && (valor == null || !valor.isFinite || valor <= 0)) {
        final produto = widget.produtos.firstWhere((p) => '${p['produto_id']}' == '$id');
        _busca.text = '${produto['nmproduto']}';
        _incluindoProdutos = true;
        _mostrarResultados();
        return _avisar('Informe um preço válido para ${produto['nmproduto']}.');
      }
      itens.add({'produto_id': id, 'preco_promocional': valor});
    }
    Navigator.pop<DadosDestaque>(context, (
      arquivo: _arquivo,
      bytes: _bytes,
      campanha: <String, dynamic>{
        'nome': _nome.text.trim(),
        'cardapio_id': _cardapio,
        'urlimagem': _url,
        'inicio': _inicio.toIso8601String(),
        'fim': _fim?.toIso8601String(),
        'validade_ticket_dias': diasValidade,
        'situacao': widget.inicial['situacao'] ?? 'ATIVA',
        'itens': itens,
      },
    ));
  }

  Future<void> _imagem() async {
    final foto = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (foto == null || !mounted) return;
    final bytes = await foto.readAsBytes();
    if (!mounted) return;
    if (bytes.length > 1024 * 1024) return _avisar('Selecione uma imagem de até 1 MB.');
    setState(() {
      _arquivo = foto.name;
      _bytes = bytes;
      _aviso = null;
    });
  }

  Future<void> _data(bool inicio) async {
    final valor = inicio ? _inicio : _fim ?? _inicio;
    final dia = await showDatePicker(
      context: context,
      initialDate: valor,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (dia == null || !mounted) return;
    final hora = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(valor));
    if (hora == null || !mounted) return;
    final data = DateTime(dia.year, dia.month, dia.day, hora.hour, hora.minute);
    setState(() {
      if (inicio) {
        _inicio = data;
      } else {
        _fim = data;
      }
      _aviso = null;
    });
  }

  Future<Map?> _escolher(String titulo, List opcoes, String campo) => showDialog<Map>(
    context: context,
    builder: (c) => SimpleDialog(
      title: Text(titulo),
      children: [
        for (final item in opcoes)
          SimpleDialogOption(
            onPressed: () => Navigator.pop(c, item),
            child: Text('${item[campo]}'),
          ),
      ],
    ),
  );

  Future<void> _categoria() async {
    final disponiveis = widget.cardapios
        .where(
          (m) => (m['versoes'] as List? ?? const []).any((v) => v['statusversao'] == 'PUBLICADA'),
        )
        .toList();
    if (disponiveis.isEmpty) return _avisar('Não há cardápios publicados para selecionar.');
    final escolhido = await _escolher('Escolha o cardápio', disponiveis, 'nmcardapio');
    if (escolhido == null || !mounted) return;
    setState(() => _carregandoCategoria = true);
    try {
      final versao = (escolhido['versoes'] as List).firstWhere(
        (v) => v['statusversao'] == 'PUBLICADA',
      );
      final dados = await widget.consultarVersao(int.parse('${versao['cardapioversao_id']}'));
      if (!mounted) return;
      final categorias = dados['categorias'] as List? ?? const [];
      if (categorias.isEmpty) return _avisar('Esse cardápio não tem categorias.');
      final categoria = await _escolher('Escolha a categoria', categorias, 'nmcategoria');
      if (categoria == null || !mounted) return;
      final ids = {for (final p in widget.produtos) int.parse('${p['produto_id']}')};
      setState(() {
        for (final item in categoria['itens'] as List? ?? const []) {
          final id = int.tryParse('${item['produto_id']}');
          if (id != null && ids.contains(id)) _selecionados.add(id);
        }
        _aviso = null;
      });
    } catch (_) {
      if (mounted) _avisar('Não foi possível carregar a categoria.');
    } finally {
      if (mounted) setState(() => _carregandoCategoria = false);
    }
  }

  Widget _campoData(bool inicio) {
    final data = inicio ? _inicio : _fim;
    return InkWell(
      onTap: () => _data(inicio),
      borderRadius: BorderRadius.circular(12),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: inicio ? 'Início' : 'Término (opcional)',
          prefixIcon: const Icon(Icons.calendar_today_outlined, size: 19),
          suffixIcon: !inicio && _fim != null
              ? IconButton(
                  tooltip: 'Remover término',
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: () => setState(() => _fim = null),
                )
              : null,
        ),
        child: Text(data == null ? 'Sem término' : DateFormat('dd/MM/yyyy  HH:mm').format(data)),
      ),
    );
  }

  Widget _campos() {
    final temImagem = _bytes != null || (_url?.isNotEmpty ?? false);
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          Text(
            'Dados da campanha',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
          ),
          TextField(
            controller: _nome,
            decoration: const InputDecoration(labelText: 'Nome da campanha'),
          ),
          DropdownButtonFormField<int?>(
            initialValue: _cardapio,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Cardápio'),
            items: [
              const DropdownMenuItem(value: null, child: Text('Todos os cardápios')),
              for (final m in widget.cardapios)
                DropdownMenuItem(
                  value: int.tryParse('${m['cardapio_id']}'),
                  child: Text('${m['nmcardapio']}', overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: (valor) => setState(() => _cardapio = valor),
          ),
          _campoData(true),
          _campoData(false),
          TextField(
            controller: _validade,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Validade do QR Code (dias)',
              helperText: 'Em branco, usa a validade do estabelecimento.',
              helperMaxLines: 2,
            ),
          ),
          if (temImagem)
            _bytes != null
                ? Image.memory(_bytes!, height: 90)
                : Image.network(
                    ApiConfig.buildUrl(_url!),
                    height: 90,
                    errorBuilder: (_, _, _) => const Icon(Icons.broken_image_outlined),
                  ),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _imagem,
                  style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
                  icon: const Icon(Icons.add_photo_alternate_outlined),
                  label: Text(
                    temImagem ? 'Alterar imagem' : 'Selecionar imagem da campanha',
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
              if (temImagem)
                IconButton(
                  tooltip: 'Remover imagem',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => setState(() {
                    _arquivo = null;
                    _bytes = null;
                    _url = null;
                  }),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _produto(Map<String, dynamic> produto) {
    final id = int.parse('${produto['produto_id']}');
    final marcado = _selecionados.contains(id);
    return Material(
      key: ValueKey(id),
      color: marcado ? ClubbarColors.primariaClaro : Colors.white,
      child: Column(
        children: [
          CheckboxListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 16),
            controlAffinity: ListTileControlAffinity.leading,
            value: marcado,
            title: Text(
              '${produto['nmproduto']}',
              style: TextStyle(
                fontSize: 14,
                fontWeight: marcado ? FontWeight.w600 : FontWeight.normal,
              ),
            ),
            onChanged: (valor) => setState(() {
              if (valor == true) {
                _selecionados.add(id);
              } else {
                _selecionados.remove(id);
              }
              _aviso = null;
            }),
          ),
          if (marcado && _temPrecosProprios)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
              child: TextFormField(
                initialValue: _precos[id] ?? '',
                onChanged: (valor) => _precos[id] = valor,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'Preço promocional (opcional)',
                  prefixText: r'R$ ',
                ),
              ),
            ),
          const Divider(height: 1, color: ClubbarColors.divisor),
        ],
      ),
    );
  }

  Widget _produtos(bool compacto) {
    final busca = normalizarTextoBusca(_busca.text);
    final produtos = !_incluindoProdutos
        ? widget.produtos
              .where((p) => _selecionados.contains(int.tryParse('${p['produto_id']}')))
              .toList()
        : busca.isEmpty
        ? widget.produtos
        : widget.produtos
              .where(
                (p) =>
                    normalizarTextoBusca('${p['nmproduto']}').contains(busca) ||
                    '${p['produto_id']}'.contains(busca),
              )
              .toList();
    return CustomScrollView(
      primary: false,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        if (compacto)
          SliverToBoxAdapter(
            child: ColoredBox(color: const Color(0xFFF6F9F7), child: _campos()),
          ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  children: [
                    Text(
                      _incluindoProdutos ? 'Incluir produtos' : 'Produtos da campanha',
                      style: Theme.of(
                        context,
                      ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    TextButton.icon(
                      onPressed: _carregandoCategoria ? null : _categoria,
                      icon: const Icon(Icons.playlist_add_rounded),
                      label: const Text('Selecionar categoria'),
                    ),
                    TextButton.icon(
                      onPressed: () => setState(() {
                        _incluindoProdutos = !_incluindoProdutos;
                        _busca.clear();
                      }),
                      icon: Icon(_incluindoProdutos ? Icons.check : Icons.add_circle_outline),
                      label: Text(_incluindoProdutos ? 'Concluir seleção' : 'Incluir produto'),
                    ),
                  ],
                ),
                Text(
                  _temPrecosProprios
                      ? 'Deixe o preço em branco para usar o valor do cardápio.'
                      : 'Selecione um ou mais produtos pelo preço do cardápio.',
                  style: Theme.of(
                    context,
                  ).textTheme.bodyMedium?.copyWith(color: ClubbarColors.textoSecundario),
                ),
              ],
            ),
          ),
        ),
        if (_incluindoProdutos)
          PinnedHeaderSliver(
            child: ColoredBox(
              key: _topoBusca,
              color: Colors.white,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                child: TextField(
                  controller: _busca,
                  focusNode: _focoBusca,
                  textInputAction: TextInputAction.search,
                  scrollPadding: const EdgeInsets.only(bottom: 160),
                  onTap: compacto ? _mostrarResultados : null,
                  onChanged: (_) {
                    setState(() {});
                    _mostrarResultados();
                  },
                  decoration: InputDecoration(
                    labelText: 'Pesquisar produto',
                    hintText: 'Nome ou código',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: _busca.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Limpar pesquisa',
                            icon: const Icon(Icons.close_rounded),
                            onPressed: () {
                              setState(_busca.clear);
                              _mostrarResultados();
                            },
                          ),
                  ),
                ),
              ),
            ),
          ),
        if (produtos.isEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Text(
                _incluindoProdutos
                    ? 'Nenhum produto encontrado.'
                    : 'Nenhum produto incluído. Toque em Incluir produto.',
                textAlign: TextAlign.center,
              ),
            ),
          )
        else
          SliverList.builder(
            itemCount: produtos.length,
            itemBuilder: (_, i) => _produto(produtos[i]),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final pequeno = MediaQuery.sizeOf(context).width < 600;
    final tecladoAberto = MediaQuery.viewInsetsOf(context).bottom > 0;
    final total = _selecionados.length;
    return Dialog(
      backgroundColor: Colors.white,
      insetPadding: pequeno ? EdgeInsets.zero : const EdgeInsets.all(24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(pequeno ? 0 : 20)),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: 920,
        height: pequeno ? double.infinity : 624,
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 20, vertical: pequeno ? 12 : 18),
              child: Row(
                children: [
                  const Icon(Icons.collections_outlined, color: ClubbarColors.primaria),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      widget.inicial['grupo_id'] == null
                          ? 'Produtos em promoção'
                          : 'Editar campanha de produtos',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontSize: pequeno ? 18 : 21,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: LayoutBuilder(
                builder: (context, area) {
                  if (area.maxWidth < 740) {
                    if (tecladoAberto && _focoBusca.hasFocus) _mostrarResultados();
                    return _produtos(true);
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        width: 356,
                        child: ColoredBox(
                          color: const Color(0xFFF6F9F7),
                          child: SingleChildScrollView(primary: false, child: _campos()),
                        ),
                      ),
                      const VerticalDivider(width: 1),
                      Expanded(child: _produtos(false)),
                    ],
                  );
                },
              ),
            ),
            const Divider(height: 1),
            if (_aviso != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Text(_aviso!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: pequeno ? 12 : 20, vertical: 10),
              child: OverflowBar(
                alignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    total == 1 ? '1 selecionado' : '$total selecionados',
                    style: const TextStyle(
                      color: ClubbarColors.primariaEscuro,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Cancelar'),
                      ),
                      const SizedBox(width: 6),
                      FilledButton(
                        onPressed: _carregandoCategoria ? null : _salvar,
                        child: const Text('Salvar'),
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
}
