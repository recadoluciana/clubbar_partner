import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:audioplayers/audioplayers.dart';

import '../../core/config/api_config.dart';
import '../../core/repositories/atracao_repository.dart';
import '../../core/repositories/evento_lote_repository.dart';
import '../../core/repositories/evento_repository.dart';
import '../../core/theme/clubbar_colors.dart';
import '../../core/utils/horario_brasil.dart';
import '../../core/widgets/app_snackbar.dart';
import '../../core/widgets/clubbar_action_bar.dart';
import '../../core/widgets/clubbar_app_bar.dart';
import '../../core/widgets/clubbar_calendar_delegate.dart';
import '../../core/widgets/clubbar_card.dart';
import '../../core/widgets/clubbar_page_header.dart';
import '../../models/evento.dart';
import '../../models/evento_lote.dart';
import '../../models/atracao.dart';
import 'evento_lote_form_page.dart';
import 'ajuste_banner_evento.dart';

class EventoLoteListPage extends StatefulWidget {
  final int eventoId;
  final String eventoTitulo;
  final String? eventoBanner;
  final int organizacaoId;
  final int lojaId;
  final String? eventoInicio;
  final EventoSetor? setorParaGerenciar;
  final int abaInicial;
  final bool somenteConsulta;

  const EventoLoteListPage({
    super.key,
    required this.eventoId,
    required this.eventoTitulo,
    this.eventoBanner,
    required this.organizacaoId,
    required this.lojaId,
    this.eventoInicio,
    this.setorParaGerenciar,
    this.abaInicial = 0,
    this.somenteConsulta = false,
  });

  @override
  State<EventoLoteListPage> createState() => _EventoLoteListPageState();
}

class _EventoLoteListPageState extends State<EventoLoteListPage> {
  final _repo = EventoLoteRepository();
  final _eventoRepo = EventoRepository();
  final _atracaoRepo = AtracaoRepository();
  final _moeda = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$');
  bool _carregando = true;
  String? _erro;
  int _aba = 0;
  List<EventoSetor> _setores = [];
  List<EventoLoteGlobal> _globais = [];
  List<ModalidadeIngressoCatalogo> _modalidadesEvento = [];
  List<EventoAtracao> _atracoes = [];
  CapacidadeEvento? _capacidade;
  Evento? _evento;
  late String? _eventoInicio;
  late String _eventoTitulo;
  late String? _eventoBanner;
  Uint8List? _bannerPreview;
  bool _alterandoPublicacao = false;
  bool _enviandoAudio = false;
  bool _gerandoNarracao = false;
  final AudioPlayer _reprodutorNarracao = AudioPlayer();

  Future<void> _ouvirNarracao() async {
    try {
      setState(() => _gerandoNarracao = true);
      final dados = await _eventoRepo.previaNarracao(widget.eventoId);
      if (!mounted) return;
      await _reprodutorNarracao.stop();
      await _reprodutorNarracao.play(BytesSource(Uint8List.fromList(dados), mimeType: 'audio/wav'));
    } catch (erro) {
      if (mounted) AppSnackBar.erro(context, 'Não foi possível reproduzir a prévia da narração.');
    } finally {
      if (mounted) setState(() => _gerandoNarracao = false);
    }
  }

  @override
  void dispose() {
    _reprodutorNarracao.dispose();
    super.dispose();
  }

  Future<void> _escolherAudio() async {
    try {
      final resultado = await FilePicker.pickFiles(
        type: FileType.custom, allowedExtensions: ['mp3', 'm4a', 'wav'], withData: true,
      );
      if (resultado == null || !mounted) return;
      final arquivo = resultado.files.single;
      if (arquivo.bytes == null || arquivo.size > 12 * 1024 * 1024) {
        AppSnackBar.erro(context, 'Escolha um áudio de até 12 MB.');
        return;
      }
      setState(() => _enviandoAudio = true);
      await _eventoRepo.enviarAudioEvento(widget.eventoId, arquivo.name, arquivo.bytes!);
      await _carregar();
      if (mounted) AppSnackBar.sucesso(context, 'Áudio do evento salvo.');
    } catch (erro) {
      if (mounted) AppSnackBar.erro(context, erro.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _enviandoAudio = false);
    }
  }

  Future<void> _removerAudio() async {
    try {
      setState(() => _enviandoAudio = true);
      await _eventoRepo.removerAudioEvento(widget.eventoId);
      await _carregar();
      if (mounted) AppSnackBar.sucesso(context, 'Áudio removido.');
    } catch (erro) {
      if (mounted) AppSnackBar.erro(context, erro.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _enviandoAudio = false);
    }
  }

  @override
  void initState() {
    super.initState();
    _aba = widget.abaInicial.clamp(0, 3);
    _eventoInicio = widget.eventoInicio;
    _eventoTitulo = widget.eventoTitulo;
    _eventoBanner = widget.eventoBanner;
    _carregar();
  }

  String get _dataEvento {
    final data = DateTime.tryParse(_eventoInicio ?? '');
    return data == null
        ? 'Data e hora do evento não informadas'
        : DateFormat("dd/MM/yyyy 'às' HH:mm 'horas'").format(data);
  }

  DateTime? get _fimEvento => DateTime.tryParse(_evento?.dtfimevento ?? '');

  String _data(String? valor) {
    final data = DateTime.tryParse(valor ?? '');
    return data == null
        ? 'Não informada'
        : DateFormat("dd/MM/yyyy 'às' HH:mm").format(data);
  }

  void _selecionarPrecoZero(TextEditingController controller) {
    final valor =
        double.tryParse(
          controller.text.replaceAll('.', '').replaceAll(',', '.'),
        ) ??
        0;
    if (valor != 0) return;
    controller.selection = TextSelection(
      baseOffset: 0,
      extentOffset: controller.text.length,
    );
  }

