import 'dart:convert';

import 'package:flutter/material.dart';
import '../../core/services/api_service.dart';
import '../../core/repositories/produto_repository.dart';
import '../../core/widgets/clubbar_app_bar.dart';
import '../../core/widgets/clubbar_page_header.dart';

class MateriasPrimasPage extends StatefulWidget {
  final int organizacaoId;
  const MateriasPrimasPage({super.key, required this.organizacaoId});

  @override
  State<MateriasPrimasPage> createState() => _MateriasPrimasPageState();
}

class _MateriasPrimasPageState extends State<MateriasPrimasPage> {
  List<Map<String, dynamic>> _itens = [];
  List<Map<String, dynamic>> _unidades = [];
  bool _carregando = true;
  bool _excluindo = false;
  String? _erroCarregamento;
  String get _base => '/organizacoes/${widget.organizacaoId}/produtos';

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  dynamic _dados(dynamic response) {
    final data = response.body.isEmpty ? null : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
        data is Map ? data['detail'] : 'Não foi possível concluir.',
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
    if (mounted)
      setState(() {
        _carregando = true;
        _erroCarregamento = null;
      });
    try {
      final respostas = await Future.wait([
        ApiService.get(_base),
        ApiService.get('/unidades-medida'),
      ]);
      final itens = _dados(respostas[0]) as List;
      final unidades = _dados(respostas[1]) as List;
      if (mounted)
        setState(() {
          _itens = itens
              .map((e) => Map<String, dynamic>.from(e as Map))
              .where((e) => e['produto_venda'] == false)
              .toList();
          _unidades = unidades
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();
          if (_unidades.isEmpty)
            _erroCarregamento =
                'Nenhuma unidade de medida disponível. Tente novamente mais tarde.';
          _carregando = false;
        });
    } catch (e) {
      if (mounted)
        setState(() {
          _carregando = false;
          _erroCarregamento =
              'Não foi possível carregar as matérias-primas e unidades.';
        });
      _erro(e);
    }
  }

