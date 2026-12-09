import 'dart:convert';

import 'package:flutter/material.dart';
import '../../core/services/api_service.dart';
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
  bool _carregando = true;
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
    try {
      final itens = _dados(await ApiService.get(_base)) as List;
      if (mounted)
        setState(() {
          _itens = itens
              .map((e) => Map<String, dynamic>.from(e as Map))
              .where((e) => e['produto_venda'] == false)
              .toList();
          _carregando = false;
        });
    } catch (e) {
      if (mounted) setState(() => _carregando = false);
      _erro(e);
    }
  }

  Future<void> _editar([Map<String, dynamic>? item]) async {
    final nome = TextEditingController(
      text: item?['nmproduto']?.toString() ?? '',
    );
    final unidade = TextEditingController(
      text: item?['unidade_medida']?.toString() ?? '',
    );
    final preco = TextEditingController(
      text: item == null ? '' : '${item['vrprecopadrao']}'.replaceAll('.', ','),
    );
    final form = GlobalKey<FormState>();
    final dados = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialog) => AlertDialog(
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
                    decoration: const InputDecoration(
                      labelText: 'Nome',
                      hintText: 'Ex.: Cebola',
                    ),
                    validator: (v) =>
                        (v?.trim().length ?? 0) < 2 ? 'Informe o nome.' : null,
                  ),
                  TextFormField(
                    controller: unidade,
                    maxLength: 30,
                    decoration: const InputDecoration(
                      labelText: 'Unidade de medida',
                      hintText: 'Ex.: kg, g, litro ou unidade',
                    ),
                    validator: (v) => (v?.trim().isEmpty ?? true)
                        ? 'Informe a unidade.'
                        : null,
                  ),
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
            onPressed: () {
              if (!form.currentState!.validate()) return;
              Navigator.pop(dialog, {
                'nmproduto': nome.text.trim(),
                'unidade_medida': unidade.text.trim(),
                'vrprecopadrao': preco.text.trim().replaceAll(',', '.'),
                'produto_venda': false,
                'sitproduto': item?['sitproduto'] ?? 'ATIVO',
                'dsproduto': item?['dsproduto'],
                'skuproduto': item?['skuproduto'],
                'urlfotoproduto': item?['urlfotoproduto'],
              });
            },
            child: const Text('Salvar'),
          ),
        ],
      ),
    );
    nome.dispose();
    unidade.dispose();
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

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: const ClubbarAppBar(mostrarVoltar: true),
    body: Column(
      children: [
        ClubbarPageHeader(
          titulo: 'Matérias-primas',
          subtitulo: 'Ingredientes utilizados nas receitas',
        ),
        Expanded(
          child: _carregando
              ? const Center(child: CircularProgressIndicator())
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
                        trailing: const Icon(Icons.edit_outlined),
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
              onPressed: _editar,
              icon: const Icon(Icons.add),
              label: const Text('Adicionar matéria-prima'),
            ),
          ),
        ),
      ],
    ),
  );
}
