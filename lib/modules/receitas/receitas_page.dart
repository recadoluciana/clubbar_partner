import 'dart:convert';

import 'package:flutter/material.dart';
import '../../core/services/api_service.dart';
import '../../core/widgets/clubbar_app_bar.dart';
import '../../core/widgets/clubbar_page_header.dart';

class ReceitasPage extends StatefulWidget {
  final int organizacaoId;
  const ReceitasPage({super.key, required this.organizacaoId});

  @override
  State<ReceitasPage> createState() => _ReceitasPageState();
}

class _ReceitasPageState extends State<ReceitasPage> {
  List<Map<String, dynamic>> _itens = [];
  final List<Map<String, dynamic>> _caminho = [];
  bool _carregando = true;
  String get _base => '/organizacoes/${widget.organizacaoId}/receitas';
  int? get _paiId =>
      _caminho.isEmpty ? null : _caminho.last['receita_id'] as int;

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
        'pai_id': item?['pai_id'] ?? _paiId,
      };
      final resp = item == null
          ? await ApiService.post(_base, dados)
          : await ApiService.put('$_base/${item['receita_id']}', dados);
      _resposta(resp);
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
      await _carregar();
    } catch (e) {
      _erro(e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final atuais = _itens.where((e) => e['pai_id'] == _paiId).toList();
    return Scaffold(
      appBar: const ClubbarAppBar(mostrarVoltar: true),
      body: Column(
        children: [
          ClubbarPageHeader(
            titulo: 'Receitas',
            subtitulo: _caminho.isEmpty
                ? 'Organize suas receitas'
                : _caminho.map((e) => e['nome']).join(' / '),
          ),
          if (_caminho.isNotEmpty)
            ListTile(
              leading: const Icon(Icons.arrow_back),
              title: const Text('Voltar um nível'),
              onTap: () => setState(() => _caminho.removeLast()),
            ),
          Expanded(
            child: _carregando
                ? const Center(child: CircularProgressIndicator())
                : atuais.isEmpty
                ? const Center(
                    child: Text('Nenhum grupo ou receita neste nível.'),
                  )
                : ListView.builder(
                    itemCount: atuais.length,
                    itemBuilder: (context, index) {
                      final item = atuais[index];
                      final grupo = item['tipo'] == 'GRUPO';
                      return Card(
                        child: ListTile(
                          leading: Icon(
                            grupo
                                ? Icons.folder_outlined
                                : Icons.restaurant_menu,
                          ),
                          title: Text('${item['nome']}'),
                          subtitle: Text(grupo ? 'Grupo' : 'Receita'),
                          onTap: () async {
                            if (grupo) {
                              setState(() => _caminho.add(item));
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
                          trailing: PopupMenuButton<String>(
                            onSelected: (acao) {
                              if (acao == 'editar')
                                _editar(item: item, tipo: '${item['tipo']}');
                              if (acao == 'excluir') _excluir(item);
                            },
                            itemBuilder: (_) => const [
                              PopupMenuItem(
                                value: 'editar',
                                child: Text('Renomear'),
                              ),
                              PopupMenuItem(
                                value: 'excluir',
                                child: Text('Excluir'),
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
              child: Wrap(
                spacing: 12,
                children: [
                  OutlinedButton.icon(
                    onPressed: () => _editar(tipo: 'GRUPO'),
                    icon: const Icon(Icons.create_new_folder_outlined),
                    label: const Text('Adicionar grupo'),
                  ),
                  FilledButton.icon(
                    onPressed: () => _editar(tipo: 'RECEITA'),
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
  bool _carregando = true;
  String get _base =>
      '/organizacoes/${widget.organizacaoId}/receitas/${widget.receita['receita_id']}/ingredientes';
  @override
  void initState() {
    super.initState();
    _carregar();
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

  Future<void> _carregar() async {
    try {
      final dados = await Future.wait([
        ApiService.get(_base),
        ApiService.get('/organizacoes/${widget.organizacaoId}/produtos'),
      ]);
      final itens = _resposta(dados[0]) as List;
      final produtos = _resposta(dados[1]) as List;
      if (mounted)
        setState(() {
          _ingredientes = itens
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();
          _produtos = produtos
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();
          _carregando = false;
        });
    } catch (e) {
      if (mounted) setState(() => _carregando = false);
      _erro(e);
    }
  }

  Future<void> _adicionar({Map<String, dynamic>? item}) async {
    String tipo = item != null && item['subreceita_id'] != null
        ? 'receita'
        : 'produto';
    int? selecionado = item == null
        ? null
        : (item['produto_id'] ?? item['subreceita_id']) as int;
    final quantidade = TextEditingController(
      text: item == null ? '' : '${item['quantidade']}',
    );
    final unidade = TextEditingController(
      text: item == null ? '' : '${item['unidade']}',
    );
    final dados = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (context, atualizar) {
          final opcoes = tipo == 'produto'
              ? _produtos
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
                      }),
                    ),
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
                      onChanged: (v) => atualizar(() => selecionado = v),
                    ),
                    TextField(
                      controller: quantidade,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Quantidade',
                      ),
                    ),
                    TextField(
                      controller: unidade,
                      maxLength: 30,
                      decoration: const InputDecoration(
                        labelText: 'Unidade de medida',
                        hintText: 'Ex.: g, kg, ml, unidade',
                      ),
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
                      q <= 0 ||
                      unidade.text.trim().isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Selecione o item e informe quantidade e unidade.',
                        ),
                      ),
                    );
                    return;
                  }
                  Navigator.pop(dialog, {
                    tipo == 'produto' ? 'produto_id' : 'subreceita_id':
                        selecionado,
                    'quantidade': quantidade.text.trim().replaceAll(',', '.'),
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
              : _ingredientes.isEmpty
              ? const Center(
                  child: Text('Esta receita ainda não possui ingredientes.'),
                )
              : ListView.builder(
                  itemCount: _ingredientes.length,
                  itemBuilder: (context, i) {
                    final item = _ingredientes[i];
                    return Card(
                      child: ListTile(
                        leading: Icon(
                          item['produto_id'] == null
                              ? Icons.restaurant_menu
                              : Icons.shopping_basket_outlined,
                        ),
                        title: Text('${item['nome']}'),
                        subtitle: Text(
                          '${item['quantidade']} ${item['unidade']} • ${item['produto_id'] == null ? 'Subreceita' : 'Produto'}',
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
