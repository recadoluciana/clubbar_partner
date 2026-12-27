import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/config/api_config.dart';
import '../../core/repositories/evento_repository.dart';
import '../../core/repositories/loja_repository.dart';
import '../../core/theme/clubbar_colors.dart';
import '../../core/utils/horario_brasil.dart';
import '../../core/utils/text_normalizer.dart';
import '../../core/widgets/app_snackbar.dart';
import '../../core/widgets/clubbar_app_bar.dart';
import '../../core/widgets/clubbar_action_bar.dart';
import '../../core/widgets/clubbar_card.dart';
import '../../core/widgets/clubbar_page_header.dart';
import '../../models/evento.dart';
import '../../models/loja.dart';
import 'evento_form_page.dart';

class EventoListPage extends StatefulWidget {
  final int organizacaoId;
  final int? lojaIdInicial;
  final bool fixarLoja;
  final DateTime? dataInicialAgendamento;

  const EventoListPage({
    super.key,
    required this.organizacaoId,
    this.lojaIdInicial,
    this.fixarLoja = false,
    this.dataInicialAgendamento,
  });

  @override
  State<EventoListPage> createState() => _EventoListPageState();
}

class _EventoListPageState extends State<EventoListPage> {
  final EventoRepository _repository = EventoRepository();
  final LojaRepository _lojaRepository = LojaRepository();
  final TextEditingController _buscaController = TextEditingController();

  bool _carregando = true;
  bool _excluindo = false;
  int? _sincronizandoDescricaoId;
  int? _alterandoStatusEventoId;
  int? _eventoSelecionadoId;
  String? _erro;

  List<Evento> _eventos = [];
  List<Evento> _eventosFiltrados = [];
  List<Loja> _lojas = [];
  int? _lojaIdSelecionada;

  bool get _modoSelecaoAgenda => widget.dataInicialAgendamento != null;

  @override
  void initState() {
    super.initState();
    _lojaIdSelecionada = widget.lojaIdInicial;
    _carregarLojas();
  }

  @override
  void dispose() {
    _buscaController.dispose();
    super.dispose();
  }

  String _extrairMensagemErro(Object erro) {
    final texto = erro.toString();

    try {
      final inicio = texto.indexOf('{');
      final fim = texto.lastIndexOf('}');

      if (inicio != -1 && fim != -1 && fim > inicio) {
        final decoded = jsonDecode(texto.substring(inicio, fim + 1));
        if (decoded is Map && decoded['detail'] != null) {
          return decoded['detail'].toString();
        }
      }
    } catch (_) {}

    final mensagem = texto
        .replaceFirst('Exception: ', '')
        .replaceFirst('Exception:', '')
        .trim();

    return AppSnackBar.mensagemSegura(
      mensagem.isEmpty ? 'Ocorreu um erro inesperado.' : mensagem,
    );
  }

  String _nomeLojaSelecionada() {
    final lojaId = _lojaIdSelecionada;
    if (lojaId == null) return '';

    for (final loja in _lojas) {
      if (loja.lojaId == lojaId) return loja.nmloja;
    }
    return '';
  }

  String _montarUrlBanner(Evento evento) {
    final caminho = (evento.urlbannerevento ?? '').trim();
    if (caminho.isEmpty) return '';
    if (caminho.startsWith('http://') || caminho.startsWith('https://')) {
      return caminho;
    }
    return caminho.startsWith('/')
        ? '${ApiConfig.baseUrl}$caminho'
        : '${ApiConfig.baseUrl}/$caminho';
  }

  Future<void> _carregarLojas() async {
    setState(() {
      _carregando = true;
      _erro = null;
    });

    try {
      final lojas = await _lojaRepository.listar(widget.organizacaoId);
      if (!mounted) return;

      int? selecionada = widget.fixarLoja
          ? widget.lojaIdInicial ?? _lojaIdSelecionada
          : null;
      if (widget.fixarLoja && lojas.isNotEmpty) {
        if (!lojas.any((loja) => loja.lojaId == selecionada)) {
          selecionada = lojas.first.lojaId;
        }
      } else {
        selecionada = null;
      }

      setState(() {
        _lojas = lojas;
        _lojaIdSelecionada = selecionada;
      });

      await _carregarEventos();
    } catch (e) {
      if (!mounted) return;
      final mensagem = _extrairMensagemErro(e);
      setState(() {
        _carregando = false;
        _erro = mensagem;
      });
      AppSnackBar.erro(context, mensagem);
    }
  }