  Future<void> _editar([Map<String, dynamic>? item]) async {
    final nome = TextEditingController(
      text: item?['nmproduto']?.toString() ?? '',
    );
    final descricao = TextEditingController(
      text: item?['dsproduto']?.toString() ?? '',
    );
    final nomeEn = TextEditingController(
      text: item?['nmproduto_en']?.toString() ?? '',
    );
    final descricaoEn = TextEditingController(
      text: item?['dsproduto_en']?.toString() ?? '',
    );
    var traduzindo = false;
    var revisado = false;
    var originalAlterado = false;
    final unidadeAnterior = item?['unidade_medida']?.toString().trim() ?? '';
    final aliases = {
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
    final normalizada =
        aliases[unidadeAnterior.toLowerCase()] ?? unidadeAnterior.toLowerCase();
    final encontrada = _unidades
        .where((u) => u['codigo'] == normalizada)
        .firstOrNull;
    String? unidadeSelecionada = encontrada != null
        ? normalizada
        : (unidadeAnterior.isEmpty ? null : unidadeAnterior);
    final preco = TextEditingController(
      text: item == null ? '' : '${item['vrprecopadrao']}'.replaceAll('.', ','),
    );
    final form = GlobalKey<FormState>();
    final dados = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (dialog, atualizarDialogo) => AlertDialog(
          title: Text(
            item == null ? 'Nova matéria-prima' : 'Editar matéria-prima',
          ),
          content: SizedBox(
            width: 420,
            child: Form(
              key: form,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextFormField(
                      controller: nome,
                      autofocus: true,
                      maxLength: 100,
                      onChanged: (_) {
                        originalAlterado = true;
                        revisado = false;
                      },
                      decoration: const InputDecoration(
                        labelText: 'Nome',
                        hintText: 'Ex.: Cebola',
                      ),
                      validator: (v) => (v?.trim().length ?? 0) < 2
                          ? 'Informe o nome.'
                          : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: descricao,
                      maxLines: 2,
                      onChanged: (_) {
                        originalAlterado = true;
                        revisado = false;
                      },
                      decoration: const InputDecoration(
                        labelText: 'Descrição (opcional)',
                      ),
                    ),
                    TextButton.icon(
                      onPressed: traduzindo
                          ? null
                          : () async {
                              final nomeOriginal = nome.text.trim();
                              final descricaoOriginal = descricao.text.trim();
                              if (nomeOriginal.isEmpty) {
                                _erro('Informe o nome antes de traduzir.');
                                return;
                              }
                              atualizarDialogo(() => traduzindo = true);
                              try {
                                final traducao = await ProdutoRepository()
                                    .traduzir(
                                      organizacaoId: widget.organizacaoId,
                                      nome: nomeOriginal,
                                      descricao: descricaoOriginal,
                                    );
                                if (!dialog.mounted) return;
                                if (nome.text.trim() != nomeOriginal ||
                                    descricao.text.trim() !=
                                        descricaoOriginal) {
                                  _erro(
                                    'A matéria-prima mudou durante a tradução. Tente novamente.',
                                  );
                                  return;
                                }
                                nomeEn.text =
                                    '${traducao['nmproduto_en'] ?? ''}';
                                descricaoEn.text =
                                    '${traducao['dsproduto_en'] ?? ''}';
                                revisado = true;
                                originalAlterado = false;
                              } catch (e) {
                                _erro(e);
                              } finally {
                                if (dialog.mounted)
                                  atualizarDialogo(() => traduzindo = false);
                              }
                            },
                      icon: const Icon(Icons.translate),
                      label: Text(
                        traduzindo
                            ? 'Traduzindo...'
                            : 'Traduzir automaticamente',
                      ),
                    ),
                    TextFormField(
                      controller: nomeEn,
                      maxLength: 200,
                      onChanged: (_) => revisado = true,
                      decoration: const InputDecoration(
                        labelText: 'Nome em inglês',
                      ),
                    ),
                    TextFormField(
                      controller: descricaoEn,
                      maxLines: 2,
                      maxLength: 500,
                      onChanged: (_) => revisado = true,
                      decoration: const InputDecoration(
                        labelText: 'Descrição em inglês',
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: unidadeSelecionada,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Unidade de medida',
                      ),
                      items: [
                        if (encontrada == null && unidadeAnterior.isNotEmpty)
                          DropdownMenuItem(
                            value: unidadeAnterior,
                            child: Text(
                              '$unidadeAnterior (cadastrada anteriormente)',
                            ),
                          ),
                        for (final unidade in _unidades)
                          DropdownMenuItem(
                            value: unidade['codigo'].toString(),
                            child: Text(
                              '${unidade['nome']} (${unidade['codigo']})',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (v) => unidadeSelecionada = v,
                      validator: (v) => v == null || v.isEmpty
                          ? 'Selecione a unidade.'
                          : null,
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: preco,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Preço (R\$)',
                        helperText: 'Preço por unidade de medida informada',
                      ),
                      validator: (v) {
                        final n = double.tryParse(
                          (v ?? '').trim().replaceAll(',', '.'),
                        );
                        return n == null || !n.isFinite || n < 0
                            ? 'Informe um preço válido.'
                            : null;
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: traduzindo
                  ? null
                  : () async {
                      if (!form.currentState!.validate()) return;
                      if (nomeEn.text.trim().isEmpty ||
                          (originalAlterado && !revisado)) {
                        atualizarDialogo(() => traduzindo = true);
                        final nomeOriginal = nome.text.trim();
                        final descricaoOriginal = descricao.text.trim();
                        try {
                          final traducao = await ProdutoRepository().traduzir(
                            organizacaoId: widget.organizacaoId,
                            nome: nomeOriginal,
                            descricao: descricaoOriginal,
                          );
                          if (!dialog.mounted) return;
                          if (nome.text.trim() != nomeOriginal ||
                              descricao.text.trim() != descricaoOriginal) {
                            _erro(
                              'A matéria-prima mudou durante a tradução. Tente salvar novamente.',
                            );
                            return;
                          }
                          nomeEn.text = '${traducao['nmproduto_en'] ?? ''}';
                          descricaoEn.text =
                              '${traducao['dsproduto_en'] ?? ''}';
                        } catch (_) {
                          if (!dialog.mounted) return;
                          if (originalAlterado) {
                            nomeEn.clear();
                            descricaoEn.clear();
                          }
                          _erro(
                            'Não foi possível traduzir automaticamente. Você pode revisar a tradução depois.',
                          );
                        } finally {
                          if (dialog.mounted)
                            atualizarDialogo(() => traduzindo = false);
                        }
                      }
                      if (!dialog.mounted) return;
                      Navigator.pop(dialog, {
                        'nmproduto': nome.text.trim(),
                        'unidade_medida': unidadeSelecionada,
                        'vrprecopadrao': preco.text.trim().replaceAll(',', '.'),
                        'produto_venda': false,
                        'sitproduto': item?['sitproduto'] ?? 'ATIVO',
                        'dsproduto': descricao.text.trim().isEmpty
                            ? null
                            : descricao.text.trim(),
                        'nmproduto_en': nomeEn.text.trim().isEmpty
                            ? null
                            : nomeEn.text.trim(),
                        'dsproduto_en': descricaoEn.text.trim().isEmpty
                            ? null
                            : descricaoEn.text.trim(),
                        'skuproduto': item?['skuproduto'],
                        'urlfotoproduto': item?['urlfotoproduto'],
                      });
                    },
              child: const Text('Salvar'),
            ),
          ],
        ),
      ),
    );
    nome.dispose();
    descricao.dispose();
    nomeEn.dispose();
    descricaoEn.dispose();
    preco.dispose();
    if (dados == null) return;
    try {
      _dados(
        item == null
            ? await ApiService.post(_base, dados)
            : await ApiService.put('$_base/${item['produto_id']}', dados),
      );
      await _carregar();
    } catch (e) {
      _erro(e);
    }
  }

  Future<void> _excluir(Map<String, dynamic> item) async {
    if (_excluindo) return;
    setState(() => _excluindo = true);
    try {
      final receitas =
          _dados(
                await ApiService.get(
                  '/organizacoes/${widget.organizacaoId}/materias-primas/${item['produto_id']}/receitas',
                ),
              )
              as List;
      if (!mounted) return;
      if (receitas.isNotEmpty) {
        await showDialog<void>(
          context: context,
          builder: (dialog) => AlertDialog(
            title: const Text('Matéria-prima em uso'),
            content: SingleChildScrollView(
              child: Text(
                '“${item['nmproduto']}” está nas seguintes receitas:\n\n'
                '${receitas.map((r) => '• ${r['nome']}').join('\n')}\n\n'
                'Remova a matéria-prima dessas receitas antes de excluí-la.',
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialog),
                child: const Text('Entendi'),
              ),
            ],
          ),
        );
        return;
      }
      final confirmar = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: const Text('Excluir matéria-prima?'),
          content: Text('Deseja excluir “${item['nmproduto']}”?'),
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
      if (confirmar != true || !mounted) return;
      _dados(await ApiService.delete('/produtos/${item['produto_id']}'));
      await _carregar();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Matéria-prima excluída.')),
        );
      }
    } catch (e) {
      _erro(e);
    } finally {
      if (mounted) setState(() => _excluindo = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: ClubbarAppBar(
      mostrarVoltar: true,
      actions: [
        IconButton(
          tooltip: 'Atualizar',
          onPressed: _carregar,
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: Column(
      children: [
        ClubbarPageHeader(
          titulo: 'Matérias-primas',
          subtitulo: 'Ingredientes utilizados nas receitas',
        ),
        Expanded(
          child: _carregando
              ? const Center(child: CircularProgressIndicator())
              : _erroCarregamento != null
              ? Center(child: Text(_erroCarregamento!))
              : _itens.isEmpty
              ? const Center(child: Text('Nenhuma matéria-prima cadastrada.'))
              : ListView.builder(
                  itemCount: _itens.length,
                  itemBuilder: (context, i) {
                    final item = _itens[i];
                    return Card(
                      child: ListTile(
                        leading: const Icon(Icons.shopping_basket_outlined),
                        title: Text('${item['nmproduto']}'),
                        subtitle: Text(
                          'R\$ ${double.tryParse('${item['vrprecopadrao']}')?.toStringAsFixed(2).replaceAll('.', ',') ?? '0,00'} / ${item['unidade_medida'] ?? 'unidade não informada'}',
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: 'Editar matéria-prima',
                              onPressed: _excluindo
                                  ? null
                                  : () => _editar(item),
                              icon: const Icon(Icons.edit_outlined),
                            ),
                            IconButton(
                              tooltip: 'Excluir matéria-prima',
                              onPressed: _excluindo
                                  ? null
                                  : () => _excluir(item),
                              icon: const Icon(Icons.delete_outline),
                            ),
                          ],
                        ),
                        onTap: () => _editar(item),
                      ),
                    );
                  },
                ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: FilledButton.icon(
              onPressed: _carregando || _erroCarregamento != null
                  ? null
                  : _editar,
              icon: const Icon(Icons.add),
              label: const Text('Adicionar matéria-prima'),
            ),
          ),
        ),
      ],
    ),
  );
}
