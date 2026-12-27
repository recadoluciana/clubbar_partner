import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/services/storage_service.dart';
import '../../core/repositories/organizacao_repository.dart';
import '../../core/theme/clubbar_colors.dart';
import '../../core/utils/horario_brasil.dart';
import '../../core/widgets/app_snackbar.dart';
import '../../core/widgets/clubbar_app_bar.dart';
import '../../core/widgets/api_status_indicator.dart';
import '../../core/widgets/clubbar_page_header.dart';
import '../../core/widgets/clubbar_card.dart';
import '../auth/login_page.dart';
import '../lojas/loja_list_page.dart';
import '../organizacao/organizacao_list_page.dart';
import '../painel_gerencial/painel_gerencial_page.dart';
import '../usuarios/usuario_list_page.dart';
import '../financeiro_onboarding/titulares_financeiros_page.dart';
import '../financeiro_onboarding/terminal_point_loja_page.dart';
import '../atracoes/atracao_list_page.dart';
import '../estilos_musicais/estilo_musical_list_page.dart';
import '../auditoria/auditoria_page.dart';
import '../cardapio/cardapio_padrao_empresa_page.dart';
import '../cardapio/cardapios_empresa_page.dart';
import '../cardapio/relatorio_cardapio_page.dart';
import '../categorias/categorias_produtos_page.dart';
import '../agenda/agenda_loja_page.dart';
import '../extrato_asaas/extrato_asaas_page.dart';
import '../extrato_mercado_pago/extrato_mercado_pago_page.dart';
import '../acompanhamento_vendas/acompanhamento_vendas_page.dart';
import '../acompanhamento_vendas/compras_produtos_page.dart';
import '../acompanhamento_vendas/vendas_produtos_periodo_page.dart';
import '../clientes/clientes_compras_page.dart';
import '../eventos/evento_list_page.dart';
import '../ingressos/catalogo_ingressos_partner_page.dart';
import '../entregas/pedidos_entrega_page.dart';
import '../reconciliacao_cancelamentos/reconciliacao_cancelamentos_page.dart';
import '../beneficios_produtos/beneficios_produtos_page.dart';
import '../beneficios_produtos/acompanhamento_campanhas_page.dart';
import '../promocoes/campanhas_promocionais_page.dart';
import '../promocoes/campanhas_automatizadas_page.dart';
import '../receitas/receitas_page.dart';
import '../receitas/materias_primas_page.dart';

