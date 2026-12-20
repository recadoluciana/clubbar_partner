import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/services/api_service.dart';
import '../../core/widgets/app_snackbar.dart';

class StripeConnectLojaSecao extends StatefulWidget {
  const StripeConnectLojaSecao({
    super.key,
    required this.lojaId,
    required this.habilitado,
  });

  final int lojaId;
  final bool habilitado;

  @override
  State<StripeConnectLojaSecao> createState() => _StripeConnectLojaSecaoState();
}

class _StripeConnectLojaSecaoState extends State<StripeConnectLojaSecao> {
  Map<String, dynamic>? _situacao;
  bool _ocupado = false;
  bool _falhaConsulta = false;
  Uri? _autorizacao;

  String get _rota => '/stripe-connect/lojas/${widget.lojaId}';

  @override
  void initState() {
    super.initState();
    _atualizar();
  }

  Future<Map<String, dynamic>> _consultar() async {
    final resposta = await ApiService.get(_rota);
    if (resposta.statusCode != 200) {
      throw Exception('Não foi possível consultar a Stripe.');
    }
    return Map<String, dynamic>.from(jsonDecode(resposta.body));
  }

  Future<void> _atualizar({bool sincronizarDominio = false}) async {
    if (sincronizarDominio) setState(() => _ocupado = true);
    try {
      final situacao = await _consultar();
      if (!mounted) return;
      final dominio = situacao['dominio_checkout_situacao'];
      if (sincronizarDominio &&
          widget.habilitado &&
          (dominio == 'PENDENTE' || dominio == 'INDISPONIVEL')) {
        try {
          final resposta = await ApiService.post(
            '$_rota/sincronizar-dominio-checkout',
            {},
          );
          if (resposta.statusCode == 200) {
            situacao.addAll(jsonDecode(resposta.body) as Map<String, dynamic>);
          }
        } catch (_) {
          // A consulta da conexão continua válida mesmo se o domínio estiver pendente.
        }
      }
      if (!mounted) return;
      setState(() {
        _situacao = situacao;
        _falhaConsulta = false;
        _autorizacao = null;
      });
    } catch (_) {
      if (mounted) setState(() => _falhaConsulta = true);
    } finally {
      if (mounted && sincronizarDominio) setState(() => _ocupado = false);
    }
  }

  Future<void> _abrirAutorizacao(Uri url) async {
    if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
      throw Exception('Não foi possível abrir a autorização da Stripe.');
    }
  }

  Future<void> _executar(String acao) async {
    setState(() => _ocupado = true);
    try {
      final resposta = await ApiService.post('$_rota/$acao', {});
      final dados = jsonDecode(resposta.body) as Map<String, dynamic>;
      if (resposta.statusCode != 200) {
        throw Exception(
          dados['detail'] ?? 'Não foi possível concluir a operação.',
        );
      }
      if (!mounted) return;
      if (acao == 'conectar') {
        final url = Uri.tryParse(dados['url']?.toString() ?? '');
        if (url == null || url.scheme != 'https' || url.host.isEmpty) {
          throw Exception('Autorização da Stripe indisponível.');
        }
        setState(() => _autorizacao = url);
        await _abrirAutorizacao(url);
      } else {
        await _atualizar();
      }
    } catch (erro) {
      if (mounted) {
        AppSnackBar.erro(context, ApiService().mensagemErroAmigavel(erro));
      }
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final situacao = _situacao;
    if (_falhaConsulta) {
      return TextButton(
        onPressed: _ocupado ? null : () => _atualizar(sincronizarDominio: true),
        child: const Text('Reconsultar Stripe'),
      );
    }
    if (situacao == null || situacao['disponivel'] != true) {
      return const SizedBox.shrink();
    }
    final conectada = situacao['conectada'] == true;
    final pronta = situacao['pronta'] == true;
    final applePay = situacao['apple_pay'] == true;
    final podeAtivar = situacao['pode_ativar'] == true;
    final percentual = '${situacao['percentual']}'
        .replaceAll(RegExp(r'\.0$'), '')
        .replaceAll('.', ',');
    final autorizacao = _autorizacao;
    final dominio = situacao['dominio_checkout'];
    final statusDominio = switch (situacao['dominio_checkout_situacao']) {
      'ATIVO' => 'Domínio $dominio cadastrado na Stripe.',
      'DESATIVADO' => 'Domínio $dominio desativado na Stripe.',
      'PENDENTE' => 'Cadastro do domínio $dominio pendente.',
      'INDISPONIVEL' => 'Não foi possível consultar o domínio $dominio.',
      _ => null,
    };
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Stripe Connect · comissão de $percentual%'),
          if (conectada)
            Text(
              applePay
                  ? 'Apple Pay ativado'
                  : pronta
                  ? 'Conta Stripe conectada'
                  : 'Aguardando liberação da Stripe',
            ),
          if (conectada && statusDominio != null) Text(statusDominio),
          if (!conectada)
            OutlinedButton(
              onPressed: widget.habilitado && !_ocupado
                  ? () => _executar('conectar')
                  : null,
              child: const Text('Conectar com a Stripe'),
            ),
          if (autorizacao != null)
            TextButton(
              onPressed: _ocupado
                  ? null
                  : () async {
                      try {
                        await _abrirAutorizacao(autorizacao);
                      } catch (erro) {
                        if (context.mounted) {
                          AppSnackBar.erro(
                            context,
                            ApiService().mensagemErroAmigavel(erro),
                          );
                        }
                      }
                    },
              child: const Text('Abrir autorização'),
            ),
          if (!applePay && podeAtivar)
            OutlinedButton(
              onPressed: widget.habilitado && !_ocupado
                  ? () => _executar('ativar-apple-pay')
                  : null,
              child: const Text('Ativar Apple Pay'),
            ),
          if (conectada || autorizacao != null)
            TextButton(
              onPressed: _ocupado
                  ? null
                  : () => _atualizar(sincronizarDominio: true),
              child: const Text('Atualizar situação'),
            ),
        ],
      ),
    );
  }
}
