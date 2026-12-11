import 'dart:convert';
import 'package:flutter/material.dart';
import '../../core/services/api_service.dart';
import '../../core/widgets/app_snackbar.dart';

class LembretesFichasCard extends StatefulWidget {
  const LembretesFichasCard({super.key, required this.lojaId});
  final int lojaId;

  @override
  State<LembretesFichasCard> createState() => _LembretesFichasCardState();
}

class _LembretesFichasCardState extends State<LembretesFichasCard> {
  bool _email = false;
  bool _push = false;
  bool _carregando = true;
  bool _erro = false;
  bool _salvando = false;

  String get _endpoint => '/lembretes-fichas/lojas/${widget.lojaId}';

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    setState(() {
      _carregando = true;
      _erro = false;
    });
    try {
      final resposta = await ApiService.get(_endpoint);
      if (resposta.statusCode != 200) throw Exception();
      final dados = jsonDecode(resposta.body) as Map<String, dynamic>;
      if (!mounted) return;
      setState(() {
        _email = dados['email'] == true;
        _push = dados['push'] == true;
      });
    } catch (_) {
      if (mounted) setState(() => _erro = true);
    } finally {
      if (mounted) setState(() => _carregando = false);
    }
  }

  Future<void> _salvar() async {
    setState(() => _salvando = true);
    try {
      final resposta = await ApiService.put(_endpoint, {
        'email': _email,
        'push': _push,
      });
      if (resposta.statusCode != 200) throw Exception();
      if (mounted) {
        AppSnackBar.sucesso(context, 'Configuração dos lembretes salva.');
      }
    } catch (_) {
      if (mounted) {
        AppSnackBar.erro(context, 'Não foi possível salvar os lembretes.');
      }
    } finally {
      if (mounted) setState(() => _salvando = false);
    }
  }

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Lembretes de fichas',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 6),
          const Text(
            'Lembre clientes com fichas disponíveis a cada 3 dias. O primeiro lembrete é enviado após 3 dias. As preferências de contato dos clientes são respeitadas.',
          ),
          if (_carregando)
            const LinearProgressIndicator()
          else if (_erro)
            TextButton(
              onPressed: _carregar,
              child: const Text('Não foi possível carregar. Tentar novamente'),
            )
          else ...[
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('E-mail'),
              value: _email,
              onChanged: _salvando
                  ? null
                  : (v) => setState(() => _email = v ?? false),
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Notificação no aplicativo'),
              value: _push,
              onChanged: _salvando
                  ? null
                  : (v) => setState(() => _push = v ?? false),
            ),
            FilledButton(
              onPressed: _salvando ? null : _salvar,
              child: Text(_salvando ? 'Salvando...' : 'Salvar lembretes'),
            ),
          ],
        ],
      ),
    ),
  );
}
