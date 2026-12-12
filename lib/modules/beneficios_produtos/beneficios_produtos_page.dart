import 'dart:convert';
import 'dart:async';
import 'package:flutter/material.dart';
import '../../core/repositories/cardapio_repository.dart';
import '../../core/repositories/loja_repository.dart';
import '../../core/services/api_service.dart';
import '../../core/widgets/app_snackbar.dart';
import '../../core/widgets/clubbar_app_bar.dart';
import '../../core/widgets/clubbar_page_header.dart';
import '../../core/utils/text_normalizer.dart';
import '../../core/utils/horario_brasil.dart';
import '../../models/loja.dart';

class BeneficiosProdutosPage extends StatefulWidget {
  final int organizacaoId;
  const BeneficiosProdutosPage({super.key, required this.organizacaoId});
  @override
  State<BeneficiosProdutosPage> createState() => _BeneficiosProdutosPageState();
}

enum _FiltroCampanhas { ativas, inativas, todas }

bool campanhaAtivaNoHorario(Map<String, dynamic> campanha, DateTime agora) {
  final situacao = '${campanha['situacao'] ?? ''}'.trim().toUpperCase();
  final inicio = HorarioBrasil.deTextoBrasil(campanha['dthrinicio']);
  final fim = HorarioBrasil.deTextoBrasil(campanha['dthrfim']);
  return (situacao.isEmpty || situacao == 'ATIVA') &&
      (inicio == null || !agora.isBefore(inicio)) &&
      (fim == null || !agora.isAfter(fim));
}

class _BeneficiosProdutosPageState extends State<BeneficiosProdutosPage> {
  final _lojasRepo = LojaRepository();
  final _produtosRepo = CardapioRepository();
  List<Loja> _lojas = const [];
  List<Map<String, dynamic>> _produtos = const [];
  List<Map<String, dynamic>> _campanhas = const [];
  List<Map<String, dynamic>> _cardapios = const [];
  int? _lojaId;
  bool _carregando = true;
  _FiltroCampanhas _filtro = _FiltroCampanhas.ativas;
  Timer? _relogio;
  final Set<int> _alterandoSituacao = {};

  bool _campanhaEstaAtivaAgora(Map<String, dynamic> campanha) =>
      campanhaAtivaNoHorario(campanha, HorarioBrasil.agora());

  List<Map<String, dynamic>> get _campanhasExibidas => _campanhas.where((campanha) {
    if (_filtro == _FiltroCampanhas.todas) return true;
    final ativa = _campanhaEstaAtivaAgora(campanha);
    return _filtro == _FiltroCampanhas.ativas ? ativa : !ativa;
  }).toList();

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

  Future<void> _carregar() async {
    setState(() => _carregando = true);
    try {
      _lojas = await _lojasRepo.listar(widget.organizacaoId);
      _lojaId ??= _lojas.isEmpty ? null : _lojas.first.lojaId;
      _produtos = await _produtosRepo.listarProdutosPadraoOrganizacao(
        widget.organizacaoId,
      );
      if (_lojaId != null) {
        _cardapios = await _produtosRepo.listar(_lojaId!);
        final r = await ApiService.get(
          '/beneficios-produtos/lojas/$_lojaId?organizacao_id=${widget.organizacaoId}&incluir_inativas=true',
        );
        if (r.statusCode == 200) {
          _campanhas = (jsonDecode(r.body) as List)
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
        }
      }
    } catch (e) {
      if (mounted) AppSnackBar.erro(context, e.toString());
    } finally {
      if (mounted) setState(() => _carregando = false);
    }
  }

