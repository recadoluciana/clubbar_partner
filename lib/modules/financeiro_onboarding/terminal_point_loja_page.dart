import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../../core/repositories/loja_repository.dart';
import '../../core/services/api_service.dart';
import '../../core/services/storage_service.dart';
import '../../core/widgets/app_snackbar.dart';
import '../../core/widgets/clubbar_app_bar.dart';
import '../../models/loja.dart';

class TerminalPointLojaPage extends StatefulWidget {
  const TerminalPointLojaPage({super.key, required this.organizacaoId});

  final int organizacaoId;

  @override
  State<TerminalPointLojaPage> createState() => _TerminalPointLojaPageState();
}

class _TerminalPointLojaPageState extends State<TerminalPointLojaPage> {
  List<Loja> _lojas = [];
  int? _lojaId;
  String? _terminal;
  String? _erro;
  bool _terminalCarregado = false;
  bool _ocupado = false;

  String get _base => '/caixa/lojas/$_lojaId';

  @override
  void initState() {
    super.initState();
    _executar(_carregarLojas);
  }

  Future<dynamic> _dados(Future<http.Response> pedido) async {
    final resposta = await pedido;
    final dados = jsonDecode(resposta.body);
    if (resposta.statusCode < 200 || resposta.statusCode >= 300) {
      throw Exception(
        dados is Map && dados['detail'] is String
            ? dados['detail']
            : 'Não foi possível consultar ou alterar o vínculo da Point.',
      );
    }
    return dados;
  }

  Future<void> _executar(Future<void> Function() tarefa) async {
    if (_ocupado) return;
    setState(() {
      _ocupado = true;
      _erro = null;
    });
    try {
      await tarefa();
    } catch (erro) {
      if (mounted) {
        setState(() => _erro = ApiService().mensagemErroAmigavel(erro));
      }
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _carregarLojas() async {
    final lojaUsuario = await StorageService.getLojaId();
    final lojas = await LojaRepository().listar(widget.organizacaoId);
    if (!mounted) return;
    setState(() {
      _lojas = lojaUsuario == null
          ? lojas
          : lojas.where((loja) => loja.lojaId == lojaUsuario).toList();
    });
    if (_lojas.length == 1) await _selecionarLoja(_lojas.single.lojaId);
  }

  Future<void> _selecionarLoja(int lojaId) async {
    setState(() {
      _lojaId = lojaId;
      _terminal = null;
      _terminalCarregado = false;
    });
    await _carregarTerminal();
  }

  Future<void> _carregarTerminal() async {
    final dados = await _dados(ApiService.get('$_base/terminal-point')) as Map;
    if (!mounted) return;
    setState(() {
      _terminal = dados['terminal_id']?.toString();
      _terminalCarregado = true;
    });
  }

  Future<void> _associar() => _executar(() async {
    final dados =
        await _dados(ApiService.get('$_base/terminais-point')) as List;
    if (!mounted) return;
    final terminais = dados.whereType<Map>().where(
      (item) =>
          item['operating_mode'] == 'PDV' &&
          item['store_id'] != null &&
          item['pos_id'] != null &&
          item['id'] != null,
    );
    if (terminais.isEmpty) {
      setState(
        () => _erro =
            'Nenhuma Point em modo PDV está disponível para este vínculo.',
      );
      return;
    }
    final terminal = await showDialog<String>(
      context: context,
      builder: (dialog) => SimpleDialog(
        title: const Text('Selecionar terminal Point'),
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
    final vinculo =
        await _dados(
              ApiService.put('$_base/terminal-point', {
                'terminal_id': terminal,
              }),
            )
            as Map;
    if (!mounted) return;
    setState(() => _terminal = vinculo['terminal_id']?.toString());
    AppSnackBar.sucesso(context, 'Terminal Point associado.');
  });

  Future<void> _desassociar() => _executar(() async {
    final terminal = _terminal;
    if (terminal == null) return;
    final loja = _lojas.firstWhere((loja) => loja.lojaId == _lojaId);
    final confirmado = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Desassociar terminal Point?'),
        content: Text(
          '${loja.nmloja} ficará sem terminal no Clubbar até uma nova associação.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Desassociar'),
          ),
        ],
      ),
    );
    if (confirmado != true || !mounted) return;
    final filtro = Uri(queryParameters: {'terminal_id': terminal}).query;
    await _dados(ApiService.delete('$_base/terminal-point?$filtro'));
    if (!mounted) return;
    setState(() => _terminal = null);
    AppSnackBar.sucesso(context, 'Terminal Point desassociado.');
  });

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: const ClubbarAppBar(mostrarVoltar: true),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Terminal Point da loja',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 16),
        if (_lojas.isNotEmpty)
          DropdownButtonFormField<int>(
            key: ValueKey(_lojaId),
            initialValue: _lojaId,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Estabelecimento'),
            hint: const Text('Selecione a loja'),
            items: [
              for (final loja in _lojas)
                DropdownMenuItem(
                  value: loja.lojaId,
                  child: Text(loja.nmloja, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: _ocupado
                ? null
                : (id) {
                    if (id != null) _executar(() => _selecionarLoja(id));
                  },
          ),
        if (_ocupado) const LinearProgressIndicator(),
        if (_erro case final erro?)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(erro),
            trailing: TextButton(
              onPressed: _ocupado
                  ? null
                  : () => _executar(
                      _lojaId == null ? _carregarLojas : _carregarTerminal,
                    ),
              child: const Text('Atualizar'),
            ),
          )
        else if (!_ocupado && _lojas.isEmpty)
          const Text('Nenhum estabelecimento disponível.'),
        if (_terminalCarregado) ...[
          const SizedBox(height: 16),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.point_of_sale_outlined),
            title: Text(_terminal ?? 'Nenhum terminal associado'),
            subtitle: _terminal == null
                ? null
                : const Text('Terminal associado à loja'),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              FilledButton(
                onPressed: _ocupado ? null : _associar,
                child: Text(
                  _terminal == null ? 'Associar terminal' : 'Trocar terminal',
                ),
              ),
              if (_terminal != null)
                OutlinedButton(
                  onPressed: _ocupado ? null : _desassociar,
                  child: const Text('Desassociar terminal'),
                ),
            ],
          ),
        ],
      ],
    ),
  );
}
