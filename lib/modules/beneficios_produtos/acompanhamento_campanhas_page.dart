import 'dart:convert';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/repositories/loja_repository.dart';
import '../../core/services/api_service.dart';
import '../../core/utils/horario_brasil.dart';
import '../../core/widgets/clubbar_app_bar.dart';
import '../../core/widgets/clubbar_page_header.dart';
import '../../models/loja.dart';
import 'beneficios_produtos_page.dart' show campanhaAtivaNoHorario;

List<Map<String, dynamic>> campanhasGerenciaisAtivas(
  List<Map<String, dynamic>> campanhas,
  DateTime agora,
) => campanhas
    .where((campanha) => campanhaAtivaNoHorario(campanha, agora))
    .toList();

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
  Timer? _relogio;

  List<Map<String, dynamic>> get _campanhasAtivas =>
      campanhasGerenciaisAtivas(_campanhas, HorarioBrasil.agora());

  @override
  void initState() {
    super.initState();
    _relogio = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
    _carregar();
  }

  @override
  void dispose() {
    _relogio?.cancel();
    super.dispose();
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
          subtitulo: 'Acompanhe as campanhas de produtos ativas.',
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
              : _campanhasAtivas.isEmpty
              ? const Center(
                  child: Text('Nenhuma campanha ativa neste estabelecimento.'),
                )
              : RefreshIndicator(
                  onRefresh: () => _carregar(),
                  child: ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                    itemCount: _campanhasAtivas.length,
                    itemBuilder: (context, index) {
                      return CampanhaGerencialCard(
                        campanha: _campanhasAtivas[index],
                      );
                    },
                  ),
                ),
        ),
      ],
    ),
  );
}

class CampanhaGerencialCard extends StatelessWidget {
  const CampanhaGerencialCard({super.key, required this.campanha});

  final Map<String, dynamic> campanha;

  String _data(Object? valor, String vazio) {
    final data = HorarioBrasil.deTextoBrasil(valor);
    return data == null ? vazio : DateFormat('dd/MM/yyyy HH:mm').format(data);
  }

  @override
  Widget build(BuildContext context) {
    final tipo = '${campanha['tipo'] ?? ''}'.toUpperCase();
    final (tituloTipo, icone, cor) = switch (tipo) {
      'CORTESIA' => (
        'Cortesia',
        Icons.card_giftcard_rounded,
        const Color(0xFF168348),
      ),
      'COMPRE_GANHE' => (
        'Compre e ganhe',
        Icons.redeem_rounded,
        const Color(0xFF9A6200),
      ),
      'PERCENTUAL' => (
        'Desconto',
        Icons.percent_rounded,
        const Color(0xFF1769AA),
      ),
      'PACOTE' => (
        'Promoção por quantidade',
        Icons.local_offer_rounded,
        const Color(0xFFB54C20),
      ),
      'ROLETA' => ('Roleta', Icons.casino_rounded, const Color(0xFF7340A2)),
      _ => ('Promoção', Icons.local_offer_outlined, const Color(0xFF168348)),
    };
    final limite = campanha['qtlimite'];
    final restantes = campanha['restantes'];
    final condicao = switch (tipo) {
      'COMPRE_GANHE' =>
        'Ganhe: ${campanha['nmproduto_brinde'] ?? 'Produto não informado'}',
      'PERCENTUAL' when campanha['percentual_desconto'] != null =>
        'Desconto: ${campanha['percentual_desconto']}%',
      'PACOTE'
          when campanha['qtitenspacote'] != null &&
              campanha['vrpacote'] != null =>
        '${campanha['qtitenspacote']} por ${NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$').format(num.tryParse('${campanha['vrpacote']}') ?? 0)}',
      'ROLETA' => 'Descontos de 0%, 10% ou 20%',
      _ => null,
    };
    final textoLimite = limite == null
        ? 'Sem limite de quantidade'
        : restantes == null
        ? 'Quantidade restante indisponível'
        : '$restantes de $limite restantes';

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      color: Colors.white,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: cor.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icone, color: cor, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${campanha['nmcampanha'] ?? 'Campanha'}',
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        tituloTipo,
                        style: TextStyle(
                          color: cor,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE4F4E8),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Text(
                    'Ativa',
                    style: TextStyle(
                      color: Color(0xFF176C38),
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              'Produto: ${campanha['nmproduto'] ?? 'Não informado'}',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            if (condicao != null) ...[
              const SizedBox(height: 5),
              Text(condicao),
            ],
            const SizedBox(height: 12),
            Wrap(
              spacing: 18,
              runSpacing: 6,
              children: [
                Text(
                  'Início: ${_data(campanha['dthrinicio'], 'Não informado')}',
                ),
                Text('Fim: ${_data(campanha['dthrfim'], 'Sem data final')}'),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: cor.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                textoLimite,
                style: TextStyle(color: cor, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
