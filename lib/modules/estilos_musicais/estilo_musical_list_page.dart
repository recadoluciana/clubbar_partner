import 'package:flutter/material.dart';

import '../../core/repositories/atracao_repository.dart';
import '../../core/services/storage_service.dart';
import '../../core/theme/clubbar_colors.dart';
import '../../core/utils/text_normalizer.dart';
import '../../core/widgets/app_snackbar.dart';
import '../../core/widgets/clubbar_action_bar.dart';
import '../../core/widgets/clubbar_page_header.dart';
import '../../core/widgets/clubbar_app_bar.dart';
import '../../models/atracao.dart';

class EstiloMusicalListPage extends StatefulWidget {
  const EstiloMusicalListPage({super.key});

  @override
  State<EstiloMusicalListPage> createState() => _EstiloMusicalListPageState();
}

class _EstiloMusicalListPageState extends State<EstiloMusicalListPage> {
  final _repo = AtracaoRepository();
  final _busca = TextEditingController();
  List<EstiloMusical> _itens = [];
  bool _carregando = true;
  String? _erro;
  String _nomeOrganizacao = 'Empresa não identificada';

  List<EstiloMusical> get _filtrados {
    final termo = normalizarTextoBusca(_busca.text);
    if (termo.isEmpty) return _itens;
    return _itens
        .where((e) => normalizarTextoBusca(e.nome).contains(termo))
        .toList();
  }

  @override
  void initState() {
    super.initState();
    _carregar();
    _carregarNomeOrganizacao();
  }

  Future<void> _carregarNomeOrganizacao() async {
    final nome = (await StorageService.getNomeOrganizacao() ?? '').trim();
    if (!mounted || nome.isEmpty) return;
    setState(() => _nomeOrganizacao = nome);
  }

  @override
  void dispose() {
    _busca.dispose();
    super.dispose();
  }

  Future<void> _carregar() async {
    setState(() {
      _carregando = true;
      _erro = null;
    });
    try {
      final itens = await _repo.listarEstilosParaGerenciar();
      if (mounted) {
        setState(() {
          _itens = itens;
          _carregando = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _erro = e.toString().replaceFirst('Exception: ', '');
          _carregando = false;
        });
      }
    }
  }

