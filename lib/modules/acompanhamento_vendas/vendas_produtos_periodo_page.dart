import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/repositories/acompanhamento_vendas_repository.dart';
import '../../core/repositories/loja_repository.dart';
import '../../core/services/storage_service.dart';
import '../../core/theme/clubbar_colors.dart';
import '../../core/utils/horario_brasil.dart';
import '../../core/widgets/clubbar_app_bar.dart';
import '../../core/widgets/clubbar_page_header.dart';
import '../../models/loja.dart';
import '../../models/vendas_produtos_periodo.dart';

class VendasProdutosPeriodoPage extends StatefulWidget {
  const VendasProdutosPeriodoPage({super.key, required this.organizacaoId});

  final int organizacaoId;

  @override
  State<VendasProdutosPeriodoPage> createState() =>
      _VendasProdutosPeriodoPageState();
}

class _VendasProdutosPeriodoPageState extends State<VendasProdutosPeriodoPage> {
  final _repositorio = AcompanhamentoVendasRepository();
  final _moeda = NumberFormat.currency(locale: 'pt_BR', symbol: r'R$');
  final _data = DateFormat('dd/MM/yyyy');
  final _dataHora = DateFormat('dd/MM/yyyy HH:mm');

  late DateTimeRange _periodo;
  List<Loja> _lojas = const [];
  int? _lojaId;
  bool _podeFiltrarConta = false;
  bool _somenteContaAtual = false;
  bool _carregando = false;
  String? _erro;
  VendasProdutosPeriodo? _consulta;
  List<VendaProdutoPeriodo> _vendas = const [];

  @override
  void initState() {
    super.initState();
    final hoje = DateUtils.dateOnly(HorarioBrasil.agora());
    _periodo = DateTimeRange(start: DateTime(hoje.year, hoje.month), end: hoje);
    _executar(_carregarLojas);
  }

  Future<void> _executar(Future<void> Function() tarefa) async {
    if (_carregando) return;
    setState(() {
      _carregando = true;
      _erro = null;
    });
    try {
      await tarefa();
    } catch (erro) {
      if (mounted) {
        setState(() => _erro = erro.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _carregando = false);
    }
  }

  Future<void> _carregarLojas() async {
    final lojaDoUsuario = await StorageService.getLojaId();
    final cargo = (await StorageService.getCargo())?.trim().toUpperCase();
    final lojas = await LojaRepository().listar(widget.organizacaoId);
    if (!mounted) return;
    setState(() {
      _podeFiltrarConta = cargo == 'ADMIN' || cargo == 'SUPERADMIN';
      _lojas = lojaDoUsuario == null
          ? lojas
          : lojas.where((loja) => loja.lojaId == lojaDoUsuario).toList();
      if (_lojas.length == 1) _lojaId = _lojas.single.lojaId;
    });
    if (_lojaId != null) await _consultar();
  }

  Future<void> _consultar({bool mais = false}) async {
    final lojaId = _lojaId;
    if (lojaId == null) return;
    if (!mais) {
      setState(() {
        _consulta = null;
        _vendas = const [];
      });
    }
    final consulta = await _repositorio.vendasProdutosNoPeriodo(
      lojaId: lojaId,
      inicio: _periodo.start,
      fim: _periodo.end,
      offset: mais ? _vendas.length : 0,
      somenteContaAtual: _somenteContaAtual,
    );
    if (!mounted) return;
    setState(() {
      _consulta = consulta;
      _vendas = mais ? [..._vendas, ...consulta.vendas] : consulta.vendas;
    });
  }

  Future<void> _atualizar() =>
      _executar(_lojaId == null ? _carregarLojas : _consultar);

  Future<void> _selecionarPeriodo() async {
    final periodo = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: HorarioBrasil.agora(),
      initialDateRange: _periodo,
      locale: const Locale('pt', 'BR'),
      helpText: 'Período das vendas',
      confirmText: 'Aplicar',
      builder: (context, child) {
        if (MediaQuery.sizeOf(context).width >= 450) return child!;
        return DatePickerTheme(
          data: DatePickerTheme.of(context).copyWith(
            rangePickerHeaderHeadlineStyle: Theme.of(
              context,
            ).textTheme.titleMedium,
          ),
          child: child!,
        );
      },
    );
    if (!mounted || periodo == null) return;
    setState(() => _periodo = periodo);
    await _executar(_consultar);
  }

