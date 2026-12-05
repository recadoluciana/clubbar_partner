import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/repositories/loja_repository.dart';
import '../../core/services/api_service.dart';
import '../../core/utils/horario_brasil.dart';
import '../../core/widgets/clubbar_app_bar.dart';
import '../../core/widgets/clubbar_page_header.dart';
import '../../models/loja.dart';

class AcompanhamentoCampanhasPage extends StatefulWidget {
  const AcompanhamentoCampanhasPage({super.key, required this.organizacaoId});

  final int organizacaoId;

  @override
  State<AcompanhamentoCampanhasPage> createState() =>
      _AcompanhamentoCampanhasPageState();
}

class _AcompanhamentoCampanhasPageState
    extends State<AcompanhamentoCampanhasPage> {
  final _lojasRepo = LojaRepository();
  List<Loja> _lojas = [];
  List<Map<String, dynamic>> _campanhas = [];
  int? _lojaId;
  bool _carregando = true;
  String? _erro;
  int _requisicao = 0;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar({int? lojaId}) async {
    final requisicao = ++_requisicao;
    setState(() {
      _carregando = true;
      _erro = null;
      if (lojaId != null) _lojaId = lojaId;
    });
    try {
      final lojas = await _lojasRepo.listar(widget.organizacaoId);
      final selecionada =
          _lojaId != null && lojas.any((loja) => loja.lojaId == _lojaId)
          ? _lojaId
          : (lojas.isEmpty ? null : lojas.first.lojaId);
      var campanhas = <Map<String, dynamic>>[];
      if (selecionada != null) {
        final resposta = await ApiService.get(
          '/beneficios-produtos/lojas/$selecionada?organizacao_id=${widget.organizacaoId}&incluir_inativas=true',
        );
        if (resposta.statusCode != 200) {
          throw Exception('Não foi possível carregar as campanhas.');
        }
        campanhas = (jsonDecode(resposta.body) as List)
            .map((item) => Map<String, dynamic>.from(item))
            .toList();
      }
      if (!mounted || requisicao != _requisicao) return;
      setState(() {
        _lojas = lojas;
        _lojaId = selecionada;
        _campanhas = campanhas;
      });
    } catch (_) {
      if (!mounted || requisicao != _requisicao) return;
      setState(() {
        _campanhas = [];
        _erro = 'Não foi possível carregar as campanhas. Tente novamente.';
      });
    } finally {
      if (mounted && requisicao == _requisicao) {
        setState(() => _carregando = false);
      }
    }
  }

  String _data(Object? valor, String vazio) {
    final data = HorarioBrasil.deTextoBrasil(valor);
    return data == null ? vazio : DateFormat('dd/MM/yyyy HH:mm').format(data);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: ClubbarAppBar(
      mostrarVoltar: true,
      actions: [
        IconButton(
          tooltip: 'Atualizar',
          onPressed: _carregando ? null : () => _carregar(),
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
    ),
    body: Column(
      children: [
        const ClubbarPageHeader(
          titulo: 'Gerencial de campanhas',
          subtitulo: 'Acompanhe a validade e a quantidade restante.',
        ),
        if (_lojas.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: DropdownButtonFormField<int>(
              initialValue: _lojaId,
              decoration: const InputDecoration(labelText: 'Estabelecimento'),
              items: _lojas
                  .map(
                    (loja) => DropdownMenuItem(
                      value: loja.lojaId,
                      child: Text(loja.nmloja, overflow: TextOverflow.ellipsis),
                    ),
                  )
                  .toList(),
              onChanged: _carregando
                  ? null
                  : (valor) {
                      if (valor != null) _carregar(lojaId: valor);
                    },
            ),
          ),
        Expanded(
          child: _carregando
              ? const Center(child: CircularProgressIndicator())
              : _erro != null
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_erro!, textAlign: TextAlign.center),
                      TextButton(
                        onPressed: () => _carregar(),
                        child: const Text('Tentar novamente'),
                      ),
                    ],
                  ),
                )
              : _lojas.isEmpty
              ? const Center(child: Text('Nenhum estabelecimento encontrado.'))
              : _campanhas.isEmpty
              ? const Center(
                  child: Text(
                    'Nenhuma campanha cadastrada neste estabelecimento.',
                  ),
                )
              : RefreshIndicator(
                  onRefresh: () => _carregar(),
                  child: ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                    itemCount: _campanhas.length,
                    itemBuilder: (context, index) {
                      final campanha = _campanhas[index];
                      final limitado = campanha['qtlimite'] != null;
                      final restantes = campanha['restantes'];
                      return Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${campanha['nmcampanha'] ?? 'Campanha'}',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 24,
                                runSpacing: 8,
                                children: [
                                  Text(
                                    'Início: ${_data(campanha['dthrinicio'], 'Não informado')}',
                                  ),
                                  Text(
                                    'Fim: ${_data(campanha['dthrfim'], 'Sem data final')}',
                                  ),
                                  Text(
                                    !limitado
                                        ? 'Sem limite'
                                        : restantes == null
                                        ? 'Restantes: indisponível'
                                        : 'Restantes: $restantes',
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
        ),
      ],
    ),
  );
}