  Future<void> _nova([Map<String, dynamic>? campanha]) async {
    if (_lojaId == null || _produtos.isEmpty) return;
    String tipo = '${campanha?['tipo'] ?? 'CORTESIA'}';
    int produtoId =
        int.tryParse('${campanha?['produto_id']}') ??
        int.parse('${_produtos.first['produto_id']}');
    int? produtoBrindeId = int.tryParse('${campanha?['produto_brinde_id']}');
    int? cardapioId = int.tryParse('${campanha?['cardapio_id']}');
    final nome = TextEditingController(
      text: '${campanha?['nmcampanha'] ?? ''}',
    );
    final limite = TextEditingController(
      text: campanha?['qtlimite']?.toString() ?? '',
    );
    final validadeTicket = TextEditingController(
      text: campanha?['validade_ticket_dias']?.toString() ?? '',
    );
    final quantidadePacote = TextEditingController(
      text: campanha?['qtitenspacote']?.toString() ?? '',
    );
    final valorPacote = TextEditingController(
      text: campanha?['vrpacote']?.toString() ?? '',
    );
    final percentualDesconto = TextEditingController(
      text: campanha?['percentual_desconto']?.toString() ?? '',
    );
    DateTime inicio = HorarioBrasil.deTextoBrasil(campanha?['dthrinicio']) ??
        HorarioBrasil.agora();
    DateTime? fim = campanha?['dthrfim'] == null
        ? null
        : HorarioBrasil.deTextoBrasil(campanha?['dthrfim']);
    bool possuiFim = fim != null;
    bool mostrarFimCardapio = campanha?['mostrar_fim_cardapio'] != false;
    TimeOfDay lerHora(dynamic valor, TimeOfDay padrao) {
      final partes = (valor?.toString() ?? '').split(':');
      final hora = partes.isNotEmpty ? int.tryParse(partes[0]) : null;
      final minuto = partes.length > 1 ? int.tryParse(partes[1]) : null;
      return hora == null || minuto == null ? padrao : TimeOfDay(hour: hora, minute: minuto);
    }
    bool restringirConsumo = campanha?['consumo_inicio'] != null && campanha?['consumo_fim'] != null;
    final diasSalvos = campanha?['consumo_dias'];
    bool restringirDias = diasSalvos is List && diasSalvos.isNotEmpty;
    bool exibirApenasDias = campanha?['exibir_apenas_dias_consumo'] == true;
    final diasConsumo = diasSalvos is List
        ? diasSalvos.map((d) => int.tryParse('$d')).whereType<int>().where((d) => d >= 1 && d <= 7).toSet()
        : <int>{};
    TimeOfDay consumoInicio = lerHora(campanha?['consumo_inicio'], const TimeOfDay(hour: 17, minute: 0));
    TimeOfDay consumoFim = lerHora(campanha?['consumo_fim'], const TimeOfDay(hour: 20, minute: 0));
    String horaTexto(TimeOfDay hora) => '${hora.hour.toString().padLeft(2, '0')}:${hora.minute.toString().padLeft(2, '0')}';

    String formatarDataHora(DateTime data) {
      String doisDigitos(int valor) => valor.toString().padLeft(2, '0');
      return '${doisDigitos(data.day)}/${doisDigitos(data.month)}/${data.year} '
          '${doisDigitos(data.hour)}:${doisDigitos(data.minute)}';
    }

    String nomeProdutoSelecionado() {
      final produto = _produtos.where(
        (item) => int.tryParse('${item['produto_id']}') == produtoId,
      );
      return produto.isEmpty
          ? 'Selecione o produto'
          : '${produto.first['nmproduto']}';
    }

    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (c) => StatefulBuilder(
        builder: (c, atualizar) => AlertDialog(
          title: Text(campanha == null ? 'Novo benefício' : 'Editar benefício'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField(
                  initialValue: tipo,
                  items: const [
                    DropdownMenuItem(
                      value: 'CORTESIA',
                      child: Text('Cortesia'),
                    ),
                    DropdownMenuItem(
                      value: 'ROLETA',
                      child: Text('Gire a roleta'),
                    ),
                    DropdownMenuItem(
                      value: 'PERCENTUAL',
                      child: Text('Promoção por percentual'),
                    ),
                    DropdownMenuItem(
                      value: 'PACOTE',
                      child: Text('Promoção por quantidade'),
                    ),
                    DropdownMenuItem(
                      value: 'COMPRE_GANHE',
                      child: Text('Compre e ganhe'),
                    ),
                  ],
                  onChanged: (v) => atualizar(() => tipo = v!),
                ),
                const SizedBox(height: 12),
                Semantics(
                  button: true,
                  label: tipo == 'COMPRE_GANHE' ? 'Produto comprado' : 'Selecione o produto',
                  child: InkWell(
                    borderRadius: BorderRadius.circular(4),
                    onTap: () async {
                      final selecionado = await Navigator.of(context)
                          .push<Map<String, dynamic>>(
                            MaterialPageRoute(
                              builder: (_) => _SelecionarProdutoPage(
                                produtos: _produtos,
                                produtoIdSelecionado: produtoId,
                              ),
                            ),
                          );
                      if (selecionado == null) return;
                      atualizar(() {
                        produtoId = int.parse('${selecionado['produto_id']}');
                      });
                    },
                    child: InputDecorator(
                      decoration: InputDecoration(
                        labelText: tipo == 'COMPRE_GANHE' ? 'Produto comprado' : 'Selecione o produto',
                        suffixIcon: const Icon(Icons.search_rounded),
                      ),
                      child: Text(
                        nomeProdutoSelecionado(),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ),
                if (tipo == 'COMPRE_GANHE') ...[
                  const SizedBox(height: 12),
                  Semantics(
                    button: true,
                    label: 'Produto do brinde',
                    child: InkWell(
                      borderRadius: BorderRadius.circular(4),
                      onTap: () async {
                        final selecionado = await Navigator.of(context)
                            .push<Map<String, dynamic>>(
                          MaterialPageRoute(
                            builder: (_) => _SelecionarProdutoPage(
                              produtos: _produtos,
                              produtoIdSelecionado: produtoBrindeId ?? -1,
                            ),
                          ),
                        );
                        if (selecionado == null) return;
                        atualizar(() {
                          produtoBrindeId = int.parse('${selecionado['produto_id']}');
                        });
                      },
                      child: InputDecorator(
                        decoration: const InputDecoration(
                          labelText: 'Produto do brinde',
                          suffixIcon: Icon(Icons.search_rounded),
                        ),
                        child: Text(
                          _produtos.where((p) => int.tryParse('${p['produto_id']}') == produtoBrindeId)
                              .map((p) => '${p['nmproduto']}')
                              .firstOrNull ?? 'Selecione o brinde',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                TextField(
                  controller: nome,
                  decoration: const InputDecoration(
                    labelText: 'Nome da campanha',
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<int>(
                  initialValue: cardapioId,
                  decoration: const InputDecoration(
                    labelText: 'Cardápio da promoção',
                    helperText: 'Selecione um cardápio ou aplique a todos da loja.',
                  ),
                  isExpanded: true,
                  items: [
                    const DropdownMenuItem<int>(value: null, child: Text('Todos os cardápios')),
                    ..._cardapios.map((cardapio) => DropdownMenuItem<int>(
                      value: int.tryParse('${cardapio['cardapio_id']}'),
                      child: Text('${cardapio['nmcardapio']}', overflow: TextOverflow.ellipsis),
                    )),
                  ],
                  onChanged: (valor) => atualizar(() => cardapioId = valor),
                ),
                const SizedBox(height: 12),
                InkWell(
                  borderRadius: BorderRadius.circular(4),
                  onTap: () async {
                    final data = await showDatePicker(
                      context: c,
                      initialDate: inicio,
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2100),
                    );
                    if (data == null || !c.mounted) return;
                    final hora = await showTimePicker(
                      context: c,
                      initialTime: TimeOfDay.fromDateTime(inicio),
                    );
                    if (hora == null) return;
                    atualizar(() {
                      inicio = DateTime(
                        data.year,
                        data.month,
                        data.day,
                        hora.hour,
                        hora.minute,
                      );
                    });
                  },
                  child: InputDecorator(
                    decoration: const InputDecoration(
                      labelText: 'Início da campanha',
                      suffixIcon: Icon(Icons.calendar_month_outlined),
                    ),
                    child: Text(formatarDataHora(inicio)),
                  ),
                ),
                const SizedBox(height: 4),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Definir data e hora de término'),
                  subtitle: const Text(
                    'Desative para manter a campanha sem prazo final.',
                  ),
                  value: possuiFim,
                  onChanged: (valor) => atualizar(() {
                    possuiFim = valor;
                    fim ??= inicio.add(const Duration(days: 1));
                  }),
                ),
                if (possuiFim) ...[
                  InkWell(
                    borderRadius: BorderRadius.circular(4),
                    onTap: () async {
                      final referencia =
                          fim ?? inicio.add(const Duration(days: 1));
                      final data = await showDatePicker(
                        context: c,
                        initialDate: referencia,
                        firstDate: DateTime(2020),
                        lastDate: DateTime(2100),
                      );
                      if (data == null || !c.mounted) return;
                      final hora = await showTimePicker(
                        context: c,
                        initialTime: TimeOfDay.fromDateTime(referencia),
                      );
                      if (hora == null) return;
                      atualizar(() {
                        fim = DateTime(
                          data.year,
                          data.month,
                          data.day,
                          hora.hour,
                          hora.minute,
                        );
                      });
                    },
                    child: InputDecorator(
                      decoration: const InputDecoration(
                        labelText: 'Fim da campanha',
                        suffixIcon: Icon(Icons.event_available_outlined),
                      ),
                      child: Text(formatarDataHora(fim!)),
                    ),
                  ),
                  const SizedBox(height: 4),
                  if (tipo != 'COMPRE_GANHE') SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Mostrar término no cardápio'),
                    subtitle: const Text('Exibe a data e a hora de término da campanha no produto.'),
                    value: mostrarFimCardapio,
                    onChanged: (valor) => atualizar(() => mostrarFimCardapio = valor),
                  ),
                  const SizedBox(height: 12),
                ],
                if (tipo == 'PACOTE') ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: quantidadePacote,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Quantidade de produtos no pacote',
                      hintText: 'Ex.: 3',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: valorPacote,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Preço do pacote',
                      hintText: 'Ex.: 40,00',
                    ),
                  ),
                ],
                if (tipo == 'PERCENTUAL') ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: percentualDesconto,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Desconto percentual',
                      hintText: 'Ex.: 20',
                      suffixText: '%',
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                TextField(
                  controller: limite,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: tipo == 'ROLETA'
                        ? 'Limite de prêmios utilizados (opcional)'
                        : 'Quantidade total (opcional)',
                    helperText: tipo == 'ROLETA'
                        ? 'São contados os prêmios com pagamento confirmado. Deixe vazio para não limitar.'
                        : null,
                    helperMaxLines: 2,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: validadeTicket,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Validade do ticket em dias (opcional)',
                    helperText: 'Em branco, usa a validade do estabelecimento.',
                    helperMaxLines: 2,
                  ),
                ),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Restringir horário de consumo'),
                  subtitle: const Text('A compra continua disponível durante a campanha. A ficha só pode ser usada no horário informado.'),
                  value: restringirConsumo,
                  onChanged: (valor) => atualizar(() => restringirConsumo = valor),
                ),
                if (restringirConsumo)
                  Row(children: [
                    Expanded(child: TextButton(
                      onPressed: () async {
                        final hora = await showTimePicker(context: c, initialTime: consumoInicio);
                        if (hora != null) atualizar(() => consumoInicio = hora);
                      },
                      child: Text('De ${horaTexto(consumoInicio)}'),
                    )),
                    Expanded(child: TextButton(
                      onPressed: () async {
                        final hora = await showTimePicker(context: c, initialTime: consumoFim);
                        if (hora != null) atualizar(() => consumoFim = hora);
                      },
                      child: Text('Até ${horaTexto(consumoFim)}'),
                    )),
                  ]),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Restringir dias de consumo'),
                  subtitle: const Text('Escolha os dias em que a ficha poderá ser utilizada.'),
                  value: restringirDias,
                  onChanged: (valor) => atualizar(() => restringirDias = valor),
                ),
                if (restringirDias)
                  Wrap(
                    spacing: 6,
                    children: List.generate(7, (index) {
                      final dia = index + 1;
                      return FilterChip(
                        label: Text(const ['Seg', 'Ter', 'Qua', 'Qui', 'Sex', 'Sáb', 'Dom'][index]),
                        selected: diasConsumo.contains(dia),
                        onSelected: (selecionado) => atualizar(() {
                          if (selecionado) { diasConsumo.add(dia); } else { diasConsumo.remove(dia); }
                        }),
                      );
                    }),
                  ),
                if (restringirDias)
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Exibir e vender apenas nos dias de consumo'),
                    subtitle: const Text('A promoção aparece o dia inteiro nos dias selecionados. O horário de retirada continua valendo.'),
                    value: exibirApenasDias,
                    onChanged: (valor) => atualizar(() => exibirApenasDias = valor),
                  ),
                if (restringirDias && restringirConsumo)
                  const Text('Se o horário passar da meia-noite, o período pertence ao dia em que começou.', style: TextStyle(fontSize: 12)),
                const SizedBox(height: 12),
                Text(
                  tipo == 'COMPRE_GANHE'
                      ? 'Ao comprar o produto da campanha, o cliente recebe uma unidade do brinde. O conjunto permanece vinculado no carrinho.'
                      : tipo == 'PACOTE'
                      ? 'O cliente verá o produto normal no cardápio e, abaixo dele, a oferta do pacote. A compra gera uma ficha individual para cada unidade.'
                      : tipo == 'PERCENTUAL'
                      ? 'O desconto será aplicado automaticamente ao produto no cardápio e no carrinho, sem sorteio ou etapas extras.'
                      : tipo == 'ROLETA'
                      ? 'No cardápio, o cliente gira a roleta do produto e confirma antes de adicionar uma unidade com o desconto sorteado de 0%, 10% ou 20%.'
                      : 'O cliente poderá resgatar esta cortesia diretamente para a carteira.',
                  style: const TextStyle(fontSize: 12),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              style: TextButton.styleFrom(foregroundColor: Colors.red.shade700),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              onPressed: () {
                if (restringirDias && diasConsumo.isEmpty) {
                  AppSnackBar.erro(context, 'Selecione ao menos um dia da semana.');
                  return;
                }
                if (restringirConsumo && consumoInicio == consumoFim) {
                  AppSnackBar.erro(context, 'Os horários de início e fim devem ser diferentes.');
                  return;
                }
                if (tipo == 'COMPRE_GANHE' && produtoBrindeId == null) {
                  AppSnackBar.erro(context, 'Selecione o produto do brinde.');
                  return;
                }
                Navigator.pop(c, true);
              },
              child: const Text('Salvar'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    if (possuiFim && (fim == null || !fim!.isAfter(inicio))) {
      if (mounted) {
        AppSnackBar.erro(
          context,
          'O fim da campanha deve ser posterior ao início.',
        );
      }
      return;
    }
    if (tipo == 'COMPRE_GANHE' && produtoBrindeId == null) {
      if (mounted) AppSnackBar.erro(context, 'Selecione o produto do brinde.');
      return;
    }
    final textoValidade = validadeTicket.text.trim();
    final diasValidade = int.tryParse(textoValidade);
    if (textoValidade.isNotEmpty &&
        (diasValidade == null || diasValidade < 1 || diasValidade > 36500)) {
      if (mounted) {
        AppSnackBar.erro(context, 'Informe uma validade entre 1 e 36500 dias.');
      }
      return;
    }
    final percentual = double.tryParse(
      percentualDesconto.text.trim().replaceAll(',', '.'),
    );
    if (tipo == 'PERCENTUAL' &&
        (percentual == null || percentual <= 0 || percentual >= 100)) {
      if (mounted) {
        AppSnackBar.erro(
          context,
          'Informe um desconto maior que 0% e menor que 100%.',
        );
      }
      return;
    }
    final dados = {
      'organizacao_id': widget.organizacaoId,
      'loja_id': _lojaId,
      'produto_id': produtoId,
      'cardapio_id': cardapioId,
      'tipo': tipo,
      'produto_brinde_id': tipo == 'COMPRE_GANHE' ? produtoBrindeId : null,
      'nmcampanha': nome.text.trim().isEmpty
          ? (tipo == 'COMPRE_GANHE'
                ? 'Compre e ganhe'
                : tipo == 'ROLETA'
                ? 'Roleta promocional'
                : tipo == 'PERCENTUAL'
                ? 'Promoção percentual'
                : tipo == 'PACOTE'
                ? 'Promoção por quantidade'
                : 'Cortesia de produto')
          : nome.text.trim(),
      'dthrinicio': inicio.toIso8601String(),
      'dthrfim': possuiFim ? fim!.toIso8601String() : null,
      'mostrar_fim_cardapio': mostrarFimCardapio,
      'qtlimite': int.tryParse(limite.text),
      'validade_ticket_dias': diasValidade,
      'consumo_inicio': restringirConsumo ? horaTexto(consumoInicio) : null,
      'consumo_fim': restringirConsumo ? horaTexto(consumoFim) : null,
      'consumo_dias': restringirDias ? (diasConsumo.toList()..sort()) : null,
      'exibir_apenas_dias_consumo': restringirDias && exibirApenasDias,
      'limite_cliente_dia': 1,
      'qtitenspacote': tipo == 'PACOTE'
          ? int.tryParse(quantidadePacote.text.trim())
          : null,
      'vrpacote': tipo == 'PACOTE'
          ? double.tryParse(valorPacote.text.trim().replaceAll(',', '.'))
          : null,
      'percentual_desconto': tipo == 'PERCENTUAL' ? percentual : null,
      'situacao': campanha?['situacao'] ?? 'ATIVA',
    };
    final r = campanha == null
        ? await ApiService.post('/beneficios-produtos', dados)
        : await ApiService.put(
            '/beneficios-produtos/${campanha['campanha_id']}',
            dados,
          );
    if (r.statusCode >= 200 && r.statusCode < 300) {
      await _carregar();
      if (mounted) {
        AppSnackBar.sucesso(
          context,
          campanha == null ? 'Benefício criado.' : 'Campanha atualizada.',
        );
      }
    } else {
      if (mounted) {
        AppSnackBar.erro(
          context,
          jsonDecode(r.body)['detail']?.toString() ??
              'Não foi possível salvar.',
        );
      }
    }
  }

  Future<void> _alterarSituacao(Map<String, dynamic> campanha) async {
    final id = int.parse('${campanha['campanha_id']}');
    final habilitada = '${campanha['situacao'] ?? 'ATIVA'}'.toUpperCase() == 'ATIVA';
    setState(() => _alterandoSituacao.add(id));
    try {
      final r = await ApiService.patch(
        '/beneficios-produtos/$id/situacao',
        body: {'situacao': habilitada ? 'INATIVA' : 'ATIVA'},
      );
      if (r.statusCode >= 200 && r.statusCode < 300) {
        await _carregar();
        if (mounted) AppSnackBar.sucesso(context, habilitada ? 'Campanha inativada.' : 'Campanha ativada.');
      } else if (mounted) {
        final dados = jsonDecode(r.body);
        AppSnackBar.erro(context, dados['detail']?.toString() ?? 'Não foi possível alterar a campanha.');
      }
    } catch (_) {
      if (mounted) AppSnackBar.erro(context, 'Não foi possível alterar a campanha.');
    } finally {
      if (mounted) setState(() => _alterandoSituacao.remove(id));
    }
  }

  Future<void> _excluir(Map<String, dynamic> campanha) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Excluir campanha'),
        content: Text('Excluir "${campanha['nmcampanha']}"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Excluir'),
          ),
        ],
      ),
    );
    if (confirmar != true) return;
    final r = await ApiService.delete(
      '/beneficios-produtos/${campanha['campanha_id']}',
    );
    if (r.statusCode == 204) {
      await _carregar();
      if (mounted) AppSnackBar.sucesso(context, 'Campanha excluída.');
    } else if (mounted) {
      AppSnackBar.erro(context, 'Não foi possível excluir a campanha.');
    }
  }

