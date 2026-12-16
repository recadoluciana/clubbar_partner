import 'dart:convert';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/repositories/loja_repository.dart';
import '../../core/services/api_service.dart';
import '../../core/utils/horario_brasil.dart';
import '../../core/utils/text_normalizer.dart';
import '../../core/widgets/clubbar_app_bar.dart';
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
  String _pesquisa = '';
  DateTime? _atualizadoEm;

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
        _atualizadoEm = HorarioBrasil.agora();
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
    backgroundColor: const Color(0xFFF3F6F3),
    body: Column(
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 22),
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [Color(0xFF103F2C), Color(0xFF1A7750)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.only(
              bottomLeft: Radius.circular(24),
              bottomRight: Radius.circular(24),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'VISÃO GERENCIAL',
                style: TextStyle(
                  color: Color(0xFFAEE8C7),
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.4,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Campanhas',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Acompanhe as promoções ativas da sua loja.',
                style: TextStyle(color: Color(0xFFDCF3E5)),
              ),
            ],
          ),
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
              : RefreshIndicator(
                  onRefresh: () => _carregar(),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final loja = _lojas.firstWhere((l) => l.lojaId == _lojaId);
                      final validadePadraoDias = loja.idvalidadeprod == 'S'
                          ? loja.nrdiavalidade
                          : null;
                      final ativas = _campanhasAtivas;
                      final termo = normalizarTextoBusca(_pesquisa);
                      final filtradas = ativas
                          .where(
                            (campanha) => normalizarTextoBusca(
                              '${campanha['nmcampanha'] ?? ''} ${campanha['nmproduto'] ?? ''} ${campanha['nmproduto_brinde'] ?? ''}',
                            ).contains(termo),
                          )
                          .toList();
                      final agora = HorarioBrasil.agora();
                      final encerram = ativas.where((campanha) {
                        final fim = HorarioBrasil.deTextoBrasil(
                          campanha['dthrfim'],
                        );
                        return fim != null &&
                            !fim.isBefore(agora) &&
                            fim.difference(agora) <= const Duration(hours: 48);
                      }).length;
                      final esgotadas = ativas
                          .where(
                            (campanha) =>
                                campanha['qtlimite'] != null &&
                                int.tryParse('${campanha['restantes']}') == 0,
                          )
                          .length;
                      final colunas = constraints.maxWidth >= 1100
                          ? 3
                          : constraints.maxWidth >= 700
                          ? 2
                          : 1;
                      final largura =
                          (constraints.maxWidth - 32 - (colunas - 1) * 12) /
                          colunas;
                      return ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: _ResumoCampanha(
                                  valor: '${ativas.length}',
                                  rotulo: 'Ativas',
                                  icone: Icons.campaign_outlined,
                                  cor: const Color(0xFF168348),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: _ResumoCampanha(
                                  valor: '$encerram',
                                  rotulo: 'Terminando\nem 48h',
                                  icone: Icons.schedule_rounded,
                                  cor: const Color(0xFFB47312),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: _ResumoCampanha(
                                  valor: '$esgotadas',
                                  rotulo: 'Esgotadas',
                                  icone: Icons.inventory_2_outlined,
                                  cor: const Color(0xFFB24A35),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 20),
                          TextField(
                            onChanged: (valor) =>
                                setState(() => _pesquisa = valor),
                            decoration: InputDecoration(
                              hintText: 'Buscar campanha ou produto',
                              prefixIcon: const Icon(Icons.search_rounded),
                              filled: true,
                              fillColor: Colors.white,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(14),
                                borderSide: const BorderSide(
                                  color: Color(0xFFE0E8E2),
                                ),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(14),
                                borderSide: const BorderSide(
                                  color: Color(0xFFE0E8E2),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 20),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'Campanhas ativas',
                                  style: Theme.of(context).textTheme.titleMedium
                                      ?.copyWith(
                                        fontWeight: FontWeight.w800,
                                        color: const Color(0xFF183E2C),
                                      ),
                                ),
                              ),
                              Text(
                                '${filtradas.length} ${filtradas.length == 1 ? 'campanha' : 'campanhas'}',
                                style: const TextStyle(
                                  color: Color(0xFF697B70),
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                          if (_atualizadoEm != null) ...[
                            const SizedBox(height: 4),
                            Text(
                              'Atualizado às ${DateFormat('HH:mm').format(_atualizadoEm!)}',
                              style: const TextStyle(
                                color: Color(0xFF75867A),
                                fontSize: 12,
                              ),
                            ),
                          ],
                          const SizedBox(height: 12),
                          if (filtradas.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                vertical: 40,
                                horizontal: 12,
                              ),
                              child: Center(
                                child: Text(
                                  ativas.isEmpty
                                      ? 'Nenhuma campanha ativa neste estabelecimento.'
                                      : 'Nenhuma campanha encontrada para essa busca.',
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            )
                          else
                            Wrap(
                              spacing: 12,
                              children: filtradas
                                  .map(
                                    (campanha) => SizedBox(
                                      width: largura,
                                      child: CampanhaGerencialCard(
                                        campanha: campanha,
                                        validadePadraoDias: validadePadraoDias,
                                      ),
                                    ),
                                  )
                                  .toList(),
                            ),
                        ],
                      );
                    },
                  ),
                ),
        ),
      ],
    ),
  );
}