  Widget _valorResumo(String titulo, String valor, Color cor) => Expanded(
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: cor.withValues(alpha: .08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: cor.withValues(alpha: .25)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(titulo),
            const SizedBox(height: 4),
            Text(
              valor,
              style: TextStyle(color: cor, fontWeight: FontWeight.w800),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _resumo(VendasProdutosPeriodo consulta) {
    final faltantes = consulta.vendasSemLiquido ?? 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            _valorResumo(
              'Total das vendas',
              _moeda.format(consulta.bruto),
              ClubbarColors.info,
            ),
            if (consulta.podeVerLiquido) ...[
              const SizedBox(width: 8),
              _valorResumo(
                'Líquido Mercado Pago',
                consulta.liquido == null
                    ? 'Indisponível'
                    : _moeda.format(consulta.liquido),
                ClubbarColors.primariaEscuro,
              ),
            ],
          ],
        ),
        if (faltantes > 0)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              faltantes == 1
                  ? '1 venda sem líquido disponível para conciliação.'
                  : '$faltantes vendas sem líquido disponível para conciliação.',
              style: const TextStyle(color: ClubbarColors.aviso),
            ),
          ),
        const SizedBox(height: 12),
        Text(
          consulta.quantidade == 1
              ? '1 venda'
              : '${consulta.quantidade} vendas',
        ),
      ],
    );
  }

  Color _corSituacao(SituacaoItemVenda situacao) => switch (situacao) {
    SituacaoItemVenda.entregue => ClubbarColors.sucesso,
    SituacaoItemVenda.cancelamentoSolicitado => ClubbarColors.aviso,
    SituacaoItemVenda.pendente ||
    SituacaoItemVenda.expirado ||
    SituacaoItemVenda.cancelado => ClubbarColors.erro,
  };

  Widget _item(ItemVendaPeriodo item) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${item.quantidade} × ${item.produto}'),
              Text(
                item.situacao.rotulo,
                style: TextStyle(
                  color: _corSituacao(item.situacao),
                  fontSize: 12,
                  fontWeight: item.situacao == SituacaoItemVenda.pendente
                      ? FontWeight.w800
                      : null,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(_moeda.format(item.total)),
            if (item.quantidade > 1)
              Text(
                '${_moeda.format(item.precoUnitario)} un.',
                style: const TextStyle(fontSize: 11),
              ),
          ],
        ),
      ],
    ),
  );

  Widget _cupom(VendaProdutoPeriodo venda, bool podeVerLiquido) => Card(
    margin: const EdgeInsets.only(top: 10),
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Icons.receipt_long_outlined,
                color: ClubbarColors.primaria,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Venda #${venda.id}',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              if (venda.data case final data?) Text(_dataHora.format(data)),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            venda.cliente,
            style: const TextStyle(color: ClubbarColors.textoSecundario),
          ),
          if (venda.itens.isNotEmpty) _estadoDasEntregas(venda),
          const Divider(height: 20),
          if (venda.itens.isEmpty)
            const Text('Itens indisponíveis para esta venda.'),
          for (final item in venda.itens) _item(item),
          const Divider(height: 20),
          _linhaValor('Total da venda', _moeda.format(venda.total)),
          if (podeVerLiquido)
            _linhaValor(
              'Líquido Mercado Pago',
              venda.liquido == null
                  ? 'Indisponível'
                  : _moeda.format(venda.liquido),
            ),
        ],
      ),
    ),
  );

  Widget _estadoDasEntregas(VendaProdutoPeriodo venda) {
    final situacoes = venda.itens.map((item) => item.situacao).toSet();
    final situacao = situacoes.length == 1 ? situacoes.single : null;
    final parcial =
        situacao == null && situacoes.contains(SituacaoItemVenda.entregue);
    final rotulo =
        situacao?.rotulo ??
        (parcial ? 'Entrega parcial' : 'Sem entrega concluída');
    final cor = switch (situacao) {
      SituacaoItemVenda.entregue => ClubbarColors.sucesso,
      SituacaoItemVenda.pendente => ClubbarColors.erro,
      _ => parcial ? Colors.blue.shade800 : ClubbarColors.textoSecundario,
    };
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Text(
        rotulo,
        style: TextStyle(
          fontWeight: situacao == SituacaoItemVenda.pendente
              ? FontWeight.w800
              : FontWeight.w700,
          color: cor,
        ),
      ),
    );
  }

  Widget _linhaValor(String rotulo, String valor) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(
      children: [
        Expanded(child: Text(rotulo)),
        const SizedBox(width: 8),
        Text(valor, style: const TextStyle(fontWeight: FontWeight.w800)),
      ],
    ),
  );

  Widget _filtros() => Column(
    children: [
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
          onChanged: _carregando
              ? null
              : (id) {
                  if (id == null) return;
                  setState(() => _lojaId = id);
                  _executar(_consultar);
                },
        ),
      if (_lojaId != null && _podeFiltrarConta) ...[
        const SizedBox(height: 12),
        DropdownButtonFormField<bool>(
          initialValue: _somenteContaAtual,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Conta Mercado Pago'),
          items: const [
            DropdownMenuItem(value: false, child: Text('Todas as vendas')),
            DropdownMenuItem(value: true, child: Text('Conta atual')),
          ],
          onChanged: _carregando
              ? null
              : (somenteAtual) {
                  if (somenteAtual == null ||
                      somenteAtual == _somenteContaAtual)
                    return;
                  setState(() => _somenteContaAtual = somenteAtual);
                  _executar(_consultar);
                },
        ),
      ],
      if (_lojas.isNotEmpty) const SizedBox(height: 12),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final consulta = _consulta;
    return Scaffold(
      backgroundColor: ClubbarColors.fundo,
      appBar: ClubbarAppBar(
        mostrarVoltar: true,
        actions: [
          IconButton(
            tooltip: 'Atualizar vendas',
            onPressed: _carregando ? null : _atualizar,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: Column(
        children: [
          ClubbarPageHeader(
            titulo: 'Vendas de produtos no período',
            subtitulo:
                '${_data.format(_periodo.start)} a ${_data.format(_periodo.end)}',
            trailing: IconButton(
              tooltip: 'Alterar período',
              onPressed: _carregando || _lojaId == null
                  ? null
                  : _selecionarPeriodo,
              icon: const Icon(Icons.edit_calendar_outlined),
            ),
          ),
          if (_carregando) const LinearProgressIndicator(),
          Expanded(
            child: CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _filtros(),
                        if (_erro case final erro?)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(erro),
                            trailing: TextButton(
                              onPressed: _atualizar,
                              child: const Text('Tentar novamente'),
                            ),
                          )
                        else if (!_carregando && _lojas.isEmpty)
                          const Text('Nenhum estabelecimento disponível.'),
                        if (consulta != null) _resumo(consulta),
                        if (consulta != null && _vendas.isEmpty)
                          const Padding(
                            padding: EdgeInsets.only(top: 12),
                            child: Text(
                              'Nenhuma venda de produtos neste período.',
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  sliver: SliverList.builder(
                    itemCount: _vendas.length,
                    itemBuilder: (_, indice) =>
                        _cupom(_vendas[indice], consulta!.podeVerLiquido),
                  ),
                ),
                if (consulta?.possuiMais == true)
                  SliverToBoxAdapter(
                    child: Center(
                      child: TextButton(
                        onPressed: _carregando
                            ? null
                            : () => _executar(() => _consultar(mais: true)),
                        child: const Text('Ver mais vendas'),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
