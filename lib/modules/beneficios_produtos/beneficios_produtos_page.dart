import 'dart:convert';
import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import '../../core/config/api_config.dart';
import '../../core/services/storage_service.dart';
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
  List<Map<String, dynamic>> _grupos = const [];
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
        final grupos = await ApiService.get('/beneficios-produtos/grupos/lojas/$_lojaId?organizacao_id=${widget.organizacaoId}');
        if (grupos.statusCode == 200) {
          _grupos = (jsonDecode(grupos.body) as List).map((e) => Map<String, dynamic>.from(e)).toList();
        }
      }
    } catch (e) {
      if (mounted) AppSnackBar.erro(context, e.toString());
    } finally {
      if (mounted) setState(() => _carregando = false);
    }
  }

  Future<void> _editarGrupo([Map<String, dynamic>? grupo, Map<String, dynamic>? dadosIniciais]) async {
    if (_lojaId == null || _produtos.isEmpty) return;
    final nome = TextEditingController(text: '${grupo?['nome'] ?? dadosIniciais?['nome'] ?? ''}');
    final selecionados = <int>{
      for (final i in (grupo?['itens'] as List? ?? const [])) int.parse('${i['produto_id']}')
    };
    final possuiPrecosAnteriores = (grupo?['itens'] as List? ?? const [])
        .any((item) => item['preco_promocional'] != null);
    final precos = <int, TextEditingController>{
      for (final p in _produtos) int.parse('${p['produto_id']}'): TextEditingController(
        text: (grupo?['itens'] as List? ?? const []).where((i) => '${i['produto_id']}' == '${p['produto_id']}').map((i) => '${i['preco_promocional'] ?? ''}').firstOrNull ?? '')
    };
    var inicio = HorarioBrasil.deTextoBrasil(grupo?['inicio']) ?? (dadosIniciais?['inicio'] as DateTime?) ?? HorarioBrasil.agora();
    var fim = HorarioBrasil.deTextoBrasil(grupo?['fim']) ?? (dadosIniciais?['fim'] as DateTime?);
    int? cardapio = int.tryParse('${grupo?['cardapio_id'] ?? dadosIniciais?['cardapio_id']}');
    String? url = (grupo?['urlimagem'] ?? dadosIniciais?['urlimagem'])?.toString();
    XFile? imagem = dadosIniciais?['imagem'] as XFile?;
    Uint8List? bytes = dadosIniciais?['imagem_bytes'] as Uint8List?;
    final ok = await showDialog<bool>(context: context, builder: (c) => StatefulBuilder(builder: (c, atualiza) {
      Future<void> data(bool primeira) async {
        final valor = primeira ? inicio : fim ?? inicio;
        final dia = await showDatePicker(context: c, initialDate: valor, firstDate: DateTime(2020), lastDate: DateTime(2100));
        if (dia == null || !c.mounted) return;
        final hora = await showTimePicker(context: c, initialTime: TimeOfDay.fromDateTime(valor));
        if (hora == null) return;
        atualiza(() { final v = DateTime(dia.year, dia.month, dia.day, hora.hour, hora.minute); if (primeira) { inicio = v; } else { fim = v; } });
      }
      return AlertDialog(title: Text(grupo == null ? 'Destaque de produtos' : 'Editar campanha de produtos'),
        content: SizedBox(width: 520, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: nome, decoration: const InputDecoration(labelText: 'Nome da campanha')),
          DropdownButtonFormField<int?>(initialValue: cardapio, decoration: const InputDecoration(labelText: 'Cardápio'),
            items: [const DropdownMenuItem<int?>(value: null, child: Text('Todos os cardápios')),
              for (final x in _cardapios) DropdownMenuItem<int?>(value: int.tryParse('${x['cardapio_id']}'), child: Text('${x['nmcardapio']}'))],
            onChanged: (v) => atualiza(() => cardapio = v)),
          OutlinedButton.icon(icon: const Icon(Icons.photo), label: const Text('Selecionar imagem da campanha'), onPressed: () async {
            final f = await ImagePicker().pickImage(source: ImageSource.gallery);
            if (f == null) return;
            final b = await f.readAsBytes();
            if (b.length > 1024 * 1024) { if (mounted) AppSnackBar.aviso(context, 'Imagem deve ter até 1 MB.'); return; }
            atualiza(() { imagem = f; bytes = b; });
          }),
          if (bytes != null) Image.memory(bytes!, height: 80) else if (url != null && url!.isNotEmpty) Image.network(ApiConfig.buildUrl(url!), height: 80),
          if (bytes != null || (url?.isNotEmpty ?? false)) TextButton(onPressed: () => atualiza(() { imagem = null; bytes = null; url = null; }), child: const Text('Remover imagem')),
          TextButton(onPressed: () => data(true), child: Text('Início: ${inicio.day}/${inicio.month}/${inicio.year} ${inicio.hour.toString().padLeft(2,'0')}:${inicio.minute.toString().padLeft(2,'0')}')),
          Row(children: [Expanded(child: TextButton(onPressed: () => data(false), child: Text(fim == null ? 'Definir término (opcional)' : 'Término: ${fim!.day}/${fim!.month}/${fim!.year} ${fim!.hour.toString().padLeft(2,'0')}:${fim!.minute.toString().padLeft(2,'0')}'))),
            if (fim != null) IconButton(onPressed: () => atualiza(() => fim = null), icon: const Icon(Icons.clear))]),
          Text(possuiPrecosAnteriores
              ? 'Esta campanha já possui preços próprios. Você pode preservá-los ou deixá-los em branco para usar o preço do cardápio.'
              : 'Selecione um ou mais produtos. A campanha usa o preço do cardápio.'),
          OutlinedButton.icon(icon: const Icon(Icons.playlist_add), label: const Text('Selecionar produtos de uma categoria'), onPressed: () async {
            final disponiveis = _cardapios.where((m) => (m['versoes'] as List? ?? const []).any((v) => v['statusversao'] == 'PUBLICADA')).toList();
            if (disponiveis.isEmpty) { if (mounted) AppSnackBar.aviso(context, 'Não há cardápios publicados para selecionar.'); return; }
            final escolhido = await showDialog<Map<String, dynamic>>(context: c, builder: (d) => SimpleDialog(
              title: const Text('Escolha o cardápio'), children: [for (final m in disponiveis)
                SimpleDialogOption(onPressed: () => Navigator.pop(d, m), child: Text('${m['nmcardapio']}'))]));
            if (escolhido == null || !c.mounted) return;
            try {
              final versao = (escolhido['versoes'] as List).firstWhere((v) => v['statusversao'] == 'PUBLICADA');
              final conteudo = await _produtosRepo.consultarVersao(int.parse('${versao['cardapioversao_id']}'), lojaId: _lojaId);
              if (!c.mounted) return;
              final categorias = (conteudo['categorias'] as List? ?? const []);
              final categoria = await showDialog<Map>(context: c, builder: (d) => SimpleDialog(
                title: const Text('Escolha a categoria'), children: [for (final cat in categorias)
                  SimpleDialogOption(onPressed: () => Navigator.pop(d, cat), child: Text('${cat['nmcategoria']}'))]));
              if (categoria == null || !c.mounted) return;
              atualiza(() { for (final item in (categoria['itens'] as List? ?? const [])) {
                final id = int.tryParse('${item['produto_id']}');
                if (id != null && precos.containsKey(id)) selecionados.add(id);
              }});
            } catch (_) { if (mounted) AppSnackBar.erro(context, 'Não foi possível carregar a categoria.'); }
          }),
          for (final produto in _produtos) CheckboxListTile(dense: true, title: Text('${produto['nmproduto']}'),
            value: selecionados.contains(int.parse('${produto['produto_id']}')), onChanged: (v) => atualiza(() {
              final id = int.parse('${produto['produto_id']}'); if (v == true) { selecionados.add(id); } else { selecionados.remove(id); }
            }), subtitle: possuiPrecosAnteriores && selecionados.contains(int.parse('${produto['produto_id']}'))
              ? TextField(controller: precos[int.parse('${produto['produto_id']}')], keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Preço promocional (opcional)', hintText: 'Vazio: preço do cardápio'))
              : null),
        ]))),
        actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () {
            if (nome.text.trim().length < 2 || selecionados.isEmpty || (fim != null && !fim!.isAfter(inicio))) {
              AppSnackBar.aviso(context, 'Informe o nome, selecione produtos e confira o período.');
              return;
            }
            for (final id in selecionados) {
              final texto = precos[id]!.text.trim().replaceAll(',', '.');
              final valor = double.tryParse(texto);
              if (texto.isNotEmpty && (valor == null || !valor.isFinite || valor <= 0)) {
                AppSnackBar.aviso(context, 'Informe um preço promocional válido.');
                return;
              }
            }
            Navigator.pop(c, true);
          }, child: const Text('Salvar'))]);
    }));
    if (ok != true || !mounted) return;
    try {
      if (imagem != null && bytes != null) {
        final token = await StorageService.getToken();
        final req = http.MultipartRequest('POST', Uri.parse('${ApiConfig.baseUrl}/campanhas-promocionais/lojas/$_lojaId/banner'));
        if (token != null && token.isNotEmpty) req.headers['Authorization'] = 'Bearer $token';
        req.files.add(http.MultipartFile.fromBytes('arquivo', bytes!, filename: imagem!.name));
        final resp = await http.Response.fromStream(await req.send());
        if (resp.statusCode != 201) throw Exception('Não foi possível enviar a imagem.');
        url = (jsonDecode(resp.body) as Map)['url'] as String;
      }
      final valores = <int, double?>{};
      for (final id in selecionados) {
        final texto = precos[id]!.text.trim().replaceAll(',', '.');
        final valor = texto.isEmpty ? null : double.tryParse(texto);
        if (texto.isNotEmpty && (valor == null || valor <= 0)) throw Exception('Informe um preço promocional válido.');
        valores[id] = valor;
      }
      final dados = {'organizacao_id': widget.organizacaoId, 'loja_id': _lojaId, 'nome': nome.text.trim(),
        'cardapio_id': cardapio, 'urlimagem': url, 'inicio': inicio.toIso8601String(), 'fim': fim?.toIso8601String(),
        'situacao': grupo?['situacao'] ?? 'ATIVA', 'itens': [for (final id in selecionados) {'produto_id': id, 'preco_promocional': valores[id]}]};
      final resposta = grupo == null ? await ApiService.post('/beneficios-produtos/grupos', dados)
          : await ApiService.put('/beneficios-produtos/grupos/${grupo['grupo_id']}', dados);
      if (resposta.statusCode < 200 || resposta.statusCode >= 300) throw Exception('${jsonDecode(resposta.body)['detail']}');
      await _carregar();
      if (mounted) AppSnackBar.sucesso(context, 'Campanha salva.');
    } catch (e) { if (mounted) AppSnackBar.erro(context, e.toString()); }
  }

  Future<void> _nova([Map<String, dynamic>? campanha]) async {
    if (_lojaId == null || _produtos.isEmpty) return;
    XFile? imagem;
    Uint8List? imagemBytes;
    var urlImagem = campanha?['urlimagem']?.toString();
    var selecionouDestaque = false;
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
    final valorDesconto = TextEditingController(
      text: campanha?['valor_desconto']?.toString() ?? '',
    );
    DateTime inicio = HorarioBrasil.deTextoBrasil(campanha?['dthrinicio']) ??
        HorarioBrasil.agora();
    DateTime? fim = campanha?['dthrfim'] == null
        ? null
        : HorarioBrasil.deTextoBrasil(campanha?['dthrfim']);
    bool possuiFim = fim != null;
    bool mostrarFimCardapio = campanha?['mostrar_fim_cardapio'] != false;
    bool permitirNovoAposRetirada = campanha?['permitir_novo_apos_retirada'] == true;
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
                OutlinedButton.icon(
                  icon: const Icon(Icons.image_outlined),
                  label: Text(imagem != null || (urlImagem?.isNotEmpty ?? false) ? 'Alterar imagem da campanha' : 'Adicionar imagem da campanha'),
                  onPressed: () async {
                    final selecionada = await ImagePicker().pickImage(source: ImageSource.gallery);
                    if (selecionada == null) return;
                    final bytes = await selecionada.readAsBytes();
                    if (bytes.length > 1024 * 1024) {
                      if (context.mounted) AppSnackBar.aviso(context, 'Selecione uma imagem JPG ou PNG de até 1 MB.');
                      return;
                    }
                    atualizar(() { imagem = selecionada; imagemBytes = bytes; });
                  },
                ),
                if (imagemBytes != null) Image.memory(imagemBytes!, height: 90, fit: BoxFit.contain)
                else if (urlImagem != null && urlImagem!.isNotEmpty) Image.network(ApiConfig.buildUrl(urlImagem!), height: 90, fit: BoxFit.contain),
                if (imagem != null || (urlImagem?.isNotEmpty ?? false)) TextButton(
                  onPressed: () => atualizar(() { imagem = null; imagemBytes = null; urlImagem = null; }),
                  child: const Text('Remover imagem')),
                DropdownButtonFormField(
                  initialValue: tipo,
                  items: [
                    if (campanha == null) const DropdownMenuItem(
                      value: 'DESTAQUE',
                      child: Text('Destaque de produtos (preço do cardápio)'),
                    ),
                    const DropdownMenuItem(
                      value: 'CORTESIA',
                      child: Text('Cortesia'),
                    ),
                    const DropdownMenuItem(
                      value: 'ROLETA',
                      child: Text('Gire a roleta'),
                    ),
                    const DropdownMenuItem(
                      value: 'PERCENTUAL',
                      child: Text('Promoção por percentual'),
                    ),
                    const DropdownMenuItem(
                      value: 'VALOR',
                      child: Text('Promoção por valor'),
                    ),
                    const DropdownMenuItem(
                      value: 'PACOTE',
                      child: Text('Promoção por quantidade'),
                    ),
                    const DropdownMenuItem(
                      value: 'COMPRE_GANHE',
                      child: Text('Compre e ganhe'),
                    ),
                  ],
                  onChanged: (v) {
                    if (v == 'DESTAQUE') {
                      selecionouDestaque = true;
                      Navigator.pop(c, false);
                    } else {
                      atualizar(() => tipo = v!);
                    }
                  },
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
                if (tipo == 'VALOR') ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: valorDesconto,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Valor do desconto', prefixText: 'R\$ ', hintText: 'Ex.: 5,00'),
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
                if (tipo == 'CORTESIA')
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Permitir novo resgate após a retirada'),
                    subtitle: const Text('O cliente pode resgatar novamente somente depois de retirar a cortesia anterior.'),
                    value: permitirNovoAposRetirada,
                    onChanged: (valor) => atualizar(() => permitirNovoAposRetirada = valor),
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
                      : tipo == 'PERCENTUAL' || tipo == 'VALOR'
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
    if (selecionouDestaque && mounted) {
      await _editarGrupo(null, {'nome': nome.text, 'cardapio_id': cardapioId,
        'inicio': inicio, 'fim': possuiFim ? fim : null, 'urlimagem': urlImagem,
        'imagem': imagem, 'imagem_bytes': imagemBytes});
      return;
    }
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
    final valor = double.tryParse(valorDesconto.text.trim().replaceAll(',', '.'));
    if (tipo == 'VALOR' && (valor == null || !valor.isFinite || valor <= 0)) {
      if (mounted) AppSnackBar.erro(context, 'Informe um valor de desconto maior que zero.');
      return;
    }
    if (imagem != null && imagemBytes != null) {
      try {
        final token = await StorageService.getToken();
        final request = http.MultipartRequest('POST', Uri.parse('${ApiConfig.baseUrl}/campanhas-promocionais/lojas/$_lojaId/banner'));
        if (token != null && token.isNotEmpty) request.headers['Authorization'] = 'Bearer $token';
        request.files.add(http.MultipartFile.fromBytes('arquivo', imagemBytes!, filename: imagem!.name));
        final resposta = await http.Response.fromStream(await request.send());
        if (resposta.statusCode != 201) throw Exception('Não foi possível enviar a imagem.');
        urlImagem = (jsonDecode(resposta.body) as Map)['url'] as String;
      } catch (_) {
        if (mounted) AppSnackBar.erro(context, 'Não foi possível enviar a imagem da campanha.');
        return;
      }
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
                : tipo == 'VALOR'
                ? 'Promoção por valor'
                : tipo == 'PACOTE'
                ? 'Promoção por quantidade'
                : 'Cortesia de produto')
          : nome.text.trim(),
      'urlimagem': urlImagem,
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
      'permitir_novo_apos_retirada': tipo == 'CORTESIA' && permitirNovoAposRetirada,
      'qtitenspacote': tipo == 'PACOTE'
          ? int.tryParse(quantidadePacote.text.trim())
          : null,
      'vrpacote': tipo == 'PACOTE'
          ? double.tryParse(valorPacote.text.trim().replaceAll(',', '.'))
          : null,
      'percentual_desconto': tipo == 'PERCENTUAL' ? percentual : null,
      'valor_desconto': tipo == 'VALOR' ? valor : null,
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
                  trailing: FilledButton.icon(onPressed: _nova, icon: const Icon(Icons.add_rounded), label: const Text('Nova campanha')),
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
                for (final grupo in _grupos.where((g) {
                  final ativa = '${g['situacao']}' == 'ATIVA';
                  return _filtro == _FiltroCampanhas.todas || (_filtro == _FiltroCampanhas.ativas ? ativa : !ativa);
                })) Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4), child: Card(child: ListTile(
                  leading: (grupo['urlimagem']?.toString().isNotEmpty ?? false)
                    ? Image.network(ApiConfig.buildUrl('${grupo['urlimagem']}'), width: 60, height: 60, fit: BoxFit.cover)
                    : const Icon(Icons.collections_outlined),
                  title: Text('${grupo['nome']}'),
                  subtitle: Text('${(grupo['itens'] as List? ?? const []).length} produtos • ${grupo['situacao'] == 'ATIVA' ? 'Ativa' : 'Inativa'}'),
                  trailing: Wrap(children: [
                    IconButton(tooltip: grupo['situacao'] == 'ATIVA' ? 'Inativar campanha' : 'Ativar campanha',
                      icon: Icon(grupo['situacao'] == 'ATIVA' ? Icons.toggle_on : Icons.toggle_off),
                      onPressed: () async {
                        final r = await ApiService.patch('/beneficios-produtos/grupos/${grupo['grupo_id']}/situacao',
                          body: {'situacao': grupo['situacao'] == 'ATIVA' ? 'INATIVA' : 'ATIVA'});
                        if (r.statusCode >= 200 && r.statusCode < 300) { await _carregar(); }
                        else if (mounted) { AppSnackBar.erro(context, 'Não foi possível alterar a campanha.'); }
                      }),
                    IconButton(tooltip: 'Editar campanha de produtos', icon: const Icon(Icons.edit_outlined), onPressed: () => _editarGrupo(grupo)),
                  ]),
                ))),
                if (_campanhasExibidas.isEmpty && !_grupos.any((g) {
                  final ativa = '${g['situacao']}' == 'ATIVA';
                  return _filtro == _FiltroCampanhas.todas || (_filtro == _FiltroCampanhas.ativas ? ativa : !ativa);
                }))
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
                        leading: (x['urlimagem']?.toString().isNotEmpty ?? false)
                          ? Image.network(ApiConfig.buildUrl('${x['urlimagem']}'), width: 60, height: 60, fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => const Icon(Icons.image_not_supported_outlined))
                          : Icon(
                          x['tipo'] == 'VALOR' ? Icons.sell_outlined : x['tipo'] == 'PERCENTUAL'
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
                              : x['tipo'] == 'VALOR'
                              ? 'Desconto: R\$ ${x['valor_desconto']}'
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