class _ResumoCampanha extends StatelessWidget {
  const _ResumoCampanha({
    required this.valor,
    required this.rotulo,
    required this.icone,
    required this.cor,
  });
  final String valor;
  final String rotulo;
  final IconData icone;
  final Color cor;

  @override
  Widget build(BuildContext context) => Container(
    height: 112,
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: const Color(0xFFE5EDE7)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icone, color: cor, size: 19),
        const SizedBox(height: 4),
        Text(
          valor,
          style: TextStyle(
            color: cor,
            fontSize: 23,
            height: 1,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 4),
        Expanded(
          child: Text(
            rotulo,
            maxLines: 2,
            style: const TextStyle(
              color: Color(0xFF68786D),
              fontSize: 11,
              height: 1.15,
            ),
          ),
        ),
      ],
    ),
  );
}

class CampanhaGerencialCard extends StatelessWidget {
  const CampanhaGerencialCard({
    super.key,
    required this.campanha,
    this.validadePadraoDias,
  });

  final Map<String, dynamic> campanha;
  final int? validadePadraoDias;

  String get _validadeFichas {
    final prazo = int.tryParse('${campanha['validade_ticket_dias']}') ?? 0;
    final dias = prazo > 0 ? prazo : validadePadraoDias;
    if (dias == null || dias <= 0) return 'Fichas sem prazo de validade';
    final origem = prazo > 0 ? '' : ' (padrão do estabelecimento)';
    return 'Validade das fichas: $dias ${dias == 1 ? 'dia' : 'dias'}$origem';
  }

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
    final confirmadas = int.tryParse('${campanha['utilizacoes_confirmadas']}');
    final pendentes = int.tryParse('${campanha['utilizacoes_pendentes']}');
    final limiteNumerico = int.tryParse('$limite');
    final restantesNumerico = int.tryParse('$restantes');
    final esgotada = limiteNumerico != null && restantesNumerico == 0;
    final proporcao =
        limiteNumerico != null &&
            limiteNumerico > 0 &&
            restantesNumerico != null
        ? (restantesNumerico / limiteNumerico).clamp(0.0, 1.0)
        : null;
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
    final textoDisponiveis = limite == null
        ? 'Sem limite de quantidade'
        : restantes == null
        ? 'Disponíveis: não informado'
        : 'Disponíveis: $restantes';

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      color: Colors.white,
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: Color(0xFFE0EAE3)),
      ),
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
                    color: esgotada
                        ? const Color(0xFFFCEDE8)
                        : const Color(0xFFE4F4E8),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    esgotada ? 'Esgotada' : 'Ativa',
                    style: TextStyle(
                      color: esgotada
                          ? const Color(0xFFA03C26)
                          : const Color(0xFF176C38),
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
            const SizedBox(height: 6),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.schedule_rounded, size: 18, color: cor),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    _validadeFichas,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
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
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.inventory_2_outlined, size: 17, color: cor),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          textoDisponiveis,
                          style: TextStyle(
                            color: cor,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Text(
                    confirmadas == null
                        ? 'Utilizadas: não informado'
                        : 'Utilizadas: $confirmadas',
                    style: TextStyle(color: cor, fontWeight: FontWeight.w600),
                  ),
                  if (limite != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Limite da campanha: $limite',
                      style: TextStyle(color: cor, fontSize: 12),
                    ),
                  ],
                  if (pendentes != null && pendentes > 0) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Em andamento: $pendentes',
                      style: TextStyle(color: cor, fontSize: 12),
                    ),
                  ],
                  if (proporcao != null) ...[
                    const SizedBox(height: 9),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(
                        value: proporcao,
                        minHeight: 5,
                        backgroundColor: cor.withValues(alpha: 0.16),
                        valueColor: AlwaysStoppedAnimation<Color>(cor),
                      ),
                    ),
                  ],
                  if (pendentes != null && pendentes > 0 && limite != null) ...[
                    const SizedBox(height: 5),
                    Text(
                      'Em andamento inclui reservas ou pagamentos pendentes.',
                      style: TextStyle(color: cor, fontSize: 11),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
