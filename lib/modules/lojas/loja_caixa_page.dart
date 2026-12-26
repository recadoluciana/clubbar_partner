import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../../core/services/api_service.dart';
import '../../core/widgets/app_snackbar.dart';
import '../../core/widgets/clubbar_app_bar.dart';

class LojaCaixaPage extends StatefulWidget {
  const LojaCaixaPage({super.key, required this.lojaId});

  final int lojaId;

  @override
  State<LojaCaixaPage> createState() => _LojaCaixaPageState();
}

class _LojaCaixaPageState extends State<LojaCaixaPage> {
  String get _base => '/caixa/lojas/${widget.lojaId}';
  String? _terminal;
  List<Map> _produtos = [];
  bool _ocupado = true;

  Future<dynamic> _dados(Future<http.Response> pedido) async {
    final resposta = await pedido;
    final dynamic dados = jsonDecode(resposta.body);
    if (resposta.statusCode < 200 || resposta.statusCode >= 300) {
      throw Exception(
        dados is Map ? dados['detail'] : 'Não foi possível configurar o caixa.',
      );
    }
    return dados;
  }

  @override
  void initState() {
    super.initState();
    _executar(_carregar);
  }

  Future<void> _carregar() async {
    final dados = await _dados(ApiService.get('$_base/configuracao')) as Map;
    if (!mounted) return;
    setState(() {
      _terminal = dados['terminal_id']?.toString();
      _produtos = (dados['produtos'] as List).whereType<Map>().toList();
    });
  }

  Future<void> _executar(Future<void> Function() tarefa) async {
    setState(() => _ocupado = true);
    try {
      await tarefa();
    } catch (erro) {
      if (mounted) {
        AppSnackBar.erro(
          context,
          erro.toString().replaceFirst('Exception: ', ''),
        );
      }
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _escolherPoint() => _executar(() async {
    final dados =
        await _dados(ApiService.get('$_base/terminais-point')) as List;
    if (!mounted) return;
    final terminais = dados
        .whereType<Map>()
        .where(
          (t) =>
              t['operating_mode'] == 'PDV' &&
              t['store_id'] != null &&
              t['pos_id'] != null,
        )
        .toList();
    if (terminais.isEmpty) {
      AppSnackBar.erro(
        context,
        'Nenhuma Point em modo PDV foi encontrada na conta da loja.',
      );
      return;
    }
    final terminal = await showDialog<String>(
      context: context,
      builder: (dialog) => SimpleDialog(
        title: const Text('Point da loja'),
        children: [
          for (final item in terminais)
            ListTile(
              title: Text('${item['id']}'),
              subtitle: Text(
                'Loja MP ${item['store_id']} · Caixa ${item['pos_id']}',
              ),
              onTap: () => Navigator.pop(dialog, item['id'].toString()),
            ),
        ],
      ),
    );
    if (terminal == null || !mounted) return;
    await _dados(
      ApiService.put('$_base/terminal-point', {'terminal_id': terminal}),
    );
    await _carregar();
  });

  Future<void> _editarSaldo(Map produto) async {
    var textoSaldo = produto['saldo']?.toString() ?? '';
    final form = GlobalKey<FormState>();
    final saldo = await showDialog<int>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text('${produto['nome']}'),
        content: Form(
          key: form,
          child: TextFormField(
            initialValue: textoSaldo,
            onChanged: (texto) => textoSaldo = texto,
            autofocus: true,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Total de unidades no estoque',
            ),
            validator: (texto) {
              final valor = int.tryParse(texto ?? '');
              return valor == null || valor < 0
                  ? 'Informe um número inteiro a partir de zero.'
                  : null;
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () {
              if (form.currentState!.validate()) {
                Navigator.pop(dialog, int.parse(textoSaldo));
              }
            },
            child: const Text('Salvar estoque'),
          ),
        ],
      ),
    );
    if (saldo == null || !mounted) return;
    await _executar(() async {
      await _dados(
        ApiService.put('$_base/estoque/${produto['produto_id']}', {
          'saldo': saldo,
        }),
      );
      await _carregar();
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: const ClubbarAppBar(mostrarVoltar: true),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Frente de caixa',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        if (_ocupado) const LinearProgressIndicator(),
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Maquininha Point'),
          subtitle: Text(_terminal ?? 'Selecione um terminal em modo PDV'),
          trailing: const Icon(Icons.chevron_right),
          onTap: _ocupado ? null : _escolherPoint,
        ),
        const Divider(),
        Text(
          'Estoque por produto',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        for (final produto in _produtos)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('${produto['nome']}'),
            subtitle: Text(
              produto['saldo'] == null
                  ? 'Saldo inicial pendente'
                  : '${produto['saldo']} em estoque · ${produto['reservado']} reservadas',
            ),
            trailing: const Icon(Icons.edit_outlined),
            onTap: _ocupado ? null : () => _editarSaldo(produto),
          ),
        if (_produtos.isEmpty && !_ocupado)
          const Text('Nenhum produto no cardápio publicado.'),
      ],
    ),
  );
}
