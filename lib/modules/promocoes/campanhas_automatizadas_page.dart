import 'package:flutter/material.dart';

import '../../core/repositories/loja_repository.dart';
import '../../core/widgets/clubbar_app_bar.dart';
import '../../core/widgets/clubbar_page_header.dart';
import '../../models/loja.dart';
import 'lembretes_fichas_card.dart';

class CampanhasAutomatizadasPage extends StatefulWidget {
  const CampanhasAutomatizadasPage({super.key, required this.organizacaoId});
  final int organizacaoId;

  @override
  State<CampanhasAutomatizadasPage> createState() =>
      _CampanhasAutomatizadasPageState();
}

class _CampanhasAutomatizadasPageState
    extends State<CampanhasAutomatizadasPage> {
  List<Loja> _lojas = [];
  Loja? _selecionada;
  bool _carregando = true;
  bool _erro = false;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    setState(() {
      _carregando = true;
      _erro = false;
    });
    try {
      final lojas = await LojaRepository().listar(widget.organizacaoId);
      if (!mounted) return;
      setState(() => _lojas = lojas);
    } catch (_) {
      if (mounted) setState(() => _erro = true);
    } finally {
      if (mounted) setState(() => _carregando = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: ClubbarAppBar(mostrarTopbar: true, mostrarVoltar: true),
    body: Column(
      children: [
        ClubbarPageHeader(
          titulo: 'Campanhas Automatizadas',
          subtitulo: _selecionada?.nmloja ?? 'Escolha o estabelecimento',
          mostrarVoltar: false,
        ),
        Expanded(
          child: _carregando
              ? const Center(child: CircularProgressIndicator())
              : _erro
              ? Center(
                  child: TextButton(
                    onPressed: _carregar,
                    child: const Text(
                      'Não foi possível carregar. Tentar novamente',
                    ),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    if (_selecionada == null) ...[
                      Text(
                        'Selecione o estabelecimento',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      if (_lojas.isEmpty)
                        const Padding(
                          padding: EdgeInsets.only(top: 16),
                          child: Text('Nenhum estabelecimento disponível.'),
                        ),
                      for (final loja in _lojas)
                        Card(
                          child: ListTile(
                            leading: const Icon(Icons.storefront_outlined),
                            title: Text(loja.nmloja),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => setState(() => _selecionada = loja),
                          ),
                        ),
                    ] else ...[
                      TextButton.icon(
                        onPressed: () => setState(() => _selecionada = null),
                        icon: const Icon(Icons.swap_horiz),
                        label: const Text('Trocar estabelecimento'),
                      ),
                      LembretesFichasCard(
                        key: ValueKey(_selecionada!.lojaId),
                        lojaId: _selecionada!.lojaId,
                      ),
                    ],
                  ],
                ),
        ),
      ],
    ),
  );
}
