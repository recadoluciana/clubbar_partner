import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:http/http.dart' as http;

import '../../core/config/api_config.dart';
import '../../core/repositories/loja_repository.dart';
import '../../core/services/api_service.dart';
import '../../core/services/storage_service.dart';
import '../../models/loja.dart';
import '../../core/widgets/clubbar_app_bar.dart';
import '../../core/widgets/clubbar_page_header.dart';
import '../../core/widgets/app_snackbar.dart';
import 'resultado_campanha_dialog.dart';
import 'campanha_card.dart';
import 'lembretes_fichas_card.dart';

class CampanhasPromocionaisPage extends StatefulWidget {
  const CampanhasPromocionaisPage({super.key, required this.organizacaoId});
  final int organizacaoId;

  @override
  State<CampanhasPromocionaisPage> createState() =>
      _CampanhasPromocionaisPageState();
}

class _CampanhasPromocionaisPageState extends State<CampanhasPromocionaisPage> {
  final _titulo = TextEditingController();
  final _mensagem = TextEditingController();
  final _busca = TextEditingController();
  List<Loja> _lojas = [];
  List<dynamic> _campanhas = [];
  List<Map<String, dynamic>> _clientes = [];
  final Set<int> _clientesSelecionados = {};
  int? _loja;
  bool _carregando = true;
  bool _push = true;
  bool _email = true;
  bool _criando = false;
  XFile? _banner;
  Uint8List? _bannerBytes;

  Future<void> _selecionarBanner() async {
    try {
      final imagem = await ImagePicker().pickImage(source: ImageSource.gallery);
      if (imagem == null) return;
      final bytes = await imagem.readAsBytes();
      if (bytes.length > 1024 * 1024) {
        if (mounted)
          AppSnackBar.aviso(
            context,
            'Selecione uma imagem JPG ou PNG de até 1 MB.',
          );
        return;
      }
      if (!mounted) return;
      setState(() {
        _banner = imagem;
        _bannerBytes = bytes;
      });
    } catch (_) {
      if (mounted) _erro('Não foi possível selecionar a imagem.');
    }
  }

  Future<String?> _enviarBanner(int loja) async {
    if (_banner == null || _bannerBytes == null) return null;
    final token = await StorageService.getToken();
    final request = http.MultipartRequest(
      'POST',
      Uri.parse(
        '${ApiConfig.baseUrl}/campanhas-promocionais/lojas/$loja/banner',
      ),
    );
    if (token != null && token.isNotEmpty)
      request.headers['Authorization'] = 'Bearer $token';
    request.files.add(
      http.MultipartFile.fromBytes(
        'arquivo',
        _bannerBytes!,
        filename: _banner!.name,
      ),
    );
    final response = await http.Response.fromStream(await request.send());
    if (response.statusCode != 201)
      throw Exception(
        'Não foi possível enviar o banner. Use JPG ou PNG de até 1 MB.',
      );
    return (jsonDecode(response.body) as Map)['url'] as String;
  }

  @override
  void initState() {
    super.initState();
    _iniciar();
  }

  @override
  void dispose() {
    _titulo.dispose();
    _mensagem.dispose();
    _busca.dispose();
    super.dispose();
  }

  Future<void> _iniciar() async {
    try {
      final lojas = await LojaRepository().listar(widget.organizacaoId);
      if (!mounted) return;
      setState(() {
        _lojas = lojas;
        _carregando = false;
      });
      try {
        await _carregarClientes();
      } catch (_) {
        if (mounted) _erro('Não foi possível carregar os clientes.');
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _carregando = false);
      _erro('Não foi possível carregar os estabelecimentos.');
    }
  }

  Future<void> _carregarClientes() async {
    var r = await ApiService.get('/campanhas-promocionais/clientes');
    List<dynamic> dados;
    if (r.statusCode == 200 &&
        (jsonDecode(r.body) as List<dynamic>).isNotEmpty) {
      dados = jsonDecode(r.body) as List<dynamic>;
    } else {
      // Compatibilidade com a API anterior enquanto o endpoint específico
      // de campanhas ainda não estiver publicado em produção.
      r = await ApiService.get('/acompanhamento-vendas/clientes');
      if (r.statusCode != 200) {
        throw Exception('Não foi possível carregar os clientes.');
      }
      final resposta = jsonDecode(r.body) as Map<String, dynamic>;
      dados = ((resposta['clientes'] as List?) ?? const [])
          .whereType<Map>()
          .map(
            (cliente) => {
              'cliente_id': cliente['cliente_id'],
              'nome': cliente['nmcliente'],
              'email': cliente['emailcliente'],
            },
          )
          .toList();
    }
    if (!mounted) return;
    setState(() {
      _clientes = dados
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      _clientesSelecionados
        ..clear()
        ..addAll(_clientes.map((e) => (e['cliente_id'] as num).toInt()));
    });
  }

