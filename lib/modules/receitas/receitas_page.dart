import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:http_parser/http_parser.dart';
import 'package:mime/mime.dart';
import 'package:printing/printing.dart';
import '../../core/config/api_config.dart';
import '../../core/services/storage_service.dart';
import '../../core/services/http_with_timeout.dart' as http;
import '../../core/services/api_service.dart';
import '../../core/widgets/clubbar_app_bar.dart';
import '../../core/widgets/clubbar_page_header.dart';
import 'materias_primas_page.dart';
import 'quantidade_receita.dart';
import 'relatorio_receita_pdf.dart';

class ReceitasPage extends StatefulWidget {
  final int organizacaoId;
  const ReceitasPage({super.key, required this.organizacaoId});

  @override
  State<ReceitasPage> createState() => _ReceitasPageState();
}

class _ReceitasPageState extends State<ReceitasPage> {
  List<Map<String, dynamic>> _itens = [];
  final Set<int> _expandidos = {};
  int? _grupoSelecionado;
  bool _carregando = true;
  String get _base => '/organizacoes/${widget.organizacaoId}/receitas';

  List<({Map<String, dynamic> item, int nivel})> _nosVisiveis() {
    final porPai = <int?, List<Map<String, dynamic>>>{};
    for (final item in _itens) {
      (porPai[item['pai_id'] as int?] ??= []).add(item);
    }
    final visiveis = <({Map<String, dynamic> item, int nivel})>[];
    final pendentes = <({Map<String, dynamic> item, int nivel})>[
      for (final item in (porPai[null] ?? []).reversed) (item: item, nivel: 0),
    ];
    final visitados = <int>{};
    while (pendentes.isNotEmpty) {
      final no = pendentes.removeLast();
      final id = no.item['receita_id'] as int;
      if (!visitados.add(id)) continue;
      visiveis.add(no);
      if (no.item['tipo'] == 'GRUPO' && _expandidos.contains(id)) {
        for (final filho in (porPai[id] ?? []).reversed) {
          pendentes.add((item: filho, nivel: no.nivel + 1));
        }
      }
    }
    return visiveis;
  }

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  dynamic _resposta(dynamic response) {
    final data = response.body.isEmpty ? null : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
        data is Map
            ? (data['detail'] ?? 'Não foi possível concluir.')
            : 'Não foi possível concluir.',
      );
    }
    return data;
  }

  void _erro(Object e) {
    if (mounted)
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
  }

  Future<void> _carregar() async {
    try {
      final dados = _resposta(await ApiService.get(_base)) as List;
      if (mounted)
        setState(() {
          _itens = dados
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();
          final grupos = _itens
              .where((item) => item['tipo'] == 'GRUPO')
              .map((item) => item['receita_id'] as int)
              .toSet();
          _expandidos.retainAll(grupos);
          if (_grupoSelecionado != null &&
              !grupos.contains(_grupoSelecionado)) {
            _grupoSelecionado = null;
          }
          _carregando = false;
        });
    } catch (e) {
      if (mounted) setState(() => _carregando = false);
      _erro(e);
    }
  }

  Future<void> _editar({
    Map<String, dynamic>? item,
    required String tipo,
    int? paiId,
  }) async {
    final nome = TextEditingController(text: item?['nome'] as String? ?? '');
    final texto = await showDialog<String>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(
          '${item == null ? 'Novo' : 'Editar'} ${tipo == 'GRUPO' ? 'grupo' : 'receita'}',
        ),
        content: TextField(
          controller: nome,
          autofocus: true,
          maxLength: 120,
          decoration: const InputDecoration(labelText: 'Nome'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () {
              if (nome.text.trim().isNotEmpty)
                Navigator.pop(dialog, nome.text.trim());
            },
            child: const Text('Salvar'),
          ),
        ],
      ),
    );
    nome.dispose();
    if (texto == null) return;
    try {
      final dados = {
        'nome': texto,
        'tipo': tipo,
        'pai_id': item == null ? paiId : item['pai_id'],
      };
      final resp = item == null
          ? await ApiService.post(_base, dados)
          : await ApiService.put('$_base/${item['receita_id']}', dados);
      _resposta(resp);
      if (mounted && item == null && paiId != null) {
        setState(() => _expandidos.add(paiId));
      }
      await _carregar();
    } catch (e) {
      _erro(e);
    }
  }

  Future<void> _excluir(Map<String, dynamic> item) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Excluir item?'),
        content: Text('Excluir ${item['nome']}?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Excluir'),
          ),
        ],
      ),
    );
    if (confirmar != true) return;
    try {
      _resposta(await ApiService.delete('$_base/${item['receita_id']}'));
      if (mounted) {
        setState(() {
          _expandidos.remove(item['receita_id']);
          if (_grupoSelecionado == item['receita_id']) _grupoSelecionado = null;
        });
      }
      await _carregar();
    } catch (e) {
      _erro(e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final atuais = _nosVisiveis();
    final grupo = _itens
        .where((e) => e['receita_id'] == _grupoSelecionado)
        .firstOrNull;
    return Scaffold(
      appBar: const ClubbarAppBar(mostrarVoltar: true),
      body: Column(
        children: [
          ClubbarPageHeader(
            titulo: 'Receitas',
            subtitulo: 'Toque em um grupo para abrir seus itens',
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Row(
              children: [
                const Icon(
                  Icons.account_tree_outlined,
                  size: 20,
                  color: Color(0xFF188348),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    grupo == null
                        ? 'Criar na raiz das receitas'
                        : 'Criar em: ${grupo['nome']}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (grupo != null)
                  TextButton(
                    onPressed: () => setState(() => _grupoSelecionado = null),
                    child: const Text('Usar raiz'),
                  ),
              ],
            ),
          ),
          Expanded(
            child: _carregando
                ? const Center(child: CircularProgressIndicator())
                : atuais.isEmpty
                ? const Center(
                    child: Text('Nenhum grupo ou receita cadastrado.'),
                  )
                : ListView.builder(
                    itemCount: atuais.length,
                    itemBuilder: (context, index) {
                      final no = atuais[index];
                      final item = no.item;
                      final grupo = item['tipo'] == 'GRUPO';
                      final id = item['receita_id'] as int;
                      final aberto = _expandidos.contains(id);
                      return Padding(
                        padding: EdgeInsets.only(
                          left: (no.nivel * 18.0).clamp(0, 90),
                          right: 8,
                        ),
                        child: Card(
                          color: grupo && _grupoSelecionado == id
                              ? const Color(0xFFE8F5EC)
                              : null,
                          child: ListTile(
                            leading: Icon(
                              grupo
                                  ? (aberto
                                        ? Icons.folder_open_rounded
                                        : Icons.folder_rounded)
                                  : Icons.restaurant_menu,
                              color: grupo
                                  ? const Color(0xFF188348)
                                  : const Color(0xFFB57A00),
                            ),
                            title: Text('${item['nome']}'),
                            subtitle: Text(
                              grupo
                                  ? (aberto
                                        ? 'Grupo aberto'
                                        : 'Toque para expandir')
                                  : 'Toque para ver ingredientes',
                            ),
                            onTap: () async {
                              if (grupo) {
                                setState(() {
                                  if (aberto) {
                                    _expandidos.remove(id);
                                    _grupoSelecionado = null;
                                  } else {
                                    _expandidos.add(id);
                                    _grupoSelecionado = id;
                                  }
                                });
                                return;
                              }
                              await Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => IngredientesReceitaPage(
                                    organizacaoId: widget.organizacaoId,
                                    receita: item,
                                    receitas: _itens,
                                  ),
                                ),
                              );
                            },
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (grupo)
                                  Icon(
                                    aberto
                                        ? Icons.expand_less
                                        : Icons.expand_more,
                                  ),
                                PopupMenuButton<String>(
                                  onSelected: (acao) {
                                    if (acao == 'editar')
                                      _editar(
                                        item: item,
                                        tipo: '${item['tipo']}',
                                      );
                                    if (acao == 'excluir') _excluir(item);
                                    if (acao == 'grupo')
                                      _editar(tipo: 'GRUPO', paiId: id);
                                    if (acao == 'receita')
                                      _editar(tipo: 'RECEITA', paiId: id);
                                  },
                                  itemBuilder: (_) => [
                                    if (grupo)
                                      const PopupMenuItem(
                                        value: 'grupo',
                                        child: Text('Adicionar grupo aqui'),
                                      ),
                                    if (grupo)
                                      const PopupMenuItem(
                                        value: 'receita',
                                        child: Text('Adicionar receita aqui'),
                                      ),
                                    const PopupMenuItem(
                                      value: 'editar',
                                      child: Text('Renomear'),
                                    ),
                                    const PopupMenuItem(
                                      value: 'excluir',
                                      child: Text('Excluir'),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Wrap(
                spacing: 12,
                children: [
                  OutlinedButton.icon(
                    onPressed: () =>
                        _editar(tipo: 'GRUPO', paiId: _grupoSelecionado),
                    icon: const Icon(Icons.create_new_folder_outlined),
                    label: const Text('Adicionar grupo'),
                  ),
                  FilledButton.icon(
                    onPressed: () =>
                        _editar(tipo: 'RECEITA', paiId: _grupoSelecionado),
                    icon: const Icon(Icons.add),
                    label: const Text('Adicionar receita'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class IngredientesReceitaPage extends StatefulWidget {
  final int organizacaoId;
  final Map<String, dynamic> receita;
  final List<Map<String, dynamic>> receitas;
  const IngredientesReceitaPage({
    super.key,
    required this.organizacaoId,
    required this.receita,
    required this.receitas,
  });
  @override
  State<IngredientesReceitaPage> createState() =>
      _IngredientesReceitaPageState();
}

class _IngredientesReceitaPageState extends State<IngredientesReceitaPage> {
  List<Map<String, dynamic>> _ingredientes = [];
  List<Map<String, dynamic>> _produtos = [];
  List<Map<String, dynamic>> _unidades = [];
  bool _carregando = true;
  bool _salvandoDetalhes = false;
  bool _dadosDisponiveis = false;
  bool _gerandoRelatorio = false;
  final _modo = TextEditingController();
  List<String> _fotos = [];
  String get _receitaBase =>
      '/organizacoes/${widget.organizacaoId}/receitas/${widget.receita['receita_id']}';
  String get _base =>
      '/organizacoes/${widget.organizacaoId}/receitas/${widget.receita['receita_id']}/ingredientes';
  @override
  void initState() {
    super.initState();
    _modo.text = widget.receita['modo_preparo']?.toString() ?? '';
    _fotos = (widget.receita['fotos'] as List? ?? [])
        .map((e) => e.toString())
        .toList();
    _carregar();
  }

  @override
  void dispose() {
    _modo.dispose();
    super.dispose();
  }

  Future<void> _salvarDetalhes() async {
    if (_salvandoDetalhes) return;
    setState(() => _salvandoDetalhes = true);
    try {
      final detalhes =
          _resposta(
                await ApiService.patch(
                  '$_receitaBase/detalhes',
                  body: {'modo_preparo': _modo.text, 'fotos': _fotos},
                ),
              )
              as Map;
      widget.receita['modo_preparo'] = detalhes['modo_preparo'];
      widget.receita['fotos'] = detalhes['fotos'];
      if (mounted)
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Receita salva.')));
    } catch (e) {
      _erro(e);
    } finally {
      if (mounted) setState(() => _salvandoDetalhes = false);
    }
  }

  Future<void> _adicionarFoto() async {
    if (_fotos.length >= 10) {
      _erro('É possível adicionar até 10 fotos.');
      return;
    }
    try {
      final foto = await ImagePicker().pickImage(source: ImageSource.gallery);
      if (foto == null) return;
      final tipo = lookupMimeType(foto.name) ?? 'image/jpeg';
      if (!['image/jpeg', 'image/png', 'image/webp'].contains(tipo))
        throw Exception('Escolha uma imagem JPG, PNG ou WebP.');
      final bytes = await foto.readAsBytes();
      if (bytes.isEmpty || bytes.length > 5 * 1024 * 1024)
        throw Exception('A foto deve ter até 5 MB.');
      final token = await StorageService.getToken();
      final req = http.MultipartRequest(
        'POST',
        Uri.parse(
          '${ApiConfig.baseUrl}/organizacoes/${widget.organizacaoId}/produtos/foto',
        ),
      );
      if (token != null && token.isNotEmpty)
        req.headers['Authorization'] = 'Bearer $token';
      req.files.add(
        http.MultipartFile.fromBytes(
          'foto',
          bytes,
          filename: foto.name,
          contentType: MediaType.parse(tipo),
        ),
      );
      final response = await http.sendMultipart(req);
      final body = await response.stream.bytesToString();
      final data = jsonDecode(body);
      if (response.statusCode < 200 || response.statusCode >= 300)
        throw Exception(data['detail'] ?? 'Não foi possível enviar a foto.');
      if (mounted) setState(() => _fotos.add(data['urlfotoproduto'] as String));
    } catch (e) {
      _erro(e);
    }
  }

  dynamic _resposta(dynamic response) {
    final data = response.body.isEmpty ? null : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300)
      throw Exception(data is Map ? data['detail'] : 'Erro ao carregar dados.');
    return data;
  }

  void _erro(Object e) {
    if (mounted)
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
  }

  double? _numero(dynamic valor) => double.tryParse('${valor ?? ''}'.trim().replaceAll(',', '.'));
  double? _fatorUnidade(String unidade) {
    switch (unidade.trim().toLowerCase()) {
      case 'mg': return 0.000001;
      case 'g': return 0.001;
      case 'kg': return 1;
      case 'ml': return 0.001;
      case 'l': return 1;
      case 'un': case 'm': case 'cm': return 1;
      default: return null;
    }
  }
  double? _custoIngrediente(Map<String, dynamic> item) {
    if (item['produto_id'] == null) return null;
    final produto = _produtos.where((p) => p['produto_id'] == item['produto_id']).firstOrNull;
    if (produto == null) return null;
    final preco = _numero(produto['vrprecopadrao']);
    final quantidade = _numero(item['quantidade']);
    final unidadeProduto = produto['unidade_medida']?.toString() ?? '';
    final unidadeIngrediente = item['unidade']?.toString() ?? '';
    final fatorProduto = _fatorUnidade(unidadeProduto);
    final fatorIngrediente = _fatorUnidade(unidadeIngrediente);
    if (preco == null || quantidade == null || fatorProduto == null || fatorIngrediente == null) return null;
    final peso = ['mg', 'g', 'kg'];
    final volume = ['ml', 'l'];
    final mesmaGrandeza = (peso.contains(unidadeProduto.toLowerCase()) && peso.contains(unidadeIngrediente.toLowerCase())) ||
        (volume.contains(unidadeProduto.toLowerCase()) && volume.contains(unidadeIngrediente.toLowerCase())) ||
        unidadeProduto.toLowerCase() == unidadeIngrediente.toLowerCase();
    return mesmaGrandeza ? preco * quantidade * fatorIngrediente / fatorProduto : null;
  }
  String _reais(double valor) => 'R\$ ${valor.toStringAsFixed(2).replaceAll('.', ',')}';

  Future<void> _imprimirReceita({required bool custos}) async {
    if (_gerandoRelatorio || !_dadosDisponiveis) return;
    setState(() => _gerandoRelatorio = true);
    try {
      Uint8List? imagem;
      var fotoIndisponivel = false;
      if (!custos && _fotos.isNotEmpty) {
        try {
          final resposta = await http.get(Uri.parse(ApiConfig.buildUrl(_fotos.first)));
          if (resposta.statusCode < 200 || resposta.statusCode >= 300 || resposta.bodyBytes.isEmpty) {
            throw Exception('Foto indisponível');
          }
          // O cadastro aceita WebP, que precisa ser convertido para o PDF.
          final codec = await ui.instantiateImageCodec(resposta.bodyBytes);
          try {
            final frame = await codec.getNextFrame();
            try {
              final bytes = await frame.image.toByteData(format: ui.ImageByteFormat.png);
              if (bytes == null) throw Exception('Foto indisponível');
              imagem = bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes);
            } finally {
              frame.image.dispose();
            }
          } finally {
            codec.dispose();
          }
        } catch (_) {
          fotoIndisponivel = true;
        }
      }
      final pdf = await RelatorioReceitaPdf.gerar(
        nome: '${widget.receita['nome'] ?? 'Receita'}',
        modoPreparo: _modo.text,
        ingredientes: _ingredientes,
        produtos: _produtos,
        custoIngrediente: _custoIngrediente,
        custos: custos,
        foto: imagem,
      );
      if (!mounted) return;
      if (fotoIndisponivel) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Não foi possível carregar a foto; a ficha será aberta sem ela.'),
        ));
      }
      await Printing.layoutPdf(
        name: custos ? 'custos-receita.pdf' : 'receita-producao.pdf',
        onLayout: (_) async => pdf,
      );
    } catch (_) {
      _erro('Não foi possível preparar a impressão. Tente novamente.');
    } finally {
      if (mounted) setState(() => _gerandoRelatorio = false);
    }
  }

  Future<void> _carregar() async {
    if (mounted) setState(() { _carregando = true; _dadosDisponiveis = false; });
    try {
      final dados = await Future.wait([
        ApiService.get(_base),
        ApiService.get('/organizacoes/${widget.organizacaoId}/produtos'),
        ApiService.get('/unidades-medida'),
      ]);
      final itens = _resposta(dados[0]) as List;
      final produtos = _resposta(dados[1]) as List;
      final unidades = _resposta(dados[2]) as List;
      if (mounted)
        setState(() {
          _ingredientes = itens
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();
          _produtos = produtos
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();
          _unidades = unidades
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();
          _carregando = false;
          _dadosDisponiveis = true;
        });
    } catch (e) {
      if (mounted) setState(() => _carregando = false);
      _erro(e);
    }
  }

  Future<void> _adicionar({Map<String, dynamic>? item}) async {
    if (_unidades.isEmpty) {
      _erro(
        'Não foi possível carregar as unidades de medida. Atualize a página e tente novamente.',
      );
      return;
    }
    String normalizarUnidade(String valor) {
      final texto = valor.trim().toLowerCase();
      const aliases = {
        'unidade': 'un',
        'unidades': 'un',
        'litro': 'l',
        'litros': 'l',
        'quilo': 'kg',
        'quilos': 'kg',
        'grama': 'g',
        'gramas': 'g',
        'metro': 'm',
        'metros': 'm',
      };
      final codigo = aliases[texto] ?? texto;
      return _unidades.any((u) => u['codigo'] == codigo)
          ? codigo
          : valor.trim();
    }

    final materiasPrimas = _produtos
        .where((produto) => produto['produto_venda'] == false)
        .toList();
    String tipo = item != null && item['subreceita_id'] != null
        ? 'receita'
        : 'produto';
    int? selecionado = item == null
        ? null
        : (item['produto_id'] ?? item['subreceita_id']) as int;
    final produtoAnteriorIndisponivel =
        tipo == 'produto' &&
        selecionado != null &&
        !materiasPrimas.any((produto) => produto['produto_id'] == selecionado);
    if (produtoAnteriorIndisponivel) selecionado = null;
    final quantidade = TextEditingController(
      text: item == null ? '' : formatarQuantidadeReceita(item['quantidade']),
    );
    final unidade = TextEditingController(
      text: item == null ? '' : normalizarUnidade('${item['unidade'] ?? ''}'),
    );
    final dados = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (context, atualizar) {
          final opcoes = tipo == 'produto'
              ? materiasPrimas
              : widget.receitas
                    .where(
                      (e) =>
                          e['tipo'] == 'RECEITA' &&
                          e['receita_id'] != widget.receita['receita_id'],
                    )
                    .toList();
          return AlertDialog(
            title: const Text('Adicionar ingrediente'),
            content: SizedBox(
              width: 480,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DropdownButtonFormField<String>(
                      initialValue: tipo,
                      decoration: const InputDecoration(labelText: 'Tipo'),
                      items: const [
                        DropdownMenuItem(
                          value: 'produto',
                          child: Text('Produto'),
                        ),
                        DropdownMenuItem(
                          value: 'receita',
                          child: Text('Subreceita'),
                        ),
                      ],
                      onChanged: (v) => atualizar(() {
                        tipo = v ?? 'produto';
                        selecionado = null;
                        unidade.clear();
                      }),
                    ),
                    const SizedBox(height: 16),
                    DropdownButtonFormField<int>(
                      key: ValueKey(tipo),
                      initialValue: selecionado,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Selecione o item',
                      ),
                      items: opcoes
                          .map(
                            (e) => DropdownMenuItem<int>(
                              value:
                                  (tipo == 'produto'
                                          ? e['produto_id']
                                          : e['receita_id'])
                                      as int,
                              child: Text(
                                '${tipo == 'produto' ? e['nmproduto'] : e['nome']}',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (v) => atualizar(() {
                        selecionado = v;
                        if (tipo == 'produto' && v != null) {
                          final produto = _produtos
                              .where((p) => p['produto_id'] == v)
                              .firstOrNull;
                          final medida = produto?['unidade_medida']?.toString();
                          unidade.text = normalizarUnidade(medida ?? '');
                        }
                      }),
                    ),
                    if (tipo == 'produto' && produtoAnteriorIndisponivel)
                      const Padding(
                        padding: EdgeInsets.only(top: 8),
                        child: Text(
                          'O produto anteriormente selecionado não é matéria-prima. Selecione uma matéria-prima para salvar a alteração.',
                        ),
                      ),
                    if (tipo == 'produto' && materiasPrimas.isEmpty)
                      const Padding(
                        padding: EdgeInsets.only(top: 8),
                        child: Text(
                          'Cadastre uma matéria-prima para usá-la na receita.',
                        ),
                      ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: quantidade,
                      inputFormatters: [QuantidadeReceitaFormatter()],
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Quantidade',
                        helperText: 'Até 3 casas decimais',
                      ),
                    ),
                    const SizedBox(height: 16),
                    DropdownButtonFormField<String>(
                      key: ValueKey('unidade-${unidade.text}'),
                      initialValue: unidade.text.isEmpty ? null : unidade.text,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Unidade de medida',
                      ),
                      items: [
                        if (unidade.text.isNotEmpty &&
                            !_unidades.any((u) => u['codigo'] == unidade.text))
                          DropdownMenuItem(
                            value: unidade.text,
                            child: Text(
                              '${unidade.text} (cadastrada anteriormente)',
                            ),
                          ),
                        for (final medida in _unidades)
                          DropdownMenuItem(
                            value: medida['codigo'].toString(),
                            child: Text(
                              '${medida['nome']} (${medida['codigo']})',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (valor) =>
                          atualizar(() => unidade.text = valor ?? ''),
                    ),
                    AnimatedBuilder(
                      animation: Listenable.merge([quantidade, unidade]),
                      builder: (context, _) {
                        final valor = formatarQuantidadeComUnidade(
                          quantidade.text,
                          unidade.text,
                        );
                        if (valor ==
                                '${formatarQuantidadeReceita(quantidade.text)} ${unidade.text}' ||
                            unidade.text.trim().toLowerCase() != 'kg') {
                          return const SizedBox.shrink();
                        }
                        return Align(
                          alignment: Alignment.centerLeft,
                          child: Text('Equivale a $valor'),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialog),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: () {
                  final q = double.tryParse(
                    quantidade.text.trim().replaceAll(',', '.'),
                  );
                  if (selecionado == null ||
                      q == null ||
                      !quantidadeReceitaValida(quantidade.text) ||
                      unidade.text.trim().isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Selecione o item e informe quantidade positiva com até 3 casas decimais e unidade.',
                        ),
                      ),
                    );
                    return;
                  }
                  Navigator.pop(dialog, {
                    tipo == 'produto' ? 'produto_id' : 'subreceita_id':
                        selecionado,
                    'quantidade': normalizarQuantidadeReceita(quantidade.text),
                    'unidade': unidade.text.trim(),
                  });
                },
                child: const Text('Adicionar'),
              ),
            ],
          );
        },
      ),
    );
    quantidade.dispose();
    unidade.dispose();
    if (dados == null) return;
    try {
      final response = item == null
          ? await ApiService.post(_base, dados)
          : await ApiService.put('$_base/${item['ingrediente_id']}', dados);
      _resposta(response);
      await _carregar();
    } catch (e) {
      _erro(e);
    }
  }

  Future<void> _remover(Map<String, dynamic> item) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Remover ingrediente?'),
        content: Text('Remover ${item['nome']} desta receita?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Remover'),
          ),
        ],
      ),
    );
    if (confirmar != true) return;
    try {
      _resposta(await ApiService.delete('$_base/${item['ingrediente_id']}'));
      await _carregar();
    } catch (e) {
      _erro(e);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: const ClubbarAppBar(mostrarVoltar: true),
    body: Column(
      children: [
        ClubbarPageHeader(
          titulo: '${widget.receita['nome']}',
          subtitulo: 'Ingredientes e subreceitas',
        ),
        Expanded(
          child: _carregando
              ? const Center(child: CircularProgressIndicator())
              : ListView.builder(
                  itemCount: _ingredientes.length + 1,
                  itemBuilder: (context, i) {
                    if (i == 0)
                      return Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Wrap(
                              spacing: 10,
                              runSpacing: 8,
                              children: [
                                FilledButton.icon(
                                  onPressed: _gerandoRelatorio || !_dadosDisponiveis ? null : () => _imprimirReceita(custos: false),
                                  icon: const Icon(Icons.print_outlined),
                                  label: Text(_gerandoRelatorio ? 'Preparando impressão...' : 'Imprimir receita para produção'),
                                ),
                                OutlinedButton.icon(
                                  onPressed: _gerandoRelatorio || !_dadosDisponiveis ? null : () => _imprimirReceita(custos: true),
                                  icon: const Icon(Icons.request_quote_outlined),
                                  label: const Text('Imprimir custo da receita'),
                                ),
                              ],
                            ),
                            const SizedBox(height: 20),
                            Text(
                              'Fotos da receita',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 10,
                              runSpacing: 10,
                              children: [
                                for (var n = 0; n < _fotos.length; n++)
                                  Stack(
                                    children: [
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(8),
                                        child: Image.network(
                                          ApiConfig.buildUrl(_fotos[n]),
                                          width: 100,
                                          height: 100,
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, _, _) =>
                                              const SizedBox(
                                                width: 100,
                                                height: 100,
                                                child: Icon(
                                                  Icons.broken_image_outlined,
                                                ),
                                              ),
                                        ),
                                      ),
                                      Positioned(
                                        right: 0,
                                        top: 0,
                                        child: IconButton.filledTonal(
                                          tooltip: 'Remover foto',
                                          onPressed: () => setState(
                                            () => _fotos.removeAt(n),
                                          ),
                                          icon: const Icon(
                                            Icons.close,
                                            size: 18,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                OutlinedButton.icon(
                                  onPressed: _salvandoDetalhes
                                      ? null
                                      : _adicionarFoto,
                                  icon: const Icon(Icons.add_a_photo_outlined),
                                  label: const Text('Adicionar foto'),
                                ),
                              ],
                            ),
                            const SizedBox(height: 20),
                            TextField(
                              controller: _modo,
                              minLines: 4,
                              maxLines: 12,
                              maxLength: 20000,
                              decoration: const InputDecoration(
                                labelText: 'Modo de preparo',
                                hintText: 'Descreva como preparar a receita',
                                border: OutlineInputBorder(),
                                alignLabelWithHint: true,
                              ),
                            ),
                            const Text(
                              'Salve para guardar as fotos e o modo de preparo.',
                            ),
                            Align(
                              alignment: Alignment.centerRight,
                              child: FilledButton.icon(
                                onPressed: _salvandoDetalhes
                                    ? null
                                    : _salvarDetalhes,
                                icon: const Icon(Icons.save_outlined),
                                label: Text(
                                  _salvandoDetalhes
                                      ? 'Salvando...'
                                      : 'Salvar fotos e preparo',
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),
                            Text(
                              'Ingredientes e subreceitas',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            if (_ingredientes.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Card(
                                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                                child: ListTile(
                                  leading: const Icon(Icons.calculate_outlined),
                                  title: Text(_ingredientes.any((item) => _custoIngrediente(item) == null)
                                      ? 'Custo parcial da receita'
                                      : 'Total gasto para fazer a receita'),
                                  subtitle: Text(_ingredientes.any((item) => _custoIngrediente(item) == null)
                                      ? 'Alguns ingredientes ou subreceitas não foram calculados.'
                                      : 'Calculado pelo preço das matérias-primas'),
                                  trailing: Text(
                                    _reais(_ingredientes.fold<double>(
                                      0,
                                      (total, item) => total + (_custoIngrediente(item) ?? 0),
                                    )),
                                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                            Align(
                              alignment: Alignment.centerLeft,
                              child: TextButton.icon(
                                onPressed: () async {
                                  await Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => MateriasPrimasPage(
                                        organizacaoId: widget.organizacaoId,
                                      ),
                                    ),
                                  );
                                  if (mounted) await _carregar();
                                },
                                icon: const Icon(
                                  Icons.shopping_basket_outlined,
                                ),
                                label: const Text('Cadastrar matéria-prima'),
                              ),
                            ),
                            if (_ingredientes.isEmpty)
                              const Padding(
                                padding: EdgeInsets.symmetric(vertical: 12),
                                child: Text('Nenhum ingrediente cadastrado.'),
                              ),
                          ],
                        ),
                      );
                    final item = _ingredientes[i - 1];
                    final produto = item['produto_id'] == null
                        ? null
                        : _produtos
                              .where((p) => p['produto_id'] == item['produto_id'])
                              .firstOrNull;
                    final custo = _custoIngrediente(item);
                    return Card(
                      child: ListTile(
                        leading: Icon(
                          item['produto_id'] == null
                              ? Icons.restaurant_menu
                              : Icons.shopping_basket_outlined,
                        ),
                        title: Text('${item['nome']}'),
                        subtitle: Text(
                          '${formatarQuantidadeComUnidade(item['quantidade'], '${item['unidade']}')} • ${item['produto_id'] == null ? 'Subreceita' : 'Produto'}'
                          '${produto == null ? '' : '\nPreço: ${_reais(_numero(produto['vrprecopadrao']) ?? 0)} / ${produto['unidade_medida'] ?? 'unidade'}'}'
                          '${custo == null ? '' : '\nCusto utilizado: ${_reais(custo)}'}',
                        ),
                        onTap: item['subreceita_id'] == null
                            ? null
                            : () async {
                                final subreceita = widget.receitas
                                    .where(
                                      (r) =>
                                          r['receita_id'] ==
                                          item['subreceita_id'],
                                    )
                                    .firstOrNull;
                                if (subreceita != null)
                                  await Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => IngredientesReceitaPage(
                                        organizacaoId: widget.organizacaoId,
                                        receita: subreceita,
                                        receitas: widget.receitas,
                                      ),
                                    ),
                                  );
                              },
                        trailing: PopupMenuButton<String>(
                          onSelected: (acao) {
                            if (acao == 'editar') _adicionar(item: item);
                            if (acao == 'remover') _remover(item);
                          },
                          itemBuilder: (_) => const [
                            PopupMenuItem(
                              value: 'editar',
                              child: Text('Editar'),
                            ),
                            PopupMenuItem(
                              value: 'remover',
                              child: Text('Remover'),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: FilledButton.icon(
              onPressed: _adicionar,
              icon: const Icon(Icons.add),
              label: const Text('Adicionar ingrediente'),
            ),
          ),
        ),
      ],
    ),
  );
}