  Future<void> _carregarEventos() async {
    setState(() {
      _carregando = true;
      _erro = null;
    });

    try {
      final lista = await _repository.listar();
      if (!mounted) return;
      setState(() {
        _eventos = lista;
        _eventosFiltrados = _aplicarFiltro(lista, _buscaController.text);
        _carregando = false;
      });
    } catch (e) {
      if (!mounted) return;
      final mensagem = _extrairMensagemErro(e);
      setState(() {
        _carregando = false;
        _erro = mensagem;
      });
      AppSnackBar.erro(context, mensagem);
    }
  }

  List<Evento> _aplicarFiltro(List<Evento> eventos, String texto) {
    final busca = normalizarTextoBusca(texto);
    if (busca.isEmpty) return List<Evento>.from(eventos);

    return eventos.where((evento) {
      return evento.eventoId.toString().contains(busca) ||
          normalizarTextoBusca(evento.nmtituloevento).contains(busca) ||
          normalizarTextoBusca(evento.statusevento ?? '').contains(busca) ||
          normalizarTextoBusca(evento.nmlocalevento ?? '').contains(busca) ||
          normalizarTextoBusca(evento.dsendlocevento ?? '').contains(busca);
    }).toList();
  }

  void _filtrar(String texto) {
    setState(() {
      _eventosFiltrados = _aplicarFiltro(_eventos, texto);
    });
  }

  void _limparBusca() {
    _buscaController.clear();
    _filtrar('');
    FocusScope.of(context).unfocus();
  }

