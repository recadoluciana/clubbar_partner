import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/config/api_config.dart';
import '../../core/services/api_service.dart';
import '../../core/widgets/app_snackbar.dart';

class StripeConnectPilotoSecao extends StatefulWidget {
  const StripeConnectPilotoSecao({super.key});

  @override
  State<StripeConnectPilotoSecao> createState() =>
      _StripeConnectPilotoSecaoState();
}

class _StripeConnectPilotoSecaoState extends State<StripeConnectPilotoSecao> {
  static const _rota = '/stripe-connect/piloto';
  late final Future<String?> _email = _consultarEmail();
  bool _gerando = false;

  Future<String?> _consultarEmail() async {
    try {
      final resposta = await ApiService.get('$_rota/status');
      if (resposta.statusCode != 200) return null;
      final dados = jsonDecode(resposta.body);
      if (dados is! Map || dados['disponivel'] != true) return null;
      return dados['email'] as String?;
    } catch (_) {
      return null;
    }
  }

  Future<void> _gerarConvite() async {
    setState(() => _gerando = true);
    try {
      final resposta = await ApiService.post('$_rota/convite', {});
      if (resposta.statusCode != 200) {
        throw StateError('Convite indisponível.');
      }

      final dados = jsonDecode(resposta.body) as Map;
      final url = Uri.tryParse(dados['url']?.toString() ?? '');
      final api = Uri.parse(ApiConfig.baseUrl);
      if (url == null ||
          url.scheme != 'https' ||
          url.host != api.host ||
          url.port != api.port ||
          url.userInfo.isNotEmpty ||
          url.path != '$_rota/convite' ||
          !url.fragment.startsWith('convite=')) {
        throw StateError('Link inválido.');
      }

      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Convite da Angela'),
          content: SelectableText(url.toString()),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Fechar'),
            ),
            FilledButton(
              onPressed: () async {
                try {
                  await Clipboard.setData(ClipboardData(text: url.toString()));
                  if (dialogContext.mounted) Navigator.of(dialogContext).pop();
                  if (mounted) {
                    AppSnackBar.sucesso(context, 'Convite da Angela copiado.');
                  }
                } catch (_) {
                  if (mounted) {
                    AppSnackBar.erro(
                      context,
                      'Selecione o link para copiá-lo.',
                    );
                  }
                }
              },
              child: const Text('Copiar link'),
            ),
          ],
        ),
      );
    } catch (_) {
      if (mounted) {
        AppSnackBar.erro(
          context,
          'Não foi possível gerar o convite do Stripe.',
        );
      }
    } finally {
      if (mounted) setState(() => _gerando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String?>(
      future: _email,
      builder: (context, snapshot) {
        final email = snapshot.data;
        if (email == null) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Stripe Connect · Piloto',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  Text(email),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: _gerando ? null : _gerarConvite,
                    icon: const Icon(Icons.link_rounded),
                    label: Text(_gerando ? 'Gerando convite' : 'Gerar convite'),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