  String _descricaoPeriodo(Map<String, dynamic> campanha) {
    DateTime? converter(dynamic valor) =>
        HorarioBrasil.deTextoBrasil(valor);
    String formatar(DateTime data) {
      String doisDigitos(int valor) => valor.toString().padLeft(2, '0');
      return '${doisDigitos(data.day)}/${doisDigitos(data.month)}/${data.year} '
          '${doisDigitos(data.hour)}:${doisDigitos(data.minute)}';
    }

    final inicio = converter(campanha['dthrinicio']);
    final fim = converter(campanha['dthrfim']);
    final agora = HorarioBrasil.agora();
    if ('${campanha['situacao'] ?? ''}'.toUpperCase() == 'INATIVA') {
      return 'Campanha inativa';
    }
    if (inicio != null && agora.isBefore(inicio)) {
      return 'Agendada para ${formatar(inicio)}';
    }
    if (fim != null && agora.isAfter(fim)) {
      return 'Encerrada em ${formatar(fim)}';
    }
    return fim == null
        ? 'Ativa sem prazo final'
        : 'Ativa até ${formatar(fim)}';
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: ClubbarAppBar(
      mostrarVoltar: true,
      actions: [
        IconButton(
          tooltip: 'Atualizar',
          onPressed: _carregando ? null : _carregar,
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
    ),
    body: _carregando
        ? const Center(child: CircularProgressIndicator())
        : RefreshIndicator(
            onRefresh: _carregar,
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                ClubbarPageHeader(
                  titulo: 'Cortesias e promoções',
                  subtitulo:
                      'Planeje campanhas sem alterar ou republicar o cardápio.',
                  trailing: FilledButton.icon(
                    onPressed: _nova,
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Nova campanha'),
                  ),
                ),
                const SizedBox(height: 16),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: DropdownButtonFormField<int>(
                    initialValue: _lojaId,
                    decoration: const InputDecoration(
                      labelText: 'Estabelecimento',
                    ),
                    items: _lojas
                        .map(
                          (l) => DropdownMenuItem(
                            value: l.lojaId,
                            child: Text(l.nmloja),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      setState(() => _lojaId = v);
                      _carregar();
                    },
                  ),
                ),
                const SizedBox(height: 16),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Campanhas independentes do cardápio',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      DropdownButton<_FiltroCampanhas>(
                        value: _filtro,
                        items: const [
                          DropdownMenuItem(value: _FiltroCampanhas.ativas, child: Text('Ativas')),
                          DropdownMenuItem(value: _FiltroCampanhas.inativas, child: Text('Inativas')),
                          DropdownMenuItem(value: _FiltroCampanhas.todas, child: Text('Todas')),
                        ],
                        onChanged: (valor) {
                          if (valor != null) setState(() => _filtro = valor);
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    'O produto continua com seu preço normal no cardápio. Configure cortesias e promoções aqui, sem republicar.',
                  ),
                ),
                const SizedBox(height: 12),
                if (_campanhasExibidas.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          switch (_filtro) {
                            _FiltroCampanhas.ativas => 'Não há campanhas ativas neste momento.',
                            _FiltroCampanhas.inativas => 'Não há campanhas inativas neste momento.',
                            _FiltroCampanhas.todas => 'Não há campanhas cadastradas para este estabelecimento.',
                          },
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                  ),
                ..._campanhasExibidas.map(
                  (x) => Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 4,
                    ),
                    child: Card(
                      child: ListTile(
                        leading: Icon(
                          x['tipo'] == 'PERCENTUAL'
                              ? Icons.percent_rounded
                              : x['tipo'] == 'ROLETA'
                              ? Icons.casino_outlined
                              : x['tipo'] == 'PACOTE'
                              ? Icons.local_offer_outlined
                              : Icons.redeem_outlined,
                        ),
                        title: Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            Text('${x['nmcampanha']}'),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: _campanhaEstaAtivaAgora(x) ? const Color(0xFFE4F4E8) : const Color(0xFFFDE8E8),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                _campanhaEstaAtivaAgora(x) ? 'Ativa' : 'Inativa',
                                style: TextStyle(color: _campanhaEstaAtivaAgora(x) ? const Color(0xFF18833D) : const Color(0xFFC62828), fontSize: 12, fontWeight: FontWeight.bold),
                              ),
                            ),
                          ],
                        ),
                        subtitle: Text(
                          'Produto: ${x['nmproduto'] ?? 'Produto'}\n${x['tipo'] == 'PERCENTUAL'
                              ? 'Promoção: ${x['percentual_desconto']}% OFF'
                              : x['tipo'] == 'ROLETA'
                              ? 'Roleta: 0%, 10% ou 20% de desconto'
                              : x['tipo'] == 'PACOTE'
                              ? 'Promoção: ${x['qtitenspacote']} por R\$ ${x['vrpacote']}'
                              : x['tipo'] == 'COMPRE_GANHE'
                              ? 'Compre 1 e ganhe 1: ${x['nmproduto_brinde'] ?? 'Produto'}'
                              : 'Cortesia'}${x['tipo'] == 'COMPRE_GANHE' ? '' : ' • ${x['resgates'] ?? 0} ${(x['tipo'] == 'CORTESIA' || x['tipo'] == 'ROLETA') ? 'resgates' : 'vendas'}'}\n${_descricaoPeriodo(x)}',
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '${x['restantes'] ?? '∞'}\nrestantes',
                              textAlign: TextAlign.right,
                            ),
                            IconButton(
                              icon: Icon(
                                '${x['situacao'] ?? 'ATIVA'}'.toUpperCase() == 'ATIVA'
                                    ? Icons.toggle_on : Icons.toggle_off_outlined,
                                color: '${x['situacao'] ?? 'ATIVA'}'.toUpperCase() == 'ATIVA'
                                    ? Colors.green : Colors.red,
                              ),
                              tooltip: '${x['situacao'] ?? 'ATIVA'}'.toUpperCase() == 'ATIVA'
                                  ? 'Inativar campanha' : 'Ativar campanha',
                              onPressed: _alterandoSituacao.contains(int.tryParse('${x['campanha_id']}'))
                                  ? null : () => _alterarSituacao(x),
                            ),
                            IconButton(
                              icon: const Icon(Icons.edit_outlined),
                              tooltip: 'Editar',
                              onPressed: () => _nova(x),
                            ),
                            IconButton(
                              icon: const Icon(
                                Icons.delete_outline,
                                color: Colors.red,
                              ),
                              tooltip: 'Excluir',
                              onPressed: () => _excluir(x),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
  );
}