class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key});

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  static const bool _mostrarAsaas = false;
  String _nomeOrganizacao = 'Empresa';
  String _nomeUsuario = 'Usuário';
  String _responsavelOrganizacao = 'Não informado';
  String _cargo = '';
  int? _organizacaoId;
  bool _carregando = true;
  DateTime _agora = HorarioBrasil.agora();
  Timer? _timer;

  bool get _podeEditarOrganizacao => _cargo == 'SUPERADMIN';
  bool get _podeGerenciarAtracoes =>
      _cargo == 'SUPERADMIN' || _cargo == 'ADMIN' || _cargo == 'MANAGER';
  bool get _podeVerGerencial =>
      _cargo == 'SUPERADMIN' || _cargo == 'ADMIN' || _cargo == 'MANAGER';
  bool get _podeReconciliarCancelamentos =>
      _cargo == 'SUPERADMIN' || _cargo == 'ADMIN';

  @override
  void initState() {
    super.initState();
    _carregarDadosUsuario();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _agora = HorarioBrasil.agora());
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _carregarDadosUsuario() async {
    try {
      final dados = await Future.wait<dynamic>([
        StorageService.getNomeOrganizacao(),
        StorageService.getCargo(),
        StorageService.getOrganizacaoId(),
        StorageService.getNomeUsuario(),
        StorageService.getUsuarioId(),
      ]);
      final usuarioId = dados[4] as int?;
      String responsavel = 'Não informado';
      String? nomeOrganizacaoAtual;
      if (usuarioId != null && usuarioId > 0) {
        try {
          final organizacao = await OrganizacaoRepository().buscarPorUsuario(
            usuarioId,
          );
          responsavel = (organizacao.nmresponsavelprincipal ?? '').trim();
          if (responsavel.isEmpty) responsavel = 'Não informado';
          nomeOrganizacaoAtual = organizacao.nmorganizacao.trim();
        } catch (_) {
          responsavel = 'Não foi possível carregar';
        }
      }
      if (!mounted) return;
      final nome = (dados[0] as String? ?? '').trim();
      setState(() {
        _nomeOrganizacao = (nomeOrganizacaoAtual?.isNotEmpty ?? false)
            ? nomeOrganizacaoAtual!
            : (nome.isEmpty ? 'Empresa' : nome);
        _responsavelOrganizacao = responsavel;
        _cargo = (dados[1] as String? ?? '').trim().toUpperCase();
        _organizacaoId = dados[2] as int?;
        final usuario = (dados[3] as String? ?? '').trim();
        _nomeUsuario = usuario.isEmpty ? 'Usuário' : usuario;
        _carregando = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _carregando = false);
      AppSnackBar.erro(context, 'Não foi possível carregar a empresa.');
    }
  }

  Future<void> _abrirOrganizacao() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => const OrganizacaoListPage()),
    );
    if (mounted) await _carregarDadosUsuario();
  }

  Future<void> _abrirLojas() async {
    final organizacaoId = _organizacaoId;
    if (organizacaoId == null || organizacaoId <= 0) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => LojaListPage(organizacaoId: organizacaoId),
      ),
    );
  }

  Future<void> _abrirCardapioPadraoEmpresa() async {
    final organizacaoId = _organizacaoId;
    if (organizacaoId == null || organizacaoId <= 0) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => CardapioPadraoEmpresaPage(
          organizacaoId: organizacaoId,
          nomeOrganizacao: _nomeOrganizacao,
        ),
      ),
    );
  }

  Future<void> _abrirCardapiosEmpresa() async {
    final organizacaoId = _organizacaoId;
    if (organizacaoId == null || organizacaoId <= 0) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => CardapiosEmpresaPage(
          organizacaoId: organizacaoId,
          nomeOrganizacao: _nomeOrganizacao,
        ),
      ),
    );
  }

  Future<void> _abrirAgendaMensal() async {
    final organizacaoId = _organizacaoId;
    if (organizacaoId == null || organizacaoId <= 0) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => AgendaLojaPage(organizacaoId: organizacaoId),
      ),
    );
  }

  Future<void> _abrirGerenciarEventos() async {
    final organizacaoId = _organizacaoId;
    if (organizacaoId == null || organizacaoId <= 0) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => EventoListPage(organizacaoId: organizacaoId),
      ),
    );
  }

  Future<void> _abrirCatalogoIngressos() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => const CatalogoIngressosPartnerPage()),
    );
  }

  Future<void> _abrirAtracoes() async {
    await Navigator.of(
      context,
    ).push<void>(MaterialPageRoute(builder: (_) => const AtracaoListPage()));
  }

  Future<void> _abrirEstilosMusicais() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => const EstiloMusicalListPage()),
    );
  }

  Future<void> _abrirAuditoria() async {
    await Navigator.of(
      context,
    ).push<void>(MaterialPageRoute(builder: (_) => const AuditoriaPage()));
  }

  Future<void> _abrirUsuarios() async {
    final organizacaoId = _organizacaoId;
    if (organizacaoId == null || organizacaoId <= 0) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => UsuarioListPage(organizacaoId: organizacaoId),
      ),
    );
  }

  Future<void> _abrirGerencial() async {
    if (!_podeVerGerencial) {
      AppSnackBar.aviso(
        context,
        'Seu cargo não possui acesso ao painel gerencial.',
      );
      return;
    }
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => const PainelGerencialPage()),
    );
  }

  Future<void> _abrirFinanceiro() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => const TitularesFinanceirosPage()),
    );
  }

  Future<void> _abrirExtratoAsaas() async {
    await Navigator.of(
      context,
    ).push<void>(MaterialPageRoute(builder: (_) => const ExtratoAsaasPage()));
  }

  Future<void> _abrirAcompanhamentoVendas(TipoAcompanhamento tipo) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => AcompanhamentoVendasPage(tipo: tipo)),
    );
  }

  Future<void> _abrirComprasProdutos() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => const ComprasProdutosPage()),
    );
  }

  Future<void> _abrirClientesCompras() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => const ClientesComprasPage()),
    );
  }

  Future<void> _abrirPedidosEntrega() async {
    await Navigator.of(
      context,
    ).push<void>(MaterialPageRoute(builder: (_) => const PedidosEntregaPage()));
  }

  Future<void> _abrirReconciliacaoCancelamentos([
    String provedor = 'ASAAS',
  ]) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => ReconciliacaoCancelamentosPage(provedor: provedor),
      ),
    );
  }

  Future<void> _sair() async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: ClubbarColors.fundo,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: const Row(
          children: [
            Icon(Icons.logout_rounded, color: ClubbarColors.erro),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'Sair do Clubbar Partner',
                style: TextStyle(fontWeight: FontWeight.w900),
              ),
            ),
          ],
        ),
        content: const Text('Deseja realmente encerrar sua sessão?'),
        actions: [
          OutlinedButton.icon(
            onPressed: () => Navigator.pop(dialogContext, false),
            icon: const Icon(Icons.close_rounded),
            label: const Text('Cancelar'),
          ),
          ElevatedButton.icon(
            onPressed: () => Navigator.pop(dialogContext, true),
            icon: const Icon(Icons.logout_rounded),
            label: const Text('Sair'),
            style: ElevatedButton.styleFrom(
              backgroundColor: ClubbarColors.erro,
              foregroundColor: ClubbarColors.branco,
            ),
          ),
        ],
      ),
    );
    if (confirmar != true) return;
    await StorageService.clearToken();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginPage()),
      (_) => false,
    );
  }

  String _nomeCargo() {
    if (_cargo == 'SUPERADMIN') return 'Super administrador';
    if (_cargo == 'ADMIN') return 'Administrador';
    if (_cargo == 'MANAGER') return 'Manager';
    return _cargo;
  }

  Widget _subtituloUsuario() {
    final dataHora = DateFormat('dd/MM/yyyy HH:mm:ss', 'pt_BR').format(_agora);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Responsável: $_responsavelOrganizacao',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 14,
            color: ClubbarColors.textoSecundario,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          'Usuário: $_nomeUsuario',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 12,
            color: ClubbarColors.textoSecundario,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 3),
        Row(
          children: [
            Expanded(
              child: Text(
                _nomeCargo(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  color: ClubbarColors.textoSecundario,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Text(
              dataHora,
              style: const TextStyle(
                fontSize: 12,
                color: ClubbarColors.textoSecundario,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Color _corDoAtalho(String titulo) {
    // Tons progressivos, todos com a mesma intensidade visual. O fundo do
    // ícone é derivado da própria cor para manter a tela leve e legível.
    const cores = <String, Color>{
      'Empresa': Color(0xFF1565C0),
      'Estilos musicais': Color(0xFF3949AB),
      'Atrações': Color(0xFF7B1FA2),
      'Categoria de produto': Color(0xFFAD1457),
      'Estabelecimentos': Color(0xFFC62828),
      'Produtos': Color(0xFFEF6C00),
      'Cardápios': Color(0xFFF57C00),
      'Modalidades e benefícios': Color(0xFF9A6700),
      'Eventos': Color(0xFF00838F),
      'Agenda': Color(0xFF00897B),
      'Titular financeiro': Color(0xFF2E7D32),
      'Extrato Asaas': Color(0xFF00796B),
      'Usuários e permissões': Color(0xFF0277BD),
      'Visão gerencial - empresa': Color(0xFF4527A0),
      'Acompanhamento de vendas': Color(0xFF5E35B1),
      'Pedidos para entrega': Color(0xFF6D4C41),
      'Auditoria': Color(0xFF546E7A),
    };
    return cores[titulo] ?? ClubbarColors.primaria;
  }

  Widget _opcao({
    required String titulo,
    required String subtitulo,
    required IconData icone,
    required VoidCallback? onTap,
  }) {
    final habilitado = onTap != null;
    final cor = _corDoAtalho(titulo);
    return ClubbarCard(
      onTap: onTap,
      elevation: 1,
      child: Row(
        children: [
          Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              color: habilitado
                  ? cor.withValues(alpha: 0.12)
                  : ClubbarColors.borda,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(
              icone,
              color: habilitado ? cor : ClubbarColors.textoSecundario,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  titulo,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                    color: habilitado
                        ? ClubbarColors.textoPrincipal
                        : ClubbarColors.textoSecundario,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitulo,
                  style: const TextStyle(
                    color: ClubbarColors.textoSecundario,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
          Icon(
            habilitado ? Icons.chevron_right_rounded : Icons.lock_rounded,
            color: ClubbarColors.textoSecundario,
          ),
        ],
      ),
    );
  }

  Color _corDoMenu(String titulo) {
    const cores = <String, Color>{
      'Empresa': Color(0xFF455A64),
      'Dados e acessos': Color(0xFF1565C0),
      'Estabelecimentos': Color(0xFFC62828),
      'Produtos e cardápios': Color(0xFFB45309),
      'Eventos e atrações': Color(0xFF7B1FA2),
      'Integração Mercado Pago': Color(0xFF006C91),
      'Meus clientes': Color(0xFFAD1457),
      'Segurança': Color(0xFF455A64),
      'Gerencial - Produtos': Color(0xFF00695C),
      'Gerencial - Ingressos': Color(0xFF5E35B1),
      'Painel - Gerencial': Color(0xFF3949AB),
    };
    return cores[titulo] ?? ClubbarColors.primariaEscuro;
  }

  Widget _grupoArvore({
    required String titulo,
    required IconData icone,
    required List<Widget> filhos,
    bool abertoInicialmente = false,
  }) {
    final cor = _corDoMenu(titulo);
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      color: titulo == 'Empresa'
          ? Colors.white
          : Color.alphaBlend(cor.withValues(alpha: .07), Colors.white),
      child: ExpansionTile(
        key: PageStorageKey('dashboard-$titulo'),
        initiallyExpanded: abertoInicialmente,
        iconColor: cor,
        collapsedIconColor: cor,
        leading: Icon(icone, color: cor),
        title: Text(
          titulo,
          style: TextStyle(fontWeight: FontWeight.w800, color: cor),
        ),
        childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
        children: [
          for (final filho in filhos)
            Padding(padding: const EdgeInsets.only(top: 10), child: filho),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ClubbarColors.fundo,
      appBar: ClubbarAppBar(
        mostrarTopbar: true,
        mostrarVoltar: Navigator.canPop(context),
        mostrarSair: true,
        centralizarLogo: false,
        onSair: _sair,
        actions: [const ApiStatusIndicator(versao: '1.0.1')],
      ),
      body: SafeArea(
        child: Column(
          children: [
            ClubbarPageHeader(
              titulo: _nomeOrganizacao,
              subtitulo: '',
              mostrarVoltar: false,
              subtituloWidget: _subtituloUsuario(),
              tituloStyle: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w900,
                color: ClubbarColors.primariaEscuro,
              ),
            ),
            Expanded(
              child: _carregando
                  ? const Center(
                      child: CircularProgressIndicator(
                        color: ClubbarColors.ambar,
                      ),
                    )
                  : _organizacaoId == null || _organizacaoId == 0
                  ? const Center(child: Text('Empresa não encontrada.'))
                  : ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        _grupoArvore(
                          titulo: 'Empresa',
                          icone: Icons.business_rounded,
                          abertoInicialmente: true,
                          filhos: [
                            _grupoArvore(
                              titulo: 'Dados e acessos',
                              icone: Icons.manage_accounts_rounded,
                              filhos: [
                                _opcao(
                                  titulo: 'Empresa',
                                  subtitulo: _podeEditarOrganizacao
                                      ? 'Atualize os dados cadastrais da empresa.'
                                      : 'Disponível somente para o super administrador.',
                                  icone: Icons.business_rounded,
                                  onTap: _podeEditarOrganizacao
                                      ? _abrirOrganizacao
                                      : null,
                                ),
                                _opcao(
                                  titulo: 'Usuários e permissões',
                                  subtitulo: _cargo == 'MANAGER'
                                      ? 'Administre os usuários vinculados ao seu estabelecimento.'
                                      : 'Liste, inclua, altere e exclua acessos.',
                                  icone: Icons.manage_accounts_rounded,
                                  onTap: _abrirUsuarios,
                                ),
                              ],
                            ),
                            _grupoArvore(
                              titulo: 'Estabelecimentos',
                              icone: Icons.storefront_rounded,
                              filhos: [
                                _opcao(
                                  titulo: 'Estabelecimentos',
                                  subtitulo: _cargo == 'MANAGER'
                                      ? 'Consulte e edite os dados do seu estabelecimento.'
                                      : 'Cadastre e administre os estabelecimentos da empresa.',
                                  icone: Icons.storefront_rounded,
                                  onTap: _abrirLojas,
                                ),
                              ],
                            ),
                            _grupoArvore(
                              titulo: 'Receitas',
                              icone: Icons.restaurant_menu,
                              filhos: [
                                _opcao(
                                  titulo: 'Receitas',
                                  subtitulo:
                                      'Organize receitas, ingredientes e subreceitas.',
                                  icone: Icons.restaurant_menu,
                                  onTap:
                                      _organizacaoId == null ||
                                          !_podeVerGerencial
                                      ? null
                                      : () => Navigator.of(context).push(
                                          MaterialPageRoute(
                                            builder: (_) => ReceitasPage(
                                              organizacaoId: _organizacaoId!,
                                            ),
                                          ),
                                        ),
                                ),
                                _opcao(
                                  titulo: 'Matérias-primas',
                                  subtitulo:
                                      'Cadastre ingredientes, unidades e preços.',
                                  icone: Icons.shopping_basket_outlined,
                                  onTap:
                                      _organizacaoId == null ||
                                          !_podeVerGerencial
                                      ? null
                                      : () => Navigator.of(context).push(
                                          MaterialPageRoute(
                                            builder: (_) => MateriasPrimasPage(
                                              organizacaoId: _organizacaoId!,
                                            ),
                                          ),
                                        ),
                                ),
                              ],
                            ),
                            _grupoArvore(
                              titulo: 'Produtos e cardápios',
                              icone: Icons.shopping_bag_outlined,
                              filhos: [
                                _opcao(
                                  titulo: 'Categoria de produto',
                                  subtitulo:
                                      'Importe das categorias padrão ou crie suas categorias.',
                                  icone: Icons.category_rounded,
                                  onTap: _organizacaoId == null
                                      ? null
                                      : () => Navigator.of(context).push(
                                          MaterialPageRoute(
                                            builder: (_) =>
                                                CategoriasProdutosPage(
                                                  organizacaoId:
                                                      _organizacaoId!,
                                                ),
                                          ),
                                        ),
                                ),
                                _opcao(
                                  titulo: 'Produtos',
                                  subtitulo:
                                      'Cadastre nome, descrição, foto e situação dos produtos.',
                                  icone: Icons.local_drink_rounded,
                                  onTap:
                                      _cargo == 'SUPERADMIN' ||
                                          _cargo == 'ADMIN'
                                      ? _abrirCardapioPadraoEmpresa
                                      : null,
                                ),
                                _opcao(
                                  titulo: 'Cardápios',
                                  subtitulo:
                                      'Crie cardápios compartilháveis e seus produtos, preços, promoções e cashback.',
                                  icone: Icons.menu_book_rounded,
                                  onTap:
                                      _cargo == 'SUPERADMIN' ||
                                          _cargo == 'ADMIN'
                                      ? _abrirCardapiosEmpresa
                                      : null,
                                ),
                                _opcao(
                                  titulo: 'Cortesias e promoções',
                                  subtitulo:
                                      'Planeje cortesias e a roleta promocional sem alterar ou republicar o cardápio.',
                                  icone: Icons.casino_outlined,
                                  onTap: _organizacaoId == null
                                      ? null
                                      : () => Navigator.of(context).push(
                                          MaterialPageRoute(
                                            builder: (_) =>
                                                BeneficiosProdutosPage(
                                                  organizacaoId:
                                                      _organizacaoId!,
                                                ),
                                          ),
                                        ),
                                ),
                                _opcao(
                                  titulo: 'Imprimir cardápio',
                                  subtitulo:
                                      'Gere um PDF do cardápio com fotos e promoções.',
                                  icone: Icons.picture_as_pdf_outlined,
                                  onTap: _organizacaoId == null
                                      ? null
                                      : () => Navigator.of(context).push(
                                          MaterialPageRoute(
                                            builder: (_) =>
                                                RelatorioCardapioPage(
                                                  organizacaoId:
                                                      _organizacaoId!,
                                                ),
                                          ),
                                        ),
                                ),
                              ],
                            ),
                            _grupoArvore(
                              titulo: 'Eventos e atrações',
                              icone: Icons.event_note_rounded,
                              filhos: [
                                _opcao(
                                  titulo: 'Estilos musicais',
                                  subtitulo: _podeGerenciarAtracoes
                                      ? 'Gerencie os estilos usados nos estabelecimentos e nas atrações.'
                                      : 'Disponível para administradores da empresa.',
                                  icone: Icons.library_music_rounded,
                                  onTap: _podeGerenciarAtracoes
                                      ? _abrirEstilosMusicais
                                      : null,
                                ),
                                _opcao(
                                  titulo: 'Atrações',
                                  subtitulo: _podeGerenciarAtracoes
                                      ? 'Cadastre bandas, DJs, artistas e apresentações da empresa.'
                                      : 'Disponível para administradores da empresa.',
                                  icone: Icons.mic_external_on_rounded,
                                  onTap: _podeGerenciarAtracoes
                                      ? _abrirAtracoes
                                      : null,
                                ),
                                _opcao(
                                  titulo: 'Modalidades e benefícios',
                                  subtitulo:
                                      'Crie modalidades e benefícios próprios para usar nos seus eventos.',
                                  icone: Icons.confirmation_number_outlined,
                                  onTap: _podeGerenciarAtracoes
                                      ? _abrirCatalogoIngressos
                                      : null,
                                ),
                                _opcao(
                                  titulo: 'Eventos',
                                  subtitulo:
                                      'Cadastre e configure os eventos padrão que serão usados na agenda.',
                                  icone: Icons.event_note_rounded,
                                  onTap: _podeGerenciarAtracoes
                                      ? _abrirGerenciarEventos
                                      : null,
                                ),
                                _opcao(
                                  titulo: 'Agenda',
                                  subtitulo:
                                      'Associe eventos padrão às datas de cada estabelecimento.',
                                  icone: Icons.calendar_month_rounded,
                                  onTap: _abrirAgendaMensal,
                                ),
                              ],
                            ),
                            _grupoArvore(
                              titulo: 'Integração Mercado Pago',
                              icone: Icons.account_balance_wallet_rounded,
                              filhos: [
                                _opcao(
                                  titulo: 'Titular financeiro',
                                  subtitulo:
                                      'Pessoa física ou jurídica responsável pelos recebimentos.',
                                  icone: Icons.account_balance_wallet_rounded,
                                  onTap: () => _abrirFinanceiro(),
                                ),
                                _opcao(
                                  titulo: 'Terminal Point da loja',
                                  subtitulo:
                                      'Associe ou desassocie a maquininha.',
                                  icone: Icons.point_of_sale_outlined,
                                  onTap:
                                      _podeVerGerencial &&
                                          _organizacaoId != null
                                      ? () => Navigator.of(context).push(
                                          MaterialPageRoute(
                                            builder: (_) =>
                                                TerminalPointLojaPage(
                                                  organizacaoId:
                                                      _organizacaoId!,
                                                ),
                                          ),
                                        )
                                      : null,
                                ),
                                if (_mostrarAsaas)
                                  _opcao(
                                    titulo: 'Extrato Asaas',
                                    subtitulo:
                                        'Consulte o saldo e as transações recebidas na sua subconta.',
                                    icone: Icons.receipt_long_rounded,
                                    onTap: _podeVerGerencial
                                        ? _abrirExtratoAsaas
                                        : null,
                                  ),
                                _opcao(
                                  titulo: 'Extrato Mercado Pago',
                                  subtitulo:
                                      'Consulte os pagamentos da conta Mercado Pago conectada.',
                                  icone: Icons.receipt_long_rounded,
                                  onTap: _podeReconciliarCancelamentos
                                      ? () => Navigator.of(context).push(
                                          MaterialPageRoute(
                                            builder: (_) =>
                                                const ExtratoMercadoPagoPage(),
                                          ),
                                        )
                                      : null,
                                ),
                                if (_mostrarAsaas)
                                  _opcao(
                                    titulo:
                                        'Cancelamentos em processamento — Asaas',
                                    subtitulo: _podeReconciliarCancelamentos
                                        ? 'Consulte o Asaas e conclua ou reverta cancelamentos pendentes.'
                                        : 'Disponível para administradores da empresa.',
                                    icone: Icons.currency_exchange_rounded,
                                    onTap: _podeReconciliarCancelamentos
                                        ? _abrirReconciliacaoCancelamentos
                                        : null,
                                  ),
                                _opcao(
                                  titulo:
                                      'Cancelamentos em processamento — Mercado Pago',
                                  subtitulo:
                                      'Consulte e conclua cancelamentos confirmados pelo Mercado Pago.',
                                  icone: Icons.currency_exchange_rounded,
                                  onTap: _podeReconciliarCancelamentos
                                      ? () => _abrirReconciliacaoCancelamentos(
                                          'MERCADO_PAGO',
                                        )
                                      : null,
                                ),
                              ],
                            ),
                            _grupoArvore(
                              titulo: 'Meus clientes',
                              icone: Icons.tune_rounded,
                              filhos: [
                                _opcao(
                                  titulo: 'Clientes e compras',
                                  subtitulo:
                                      'Consulte os cadastros e o histórico completo de compras dos clientes.',
                                  icone: Icons.people_alt_rounded,
                                  onTap: _podeVerGerencial
                                      ? _abrirClientesCompras
                                      : null,
                                ),
                                _opcao(
                                  titulo: 'Campanhas de Marketing',
                                  subtitulo:
                                      'Prepare mensagens de marketing para seus clientes.',
                                  icone: Icons.campaign_outlined,
                                  onTap:
                                      _podeVerGerencial &&
                                          _organizacaoId != null
                                      ? () => Navigator.of(context).push(
                                          MaterialPageRoute(
                                            builder: (_) =>
                                                CampanhasPromocionaisPage(
                                                  organizacaoId:
                                                      _organizacaoId!,
                                                ),
                                          ),
                                        )
                                      : null,
                                ),
                                _opcao(
                                  titulo: 'Campanhas Automatizadas',
                                  subtitulo:
                                      'Configure avisos automáticos para seus clientes.',
                                  icone: Icons.notifications_active_outlined,
                                  onTap:
                                      _podeVerGerencial &&
                                          _organizacaoId != null
                                      ? () => Navigator.of(context).push(
                                          MaterialPageRoute(
                                            builder: (_) =>
                                                CampanhasAutomatizadasPage(
                                                  organizacaoId:
                                                      _organizacaoId!,
                                                ),
                                          ),
                                        )
                                      : null,
                                ),
                                _opcao(
                                  titulo: 'Pedidos para entrega',
                                  subtitulo:
                                      'Aceite pedidos, acompanhe o despacho e a confirmação pelo QR Code.',
                                  icone: Icons.delivery_dining_rounded,
                                  onTap: _podeVerGerencial
                                      ? _abrirPedidosEntrega
                                      : null,
                                ),
                              ],
                            ),
                            _grupoArvore(
                              titulo: 'Gerencial - Produtos',
                              icone: Icons.analytics_rounded,
                              filhos: [
                                _opcao(
                                  titulo: 'Acompanhamento de campanhas',
                                  subtitulo:
                                      'Consulte a validade e a quantidade restante das campanhas.',
                                  icone: Icons.campaign_outlined,
                                  onTap:
                                      _podeVerGerencial &&
                                          _organizacaoId != null
                                      ? () => Navigator.of(context).push(
                                          MaterialPageRoute(
                                            builder: (_) =>
                                                AcompanhamentoCampanhasPage(
                                                  organizacaoId:
                                                      _organizacaoId!,
                                                ),
                                          ),
                                        )
                                      : null,
                                ),
                                _opcao(
                                  titulo: 'Produtos vendidos/resgatados/entregues',
                                  subtitulo:
                                      'Consulte os produtos vendidos e confira se foram entregues.',
                                  icone: Icons.receipt_long_rounded,
                                  onTap: _podeVerGerencial
                                      ? _abrirComprasProdutos
                                      : null,
                                ),
                                _opcao(
                                  titulo: 'Vendas de produtos no período',
                                  subtitulo:
                                      'Veja os cupons, as entregas e os valores das vendas.',
                                  icone: Icons.point_of_sale_outlined,
                                  onTap:
                                      _podeVerGerencial &&
                                          _organizacaoId != null
                                      ? () => Navigator.of(context).push(
                                          MaterialPageRoute<void>(
                                            builder: (_) =>
                                                VendasProdutosPeriodoPage(
                                                  organizacaoId:
                                                      _organizacaoId!,
                                                ),
                                          ),
                                        )
                                      : null,
                                ),
                              ],
                            ),
                            _grupoArvore(
                              titulo: 'Gerencial - Ingressos',
                              icone: Icons.confirmation_number_rounded,
                              filhos: [
                                _opcao(
                                  titulo: 'Ingressos vendidos/resgatados',
                                  subtitulo:
                                      'Acompanhe as vendas de ingressos por evento.',
                                  icone: Icons.monitor_heart_rounded,
                                  onTap: _podeVerGerencial
                                      ? () => _abrirAcompanhamentoVendas(
                                          TipoAcompanhamento.ingressos,
                                        )
                                      : null,
                                ),
                              ],
                            ),
                            _grupoArvore(
                              titulo: 'Painel - Gerencial',
                              icone: Icons.analytics_rounded,
                              filhos: [
                                _opcao(
                                  titulo: 'Visão gerencial - empresa',
                                  subtitulo:
                                      'Acompanhe suas vendas por estabelecimento, produtos e ingressos.',
                                  icone: Icons.analytics_rounded,
                                  onTap: _podeVerGerencial
                                      ? _abrirGerencial
                                      : null,
                                ),
                              ],
                            ),
                            _grupoArvore(
                              titulo: 'Segurança',
                              icone: Icons.security_rounded,
                              filhos: [
                                _opcao(
                                  titulo: 'Auditoria',
                                  subtitulo: _podeGerenciarAtracoes
                                      ? 'Consulte alterações realizadas pelos usuários da empresa.'
                                      : 'Disponível para administradores da empresa.',
                                  icone: Icons.fact_check_outlined,
                                  onTap: _podeGerenciarAtracoes
                                      ? _abrirAuditoria
                                      : null,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