  void _erro(String texto) => AppSnackBar.erro(context, texto);

  Future<void> _carregar() async {
    final loja = _loja;
    if (loja == null) return;
    try {
      final r = await ApiService.get('/campanhas-promocionais/lojas/$loja');
      if (r.statusCode != 200) throw Exception();
      final dados = jsonDecode(r.body) as List<dynamic>;
      if (!mounted || _loja != loja) return;
      setState(() => _campanhas = dados);
    } catch (_) {
      if (mounted) _erro('Não foi possível carregar as campanhas.');
    }
  }

  Future<void> _selecionarLoja(Loja loja) async {
    setState(() {
      _loja = loja.lojaId;
      _campanhas = [];
      _busca.clear();
      _titulo.clear();
      _mensagem.clear();
      _banner = null;
      _bannerBytes = null;
      _carregando = true;
    });
    try {
      await _carregar();
    } finally {
      if (mounted) setState(() => _carregando = false);
    }
  }

  void _voltar() {
    if (_criando) {
      setState(() => _criando = false);
    } else if (_loja != null) {
      setState(() {
        _loja = null;
        _campanhas = [];
      });
    } else {
      Navigator.maybePop(context);
    }
  }

  Widget _selecionarEstabelecimento() => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      const Text(
        'Selecione o estabelecimento',
        style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
      ),
      const SizedBox(height: 12),
      if (_lojas.isEmpty) const Text('Nenhum estabelecimento disponível.'),
      ..._lojas.map((loja) {
        final imagem = (loja.urllogoloja ?? loja.urlfachadaloja ?? '').trim();
        final ativo = (loja.sitloja ?? '').toUpperCase() == 'ATIVA';
        return Card(
          child: ListTile(
            leading: imagem.isEmpty
                ? const Icon(Icons.storefront_outlined)
                : ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.network(
                      ApiConfig.buildUrl(imagem),
                      width: 44,
                      height: 44,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) =>
                          const Icon(Icons.storefront_outlined),
                    ),
                  ),
            title: Text(loja.nmloja),
            subtitle: Text(
              ativo ? 'Ativo' : 'Inativo',
              style: TextStyle(
                color: ativo ? Colors.green.shade700 : Colors.red.shade700,
              ),
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _selecionarLoja(loja),
          ),
        );
      }),
    ],
  );

  Future<void> _salvar() async {
    final loja = _loja;
    if (loja == null ||
        _titulo.text.trim().isEmpty ||
        _mensagem.text.trim().isEmpty) {
      AppSnackBar.aviso(
        context,
        'Informe o estabelecimento, o título e a mensagem.',
      );
      return;
    }
    setState(() => _carregando = true);
    try {
      final bannerUrl = await _enviarBanner(loja);
      final r = await ApiService.post('/campanhas-promocionais', {
        'loja_id': loja,
        'titulo': _titulo.text.trim(),
        'mensagem': _mensagem.text.trim(),
        'url_banner': bannerUrl,
      });
      if (r.statusCode != 201) throw Exception();
      _titulo.clear();
      _mensagem.clear();
      _banner = null;
      _bannerBytes = null;
      await _carregar();
      if (mounted) {
        setState(() => _criando = false);
        AppSnackBar.sucesso(
          context,
          'Rascunho salvo. Nenhuma mensagem foi enviada.',
        );
      }
    } catch (e) {
      if (mounted)
        _erro(
          e.toString().contains('banner')
              ? e.toString().replaceFirst('Exception: ', '')
              : 'Não foi possível salvar a campanha.',
        );
    } finally {
      if (mounted) setState(() => _carregando = false);
    }
  }

  Future<void> _enviar(Map campanha) async {
    var pushSelecionado = _push;
    var emailSelecionado = _email;
    final selecionados = await showDialog<Set<int>>(
      context: context,
      builder: (context) {
        final selecionadosLocal = Set<int>.from(_clientesSelecionados);
        return StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
            title: const Text('Escolha os destinatários'),
            content: SizedBox(
              width: 460,
              child: _clientes.isEmpty
                  ? const Text('Nenhum cliente disponível para envio.')
                  : SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text('Enviar campanha por'),
                          CheckboxListTile(
                            title: const Text('Notificação no aplicativo'),
                            value: pushSelecionado,
                            onChanged: (valor) => setDialogState(
                              () => pushSelecionado = valor ?? false,
                            ),
                          ),
                          CheckboxListTile(
                            title: const Text('E-mail'),
                            value: emailSelecionado,
                            onChanged: (valor) => setDialogState(
                              () => emailSelecionado = valor ?? false,
                            ),
                          ),
                          CheckboxListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Selecionar todos'),
                            value: selecionadosLocal.length == _clientes.length,
                            onChanged: (marcado) => setDialogState(() {
                              if (marcado == true) {
                                selecionadosLocal
                                  ..clear()
                                  ..addAll(
                                    _clientes.map(
                                      (e) => (e['cliente_id'] as num).toInt(),
                                    ),
                                  );
                              } else {
                                selecionadosLocal.clear();
                              }
                            }),
                          ),
                          for (final cliente in _clientes)
                            CheckboxListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text('${cliente['nome']}'),
                              subtitle: Text('${cliente['email']}'),
                              value: selecionadosLocal.contains(
                                (cliente['cliente_id'] as num).toInt(),
                              ),
                              onChanged: (marcado) => setDialogState(() {
                                final id = (cliente['cliente_id'] as num)
                                    .toInt();
                                marcado == true
                                    ? selecionadosLocal.add(id)
                                    : selecionadosLocal.remove(id);
                              }),
                            ),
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
                onPressed:
                    selecionadosLocal.isEmpty ||
                        (!pushSelecionado && !emailSelecionado)
                    ? null
                    : () => Navigator.pop(context, selecionadosLocal),
                child: Text('Enviar (${selecionadosLocal.length})'),
              ),
            ],
          ),
        );
      },
    );
    if (selecionados == null || !mounted) return;
    setState(
      () => _clientesSelecionados
        ..clear()
        ..addAll(selecionados),
    );
    _push = pushSelecionado;
    _email = emailSelecionado;
    setState(() => _carregando = true);
    try {
      final r = await ApiService.post(
        '/campanhas-promocionais/${campanha['id']}/enviar',
        {
          'push': _push,
          'email': _email,
          'cliente_ids': _clientesSelecionados.toList(),
        },
      );
      final dados = jsonDecode(r.body);
      if (r.statusCode != 200) {
        throw Exception(
          dados is Map && dados['detail'] is String
              ? dados['detail']
              : 'Não foi possível iniciar o envio.',
        );
      }
      await _carregar();
      if (mounted) {
        AppSnackBar.sucesso(
          context,
          'Envio iniciado para ${dados['destinatarios']} destino(s).',
        );
      }
    } catch (e) {
      if (mounted) _erro(e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _carregando = false);
    }
  }

  Future<void> _resultado(Map campanha) async {
    try {
      final r = await ApiService.get(
        '/campanhas-promocionais/${campanha['id']}/resultado',
      );
      if (r.statusCode != 200) throw Exception();
      final dados = jsonDecode(r.body) as Map<String, dynamic>;
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => ResultadoCampanhaDialog(dados: dados),
      );
    } catch (_) {
      if (mounted) _erro('Não foi possível consultar o resultado.');
    }
  }

  Widget _preview() => Card(
    margin: EdgeInsets.zero,
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Pré-visualização do envio',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          Text(
            _titulo.text.trim().isEmpty
                ? 'Título da campanha'
                : _titulo.text.trim(),
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 6),
          if (_bannerBytes != null) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.memory(
                _bannerBytes!,
                width: double.infinity,
                fit: BoxFit.contain,
              ),
            ),
            const SizedBox(height: 8),
          ],
          Text(
            _mensagem.text.trim().isEmpty
                ? 'A mensagem aparecerá aqui.'
                : _mensagem.text.trim(),
          ),
          const SizedBox(height: 12),
          Text('Os canais e destinatários serão escolhidos ao enviar.'),
        ],
      ),
    ),
  );

  void _mostrarPreview({Map? campanha}) {
    final titulo = campanha == null
        ? _titulo.text.trim()
        : '${campanha['titulo'] ?? ''}';
    final mensagem = campanha == null
        ? _mensagem.text.trim()
        : '${campanha['mensagem'] ?? ''}';
    final url = campanha?['url_banner']?.toString();
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(titulo.isEmpty ? 'Título da campanha' : titulo),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (campanha == null && _bannerBytes != null)
                Image.memory(_bannerBytes!, fit: BoxFit.contain)
              else if (url != null && url.isNotEmpty)
                Image.network(
                  ApiConfig.buildUrl(url),
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => const Text('Imagem indisponível'),
                ),
              const SizedBox(height: 12),
              Text(mensagem.isEmpty ? 'A mensagem aparecerá aqui.' : mensagem),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Fechar'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _loja == null && !_criando,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _voltar();
    },
    child: Scaffold(
      appBar: ClubbarAppBar(
        mostrarTopbar: true,
        mostrarVoltar: true,
        actions: [
          if (!_criando)
            IconButton(
              tooltip: 'Atualizar',
              onPressed: _carregando
                  ? null
                  : (_loja == null ? _iniciar : _carregar),
              icon: const Icon(Icons.refresh_rounded),
            ),
        ],
        onVoltar: _voltar,
      ),
      body: _carregando
          ? const Center(child: CircularProgressIndicator())
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ClubbarPageHeader(
                  titulo: _criando ? 'Nova campanha' : 'Campanhas de Marketing',
                  subtitulo: _loja != null
                      ? _lojas
                                .where((loja) => loja.lojaId == _loja)
                                .map((loja) => loja.nmloja)
                                .firstOrNull ??
                            'Estabelecimento não selecionado'
                      : 'Escolha o estabelecimento para consultar campanhas.',
                  mostrarVoltar: false,
                  padding: EdgeInsets.fromLTRB(20, 14, 20, 16),
                ),
                Expanded(
                  child: _loja == null
                      ? _selecionarEstabelecimento()
                      : ListView(
                          padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
                          children: [
                            if (_criando) ...[
                              TextField(
                                controller: _titulo,
                                maxLength: 100,
                                decoration: const InputDecoration(
                                  labelText: 'Título da campanha',
                                  border: OutlineInputBorder(),
                                ),
                                onChanged: (_) => setState(() {}),
                              ),
                              const SizedBox(height: 12),
                              OutlinedButton.icon(
                                onPressed: _selecionarBanner,
                                icon: const Icon(Icons.image_outlined),
                                label: Text(
                                  _banner == null
                                      ? 'Selecionar banner'
                                      : 'Alterar banner',
                                ),
                              ),
                              if (_banner != null)
                                TextButton(
                                  onPressed: () => setState(() {
                                    _banner = null;
                                    _bannerBytes = null;
                                  }),
                                  child: const Text('Remover banner'),
                                ),
                              const SizedBox(height: 12),
                              TextField(
                                controller: _mensagem,
                                minLines: 3,
                                maxLines: 6,
                                maxLength: 1024,
                                decoration: const InputDecoration(
                                  labelText: 'Mensagem',
                                  border: OutlineInputBorder(),
                                ),
                                onChanged: (_) => setState(() {}),
                              ),
                              const SizedBox(height: 10),
                              Card(
                                margin: EdgeInsets.zero,
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 8,
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const Padding(
                                        padding: EdgeInsets.fromLTRB(
                                          16,
                                          8,
                                          16,
                                          4,
                                        ),
                                        child: Text(
                                          'Enviar campanha por',
                                          style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                      CheckboxListTile(
                                        title: const Text(
                                          'Notificação no aplicativo',
                                        ),
                                        value: _push,
                                        onChanged: (v) =>
                                            setState(() => _push = v ?? false),
                                      ),
                                      CheckboxListTile(
                                        title: const Text('E-mail'),
                                        value: _email,
                                        onChanged: (v) =>
                                            setState(() => _email = v ?? false),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(height: 12),
                              _preview(),
                              const SizedBox(height: 12),
                              OutlinedButton.icon(
                                onPressed: () => _mostrarPreview(),
                                icon: const Icon(Icons.preview_outlined),
                                label: const Text('Visualizar campanha'),
                              ),
                              const SizedBox(height: 12),
                              FilledButton(
                                onPressed: _salvar,
                                child: const Text('Salvar rascunho'),
                              ),
                            ] else ...[
                              LembretesFichasCard(
                                key: ValueKey(_loja),
                                lojaId: _loja!,
                              ),
                              const SizedBox(height: 16),
                              TextField(
                                controller: _busca,
                                decoration: const InputDecoration(
                                  labelText: 'Buscar campanha',
                                  prefixIcon: Icon(Icons.search),
                                  border: OutlineInputBorder(),
                                ),
                                onChanged: (_) => setState(() {}),
                              ),
                              const SizedBox(height: 12),
                              FilledButton.icon(
                                onPressed: _loja == null
                                    ? null
                                    : () => setState(() => _criando = true),
                                icon: const Icon(Icons.add),
                                label: const Text('Nova campanha'),
                              ),
                              const SizedBox(height: 24),
                              Text(
                                'Campanhas',
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                              if (_campanhas
                                  .where(
                                    (c) => '${c['titulo']} ${c['mensagem']}'
                                        .toLowerCase()
                                        .contains(
                                          _busca.text.trim().toLowerCase(),
                                        ),
                                  )
                                  .isEmpty)
                                const Padding(
                                  padding: EdgeInsets.symmetric(vertical: 16),
                                  child: Text('Nenhuma campanha encontrada.'),
                                ),
                              for (final c in _campanhas.where(
                                (c) => '${c['titulo']} ${c['mensagem']}'
                                    .toLowerCase()
                                    .contains(_busca.text.trim().toLowerCase()),
                              ))
                                CampanhaCard(
                                  campanha: c as Map,
                                  onPreview: () => _mostrarPreview(campanha: c),
                                  onAcao: c['status'] == 'RASCUNHO'
                                      ? () => _enviar(c)
                                      : () => _resultado(c),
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