class _SelecionarProdutoPage extends StatefulWidget {
  final List<Map<String, dynamic>> produtos;
  final int produtoIdSelecionado;

  const _SelecionarProdutoPage({
    required this.produtos,
    required this.produtoIdSelecionado,
  });

  @override
  State<_SelecionarProdutoPage> createState() => _SelecionarProdutoPageState();
}

class _SelecionarProdutoPageState extends State<_SelecionarProdutoPage> {
  final _buscaController = TextEditingController();
  String _busca = '';

  @override
  void dispose() {
    _buscaController.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> get _produtosFiltrados {
    final busca = normalizarTextoBusca(_busca);
    if (busca.isEmpty) return widget.produtos;

    return widget.produtos.where((produto) {
      final nome = normalizarTextoBusca('${produto['nmproduto'] ?? ''}');
      final id = '${produto['produto_id'] ?? ''}';
      return nome.contains(busca) || id.contains(busca);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final produtos = _produtosFiltrados;

    return Scaffold(
      appBar: const ClubbarAppBar(mostrarVoltar: true),
      body: Column(
        children: [
          const ClubbarPageHeader(titulo: 'Selecione o produto', subtitulo: ''),
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              controller: _buscaController,
              autofocus: true,
              textInputAction: TextInputAction.search,
              onChanged: (valor) => setState(() => _busca = valor),
              decoration: InputDecoration(
                labelText: 'Pesquisar produto',
                hintText: 'Digite o nome ou código do produto',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _busca.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Limpar pesquisa',
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () {
                          _buscaController.clear();
                          setState(() => _busca = '');
                        },
                      ),
                border: const OutlineInputBorder(),
              ),
            ),
          ),
          Expanded(
            child: produtos.isEmpty
                ? const Center(child: Text('Nenhum produto encontrado.'))
                : ListView.separated(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    itemCount: produtos.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (_, index) {
                      final produto = produtos[index];
                      final produtoId = int.tryParse(
                        '${produto['produto_id']}',
                      );
                      final selecionado =
                          produtoId == widget.produtoIdSelecionado;

                      return ListTile(
                        leading: const Icon(Icons.inventory_2_outlined),
                        title: Text('${produto['nmproduto'] ?? 'Produto'}'),
                        trailing: selecionado
                            ? const Icon(
                                Icons.check_circle,
                                color: Colors.green,
                              )
                            : const Icon(Icons.chevron_right_rounded),
                        onTap: () => Navigator.of(context).pop(produto),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