  Future<void> _abrirNovoEvento() async {
    final resultado = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => EventoFormPage(organizacaoId: widget.organizacaoId),
      ),
    );

    if (resultado == true) await _carregarEventos();
  }

  Future<void> _abrirEdicao(Evento evento) async {
    final resultado = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) =>
            EventoFormPage(organizacaoId: widget.organizacaoId, evento: evento),
      ),
    );

    if (resultado == true) await _carregarEventos();
  }

  Future<bool> _agendarEvento(Evento evento) async {
    int? lojaId = widget.fixarLoja
        ? _lojaIdSelecionada
        : _lojas.firstOrNull?.lojaId;
    final hoje = HorarioBrasil.agora();
    final hojeSemHora = DateTime(hoje.year, hoje.month, hoje.day);
    final sugestao = widget.dataInicialAgendamento;
    final dataSugerida = sugestao != null && !sugestao.isBefore(hojeSemHora)
        ? DateTime(sugestao.year, sugestao.month, sugestao.day)
        : hojeSemHora;
    final data = _modoSelecaoAgenda
        ? dataSugerida
        : await showDatePicker(
            context: context,
            initialDate: dataSugerida,
            firstDate: hojeSemHora,
            lastDate: DateTime(hoje.year + 5),
          );
    if (data == null || !mounted) return false;
    final hora = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 20, minute: 0),
      helpText: 'Horário de início',
    );
    if (hora == null || !mounted) return false;
    final inicio = DateTime(
      data.year,
      data.month,
      data.day,
      hora.hour,
      hora.minute,
    );
    final fimSugerido = inicio.add(const Duration(hours: 4));
    final horaFim = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(fimSugerido),
      helpText: 'Horário de término',
    );
    if (horaFim == null || !mounted) return false;
    var fim = DateTime(
      data.year,
      data.month,
      data.day,
      horaFim.hour,
      horaFim.minute,
    );
    if (!fim.isAfter(inicio)) fim = fim.add(const Duration(days: 1));
    var recorrencia = 'UNICA';
    var repeticoes = 1;
    final loja = _lojas.where((x) => x.lojaId == lojaId).firstOrNull;
    final capacidadeController = TextEditingController(
      text: loja?.capacidadeTotal?.toString() ?? '',
    );
    final setorController = TextEditingController(text: 'Único');
    final precoController = TextEditingController(
      text: evento.vrPrecoPadrao.toStringAsFixed(2).replaceAll('.', ','),
    );
    final localController = TextEditingController(text: evento.nmlocalevento);
    final enderecoController = TextEditingController(
      text: evento.dsendlocevento,
    );
    String? erroCapacidade;
    final confirmar = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (_, setLocal) => AlertDialog(
          title: const Text('Programar ocorrência'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.schedule_rounded),
                  title: const Text(
                    'Período do evento',
                    style: TextStyle(fontSize: 15),
                  ),
                  subtitle: Text(
                    '${DateFormat("dd/MM/yyyy 'às' HH:mm").format(inicio)} até '
                    '${DateFormat("dd/MM/yyyy 'às' HH:mm").format(fim)}',
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
                DropdownButtonFormField<int>(
                  initialValue: lojaId,
                  isExpanded: true,
                  style: const TextStyle(fontSize: 14),
                  decoration: const InputDecoration(
                    labelText: 'Estabelecimento',
                    prefixIcon: Icon(Icons.storefront_rounded),
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                  ),
                  items: _lojas
                      .map(
                        (loja) => DropdownMenuItem<int>(
                          value: loja.lojaId,
                          child: Text(
                            loja.nmloja,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: widget.fixarLoja
                      ? null
                      : (valor) => setLocal(() {
                          lojaId = valor;
                          final selecionada = _lojas
                              .where((x) => x.lojaId == valor)
                              .firstOrNull;
                          capacidadeController.text =
                              selecionada?.capacidadeTotal?.toString() ?? '';
                        }),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: capacidadeController,
                  keyboardType: TextInputType.number,
                  style: const TextStyle(fontSize: 14),
                  decoration: InputDecoration(
                    labelText: 'Capacidade deste evento',
                    errorText: erroCapacidade,
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                  ),
                  onChanged: (_) {
                    if (erroCapacidade != null) {
                      setLocal(() => erroCapacidade = null);
                    }
                  },
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: setorController,
                  textCapitalization: TextCapitalization.words,
                  style: const TextStyle(fontSize: 14),
                  decoration: const InputDecoration(
                    labelText: 'Primeiro setor',
                    hintText: 'Ex.: Pista, Camarote ou Área VIP',
                    helperText: 'O sistema criará o Lote 1 para este setor.',
                    helperStyle: TextStyle(fontSize: 11),
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: precoController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  style: const TextStyle(fontSize: 14),
                  decoration: const InputDecoration(
                    labelText: 'Preço padrão do lote nesta data',
                    prefixText: 'R\$ ',
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: localController,
                  style: const TextStyle(fontSize: 14),
                  decoration: const InputDecoration(
                    labelText: 'Local (opcional)',
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: enderecoController,
                  style: const TextStyle(fontSize: 14),
                  decoration: const InputDecoration(
                    labelText: 'Endereço (opcional)',
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: recorrencia,
                  style: const TextStyle(fontSize: 14),
                  decoration: const InputDecoration(
                    labelText: 'Repetição',
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'UNICA',
                      child: Text('Somente esta data'),
                    ),
                    DropdownMenuItem(
                      value: 'SEMANAL',
                      child: Text('Toda semana'),
                    ),
                    DropdownMenuItem(
                      value: 'QUINZENAL',
                      child: Text('A cada 15 dias'),
                    ),
                    DropdownMenuItem(value: 'MENSAL', child: Text('Todo mês')),
                  ],
                  onChanged: (v) => setLocal(() {
                    recorrencia = v!;
                    if (v == 'UNICA') repeticoes = 1;
                  }),
                ),
                if (recorrencia != 'UNICA') ...[
                  const SizedBox(height: 8),
                  TextFormField(
                    initialValue: '$repeticoes',
                    keyboardType: TextInputType.number,
                    style: const TextStyle(fontSize: 14),
                    decoration: const InputDecoration(
                      labelText: 'Quantidade de datas',
                      isDense: true,
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                    ),
                    onChanged: (v) => repeticoes = int.tryParse(v) ?? 1,
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              style: TextButton.styleFrom(foregroundColor: Colors.red),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () {
                final capacidade =
                    int.tryParse(capacidadeController.text.trim()) ?? 0;
                if (capacidade <= 0) {
                  setLocal(
                    () => erroCapacidade = 'Informe a capacidade deste evento.',
                  );
                  return;
                }
                Navigator.pop(dialogContext, true);
              },
              child: const Text('Adicionar à agenda'),
            ),
          ],
        ),
      ),
    );
    if (confirmar != true) {
      capacidadeController.dispose();
      setorController.dispose();
      precoController.dispose();
      localController.dispose();
      enderecoController.dispose();
      return false;
    }
    if (lojaId == null) {
      capacidadeController.dispose();
      setorController.dispose();
      precoController.dispose();
      localController.dispose();
      enderecoController.dispose();
      if (mounted) {
        AppSnackBar.aviso(
          context,
          'Selecione o estabelecimento da ocorrência.',
        );
      }
      return false;
    }
    final capacidade = int.tryParse(capacidadeController.text.trim()) ?? 0;
    final nomeSetor = setorController.text.trim();
    final preco =
        double.tryParse(precoController.text.trim().replaceAll(',', '.')) ?? -1;
    final local = localController.text;
    final endereco = enderecoController.text;
    capacidadeController.dispose();
    setorController.dispose();
    precoController.dispose();
    localController.dispose();
    enderecoController.dispose();
    if (capacidade <= 0) {
      if (mounted) {
        AppSnackBar.aviso(context, 'Informe a capacidade desta sessão.');
      }
      return false;
    }
    if (nomeSetor.isEmpty) {
      if (mounted) AppSnackBar.aviso(context, 'Informe o primeiro setor.');
      return false;
    }
    if (preco < 0) {
      if (mounted) AppSnackBar.aviso(context, 'Informe um preço válido.');
      return false;
    }
    try {
      await _repository.agendar(
        modeloId: evento.eventoId,
        lojaId: lojaId!,
        inicio: inicio,
        fim: fim,
        capacidade: capacidade,
        nomeSetorInicial: nomeSetor,
        precoInteira: preco,
        recorrencia: recorrencia,
        repeticoes: repeticoes.clamp(1, 60),
        local: local,
        endereco: endereco,
      );
      if (mounted) {
        AppSnackBar.sucesso(
          context,
          recorrencia == 'UNICA'
              ? 'Evento adicionado à agenda.'
              : '$repeticoes datas criadas na agenda.',
        );
      }
      return true;
    } catch (e) {
      if (mounted) AppSnackBar.erro(context, _extrairMensagemErro(e));
      return false;
    }
  }

  Future<bool> _confirmarExclusao(Evento evento) async {
    final confirmar = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: ClubbarColors.fundo,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
          ),
          title: const Row(
            children: [
              Icon(
                Icons.warning_amber_rounded,
                color: ClubbarColors.erro,
                size: 30,
              ),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Excluir evento',
                  style: TextStyle(fontWeight: FontWeight.w900),
                ),
              ),
            ],
          ),
          content: Text(
            'Deseja realmente excluir o evento "${evento.nmtituloevento}"?\n\n'
            'Os lotes vinculados podem impedir a exclusão.',
            style: const TextStyle(height: 1.4),
          ),
          actions: [
            OutlinedButton.icon(
              onPressed: () => Navigator.pop(dialogContext, false),
              icon: const Icon(Icons.close_rounded),
              label: const Text(
                'Cancelar',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: ClubbarColors.textoPrincipal,
                side: const BorderSide(color: ClubbarColors.borda),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
            ElevatedButton.icon(
              onPressed: () => Navigator.pop(dialogContext, true),
              icon: const Icon(Icons.delete_rounded),
              label: const Text(
                'Excluir',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: ClubbarColors.erro,
                foregroundColor: ClubbarColors.branco,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ],
        );
      },
    );

    return confirmar == true;
  }

  Future<void> _excluirEvento(Evento evento) async {
    if (_excluindo) return;
    if (!await _confirmarExclusao(evento)) return;

    setState(() => _excluindo = true);

    try {
      await _repository.excluir(evento.eventoId);
      if (!mounted) return;
      AppSnackBar.sucesso(context, 'Evento excluído com sucesso.');
      await _carregarEventos();
    } catch (e) {
      if (!mounted) return;
      AppSnackBar.erro(context, _extrairMensagemErro(e));
    } finally {
      if (mounted) setState(() => _excluindo = false);
    }
  }

  bool _eventoAtivo(Evento evento) {
    final status = (evento.statusevento ?? 'ATIVO').trim().toUpperCase();
    return status == 'ATIVO' || status == 'ATIVA';
  }

  Future<void> _alterarStatusEvento(Evento evento) async {
    if (_alterandoStatusEventoId != null) return;
    final ativo = _eventoAtivo(evento);
    setState(() => _alterandoStatusEventoId = evento.eventoId);
    try {
      await _repository.atualizar(
        eventoId: evento.eventoId,
        status: ativo ? 'INATIVO' : 'ATIVO',
      );
      if (!mounted) return;
      AppSnackBar.sucesso(
        context,
        ativo ? 'Evento inativado com sucesso.' : 'Evento ativado com sucesso.',
      );
      await _carregarEventos();
    } catch (e) {
      if (!mounted) return;
      AppSnackBar.erro(context, _extrairMensagemErro(e));
    } finally {
      if (mounted) setState(() => _alterandoStatusEventoId = null);
    }
  }

  Future<void> _confirmarSelecaoEvento() async {
    final id = _eventoSelecionadoId;
    if (id == null) return;
    final evento = _eventos.firstWhere((item) => item.eventoId == id);
    if (!_eventoAtivo(evento)) {
      AppSnackBar.aviso(
        context,
        'Ative o evento antes de adicioná-lo à agenda.',
      );
      return;
    }
    final agendado = await _agendarEvento(evento);
    if (agendado && mounted) Navigator.pop(context, true);
  }

  Widget _campoBusca() {
    return TextField(
      controller: _buscaController,
      onChanged: _filtrar,
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: 'Buscar evento',
        prefixIcon: const Icon(
          Icons.search_rounded,
          color: ClubbarColors.textoSecundario,
        ),
        suffixIcon: _buscaController.text.isNotEmpty
            ? IconButton(
                onPressed: _limparBusca,
                icon: const Icon(Icons.close_rounded),
              )
            : null,
        filled: true,
        fillColor: ClubbarColors.branco,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: ClubbarColors.borda),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: ClubbarColors.borda),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: ClubbarColors.ambar, width: 2),
        ),
      ),
    );
  }

  Widget _botaoCircularHeader({
    required String tooltip,
    required IconData icone,
    required VoidCallback? onPressed,
  }) {
    return Tooltip(
      message: tooltip,
      child: SizedBox.square(
        dimension: 40,
        child: IconButton(
          onPressed: onPressed,
          icon: Icon(icone, size: 22),
          color: ClubbarColors.preto,
          disabledColor: ClubbarColors.textoSecundario,
          style: IconButton.styleFrom(
            backgroundColor: ClubbarColors.ambar,
            disabledBackgroundColor: ClubbarColors.borda,
            shape: const CircleBorder(),
          ),
        ),
      ),
    );
  }

  Widget _acoesHeader() {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _botaoCircularHeader(
          tooltip: 'Atualizar',
          icone: Icons.refresh_rounded,
          onPressed: _carregando ? null : _carregarEventos,
        ),
      ],
    );
  }

  Future<void> _abrirSincronizacaoDescricao(Evento evento) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sincronizar descrição'),
        content: Text(
          'A descrição atual de “${evento.nmtituloevento}” será aplicada a todos os eventos agendados que ainda não começaram. Eventos já iniciados não serão alterados. Deseja continuar?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Confirmar'),
          ),
        ],
      ),
    );
    if (confirmar != true || !mounted) return;
    setState(() => _sincronizandoDescricaoId = evento.eventoId);
    try {
      final total = await _repository.sincronizarDescricao(evento.eventoId);
      if (!mounted) return;
      AppSnackBar.sucesso(
        context,
        total == 0
            ? 'Nenhum evento futuro encontrado para atualizar.'
            : '$total evento(s) futuro(s) atualizado(s).',
      );
    } catch (e) {
      if (!mounted) return;
      AppSnackBar.erro(context, _extrairMensagemErro(e));
    } finally {
      if (mounted) setState(() => _sincronizandoDescricaoId = null);
    }
  }

  Widget _bannerEvento(Evento evento) {
    final url = _montarUrlBanner(evento);

    Widget placeholder() {
      return Container(
        color: ClubbarColors.ambarClaro,
        alignment: Alignment.center,
        child: const Icon(
          Icons.event_rounded,
          size: 54,
          color: ClubbarColors.preto,
        ),
      );
    }

    if (url.isEmpty) return placeholder();

    return ColoredBox(
      color: ClubbarColors.fundo,
      child: Image.network(
        url,
        fit: BoxFit.contain,
        alignment: Alignment.center,
        width: double.infinity,
        height: 180,
        errorBuilder: (_, _, _) => placeholder(),
      ),
    );
  }

  Widget _chipStatus(Evento evento) {
    final ativo = _eventoAtivo(evento);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: ativo ? ClubbarColors.sucessoClaro : ClubbarColors.erroClaro,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        ativo ? 'Ativo' : 'Inativo',
        style: TextStyle(
          color: ativo ? ClubbarColors.sucesso : ClubbarColors.erro,
          fontSize: 11,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }

  Widget _cardEvento(Evento evento) {
    final preco = NumberFormat.currency(
      locale: 'pt_BR',
      symbol: 'R\$',
    ).format(evento.vrPrecoPadrao);
    final ativo = _eventoAtivo(evento);
    final alterandoStatus = _alterandoStatusEventoId == evento.eventoId;
    final sincronizandoDescricao = _sincronizandoDescricaoId == evento.eventoId;
    final selecionado = _eventoSelecionadoId == evento.eventoId;

    return ClubbarCard(
      margin: const EdgeInsets.only(bottom: 10),
      elevation: 1,
      padding: EdgeInsets.zero,
      child: InkWell(
        onTap: !_modoSelecaoAgenda
            ? null
            : () {
                if (!ativo) {
                  AppSnackBar.aviso(
                    context,
                    'Ative o evento antes de adicioná-lo à agenda.',
                  );
                  return;
                }
                setState(() => _eventoSelecionadoId = evento.eventoId);
              },
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: SizedBox(
                      width: 76,
                      height: 76,
                      child: _bannerEvento(evento),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          evento.nmtituloevento,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            _chipStatus(evento),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Preço padrão: $preco',
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: ClubbarColors.textoSecundario,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (_modoSelecaoAgenda)
                    IconButton(
                      tooltip: ativo ? 'Selecionar evento' : 'Evento inativo',
                      onPressed: ativo
                          ? () => setState(
                              () => _eventoSelecionadoId = evento.eventoId,
                            )
                          : null,
                      icon: Icon(
                        selecionado
                            ? Icons.radio_button_checked_rounded
                            : Icons.radio_button_unchecked_rounded,
                        color: selecionado
                            ? ClubbarColors.primaria
                            : ClubbarColors.textoSecundario,
                      ),
                    )
                  else
                    PopupMenuButton<String>(
                      tooltip: 'Ações do evento',
                      onSelected: (acao) {
                        switch (acao) {
                          case 'editar':
                            _abrirEdicao(evento);
                          case 'sincronizar_descricao':
                            _abrirSincronizacaoDescricao(evento);
                          case 'excluir':
                            _excluirEvento(evento);
                        }
                      },
                      itemBuilder: (_) => [
                        PopupMenuItem(
                          value: 'editar',
                          child: ListTile(
                            leading: Icon(
                              Icons.edit_rounded,
                              color: Colors.blue,
                            ),
                            title: Text('Editar evento'),
                          ),
                        ),
                        PopupMenuItem(
                          value: 'sincronizar_descricao',
                          child: ListTile(
                            leading: Icon(
                              Icons.sync_rounded,
                              color: ClubbarColors.primaria,
                            ),
                            title: Text(
                              sincronizandoDescricao
                                  ? 'Sincronizando descrição...'
                                  : 'Sincronizar descrição futura',
                            ),
                          ),
                        ),
                        PopupMenuItem(
                          value: 'excluir',
                          child: ListTile(
                            leading: Icon(
                              Icons.delete_outline_rounded,
                              color: ClubbarColors.erro,
                            ),
                            title: Text('Excluir evento'),
                          ),
                        ),
                      ],
                      icon: const Icon(Icons.more_vert_rounded),
                    ),
                ],
              ),
              if (!_modoSelecaoAgenda) ...[
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: OutlinedButton.icon(
                    onPressed: alterandoStatus
                        ? null
                        : () => _alterarStatusEvento(evento),
                    icon: alterandoStatus
                        ? const SizedBox.square(
                            dimension: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Icon(
                            ativo
                                ? Icons.pause_circle_outline_rounded
                                : Icons.play_circle_outline_rounded,
                            size: 18,
                          ),
                    label: Text(ativo ? 'Inativar' : 'Ativar'),
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      foregroundColor: ativo
                          ? ClubbarColors.erro
                          : ClubbarColors.sucesso,
                      side: BorderSide(
                        color: ativo
                            ? ClubbarColors.erro
                            : ClubbarColors.sucesso,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _estadoVazio() {
    final temBusca = _buscaController.text.trim().isNotEmpty;

    return ClubbarCard(
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 34),
        child: Column(
          children: [
            Container(
              width: 76,
              height: 76,
              decoration: const BoxDecoration(
                color: ClubbarColors.ambarClaro,
                shape: BoxShape.circle,
              ),
              child: Icon(
                temBusca ? Icons.search_off_rounded : Icons.event_rounded,
                size: 39,
                color: ClubbarColors.preto,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              temBusca
                  ? 'Nenhum evento encontrado'
                  : 'Nenhum evento cadastrado',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 7),
            Text(
              temBusca
                  ? 'Tente pesquisar por outro título, local ou situação.'
                  : 'Cadastre o primeiro evento padrão da organização.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13,
                height: 1.4,
                color: ClubbarColors.textoSecundario,
              ),
            ),
            if (!temBusca) ...[
              const SizedBox(height: 20),
              ElevatedButton.icon(
                onPressed: _abrirNovoEvento,
                icon: const Icon(Icons.add_rounded),
                label: const Text(
                  'Cadastrar evento',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: ClubbarColors.ambar,
                  foregroundColor: ClubbarColors.preto,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _estadoErro() {
    return ClubbarCard(
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 30),
        child: Column(
          children: [
            Icon(
              Icons.cloud_off_rounded,
              size: 62,
              color: Colors.grey.shade400,
            ),
            const SizedBox(height: 14),
            const Text(
              'Não foi possível carregar os eventos',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 8),
            Text(
              _erro ?? 'Tente novamente em instantes.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                height: 1.4,
                color: ClubbarColors.textoSecundario,
              ),
            ),
            const SizedBox(height: 18),
            ElevatedButton.icon(
              onPressed: _carregarEventos,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text(
                'Tentar novamente',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: ClubbarColors.ambar,
                foregroundColor: ClubbarColors.preto,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _conteudoLista() {
    if (_carregando) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.only(top: 60),
          child: CircularProgressIndicator(color: ClubbarColors.ambar),
        ),
      );
    }
    if (_erro != null) return _estadoErro();
    if (_eventosFiltrados.isEmpty) return _estadoVazio();
    return Column(children: _eventosFiltrados.map(_cardEvento).toList());
  }

  @override
  Widget build(BuildContext context) {
    final nomeLoja = _nomeLojaSelecionada();

    return Scaffold(
      backgroundColor: ClubbarColors.fundo,
      appBar: ClubbarAppBar(mostrarVoltar: true, actions: [_acoesHeader()]),
      bottomNavigationBar: ClubbarActionBar(
        actions: _modoSelecaoAgenda
            ? [
                ClubbarAddButton(
                  onPressed: _eventoSelecionadoId == null
                      ? null
                      : _confirmarSelecaoEvento,
                  label: 'Selecionar evento',
                  icon: Icons.check_rounded,
                ),
              ]
            : [
                ClubbarAddButton(
                  onPressed: _abrirNovoEvento,
                  label: 'Adicionar evento padrão',
                ),
              ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            ClubbarPageHeader(
              titulo: _modoSelecaoAgenda ? 'Selecionar evento' : 'Eventos',
              subtitulo: _modoSelecaoAgenda
                  ? 'Escolha um evento para ${DateFormat('dd/MM/yyyy').format(widget.dataInicialAgendamento!)}'
                  : _carregando
                  ? 'Carregando eventos padrão...'
                  : '${widget.fixarLoja && nomeLoja.isNotEmpty ? '$nomeLoja • ' : ''}${_eventos.length} '
                        '${_eventos.length == 1 ? 'evento' : 'eventos'}',
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
              child: Column(children: [_campoBusca()]),
            ),
            const SizedBox(height: 14),
            Expanded(
              child: RefreshIndicator(
                onRefresh: _carregarEventos,
                color: ClubbarColors.ambar,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 90),
                  children: [_conteudoLista()],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