  Future<void> _editar([EstiloMusical? estilo]) async {
    final nome = TextEditingController(text: estilo?.nome ?? '');
    final estiloDoCatalogo = estilo?.origem == 'CATALOGO';
    var ativo = estilo?.situacao != 'INATIVO';
    final salvar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(
            estilo == null
                ? 'Novo estilo personalizado'
                : estiloDoCatalogo
                ? 'Ativar ou desativar estilo'
                : 'Editar estilo personalizado',
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nome,
                autofocus: !estiloDoCatalogo,
                readOnly: estiloDoCatalogo,
                maxLength: 120,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(
                  labelText: 'Nome do estilo',
                  helperText: estiloDoCatalogo
                      ? 'Estilos do catálogo não podem ter seu nome alterado.'
                      : null,
                  helperMaxLines: 2,
                ),
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('Estilo ativo'),
                activeTrackColor: Colors.green,
                value: ativo,
                onChanged: (valor) => setDialogState(() => ativo = valor),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              style: TextButton.styleFrom(foregroundColor: Colors.red),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              style: FilledButton.styleFrom(
                backgroundColor: Colors.green,
                foregroundColor: Colors.white,
              ),
              child: const Text('Salvar'),
            ),
          ],
        ),
      ),
    );
    if (salvar != true) {
      nome.dispose();
      return;
    }
    final valor = nome.text.trim();
    nome.dispose();
    if (valor.isEmpty) {
      if (mounted) {
        AppSnackBar.aviso(context, 'Informe o nome do estilo musical.');
      }
      return;
    }
    try {
      await _repo.salvarEstilo(
        estilo: estilo,
        nome: valor,
        situacao: ativo ? 'ATIVO' : 'INATIVO',
      );
      if (!mounted) return;
      AppSnackBar.sucesso(
        context,
        estilo == null
            ? 'Estilo musical incluído.'
            : 'Estilo musical atualizado.',
      );
      await _carregar();
    } catch (e) {
      if (mounted) {
        AppSnackBar.erro(context, e.toString().replaceFirst('Exception: ', ''));
      }
    }
  }

  Future<void> _importarDoCatalogo() async {
    try {
      final catalogo = await _repo.listarCatalogoEstilos();
      if (!mounted) return;
      final jaAdotados = _itens
          .where((e) => e.origem == 'CATALOGO')
          .map((e) => e.nome.toLowerCase())
          .toSet();
      final disponiveis = catalogo
          .where((e) => !jaAdotados.contains(e.nome.toLowerCase()))
          .toList();
      final selecionados = <int>{};
      var busca = '';
      final confirmar = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, setDialogState) {
            final termo = normalizarTextoBusca(busca);
            final filtrados = disponiveis
                .where(
                  (estilo) => normalizarTextoBusca(estilo.nome).contains(termo),
                )
                .toList();
            final todosSelecionados =
                filtrados.isNotEmpty &&
                filtrados.every((estilo) => selecionados.contains(estilo.id));

            return AlertDialog(
              title: const Text('Estilos do catálogo'),
              content: SizedBox(
                width: 480,
                child: disponiveis.isEmpty
                    ? const Text(
                        'Todos os estilos do catálogo já foram adicionados.',
                      )
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          TextField(
                            autofocus: true,
                            decoration: const InputDecoration(
                              labelText: 'Buscar estilo',
                              prefixIcon: Icon(Icons.search_rounded),
                              border: OutlineInputBorder(),
                            ),
                            onChanged: (valor) =>
                                setDialogState(() => busca = valor),
                          ),
                          CheckboxListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Marcar todos'),
                            value: todosSelecionados,
                            onChanged: filtrados.isEmpty
                                ? null
                                : (valor) => setDialogState(() {
                                    if (valor == true) {
                                      selecionados.addAll(
                                        filtrados.map((estilo) => estilo.id),
                                      );
                                    } else {
                                      selecionados.removeAll(
                                        filtrados.map((estilo) => estilo.id),
                                      );
                                    }
                                  }),
                          ),
                          const Divider(height: 1),
                          const SizedBox(height: 8),
                          Flexible(
                            child: filtrados.isEmpty
                                ? const Padding(
                                    padding: EdgeInsets.all(16),
                                    child: Text('Nenhum estilo encontrado.'),
                                  )
                                : ListView.builder(
                                    shrinkWrap: true,
                                    itemCount: filtrados.length,
                                    itemBuilder: (_, i) {
                                      final estilo = filtrados[i];
                                      return CheckboxListTile(
                                        value: selecionados.contains(estilo.id),
                                        title: Text(estilo.nome),
                                        onChanged: (valor) =>
                                            setDialogState(() {
                                              valor == true
                                                  ? selecionados.add(estilo.id)
                                                  : selecionados.remove(
                                                      estilo.id,
                                                    );
                                            }),
                                      );
                                    },
                                  ),
                          ),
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
                  onPressed: disponiveis.isEmpty
                      ? null
                      : () => Navigator.pop(dialogContext, true),
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.green,
                    foregroundColor: Colors.white,
                  ),
                  child: const Text('Confirmar'),
                ),
              ],
            );
          },
        ),
      );
      if (confirmar != true || selecionados.isEmpty) return;
      await _repo.importarEstilos(selecionados.toList());
      if (!mounted) return;
      AppSnackBar.sucesso(context, 'Estilos adicionados à empresa.');
      await _carregar();
    } catch (e) {
      if (mounted) {
        AppSnackBar.erro(context, e.toString().replaceFirst('Exception: ', ''));
      }
    }
  }

  Future<void> _excluir(EstiloMusical estilo) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Excluir estilo musical?'),
        content: Text('Deseja excluir “${estilo.nome}”?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            child: const Text('Excluir'),
          ),
        ],
      ),
    );
    if (confirmar != true) return;
    try {
      await _repo.excluirEstilo(estilo.id);
      if (!mounted) return;
      AppSnackBar.sucesso(context, 'Estilo musical excluído.');
      await _carregar();
    } catch (e) {
      if (mounted) {
        AppSnackBar.erro(context, e.toString().replaceFirst('Exception: ', ''));
      }
    }
  }

  IconData _iconeDoEstilo(String nome) {
    final estilo = nome.trim().toLowerCase();
    if (estilo.contains('axé')) return Icons.celebration_rounded;
    if (estilo.contains('brega funk')) return Icons.headphones_rounded;
    if (estilo.contains('country')) return Icons.agriculture_rounded;
    if (estilo.contains('pé de serra')) return Icons.terrain_rounded;
    if (estilo.contains('eletr')) return Icons.bolt_rounded;
    if (estilo.contains('forró')) return Icons.music_note_rounded;
    if (estilo.contains('sertanej')) return Icons.piano_rounded;
    if (estilo.contains('pagode') || estilo.contains('samba')) {
      return Icons.album_rounded;
    }
    if (estilo.contains('rock')) return Icons.star_rounded;
    if (estilo.contains('reggae')) return Icons.waves_rounded;
    if (estilo.contains('rap') || estilo.contains('hip hop')) {
      return Icons.mic_rounded;
    }
    if (estilo.contains('gospel')) return Icons.church_rounded;
    return Icons.graphic_eq_rounded;
  }

  @override
  Widget build(BuildContext context) {
    final itens = _filtrados;
    return Scaffold(
      backgroundColor: ClubbarColors.fundo,
      appBar: ClubbarAppBar(
        mostrarVoltar: true,
        actions: [
          IconButton(
            tooltip: 'Atualizar',
            onPressed: _carregar,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      bottomNavigationBar: ClubbarActionBar(
        actions: [
          ClubbarAddButton(
            onPressed: _importarDoCatalogo,
            label: 'Importar estilos',
            primary: false,
          ),
          ClubbarAddButton(onPressed: () => _editar(), label: 'Criar estilo'),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            ClubbarPageHeader(
              titulo: _carregando
                  ? 'Estilos musicais'
                  : 'Estilos musicais • ${_itens.length} cadastrado(s)',
              subtitulo: _nomeOrganizacao,
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
              child: TextField(
                controller: _busca,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search_rounded),
                  hintText: 'Buscar estilo musical',
                ),
              ),
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: _carregar,
                child: _carregando
                    ? const Center(child: CircularProgressIndicator())
                    : _erro != null
                    ? ListView(
                        children: [
                          const SizedBox(height: 90),
                          const Icon(
                            Icons.error_outline_rounded,
                            size: 52,
                            color: ClubbarColors.erro,
                          ),
                          Center(
                            child: Text(_erro!, textAlign: TextAlign.center),
                          ),
                          TextButton(
                            onPressed: _carregar,
                            child: const Text('Tentar novamente'),
                          ),
                        ],
                      )
                    : itens.isEmpty
                    ? ListView(
                        children: const [
                          SizedBox(height: 90),
                          Icon(Icons.music_note_rounded, size: 58),
                          Center(child: Text('Nenhum estilo encontrado.')),
                        ],
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                        itemCount: itens.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (_, index) {
                          final estilo = itens[index];
                          final ativo = estilo.situacao == 'ATIVO';
                          return Card(
                            child: ListTile(
                              leading: CircleAvatar(
                                backgroundColor: ativo
                                    ? ClubbarColors.ambarClaro
                                    : ClubbarColors.borda,
                                child: Icon(_iconeDoEstilo(estilo.nome)),
                              ),
                              title: Text(
                                estilo.nome,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const SizedBox(height: 4),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 5,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      Text(
                                        estilo.origem == 'CATALOGO'
                                            ? 'Catálogo Clubbar'
                                            : 'Personalizado',
                                        style: const TextStyle(fontSize: 12),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 3,
                                        ),
                                        decoration: BoxDecoration(
                                          color: ativo
                                              ? Colors.green.shade50
                                              : Colors.red.shade50,
                                          borderRadius: BorderRadius.circular(
                                            20,
                                          ),
                                          border: Border.all(
                                            color: ativo
                                                ? Colors.green
                                                : Colors.red,
                                          ),
                                        ),
                                        child: Text(
                                          ativo ? 'Ativo' : 'Inativo',
                                          style: TextStyle(
                                            color: ativo
                                                ? Colors.green.shade800
                                                : Colors.red.shade800,
                                            fontSize: 11,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    tooltip: 'Editar estilo musical',
                                    onPressed: () => _editar(estilo),
                                    icon: const Icon(Icons.edit_rounded),
                                    color: Colors.blue,
                                  ),
                                  IconButton(
                                    tooltip: 'Excluir estilo musical',
                                    onPressed: () => _excluir(estilo),
                                    icon: const Icon(
                                      Icons.delete_outline_rounded,
                                    ),
                                    color: ClubbarColors.erro,
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