  Future<DateTime?> _selecionarDataHora(DateTime? atual) async {
    final data = await showDatePicker(
      context: context,
      initialDate: atual ?? HorarioBrasil.agora(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      calendarDelegate: const ClubbarCalendarDelegate(),
    );
    if (data == null || !mounted) return null;
    final hora = await showTimePicker(
      context: context,
      initialTime: atual == null
          ? TimeOfDay.now()
          : TimeOfDay.fromDateTime(atual),
    );
    if (hora == null) return null;
    return DateTime(data.year, data.month, data.day, hora.hour, hora.minute);
  }

  Future<void> _editarDataGlobal(
    EventoLoteGlobal lote, {
    required bool inicio,
  }) async {
    final atual = DateTime.tryParse(
      inicio ? lote.inicioVendas ?? '' : lote.fimVendas ?? '',
    );
    final escolhida = await _selecionarDataHora(atual);
    if (escolhida == null) return;
    final fimEvento = _fimEvento;
    if (!inicio && fimEvento != null && escolhida.isAfter(fimEvento)) {
      if (mounted) {
        AppSnackBar.aviso(
          context,
          'A data limite deste preço não pode ser posterior ao término do evento.',
        );
      }
      return;
    }
    final inicioAtual = inicio
        ? escolhida
        : DateTime.tryParse(lote.inicioVendas ?? '');
    final fimAtual = inicio
        ? DateTime.tryParse(lote.fimVendas ?? '')
        : escolhida;
    if (inicioAtual != null &&
        fimAtual != null &&
        !fimAtual.isAfter(inicioAtual)) {
      if (mounted) {
        AppSnackBar.aviso(
          context,
          'O fim das vendas deve ser posterior ao início.',
        );
      }
      return;
    }
    try {
      final valor = DateFormat("yyyy-MM-dd'T'HH:mm:ss").format(escolhida);
      await _repo.atualizarGlobal(
        loteGlobalId: lote.id,
        inicioVendas: inicio ? valor : null,
        fimVendas: inicio ? null : valor,
      );
      if (mounted) {
        AppSnackBar.sucesso(
          context,
          '${inicio ? 'Início' : 'Fim'} das vendas atualizado.',
        );
        _carregar();
      }
    } catch (erro) {
      if (mounted) {
        AppSnackBar.erro(
          context,
          erro.toString().replaceFirst('Exception: ', ''),
        );
      }
    }
  }

  Future<void> _carregar() async {
    setState(() {
      _carregando = true;
      _erro = null;
    });
    try {
      final respostas = await Future.wait([
        _repo.listarSetores(widget.eventoId),
        _repo.listarGlobais(widget.eventoId),
        _repo.obterCapacidadeEvento(widget.eventoId),
        _repo.listarModalidadesDoEvento(widget.eventoId),
        _atracaoRepo.agenda(
          widget.lojaId,
          DateTime.tryParse(_eventoInicio ?? '') ?? HorarioBrasil.agora(),
        ),
        _eventoRepo.obterEventoAgendado(widget.eventoId),
      ]);
      if (!mounted) return;
      final eventos = respostas[4] as List<AgendaEvento>;
      final evento = eventos.where((item) => item.eventoId == widget.eventoId);
      setState(() {
        _setores = respostas[0] as List<EventoSetor>;
        _globais = respostas[1] as List<EventoLoteGlobal>;
        _capacidade = respostas[2] as CapacidadeEvento;
        _modalidadesEvento = respostas[3] as List<ModalidadeIngressoCatalogo>;
        _atracoes = evento.expand((item) => item.atracoes).toList()
          ..sort((a, b) => a.inicio.compareTo(b.inicio));
        _evento = respostas[5] as Evento;
        _carregando = false;
      });
    } catch (erro) {
      if (!mounted) return;
      setState(() {
        _erro = erro.toString().replaceFirst('Exception: ', '');
        _carregando = false;
      });
    }
  }

  int get _capacidadeEvento => _capacidade?.capacidadeTotal ?? 0;
  bool get _eventoPublicado =>
      (_evento?.statusevento ?? '').trim().toUpperCase() == 'ATIVO';

  DateTime? get _fimEfetivoEvento {
    final fimConfigurado = HorarioBrasil.deTextoBrasil(_evento?.dtfimevento);
    if (fimConfigurado != null) return fimConfigurado;

    DateTime? fimAtracoes;
    for (final atracao in _atracoes) {
      if (fimAtracoes == null || atracao.fim.isAfter(fimAtracoes)) {
        fimAtracoes = atracao.fim;
      }
    }
    if (fimAtracoes != null) return fimAtracoes;

    final inicio = HorarioBrasil.deTextoBrasil(
      _evento?.dtinicioevento ?? _eventoInicio,
    );
    return inicio?.add(const Duration(hours: 6));
  }

  bool get _eventoPassado {
    final fim = _fimEfetivoEvento;
    return fim != null && !HorarioBrasil.agora().isBefore(fim);
  }

  bool get _somenteConsulta => widget.somenteConsulta || _eventoPassado;

  Future<void> _alternarPublicacao() async {
    if (_alterandoPublicacao) return;
    if (!_eventoPublicado && _globais.isEmpty) {
      setState(() => _aba = 3);
      AppSnackBar.erro(
        context,
        'Cadastre ao menos um lote global ativo e configurado para venda antes de publicar o evento.',
      );
      return;
    }
    if (!_eventoPublicado) {
      var revisado = false;
      final confirmou = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, atualizar) => AlertDialog(
            title: const Text('Publicar evento?'),
            content: SizedBox(
              width: 500,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Antes de disponibilizar ingressos, confira todos os detalhes do evento:',
                    ),
                    const SizedBox(height: 12),
                    _itemRevisaoPublicacao(
                      Icons.groups_rounded,
                      'Quantidades e capacidade',
                    ),
                    _itemRevisaoPublicacao(
                      Icons.sell_outlined,
                      'Preços e limites das modalidades',
                    ),
                    _itemRevisaoPublicacao(
                      Icons.stadium_outlined,
                      'Setores e sua capacidade',
                    ),
                    _itemRevisaoPublicacao(
                      Icons.confirmation_number_outlined,
                      'Lotes, datas e regras de virada',
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Após a publicação, algumas alterações continuarão permitidas, desde que não prejudiquem clientes que já adquiriram ingressos nem a integridade do aplicativo.',
                      style: TextStyle(color: Colors.black54),
                    ),
                    const SizedBox(height: 8),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: revisado,
                      onChanged: (valor) =>
                          atualizar(() => revisado = valor ?? false),
                      title: const Text(
                        'Revisei as informações do evento.',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      controlAffinity: ListTileControlAffinity.leading,
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Cancelar'),
              ),
              FilledButton.icon(
                onPressed: revisado
                    ? () => Navigator.pop(dialogContext, true)
                    : null,
                icon: const Icon(Icons.publish_outlined),
                label: const Text('Publicar evento'),
              ),
            ],
          ),
        ),
      );
      if (confirmou != true || !mounted) return;
    }
    setState(() => _alterandoPublicacao = true);
    try {
      final mensagem = _eventoPublicado
          ? await _eventoRepo.despublicarEvento(widget.eventoId)
          : await _eventoRepo.publicarEvento(widget.eventoId);
      await _carregar();
      if (mounted) AppSnackBar.sucesso(context, mensagem);
    } catch (erro) {
      if (!mounted) return;
      AppSnackBar.erro(
        context,
        erro.toString().replaceFirst('Exception: ', ''),
        duration: const Duration(seconds: 10),
        mostrarFechar: true,
      );
    } finally {
      if (mounted) setState(() => _alterandoPublicacao = false);
    }
  }

  Widget _itemRevisaoPublicacao(IconData icone, String texto) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      children: [
        Icon(icone, size: 18, color: Colors.green.shade700),
        const SizedBox(width: 8),
        Expanded(child: Text(texto)),
      ],
    ),
  );

  Future<void> _alterarCapacidade() async {
    final capacidadeController = TextEditingController(
      text: _capacidadeEvento.toString(),
    );
    final reservaController = TextEditingController(
      text: (_capacidade?.reservasInternas ?? 0).toString(),
    );
    final nova = await showDialog<Map<String, int>>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Capacidade do evento'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: capacidadeController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Capacidade total de pessoas',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: reservaController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Reservas internas',
                helperText:
                    'Vagas bloqueadas para convidados, equipe ou operação.',
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Total = setores ativos + reservas internas.',
              style: TextStyle(fontSize: 12),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () {
              final capacidade = int.tryParse(capacidadeController.text.trim());
              final reservas = int.tryParse(reservaController.text.trim());
              if (capacidade == null || reservas == null || reservas < 0) {
                return;
              }
              Navigator.pop(context, {
                'capacidade': capacidade,
                'reservas': reservas,
              });
            },
            child: const Text('Salvar'),
          ),
        ],
      ),
    );
    if (nova == null || (nova['capacidade'] ?? 0) <= 0) return;
    try {
      await _repo.atualizarCapacidadeEvento(
        eventoId: widget.eventoId,
        capacidade: nova['capacidade']!,
        reservasInternas: nova['reservas']!,
      );
      if (mounted) {
        AppSnackBar.sucesso(context, 'Capacidade total atualizada.');
        _carregar();
      }
    } catch (erro) {
      if (mounted) {
        AppSnackBar.erro(
          context,
          erro.toString().replaceFirst('Exception: ', ''),
        );
      }
    }
  }

  Future<void> _excluirData() async {
    final data = DateTime.tryParse(_eventoInicio ?? '');
    final confirmado = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Excluir esta data?'),
        content: Text(
          'O evento “$_eventoTitulo” será removido somente de ${data == null ? 'sua data agendada' : DateFormat('dd/MM/yyyy').format(data)}. O evento padrão e as demais datas não serão alterados.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: ClubbarColors.erro),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Excluir esta data'),
          ),
        ],
      ),
    );
    if (confirmado != true || !mounted) return;
    try {
      await _eventoRepo.excluirOcorrencia(widget.eventoId);
      if (mounted) Navigator.pop(context, true);
    } catch (erro) {
      if (mounted) {
        AppSnackBar.erro(
          context,
          erro.toString().replaceFirst('Exception: ', ''),
        );
      }
    }
  }

  Future<void> _alterarHorarioEvento() async {
    final atual =
        DateTime.tryParse(_eventoInicio ?? '') ?? HorarioBrasil.agora();
    final nova = await _selecionarDataHora(atual);
    if (nova == null) {
      return;
    }
    final fimAtual = _fimEfetivoEvento ?? nova.add(const Duration(hours: 4));
    final fimSelecionado = await _selecionarDataHora(fimAtual);
    if (fimSelecionado == null) {
      return;
    }
    var novoFim = fimSelecionado;
    if (!novoFim.isAfter(nova)) {
      novoFim = novoFim.add(const Duration(days: 1));
    }
    try {
      await _eventoRepo.atualizarHorarioEventoAgendado(
        eventoId: widget.eventoId,
        inicio: nova,
        fim: novoFim,
      );
      if (!mounted) return;
      setState(() => _eventoInicio = nova.toIso8601String());
      await _carregar();
      if (mounted) {
        AppSnackBar.sucesso(context, 'Horário do evento atualizado.');
      }
    } catch (erro) {
      if (mounted) {
        AppSnackBar.erro(
          context,
          erro.toString().replaceFirst('Exception: ', ''),
        );
      }
    }
  }

  Future<void> _editarAtracao([EventoAtracao? atual]) async {
    final atracoes = await _atracaoRepo.listar();
    if (!mounted) return;
    if (atracoes.isEmpty) {
      AppSnackBar.aviso(
        context,
        'Cadastre uma atração antes de incluí-la no evento.',
      );
      return;
    }

    var atracaoId = atual?.atracao.atracaoId ?? atracoes.first.atracaoId;
    var inicio =
        atual?.inicio ??
        (DateTime.tryParse(_eventoInicio ?? '') ?? HorarioBrasil.agora());
    var fim = atual?.fim ?? inicio.add(const Duration(hours: 2));
    var salvando = false;
    final salvo = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, atualizar) => AlertDialog(
          title: Text(atual == null ? 'Adicionar atração' : 'Editar atração'),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<int>(
                  initialValue: atracaoId,
                  decoration: const InputDecoration(
                    labelText: 'Atração',
                    border: OutlineInputBorder(),
                  ),
                  items: atracoes
                      .map(
                        (item) => DropdownMenuItem(
                          value: item.atracaoId,
                          child: Text(item.nome),
                        ),
                      )
                      .toList(),
                  onChanged: (valor) => atualizar(() => atracaoId = valor!),
                ),
                const SizedBox(height: 12),
                ListTile(
                  tileColor: ClubbarColors.fundo,
                  leading: const Icon(Icons.play_arrow_rounded),
                  title: const Text('Início'),
                  subtitle: Text(DateFormat('dd/MM/yyyy HH:mm').format(inicio)),
                  onTap: () async {
                    final valor = await _selecionarDataHora(inicio);
                    if (valor != null) atualizar(() => inicio = valor);
                  },
                ),
                ListTile(
                  tileColor: ClubbarColors.fundo,
                  leading: const Icon(Icons.stop_rounded),
                  title: const Text('Fim'),
                  subtitle: Text(DateFormat('dd/MM/yyyy HH:mm').format(fim)),
                  onTap: () async {
                    final valor = await _selecionarDataHora(fim);
                    if (valor != null) atualizar(() => fim = valor);
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: salvando ? null : () => Navigator.pop(context, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: salvando
                  ? null
                  : () async {
                      if (!fim.isAfter(inicio)) {
                        AppSnackBar.aviso(
                          context,
                          'O fim deve ser posterior ao início.',
                        );
                        return;
                      }
                      atualizar(() => salvando = true);
                      try {
                        if (atual == null) {
                          await _atracaoRepo.adicionar(
                            eventoId: widget.eventoId,
                            atracaoId: atracaoId,
                            inicio: inicio,
                            fim: fim,
                          );
                        } else {
                          await _atracaoRepo.atualizarProgramacao(
                            id: atual.programacaoId,
                            atracaoId: atracaoId,
                            inicio: inicio,
                            fim: fim,
                          );
                        }
                        if (context.mounted) Navigator.pop(context, true);
                      } catch (erro) {
                        atualizar(() => salvando = false);
                        if (mounted) {
                          AppSnackBar.erro(
                            this.context,
                            erro.toString().replaceFirst('Exception: ', ''),
                          );
                        }
                      }
                    },
              child: Text(salvando ? 'Salvando...' : 'Salvar'),
            ),
          ],
        ),
      ),
    );
    if (salvo == true && mounted) await _carregar();
  }

  Future<void> _removerAtracao(EventoAtracao atracao) async {
    final confirmado = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remover atração?'),
        content: Text(
          'Deseja remover a atração “${atracao.atracao.nome}” deste evento?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remover'),
          ),
        ],
      ),
    );
    if (confirmado != true || !mounted) return;
    try {
      await _atracaoRepo.removerProgramacao(atracao.programacaoId);
      await _carregar();
      if (mounted) AppSnackBar.sucesso(context, 'Atração removida do evento.');
    } catch (erro) {
      if (mounted) {
        AppSnackBar.erro(
          context,
          erro.toString().replaceFirst('Exception: ', ''),
        );
      }
    }
  }

  Future<void> _editarNomeEvento() async {
    final nome = TextEditingController(text: _eventoTitulo);
    final novoNome = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Nome do evento'),
        content: TextField(
          controller: nome,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(labelText: 'Nome do evento'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, nome.text.trim()),
            child: const Text('Salvar'),
          ),
        ],
      ),
    );
    nome.dispose();
    if (novoNome == null || novoNome.isEmpty || novoNome == _eventoTitulo) {
      return;
    }
    try {
      await _eventoRepo.atualizarEventoAgendado(
        eventoId: widget.eventoId,
        titulo: novoNome,
      );
      if (mounted) {
        setState(() => _eventoTitulo = novoNome);
        AppSnackBar.sucesso(context, 'Nome do evento atualizado.');
      }
    } catch (erro) {
      if (mounted) {
        AppSnackBar.erro(
          context,
          erro.toString().replaceFirst('Exception: ', ''),
        );
      }
    }
  }

  Future<void> _editarFotoEvento() async {
    final foto = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
    );
    if (foto == null || !mounted) return;
    try {
      final ajustada = await ajustarBannerEvento(context, foto);
      if (ajustada == null) return;
      final bytes = await ajustada.readAsBytes();
      await _eventoRepo.atualizarEventoAgendado(
        eventoId: widget.eventoId,
        titulo: _eventoTitulo,
        imagem: ajustada,
      );
      if (mounted) {
        setState(() => _bannerPreview = bytes);
        AppSnackBar.sucesso(context, 'Foto do evento atualizada.');
      }
    } catch (erro) {
      if (mounted) {
        AppSnackBar.erro(
          context,
          erro.toString().replaceFirst('Exception: ', ''),
        );
      }
    }
  }

  Future<void> _editarDescricaoEvento() async {
    final descricao = TextEditingController(text: _evento?.dsdescevento ?? '');
    final novaDescricao = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Descrição do evento'),
        content: TextField(
          controller: descricao,
          autofocus: true,
          maxLines: 8,
          maxLength: 2000,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            hintText: 'Digite a descrição exibida para o público.',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, descricao.text.trim()),
            child: const Text('Salvar'),
          ),
        ],
      ),
    );
    descricao.dispose();
    if (novaDescricao == null ||
        novaDescricao == (_evento?.dsdescevento ?? '')) {
      return;
    }
    try {
      await _eventoRepo.atualizarEventoAgendado(
        eventoId: widget.eventoId,
        titulo: _eventoTitulo,
        descricao: novaDescricao,
      );
      if (mounted) {
        setState(() {
          _evento = _evento == null
              ? _evento
              : Evento(
                  eventoId: _evento!.eventoId,
                  organizacaoId: _evento!.organizacaoId,
                  lojaId: _evento!.lojaId,
                  nmtituloevento: _evento!.nmtituloevento,
                  classificacaoEtaria: _evento!.classificacaoEtaria,
                  dsdescevento: novaDescricao,
                  dspoliticacancelamento: _evento!.dspoliticacancelamento,
                  emailContatoEvento: _evento!.emailContatoEvento,
                  whatsappEvento: _evento!.whatsappEvento,
                  tipoLocalEvento: _evento!.tipoLocalEvento,
                  nrCepLocalEvento: _evento!.nrCepLocalEvento,
                  dtinicioevento: _evento!.dtinicioevento,
                  dtfimevento: _evento!.dtfimevento,
                  statusevento: _evento!.statusevento,
                  vrPrecoPadrao: _evento!.vrPrecoPadrao,
                  qtIngressosPadrao: _evento!.qtIngressosPadrao,
                  urlbannerevento: _evento!.urlbannerevento,
                  urlaudioevento: _evento!.urlaudioevento,
                  textonarracaoevento: _evento!.textonarracaoevento,
                  nmlocalevento: _evento!.nmlocalevento,
                  dsendlocevento: _evento!.dsendlocevento,
                );
        });
        AppSnackBar.sucesso(context, 'Descrição do evento atualizada.');
      }
    } catch (erro) {
      if (mounted) {
        AppSnackBar.erro(
          context,
          erro.toString().replaceFirst('Exception: ', ''),
        );
      }
    }
  }

  Future<void> _editarLocalEvento() async {
    final local = TextEditingController(text: _evento?.nmlocalevento ?? '');
    final endereco = TextEditingController(text: _evento?.dsendlocevento ?? '');
    final valores = await showDialog<List<String>>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Local do evento'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: local,
                autofocus: true,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Nome do local'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: endereco,
                textCapitalization: TextCapitalization.sentences,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Endereço do local',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, [
              local.text.trim(),
              endereco.text.trim(),
            ]),
            child: const Text('Salvar'),
          ),
        ],
      ),
    );
    local.dispose();
    endereco.dispose();
    if (valores == null) return;

    if (valores[0].isEmpty || valores[1].isEmpty) {
      if (mounted) {
        AppSnackBar.aviso(context, 'Informe o nome e o endereço do local.');
      }
      return;
    }

    try {
      await _eventoRepo.atualizarLocalEventoAgendado(
        eventoId: widget.eventoId,
        local: valores[0],
        endereco: valores[1],
      );
      if (mounted) {
        await _carregar();
        if (mounted) {
          AppSnackBar.sucesso(context, 'Local do evento atualizado.');
        }
      }
    } catch (erro) {
      if (mounted) {
        AppSnackBar.erro(
          context,
          erro.toString().replaceFirst('Exception: ', ''),
        );
      }
    }
  }

  String? get _urlBanner {
    final banner = _eventoBanner?.trim() ?? '';
    if (banner.isEmpty) return null;
    if (banner.startsWith('http://') || banner.startsWith('https://')) {
      return banner;
    }
    return '${ApiConfig.baseUrl}${banner.startsWith('/') ? '' : '/'}$banner';
  }

  Future<void> _editarSetor(EventoSetor? existente) async {
    final formKey = GlobalKey<FormState>();
    var nome = '';
    var descricao = '';
    var capacidade = 0;
    final resultado = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(existente == null ? 'Adicionar setor' : 'Editar setor'),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                initialValue: existente?.nome,
                decoration: const InputDecoration(labelText: 'Nome do setor'),
                validator: (valor) => (valor ?? '').trim().isEmpty
                    ? 'Informe o nome do setor.'
                    : null,
                onSaved: (valor) => nome = (valor ?? '').trim(),
              ),
              const SizedBox(height: 12),
              TextFormField(
                initialValue: existente?.descricao,
                maxLength: 255,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Descrição do setor',
                  hintText: 'Ex.: área próxima ao palco, sem assentos marcados',
                ),
                onSaved: (valor) => descricao = (valor ?? '').trim(),
              ),
              const SizedBox(height: 12),
              TextFormField(
                initialValue: existente?.capacidade.toString(),
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: 'Capacidade máxima de pessoas',
                  helperText: existente == null
                      ? null
                      : 'Ao aumentar o setor, a capacidade total do evento também pode aumentar. As reservas internas serão mantidas.',
                  helperMaxLines: 3,
                ),
                validator: (valor) {
                  final texto = (valor ?? '').trim();
                  if (texto.isEmpty) {
                    return 'Informe a capacidade máxima de pessoas.';
                  }
                  final quantidade = int.tryParse(texto);
                  if (quantidade == null || quantidade <= 0) {
                    return 'Informe um número inteiro maior que zero.';
                  }
                  return null;
                },
                onSaved: (valor) => capacidade = int.parse(valor!.trim()),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () async {
              final form = formKey.currentState!;
              if (!form.validate()) return;
              form.save();
              try {
                if (existente == null) {
                  await _repo.criarSetor(
                    eventoId: widget.eventoId,
                    nome: nome,
                    capacidade: capacidade,
                    descricao: descricao,
                  );
                } else {
                  await _repo.atualizarSetor(
                    setor: existente,
                    nome: nome,
                    capacidade: capacidade,
                    descricao: descricao,
                  );
                }
                if (context.mounted) Navigator.pop(context, true);
              } catch (erro) {
                if (context.mounted) {
                  AppSnackBar.erro(
                    context,
                    erro.toString().replaceFirst('Exception: ', ''),
                  );
                }
              }
            },
            child: const Text('Salvar'),
          ),
        ],
      ),
    );
    if (resultado == true && mounted) _carregar();
  }

  Future<void> _excluirSetor(EventoSetor setor) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Excluir ${setor.nome}?'),
        content: const Text(
          'O setor será removido do evento. A exclusão só é permitida quando ele não possui ingressos cadastrados.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: ClubbarColors.erro),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Excluir setor'),
          ),
        ],
      ),
    );
    if (confirmar != true) return;
    try {
      await _repo.excluirSetor(setor.id);
      if (mounted) {
        AppSnackBar.sucesso(context, 'Setor excluído do evento.');
        _carregar();
      }
    } catch (erro) {
      if (mounted) {
        AppSnackBar.erro(
          context,
          erro.toString().replaceFirst('Exception: ', ''),
        );
      }
    }
  }

  Future<void> _novoLote() async {
    if (_setores.where((setor) => setor.situacao == 'ATIVO').isEmpty) {
      AppSnackBar.aviso(
        context,
        'Cadastre pelo menos um setor antes de criar o lote global.',
      );
      return;
    }
    final salvou = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => EventoLoteFormPage(
          eventoId: widget.eventoId,
          organizacaoId: widget.organizacaoId,
          lojaId: widget.lojaId,
          eventoTitulo: _eventoTitulo,
          eventoInicio: _eventoInicio,
          eventoFim: _evento?.dtfimevento,
          setores: _setores
              .where((setor) => setor.situacao == 'ATIVO')
              .toList(),
          proximoNumeroLote: _globais.length + 1,
        ),
      ),
    );
    if (salvou == true && mounted) _carregar();
  }

  Future<void> _editarLoteGlobal(EventoLoteGlobal lote) async {
    final salvou = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => EventoLoteFormPage(
          eventoId: widget.eventoId,
          organizacaoId: widget.organizacaoId,
          lojaId: widget.lojaId,
          eventoTitulo: _eventoTitulo,
          eventoInicio: _eventoInicio,
          eventoFim: _evento?.dtfimevento,
          setores: _setores
              .where((setor) => setor.situacao == 'ATIVO')
              .toList(),
          proximoNumeroLote: lote.numero,
          loteGlobal: lote,
        ),
      ),
    );
    if (salvou == true && mounted) _carregar();
  }

  Future<void> _editarConfiguracao(EventoLote configuracao) async {
    final setor = _setores
        .where((item) => item.id == configuracao.eventoSetorId)
        .firstOrNull;
    final nomeSetor = TextEditingController(
      text: setor?.nome ?? configuracao.nomeSetor ?? '',
    );
    final limite = TextEditingController(
      text: (configuracao.qttotallote ?? configuracao.qtCapacidadeSetor ?? 0)
          .toString(),
    );
    final salvou = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, atualizarDialogo) => AlertDialog(
          title: Text(
            'Lote ${configuracao.numeroLote} · ${configuracao.nomeSetor ?? 'Setor'}',
          ),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: nomeSetor,
                    decoration: const InputDecoration(
                      labelText: 'Nome do setor',
                      helperText:
                          'A alteração vale para este setor em todos os lotes do evento.',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: limite,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: 'Quantidade máxima neste lote',
                      helperText: configuracao.qtCapacidadeSetor == null
                          ? null
                          : 'Capacidade do setor: ${configuracao.qtCapacidadeSetor} pessoas.',
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () async {
                final quantidade = int.tryParse(limite.text.trim());
                final nomeAtualizado = nomeSetor.text.trim();
                if (nomeAtualizado.isEmpty ||
                    quantidade == null ||
                    quantidade <= 0) {
                  AppSnackBar.aviso(
                    context,
                    'Informe o nome do setor e uma quantidade válida.',
                  );
                  return;
                }
                if (configuracao.qtCapacidadeSetor != null &&
                    quantidade > configuracao.qtCapacidadeSetor!) {
                  AppSnackBar.aviso(
                    context,
                    'A quantidade não pode superar a capacidade do setor.',
                  );
                  return;
                }
                try {
                  await _repo.atualizarConfiguracaoSetor(
                    loteId: configuracao.loteId,
                    limite: quantidade,
                    alterarLimite: true,
                  );
                  if (setor != null && nomeAtualizado != setor.nome) {
                    await _repo.atualizarSetor(
                      setor: setor,
                      nome: nomeAtualizado,
                      capacidade: setor.capacidade,
                      descricao: setor.descricao,
                    );
                  }
                  if (context.mounted) Navigator.pop(context, true);
                } catch (erro) {
                  if (context.mounted) {
                    AppSnackBar.erro(
                      context,
                      erro.toString().replaceFirst('Exception: ', ''),
                    );
                  }
                }
              },
              child: const Text('Salvar'),
            ),
          ],
        ),
      ),
    );
    nomeSetor.dispose();
    limite.dispose();
    if (salvou == true && mounted) _carregar();
  }

  Future<void> _adicionarSetorAoLoteGlobal(EventoLoteGlobal lote) async {
    final setoresDisponiveis = _setores
        .where(
          (setor) =>
              setor.situacao == 'ATIVO' &&
              !lote.setores.any(
                (configuracao) => configuracao.eventoSetorId == setor.id,
              ),
        )
        .toList();
    if (setoresDisponiveis.isEmpty) {
      AppSnackBar.aviso(
        context,
        'Todos os setores ativos já participam deste lote.',
      );
      return;
    }

    var setorId = setoresDisponiveis.first.id;
    final quantidade = TextEditingController(
      text: setoresDisponiveis.first.capacidade.toString(),
    );
    final preco = TextEditingController(text: '0,00');
    final modalidadesSelecionadas = _modalidadesEvento
        .map((item) => item.id)
        .toSet();
    var salvando = false;
    final salvo = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, atualizar) {
          final setor = setoresDisponiveis.firstWhere(
            (item) => item.id == setorId,
          );
          return AlertDialog(
            title: Text('Adicionar setor ao ${lote.nome}'),
            content: SizedBox(
              width: 440,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DropdownButtonFormField<int>(
                      key: ValueKey(setorId),
                      initialValue: setorId,
                      decoration: const InputDecoration(labelText: 'Setor'),
                      items: setoresDisponiveis
                          .map(
                            (item) => DropdownMenuItem(
                              value: item.id,
                              child: Text(item.nome),
                            ),
                          )
                          .toList(),
                      onChanged: (valor) {
                        if (valor == null) return;
                        atualizar(() {
                          setorId = valor;
                          quantidade.text = setoresDisponiveis
                              .firstWhere((item) => item.id == valor)
                              .capacidade
                              .toString();
                        });
                      },
                    ),
                    const SizedBox(height: 12),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Capacidade do setor: ${setor.capacidade} pessoas',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: quantidade,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: 'Quantidade máxima neste lote',
                        helperText:
                            'Capacidade do setor: ${setor.capacidade} pessoas.',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: preco,
                      onTap: () => _selecionarPrecoZero(preco),
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Preço da inteira',
                      ),
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'Selecione as modalidades que serão vendidas neste setor.',
                    ),
                    ..._modalidadesEvento.map(
                      (modalidade) => CheckboxListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        value: modalidadesSelecionadas.contains(modalidade.id),
                        title: Text(modalidade.nome),
                        onChanged: (valor) => atualizar(() {
                          if (valor == true) {
                            modalidadesSelecionadas.add(modalidade.id);
                          } else {
                            modalidadesSelecionadas.remove(modalidade.id);
                          }
                        }),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: salvando
                    ? null
                    : () => Navigator.pop(dialogContext, false),
                child: const Text('Cancelar'),
              ),
              FilledButton.icon(
                onPressed: salvando
                    ? null
                    : () async {
                        final limite = int.tryParse(quantidade.text.trim());
                        final inteira = double.tryParse(
                          preco.text.replaceAll('.', '').replaceAll(',', '.'),
                        );
                        if (limite == null ||
                            limite <= 0 ||
                            inteira == null ||
                            inteira < 0) {
                          AppSnackBar.aviso(
                            context,
                            'Informe uma quantidade válida e confira o preço.',
                          );
                          return;
                        }
                        if (modalidadesSelecionadas.isEmpty) {
                          AppSnackBar.aviso(
                            context,
                            'Selecione ao menos uma modalidade para este setor.',
                          );
                          return;
                        }
                        if (limite > setor.capacidade) {
                          AppSnackBar.aviso(
                            context,
                            'A quantidade não pode superar a capacidade do setor.',
                          );
                          return;
                        }
                        atualizar(() => salvando = true);
                        try {
                          await _repo.adicionarSetorAoGlobal(
                            loteGlobalId: lote.id,
                            setorId: setorId,
                            limite: limite,
                            precoInteira: inteira,
                            modalidades: _modalidadesEvento
                                .where(
                                  (item) =>
                                      modalidadesSelecionadas.contains(item.id),
                                )
                                .toList(),
                          );
                          if (dialogContext.mounted) {
                            Navigator.pop(dialogContext, true);
                          }
                        } catch (erro) {
                          if (context.mounted) {
                            AppSnackBar.erro(
                              context,
                              erro.toString().replaceFirst('Exception: ', ''),
                            );
                          }
                          atualizar(() => salvando = false);
                        }
                      },
                icon: salvando
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.add_rounded),
                label: const Text('Adicionar setor'),
              ),
            ],
          );
        },
      ),
    );
    if (salvo == true && mounted) {
      AppSnackBar.sucesso(context, 'Setor adicionado ao lote global.');
      _carregar();
    }
  }

  Future<void> _excluirSetorDoLote(EventoLote configuracao) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Excluir ${configuracao.nomeSetor} deste lote?'),
        content: const Text(
          'Este setor deixará de vender ingressos somente neste lote global. Ele continuará cadastrado no evento e poderá participar dos próximos lotes.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: ClubbarColors.erro),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Excluir setor do lote'),
          ),
        ],
      ),
    );
    if (confirmar != true) return;
    try {
      await _repo.excluirSetorDoLote(configuracao.loteId);
      if (mounted) {
        AppSnackBar.sucesso(context, 'Setor removido deste lote global.');
        _carregar();
      }
    } catch (erro) {
      if (mounted) {
        AppSnackBar.erro(
          context,
          erro.toString().replaceFirst('Exception: ', ''),
        );
      }
    }
  }

  Future<void> _editarModalidade(
    EventoLote configuracao,
    EventoLotePreco atual,
  ) async {
    final nome = TextEditingController(text: atual.nome);
    final ehCortesia = atual.tipo.trim().toUpperCase() == 'CORTESIA';
    final valor = TextEditingController(
      text: ehCortesia
          ? '0,00'
          : atual.valor.toStringAsFixed(2).replaceAll('.', ','),
    );
    final limite = TextEditingController(
      text: atual.limiteModalidade?.toString() ?? '',
    );
    final minutos = TextEditingController(
      text: atual.minutosAposInicio?.toString() ?? '',
    );
    var travarEntrada = atual.travarEntradaAposLimite;
    final salvou = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, atualizarDialogo) => AlertDialog(
          title: Text('Editar ${atual.nome}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nome,
                  decoration: const InputDecoration(labelText: 'Modalidade'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: valor,
                  enabled: !ehCortesia,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(labelText: 'Preço'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: limite,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Limite de ingressos desta modalidade',
                    helperText:
                        'Opcional: deixa vazia para usar o limite do setor.',
                  ),
                ),
                if (ehCortesia) ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: minutos,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Entrada até quantos minutos após o início?',
                      helperText:
                          'Ex.: 60 permite entrada até uma hora após o início.',
                    ),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: travarEntrada,
                    onChanged: (valor) =>
                        atualizarDialogo(() => travarEntrada = valor),
                    title: const Text('Travar entrada após este horário'),
                    subtitle: const Text(
                      'O QR Code será recusado depois do horário calculado.',
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                const Text(
                  'As regras de cota legal, benefício e comprovante são definidas pelo catálogo do Clubbar.',
                  style: TextStyle(fontSize: 12, color: Colors.black54),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () async {
                final preco = double.tryParse(
                  valor.text.replaceAll('.', '').replaceAll(',', '.'),
                );
                if (nome.text.trim().isEmpty || preco == null || preco < 0) {
                  return;
                }
                final textoLimite = limite.text.trim();
                final limiteModalidade = textoLimite.isEmpty
                    ? null
                    : int.tryParse(textoLimite);
                final textoMinutos = minutos.text.trim();
                final minutosAposInicio = textoMinutos.isEmpty
                    ? null
                    : int.tryParse(textoMinutos);
                final capacidadeSetor =
                    configuracao.qttotallote ??
                    configuracao.qtCapacidadeSetor ??
                    0;
                if ((textoLimite.isNotEmpty && limiteModalidade == null) ||
                    (limiteModalidade != null &&
                        (limiteModalidade <= 0 ||
                            limiteModalidade > capacidadeSetor))) {
                  AppSnackBar.aviso(
                    context,
                    'Informe um limite entre 1 e $capacidadeSetor ingressos.',
                  );
                  return;
                }
                if (ehCortesia &&
                    ((textoMinutos.isNotEmpty &&
                            (minutosAposInicio == null ||
                                minutosAposInicio <= 0)) ||
                        (travarEntrada && minutosAposInicio == null))) {
                  AppSnackBar.aviso(
                    context,
                    'Informe os minutos após o início para travar a entrada.',
                  );
                  return;
                }
                try {
                  await _repo.atualizarModalidadeDoSetor(
                    loteId: configuracao.loteId,
                    preco: EventoLotePreco(
                      id: atual.id,
                      modalidadeId: atual.modalidadeId,
                      nome: nome.text.trim(),
                      tipo: atual.tipo,
                      valor: preco,
                      limiteModalidade: limiteModalidade,
                      minutosAposInicio: ehCortesia ? minutosAposInicio : null,
                      travarEntradaAposLimite: ehCortesia && travarEntrada,
                      aplicaCotaLegal: atual.aplicaCotaLegal,
                      exigeComprovante: atual.exigeComprovante,
                      situacao: atual.situacao,
                      ordem: atual.ordem,
                    ),
                  );
                  if (context.mounted) Navigator.pop(context, true);
                } catch (erro) {
                  if (context.mounted) {
                    AppSnackBar.erro(
                      context,
                      erro.toString().replaceFirst('Exception: ', ''),
                    );
                  }
                }
              },
              child: const Text('Salvar'),
            ),
          ],
        ),
      ),
    );
    nome.dispose();
    valor.dispose();
    limite.dispose();
    minutos.dispose();
    if (salvou == true && mounted) _carregar();
  }

  Future<void> _excluirModalidadeDoSetor(
    EventoLote configuracao,
    EventoLotePreco modalidade,
  ) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Excluir ${modalidade.nome}?'),
        content: const Text(
          'Esta modalidade deixará de estar disponível para venda neste setor e lote. Caso já existam vendas ou reservas, a exclusão não será permitida.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: ClubbarColors.erro),
            onPressed: () => Navigator.pop(context, true),
            icon: const Icon(Icons.delete_outline),
            label: const Text('Excluir modalidade'),
          ),
        ],
      ),
    );
    if (confirmar != true) return;

    try {
      final modalidadesRestantes = configuracao.precos
          .where((item) => item.modalidadeId != modalidade.modalidadeId)
          .toList(growable: false);
      await _repo.atualizarConfiguracaoSetor(
        loteId: configuracao.loteId,
        precos: modalidadesRestantes,
      );
      if (mounted) {
        AppSnackBar.sucesso(
          context,
          'Modalidade excluída deste setor do lote.',
        );
        _carregar();
      }
    } catch (erro) {
      if (mounted) {
        AppSnackBar.erro(
          context,
          erro.toString().replaceFirst('Exception: ', ''),
        );
      }
    }
  }

  Future<void> _alterarVendasDaModalidade(
    EventoLote configuracao,
    EventoLotePreco modalidade,
  ) async {
    final ativar = modalidade.situacao != 'ATIVO';
    final confirmou = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          ativar
              ? 'Reativar vendas de ${modalidade.nome}?'
              : 'Desativar vendas de ${modalidade.nome}?',
        ),
        content: Text(
          ativar
              ? 'A modalidade voltará a aceitar novas vendas neste setor e lote.'
              : 'A modalidade deixará de aceitar novas vendas neste setor e lote. Ingressos já emitidos e reservas existentes serão preservados.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: ativar
                  ? ClubbarColors.primaria
                  : ClubbarColors.erro,
            ),
            onPressed: () => Navigator.pop(context, true),
            icon: Icon(ativar ? Icons.play_arrow_rounded : Icons.pause_rounded),
            label: Text(ativar ? 'Reativar vendas' : 'Desativar vendas'),
          ),
        ],
      ),
    );
    if (confirmou != true) return;

    try {
      final mensagem = await _repo.alterarSituacaoModalidade(
        loteId: configuracao.loteId,
        lotePrecoId: modalidade.id,
        ativa: ativar,
      );
      if (mounted) {
        AppSnackBar.sucesso(context, mensagem);
        _carregar();
      }
    } catch (erro) {
      if (mounted) {
        AppSnackBar.erro(
          context,
          erro.toString().replaceFirst('Exception: ', ''),
        );
      }
    }
  }

  double _precoSugeridoParaModalidade(
    EventoLote configuracao,
    ModalidadeIngressoCatalogo modalidade,
  ) {
    if (modalidade.codigo.toUpperCase() == 'CORTESIA') return 0;
    final inteira = configuracao.precos
        .where((preco) => preco.tipo.toUpperCase() == 'INTEIRA')
        .firstOrNull;
    final valorInteira = inteira?.valor ?? 0;
    return modalidade.tipo.toUpperCase() == 'LEGAL'
        ? valorInteira / 2
        : valorInteira;
  }

  Future<void> _incluirModalidade(EventoLote configuracao) async {
    final idsConfigurados = configuracao.precos
        .map((preco) => preco.modalidadeId)
        .toSet();
    List<ModalidadeIngressoCatalogo> catalogo;
    try {
      catalogo = await _repo.listarModalidades(
        organizacaoId: widget.organizacaoId,
      );
    } catch (erro) {
      if (mounted) {
        AppSnackBar.erro(
          context,
          erro.toString().replaceFirst('Exception: ', ''),
        );
      }
      return;
    }
    if (!mounted) return;
    final modalidadesDisponiveis = catalogo
        .where((modalidade) => !idsConfigurados.contains(modalidade.id))
        .toList();
    if (modalidadesDisponiveis.isEmpty) {
      AppSnackBar.aviso(
        context,
        'Todas as modalidades disponíveis para este evento já estão neste setor.',
      );
      return;
    }

    var modalidadeSelecionada = modalidadesDisponiveis.first;
    final valor = TextEditingController(
      text: _precoSugeridoParaModalidade(
        configuracao,
        modalidadeSelecionada,
      ).toStringAsFixed(2).replaceAll('.', ','),
    );
    final limite = TextEditingController();
    final minutos = TextEditingController();
    var travarEntrada = false;
    final salvou = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, atualizarDialogo) => AlertDialog(
          title: const Text('Incluir modalidade'),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<ModalidadeIngressoCatalogo>(
                  key: ValueKey(modalidadeSelecionada.id),
                  initialValue: modalidadeSelecionada,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Modalidade'),
                  items: modalidadesDisponiveis
                      .map(
                        (modalidade) => DropdownMenuItem(
                          value: modalidade,
                          child: Text(modalidade.nome),
                        ),
                      )
                      .toList(),
                  onChanged: (modalidade) {
                    if (modalidade == null) return;
                    atualizarDialogo(() {
                      modalidadeSelecionada = modalidade;
                      valor.text = _precoSugeridoParaModalidade(
                        configuracao,
                        modalidade,
                      ).toStringAsFixed(2).replaceAll('.', ',');
                      if (modalidade.codigo.toUpperCase() != 'CORTESIA') {
                        minutos.clear();
                        travarEntrada = false;
                      }
                    });
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: valor,
                  readOnly:
                      modalidadeSelecionada.codigo.toUpperCase() == 'CORTESIA',
                  onTap:
                      modalidadeSelecionada.codigo.toUpperCase() == 'CORTESIA'
                      ? null
                      : () => _selecionarPrecoZero(valor),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(labelText: 'Preço'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: limite,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Limite de ingressos desta modalidade',
                    helperText:
                        'Opcional: deixa vazio para usar o limite do setor.',
                  ),
                ),
                if (modalidadeSelecionada.codigo.toUpperCase() ==
                    'CORTESIA') ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: minutos,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Entrada até quantos minutos após o início?',
                      helperText:
                          'Ex.: 60 permite entrada até uma hora após o início.',
                    ),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: travarEntrada,
                    onChanged: (valor) =>
                        atualizarDialogo(() => travarEntrada = valor),
                    title: const Text('Travar entrada após este horário'),
                    subtitle: const Text(
                      'O QR Code será recusado depois do horário calculado.',
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                const Text(
                  'As regras de benefício e comprovante são aplicadas automaticamente conforme a modalidade.',
                  style: TextStyle(fontSize: 12, color: Colors.black54),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancelar'),
            ),
            FilledButton.icon(
              onPressed: () async {
                final preco = double.tryParse(
                  valor.text.replaceAll('.', '').replaceAll(',', '.'),
                );
                if (preco == null || preco < 0) {
                  AppSnackBar.aviso(context, 'Informe um preço válido.');
                  return;
                }
                final textoLimite = limite.text.trim();
                final limiteModalidade = textoLimite.isEmpty
                    ? null
                    : int.tryParse(textoLimite);
                final textoMinutos = minutos.text.trim();
                final minutosAposInicio = textoMinutos.isEmpty
                    ? null
                    : int.tryParse(textoMinutos);
                final capacidadeSetor =
                    configuracao.qttotallote ??
                    configuracao.qtCapacidadeSetor ??
                    0;
                if ((textoLimite.isNotEmpty && limiteModalidade == null) ||
                    (limiteModalidade != null &&
                        (limiteModalidade <= 0 ||
                            limiteModalidade > capacidadeSetor))) {
                  AppSnackBar.aviso(
                    context,
                    'Informe um limite entre 1 e $capacidadeSetor ingressos.',
                  );
                  return;
                }
                if (modalidadeSelecionada.codigo.toUpperCase() == 'CORTESIA' &&
                    ((textoMinutos.isNotEmpty &&
                            (minutosAposInicio == null ||
                                minutosAposInicio <= 0)) ||
                        (travarEntrada && minutosAposInicio == null))) {
                  AppSnackBar.aviso(
                    context,
                    'Informe os minutos após o início para travar a entrada.',
                  );
                  return;
                }
                try {
                  await _repo.adicionarModalidadeAoSetor(
                    loteId: configuracao.loteId,
                    preco: EventoLotePreco(
                      id: 0,
                      modalidadeId: modalidadeSelecionada.id,
                      nome: modalidadeSelecionada.nome,
                      tipo: modalidadeSelecionada.codigo,
                      valor:
                          modalidadeSelecionada.codigo.toUpperCase() ==
                              'CORTESIA'
                          ? 0
                          : preco,
                      limiteModalidade: limiteModalidade,
                      minutosAposInicio:
                          modalidadeSelecionada.codigo.toUpperCase() ==
                              'CORTESIA'
                          ? minutosAposInicio
                          : null,
                      travarEntradaAposLimite:
                          modalidadeSelecionada.codigo.toUpperCase() ==
                              'CORTESIA' &&
                          travarEntrada,
                      aplicaCotaLegal: modalidadeSelecionada.aplicaCotaLegal,
                      exigeComprovante: modalidadeSelecionada.exigeComprovante,
                      situacao: 'ATIVO',
                      ordem: modalidadeSelecionada.ordem,
                    ),
                  );
                  if (context.mounted) Navigator.pop(context, true);
                } catch (erro) {
                  if (context.mounted) {
                    AppSnackBar.erro(
                      context,
                      erro.toString().replaceFirst('Exception: ', ''),
                    );
                  }
                }
              },
              icon: const Icon(Icons.add_rounded),
              label: const Text('Incluir'),
            ),
          ],
        ),
      ),
    );
    valor.dispose();
    limite.dispose();
    minutos.dispose();
    if (salvou == true && mounted) _carregar();
  }

  Future<void> _excluirGlobal(EventoLoteGlobal lote) async {
    if (_eventoPublicado && _globais.length <= 1) {
      AppSnackBar.erro(
        context,
        'Não é possível excluir o último lote global de um evento publicado. Retire a publicação do evento antes de excluir este lote.',
        duration: const Duration(seconds: 8),
        mostrarFechar: true,
      );
      return;
    }
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Excluir ${lote.nome}?'),
        content: const Text(
          'Todas as configurações de setor deste lote serão excluídas.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Excluir'),
          ),
        ],
      ),
    );
    if (confirmar != true) return;
    try {
      await _repo.excluirGlobal(lote.id);
      if (mounted) {
        AppSnackBar.sucesso(context, 'Lote global excluído.');
        _carregar();
      }
    } catch (erro) {
      if (mounted) {
        AppSnackBar.erro(
          context,
          erro.toString().replaceFirst('Exception: ', ''),
        );
      }
    }
  }

  Future<void> _avancarGlobal(EventoLoteGlobal lote) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Iniciar o próximo lote?'),
        content: Text(
          '${lote.nome} será encerrado agora. Os ingressos não vendidos continuarão disponíveis no próximo preço.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Iniciar próximo lote'),
          ),
        ],
      ),
    );
    if (confirmar != true) return;
    try {
      await _repo.avancarGlobal(lote.id);
      if (mounted) {
        AppSnackBar.sucesso(context, 'Próximo lote iniciado.');
        _carregar();
      }
    } catch (erro) {
      if (mounted) {
        AppSnackBar.erro(
          context,
          erro.toString().replaceFirst('Exception: ', ''),
        );
      }
    }
  }

  Widget _resumo() => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      _cardAgendamento(),
      const SizedBox(height: 12),
      _cardHorarioEvento(),
      const SizedBox(height: 12),
      ClubbarCard(
        child: ListTile(
          leading: const Icon(Icons.record_voice_over, color: ClubbarColors.primariaEscuro),
          title: const Text('Apresentação do evento'),
          subtitle: Text('${_evento?.textonarracaoevento ?? 'A apresentação usa os dados cadastrados do evento.'}\nVoz gerada por inteligência artificial.'),
          trailing: IconButton(
            onPressed: _gerandoNarracao ? null : _ouvirNarracao,
            icon: _gerandoNarracao ? const CircularProgressIndicator() : const Icon(Icons.play_circle_outline),
            tooltip: 'Ouvir prévia',
          ),
        ),
      ),
      const SizedBox(height: 12),
      ClubbarCard(
        child: ListTile(
          leading: const Icon(Icons.music_note, color: ClubbarColors.primariaEscuro),
          title: const Text('Música do evento'),
          subtitle: Text((_evento?.urlaudioevento ?? '').isEmpty
              ? 'Nenhum áudio. MP3, M4A ou WAV de até 12 MB.'
              : 'Áudio cadastrado para o carrossel.'),
          trailing: _somenteConsulta ? null : Wrap(children: [
            IconButton(onPressed: _enviandoAudio ? null : _escolherAudio,
              icon: const Icon(Icons.upload_file), tooltip: 'Enviar áudio'),
            if ((_evento?.urlaudioevento ?? '').isNotEmpty)
              IconButton(onPressed: _enviandoAudio ? null : _removerAudio,
                icon: const Icon(Icons.delete_outline), tooltip: 'Remover áudio'),
          ]),
        ),
      ),
      const SizedBox(height: 12),
      ClubbarCard(
        child: Column(
          children: [
            Row(
              children: [
                const Icon(
                  Icons.title_rounded,
                  color: ClubbarColors.primariaEscuro,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Nome do evento',
                        style: TextStyle(fontSize: 12),
                      ),
                      Text(
                        _eventoTitulo,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                ),
                if (!_somenteConsulta)
                  IconButton(
                    onPressed: _editarNomeEvento,
                    icon: const Icon(Icons.edit_rounded, color: Colors.blue),
                    tooltip: 'Editar nome do evento',
                  ),
              ],
            ),
            const Divider(height: 24),
            Row(
              children: [
                const Icon(
                  Icons.groups_outlined,
                  color: ClubbarColors.primariaEscuro,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Capacidade máxima de pessoas do evento',
                        style: TextStyle(fontSize: 12),
                      ),
                      Text(
                        '$_capacidadeEvento pessoas',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                ),
                if (!_somenteConsulta)
                  IconButton(
                    onPressed: _alterarCapacidade,
                    icon: const Icon(Icons.edit_rounded, color: Colors.blue),
                    tooltip: 'Editar capacidade máxima',
                  ),
              ],
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      ClubbarCard(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(
              Icons.place_outlined,
              color: ClubbarColors.primariaEscuro,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Local do evento', style: TextStyle(fontSize: 12)),
                  Text(
                    (_evento?.nmlocalevento ?? '').trim().isEmpty
                        ? 'Local não informado'
                        : _evento!.nmlocalevento!.trim(),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    (_evento?.dsendlocevento ?? '').trim().isEmpty
                        ? 'Endereço não informado'
                        : _evento!.dsendlocevento!.trim(),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.black54),
                  ),
                ],
              ),
            ),
            if (!_somenteConsulta)
              IconButton(
                onPressed: _editarLocalEvento,
                icon: const Icon(Icons.edit_rounded, color: Colors.blue),
                tooltip: 'Editar local do evento',
              ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      ClubbarCard(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: SizedBox(
                width: 74,
                height: 54,
                child: _bannerPreview != null
                    ? Image.memory(_bannerPreview!, fit: BoxFit.cover)
                    : _urlBanner != null
                    ? Image.network(
                        _urlBanner!,
                        fit: BoxFit.cover,
                        errorBuilder: (context, error, stackTrace) =>
                            const ColoredBox(
                              color: ClubbarColors.primariaClaro,
                              child: Icon(Icons.image_not_supported_outlined),
                            ),
                      )
                    : const ColoredBox(
                        color: ClubbarColors.primariaClaro,
                        child: Icon(Icons.image_outlined),
                      ),
              ),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Foto do evento', style: TextStyle(fontSize: 12)),
                  Text(
                    'Imagem exibida para o público',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ],
              ),
            ),
            if (!_somenteConsulta)
              IconButton(
                onPressed: _editarFotoEvento,
                icon: const Icon(Icons.edit_rounded, color: Colors.blue),
                tooltip: 'Editar foto do evento',
              ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      ClubbarCard(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(
              Icons.description_outlined,
              color: ClubbarColors.primariaEscuro,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Descrição do evento',
                    style: TextStyle(fontSize: 12),
                  ),
                  Text(
                    (_evento?.dsdescevento ?? '').trim().isEmpty
                        ? 'Descrição não informada'
                        : _evento!.dsdescevento!.trim(),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
            if (!_somenteConsulta)
              IconButton(
                onPressed: _editarDescricaoEvento,
                icon: const Icon(Icons.edit_rounded, color: Colors.blue),
                tooltip: 'Editar descrição do evento',
              ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      const SizedBox(height: 18),
      _matrizCapacidade(),
      const SizedBox(height: 14),
      _matrizPrecos(),
    ],
  );

  Widget _cardAgendamento() => ClubbarCard(
    child: Row(
      children: [
        const Icon(
          Icons.event_available_outlined,
          color: ClubbarColors.primariaEscuro,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Agendado para', style: TextStyle(fontSize: 12)),
              Text(
                _dataEvento,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _cardHorarioEvento() {
    final inicio = DateTime.tryParse(_eventoInicio ?? '');
    final fim = _fimEfetivoEvento;
    final formato = DateFormat("dd/MM/yyyy 'às' HH:mm 'horas'");
    return ClubbarCard(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.schedule_rounded,
            color: ClubbarColors.primariaEscuro,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Horário do evento', style: TextStyle(fontSize: 12)),
                const SizedBox(height: 2),
                Text(
                  'Início: ${inicio == null ? 'Não informado' : formato.format(inicio)}',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'Fim: ${fim == null ? 'Não informado' : formato.format(fim)}',
                  style: const TextStyle(fontSize: 14),
                ),
              ],
            ),
          ),
          if (!_somenteConsulta)
            IconButton(
              onPressed: _alterarHorarioEvento,
              icon: const Icon(Icons.edit_rounded, color: Colors.blue),
              tooltip: 'Editar início e fim do evento',
            ),
        ],
      ),
    );
  }

  List<EventoSetor> get _setoresAtivos =>
      _setores.where((setor) => setor.situacao == 'ATIVO').toList()
        ..sort((a, b) => a.ordem.compareTo(b.ordem));

  EventoLote? _configuracaoDoSetor(EventoSetor setor, EventoLoteGlobal lote) {
    for (final configuracao in lote.setores) {
      if (configuracao.eventoSetorId == setor.id) return configuracao;
    }
    return null;
  }

  Widget _matrizCapacidade() => _cardMatriz(
    titulo: 'Quantidade por lote e setor',
    subtitulo:
        'Cada coluna mostra quantos ingressos do setor serão vendidos pelo preço daquele lote. A capacidade física permanece definida no setor.',
    child: _setoresAtivos.isEmpty || _globais.isEmpty
        ? const Text(
            'Cadastre setores e lotes globais para visualizar a matriz.',
          )
        : SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              headingRowColor: const WidgetStatePropertyAll(
                ClubbarColors.primariaClaro,
              ),
              dataRowMinHeight: 54,
              columns: [
                const DataColumn(label: Text('Setor')),
                const DataColumn(label: Text('Capacidade')),
                ..._globais.map((lote) => DataColumn(label: Text(lote.nome))),
              ],
              rows: _setoresAtivos.map((setor) {
                final configuracoes = _globais
                    .map((lote) => _configuracaoDoSetor(setor, lote))
                    .toList();
                return DataRow(
                  cells: [
                    DataCell(Text(setor.nome)),
                    DataCell(Text('${setor.capacidade}')),
                    ...configuracoes.map(
                      (configuracao) => DataCell(
                        Text(
                          configuracao == null
                              ? '—'
                              : '${configuracao.qttotallote ?? configuracao.qtCapacidadeSetor ?? 0}',
                        ),
                      ),
                    ),
                  ],
                );
              }).toList(),
            ),
          ),
  );

  Widget _matrizPrecos() => _cardMatriz(
    titulo: 'Matriz de preços',
    subtitulo: 'Preços de cada modalidade por lote e setor.',
    child: _setoresAtivos.isEmpty || _globais.isEmpty
        ? const Text(
            'Cadastre setores e lotes globais para visualizar a matriz.',
          )
        : SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              headingRowColor: const WidgetStatePropertyAll(
                ClubbarColors.primariaClaro,
              ),
              dataRowMinHeight: 64,
              dataRowMaxHeight: 128,
              columns: [
                const DataColumn(label: Text('Setor')),
                ..._globais.map((lote) => DataColumn(label: Text(lote.nome))),
              ],
              rows: _setoresAtivos.map((setor) {
                return DataRow(
                  cells: [
                    DataCell(Text(setor.nome)),
                    ..._globais.map(
                      (lote) => DataCell(
                        _precosDaConfiguracao(
                          _configuracaoDoSetor(setor, lote),
                        ),
                      ),
                    ),
                  ],
                );
              }).toList(),
            ),
          ),
  );

  Widget _precosDaConfiguracao(EventoLote? configuracao) {
    if (configuracao == null) return const Text('—');
    final precos =
        configuracao.precos.where((preco) => preco.situacao == 'ATIVO').toList()
          ..sort((a, b) => a.ordem.compareTo(b.ordem));
    if (precos.isEmpty) return const Text('Sem preço');
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: precos
          .map(
            (preco) => Text(
              '${preco.nome}: ${_moeda.format(preco.valor)}',
              style: const TextStyle(fontSize: 12),
            ),
          )
          .toList(),
    );
  }

  Widget _cardMatriz({
    required String titulo,
    required String subtitulo,
    required Widget child,
  }) => ClubbarCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          titulo,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 4),
        Text(subtitulo, style: const TextStyle(color: Colors.black54)),
        const SizedBox(height: 12),
        child,
      ],
    ),
  );

  Widget _abaSetores() => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      const Text(
        'Setores do evento',
        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
      ),
      const SizedBox(height: 6),
      const Text(
        'A capacidade de cada setor é o limite real de ingressos. Os lotes apenas dividem essa venda em preços diferentes.',
      ),
      const SizedBox(height: 12),
      ..._setores.map(
        (setor) => ClubbarCard(
          margin: const EdgeInsets.only(bottom: 10),
          child: Row(
            children: [
              const CircleAvatar(child: Icon(Icons.stadium_outlined)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      setor.nome,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                      ),
                    ),
                    Text('Capacidade máxima: ${setor.capacidade} pessoas'),
                    if (setor.descricao.trim().isNotEmpty)
                      Text(
                        setor.descricao.trim(),
                        style: const TextStyle(color: Colors.black54),
                      ),
                  ],
                ),
              ),
              if (!_somenteConsulta) ...[
                IconButton(
                  onPressed: () => _editarSetor(setor),
                  icon: const Icon(Icons.edit_rounded, color: Colors.blue),
                  tooltip: 'Editar setor',
                ),
                IconButton(
                  onPressed: () => _excluirSetor(setor),
                  icon: const Icon(
                    Icons.delete_outline,
                    color: ClubbarColors.erro,
                  ),
                  tooltip: 'Excluir setor',
                ),
              ],
            ],
          ),
        ),
      ),
    ],
  );

  Widget _lotes() => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      const Text(
        'Faixas de preço do evento',
        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
      ),
      const SizedBox(height: 6),
      const Text(
        'O primeiro lote abre quando o evento é publicado. O próximo preço entra automaticamente quando as quantidades do lote atual terminarem ou no fim das vendas, o que ocorrer primeiro.',
      ),
      const SizedBox(height: 14),
      if (_globais.isEmpty)
        const ClubbarCard(
          child: Center(
            child: Padding(
              padding: EdgeInsets.all(18),
              child: Text('Nenhuma faixa de preço cadastrada.'),
            ),
          ),
        ),
      ..._globais.map(_cardLoteGlobal),
    ],
  );

  Widget _abaAtracoes() => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      const Text(
        'Atrações do evento',
        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
      ),
      const SizedBox(height: 6),
      const Text(
        'Programe as atrações e informe o horário de início e fim de cada apresentação.',
      ),
      const SizedBox(height: 14),
      if (_atracoes.isEmpty)
        const ClubbarCard(
          child: Padding(
            padding: EdgeInsets.all(18),
            child: Center(child: Text('Nenhuma atração programada.')),
          ),
        ),
      ..._atracoes.asMap().entries.map(
        (entrada) => _cardAtracao(entrada.value),
      ),
    ],
  );

  Widget _cardAtracao(EventoAtracao atracao) => ClubbarCard(
    margin: const EdgeInsets.only(bottom: 12),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: SizedBox(
            width: 64,
            height: 64,
            child: _urlImagemAtracao(atracao) == null
                ? const ColoredBox(
                    color: ClubbarColors.primariaClaro,
                    child: Icon(Icons.music_note_rounded),
                  )
                : Image.network(
                    _urlImagemAtracao(atracao)!,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) =>
                        const ColoredBox(
                          color: ClubbarColors.primariaClaro,
                          child: Icon(Icons.image_not_supported_outlined),
                        ),
                  ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                atracao.atracao.nome,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Início: ${DateFormat("dd/MM/yyyy 'às' HH:mm").format(atracao.inicio)}',
              ),
              Text(
                'Fim: ${DateFormat("dd/MM/yyyy 'às' HH:mm").format(atracao.fim)}',
              ),
            ],
          ),
        ),
        if (!_somenteConsulta)
          Column(
            children: [
              IconButton(
                onPressed: () => _editarAtracao(atracao),
                icon: const Icon(Icons.edit_rounded, color: Colors.blue),
                tooltip: 'Editar atração',
              ),
              IconButton(
                onPressed: () => _removerAtracao(atracao),
                icon: const Icon(
                  Icons.delete_outline,
                  color: ClubbarColors.erro,
                ),
                tooltip: 'Remover atração',
              ),
            ],
          ),
      ],
    ),
  );

  String? _urlImagemAtracao(EventoAtracao atracao) {
    final banner = atracao.atracao.banner?.trim() ?? '';
    if (banner.isEmpty) return null;
    if (banner.startsWith('http://') || banner.startsWith('https://')) {
      return banner;
    }
    return '${ApiConfig.baseUrl}${banner.startsWith('/') ? '' : '/'}$banner';
  }

  Widget _cardLoteGlobal(EventoLoteGlobal lote) => ClubbarCard(
    margin: const EdgeInsets.only(bottom: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            CircleAvatar(
              backgroundColor: ClubbarColors.primariaClaro,
              child: Text(
                '${lote.numero}',
                style: const TextStyle(fontWeight: FontWeight.w900),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                lote.nome,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
            if (!_somenteConsulta) ...[
              OutlinedButton.icon(
                onPressed: () => _excluirGlobal(lote),
                icon: const Icon(Icons.delete_outline),
                label: const Text('Excluir lote'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: ClubbarColors.erro,
                  side: const BorderSide(color: ClubbarColors.erro),
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              IconButton(
                onPressed: () => _editarLoteGlobal(lote),
                icon: const Icon(Icons.edit_rounded, color: Colors.blue),
                tooltip: 'Editar lote global',
              ),
            ],
          ],
        ),
        if (!_somenteConsulta &&
            lote.disponivelGlobalmente &&
            _globais.any((item) => item.numero > lote.numero)) ...[
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => _avancarGlobal(lote),
              icon: const Icon(Icons.skip_next_rounded),
              label: const Text('Encerrar este preço e iniciar o próximo'),
            ),
          ),
        ],
        const SizedBox(height: 14),
        _dataCard(
          Icons.schedule_rounded,
          'Vendas',
          _resumoVendas(lote),
          onEditar: _somenteConsulta
              ? null
              : () => _editarDataGlobal(lote, inicio: false),
        ),
        const SizedBox(height: 10),
        Text(
          'Mudança de preço: ao atingir a quantidade deste lote, no fim das vendas ou manualmente, o que ocorrer primeiro. A sobra permanece no mesmo setor para o próximo lote.',
        ),
        const SizedBox(height: 10),
        const Text(
          'Setores do lote',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
        ),
        ...lote.setores.map((configuracao) => _setorNoLote(configuracao)),
        if (!_somenteConsulta &&
            _setores.any(
              (setor) =>
                  setor.situacao == 'ATIVO' &&
                  !lote.setores.any(
                    (configuracao) => configuracao.eventoSetorId == setor.id,
                  ),
            ))
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => _adicionarSetorAoLoteGlobal(lote),
                icon: const Icon(Icons.add_rounded),
                label: const Text('Adicionar setor a este lote'),
              ),
            ),
          ),
      ],
    ),
  );

  Widget _dataCard(
    IconData icone,
    String titulo,
    String valor, {
    VoidCallback? onEditar,
  }) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: ClubbarColors.fundo,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: ClubbarColors.borda),
    ),
    child: Row(
      children: [
        Icon(icone, color: ClubbarColors.primariaEscuro),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(titulo, style: const TextStyle(fontSize: 11)),
              Text(valor, style: const TextStyle(fontWeight: FontWeight.w800)),
            ],
          ),
        ),
        if (onEditar != null)
          IconButton(
            onPressed: onEditar,
            icon: const Icon(Icons.calendar_month_rounded, color: Colors.blue),
            tooltip: 'Alterar data e hora',
          ),
      ],
    ),
  );

  String _resumoVendas(EventoLoteGlobal lote) {
    final inicio = lote.inicioVendas == null || lote.inicioVendas!.isEmpty
        ? 'a publicação do evento'
        : _data(lote.inicioVendas);
    final fim = lote.fimVendas == null || lote.fimVendas!.isEmpty
        ? 'data ainda não definida'
        : _data(lote.fimVendas);
    return 'Começam em $inicio e terminam em $fim';
  }

  String _capacidadeDaModalidade(
    EventoLote configuracao,
    EventoLotePreco preco,
  ) {
    if (preco.limiteModalidade != null) {
      final quantidade = preco.limiteModalidade!;
      return 'Quantidade máxima nesta modalidade: $quantidade ingresso${quantidade == 1 ? '' : 's'}';
    }
    if (preco.aplicaCotaLegal) {
      final quantidade = configuracao.quantidadeCotaLegalLote;
      final percentual = configuracao.percentualCotaLegal;
      final percentualFormatado = percentual == percentual.roundToDouble()
          ? percentual.toInt().toString()
          : percentual.toStringAsFixed(1).replaceAll('.', ',');
      return 'Quantidade máxima nesta modalidade: $quantidade ingresso${quantidade == 1 ? '' : 's'} (cota legal de $percentualFormatado%)';
    }
    final quantidade =
        configuracao.qttotallote ?? configuracao.qtCapacidadeSetor ?? 0;
    return 'Quantidade máxima neste setor/modalidade: $quantidade ingresso${quantidade == 1 ? '' : 's'}';
  }

  Widget _setorNoLote(EventoLote configuracao) => Container(
    margin: const EdgeInsets.only(top: 10),
    decoration: BoxDecoration(
      border: Border.all(color: ClubbarColors.borda),
      borderRadius: BorderRadius.circular(12),
    ),
    child: ExpansionTile(
      initiallyExpanded: true,
      title: Text(
        configuracao.nomeSetor ?? 'Setor',
        style: const TextStyle(fontWeight: FontWeight.w800),
      ),
      subtitle: Text(
        'Capacidade deste lote: ${configuracao.qttotallote ?? configuracao.qtCapacidadeSetor ?? 0} ingressos',
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Tooltip(
            message: 'Toque no card para ver modalidades e preços',
            child: Icon(
              Icons.expand_more_rounded,
              color: ClubbarColors.primariaEscuro,
            ),
          ),
          const SizedBox(width: 4),
          if (!_somenteConsulta)
            IconButton(
              onPressed: () => _editarConfiguracao(configuracao),
              icon: const Icon(Icons.edit_rounded, color: Colors.blue),
              tooltip: 'Editar setor neste lote',
            ),
          if (!_somenteConsulta)
            IconButton(
              onPressed: () => _excluirSetorDoLote(configuracao),
              icon: const Icon(Icons.delete_outline, color: ClubbarColors.erro),
              tooltip: 'Excluir setor deste lote',
            ),
        ],
      ),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
          child: Column(
            children: [
              ...configuracao.precos.map(
                (preco) => Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(top: 8),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: preco.situacao == 'ATIVO'
                        ? ClubbarColors.fundo
                        : Colors.amber.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  preco.nome,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                if (preco.situacao != 'ATIVO') ...[
                                  const SizedBox(height: 4),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.amber.withValues(
                                        alpha: 0.22,
                                      ),
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                    child: const Text(
                                      'Vendas desativadas',
                                      style: TextStyle(
                                        color: Colors.brown,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 3),
                                Text(
                                  _capacidadeDaModalidade(configuracao, preco),
                                  style: const TextStyle(
                                    color: Colors.blue,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (!_somenteConsulta)
                            IconButton(
                              onPressed: () =>
                                  _editarModalidade(configuracao, preco),
                              icon: const Icon(
                                Icons.edit_rounded,
                                color: Colors.blue,
                              ),
                              tooltip: 'Editar modalidade',
                            ),
                          if (!_somenteConsulta)
                            IconButton(
                              onPressed: () => _excluirModalidadeDoSetor(
                                configuracao,
                                preco,
                              ),
                              icon: const Icon(
                                Icons.delete_outline,
                                color: ClubbarColors.erro,
                              ),
                              tooltip: 'Excluir modalidade',
                            ),
                        ],
                      ),
                      Text('Preço: ${_moeda.format(preco.valor)}'),
                      Text(
                        preco.aplicaCotaLegal
                            ? 'Regra: usa a cota legal de meia-entrada'
                            : preco.exigeComprovante
                            ? 'Regra: comprovante obrigatório'
                            : 'Regra: sem exigência',
                      ),
                      if (!_somenteConsulta) ...[
                        const SizedBox(height: 10),
                        OutlinedButton.icon(
                          onPressed: () =>
                              _alterarVendasDaModalidade(configuracao, preco),
                          icon: Icon(
                            preco.situacao == 'ATIVO'
                                ? Icons.pause_circle_outline_rounded
                                : Icons.play_circle_outline_rounded,
                          ),
                          label: Text(
                            preco.situacao == 'ATIVO'
                                ? 'Desativar vendas'
                                : 'Reativar vendas',
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: preco.situacao == 'ATIVO'
                                ? ClubbarColors.erro
                                : ClubbarColors.primaria,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              if (!_somenteConsulta)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () => _incluirModalidade(configuracao),
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('Incluir modalidade'),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 4,
    initialIndex: _aba,
    child: Scaffold(
      appBar: ClubbarAppBar(
        mostrarVoltar: true,
        actions: [
          IconButton(
            tooltip: 'Atualizar',
            onPressed: _carregando || _alterandoPublicacao ? null : _carregar,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: Column(
        children: [
          ClubbarPageHeader(
            titulo: 'Nome Evento: $_eventoTitulo',
            subtitulo: _somenteConsulta
                ? 'Evento realizado — disponível somente para consulta'
                : '${_eventoPublicado ? 'Publicado' : 'Rascunho'} — gerencie evento, setores, lotes e preços',
          ),
          TabBar(
            onTap: (indice) => setState(() => _aba = indice),
            tabs: const [
              Tab(text: 'Evento'),
              Tab(text: 'Atrações'),
              Tab(text: 'Setores'),
              Tab(text: 'Lotes'),
            ],
          ),
          Expanded(
            child: _carregando
                ? const Center(child: CircularProgressIndicator())
                : _erro != null
                ? Center(child: Text(_erro!))
                : _aba == 0
                ? _resumo()
                : _aba == 1
                ? _abaAtracoes()
                : _aba == 2
                ? _abaSetores()
                : _lotes(),
          ),
        ],
      ),
      bottomNavigationBar: ClubbarActionBar(
        actions: [
          if (!_somenteConsulta && _aba == 0)
            OutlinedButton.icon(
              onPressed: _excluirData,
              icon: const Icon(Icons.delete_outline),
              label: const Text('Excluir esta data'),
              style: OutlinedButton.styleFrom(
                foregroundColor: ClubbarColors.branco,
                side: const BorderSide(color: ClubbarColors.branco),
              ),
            ),
          if (!_somenteConsulta && _aba == 0)
            FilledButton.icon(
              onPressed: _carregando || _alterandoPublicacao
                  ? null
                  : _alternarPublicacao,
              icon: Icon(
                _eventoPublicado
                    ? Icons.visibility_off_outlined
                    : Icons.publish_outlined,
              ),
              label: Text(
                _alterandoPublicacao
                    ? 'Salvando...'
                    : _eventoPublicado
                    ? 'Retirar publicação'
                    : 'Publicar evento',
              ),
            ),
          if (!_somenteConsulta && _aba == 3)
            ClubbarAddButton(
              label: 'Adicionar lote global',
              onPressed: _novoLote,
            ),
          if (!_somenteConsulta && _aba == 1)
            ClubbarAddButton(
              label: 'Adicionar atração',
              onPressed: () => _editarAtracao(),
            ),
          if (!_somenteConsulta && _aba == 2)
            ClubbarAddButton(
              label: 'Adicionar setor',
              onPressed: () => _editarSetor(null),
            ),
        ],
      ),
    ),
  );
}
