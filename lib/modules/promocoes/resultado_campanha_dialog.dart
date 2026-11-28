import 'package:flutter/material.dart';

class ResultadoCampanhaDialog extends StatelessWidget {
  const ResultadoCampanhaDialog({super.key, required this.dados});
  final Map<String, dynamic> dados;

  String _situacao(String status) => switch (status.toUpperCase()) {
    'CONCLUIDA' => 'Concluída',
    'CONCLUIDA_COM_FALHAS' => 'Concluída com falhas',
    'EM_ENVIO' => 'Em envio',
    'RASCUNHO' => 'Rascunho',
    _ => 'Em processamento',
  };

  String _resumo(List<Map<String, dynamic>> envios, String canal) {
    final registros = envios.where((envio) => envio['canal'] == canal).toList();
    if (registros.isEmpty) return 'Não solicitado';
    final partes = <String>[];
    for (final (status, singular, plural) in [
      ('ENVIADO', 'enviado', 'enviados'),
      ('FALHA', 'falhou', 'falharam'),
      ('PENDENTE', 'pendente', 'pendentes'),
      ('PROCESSANDO', 'em processamento', 'em processamento'),
      ('IGNORADO', 'ignorado', 'ignorados'),
    ]) {
      final total = registros.where((envio) => '${envio['status']}'.toUpperCase() == status).length;
      if (total > 0) partes.add('$total ${total == 1 ? singular : plural}');
    }
    if (registros.any((envio) => envio['clicado_em'] != null)) partes.add('houve clique');
    return partes.isEmpty ? 'Status indisponível' : partes.join(' • ');
  }

  @override
  Widget build(BuildContext context) {
    final contagens = Map<String, dynamic>.from(dados['entregas'] is Map ? dados['entregas'] as Map : {});
    final destinatarios = dados['destinatarios'];
    return AlertDialog(
      title: const Text('Resultado da campanha'),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text('Situação: ${_situacao('${dados['status'] ?? ''}')}'),
            const SizedBox(height: 12),
            Text('Notificações aceitas: ${contagens['push_enviado'] ?? 0} • Falhas: ${contagens['push_falha'] ?? 0}'),
            Text('E-mails aceitos: ${contagens['email_enviado'] ?? 0} • Falhas: ${contagens['email_falha'] ?? 0}'),
            const SizedBox(height: 16),
            const Text('Destinatários', style: TextStyle(fontWeight: FontWeight.bold)),
            if (destinatarios is! List)
              const Text('Não foi possível carregar os destinatários.')
            else if (destinatarios.isEmpty)
              const Text('Não há destinatários registrados para esta campanha.')
            else
              for (final item in destinatarios.whereType<Map>())
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${item['nome'] ?? 'Cliente'}', style: const TextStyle(fontWeight: FontWeight.bold)),
                    if (item['email'] != null) Text('${item['email']}'),
                    Text('Notificações: ${_resumo((item['envios'] as List? ?? []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList(), 'push')}'),
                    Text('E-mail: ${_resumo((item['envios'] as List? ?? []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList(), 'email')}'),
                  ]),
                ),
            const SizedBox(height: 16),
            const Text('Cada dispositivo cadastrado recebe uma tentativa de notificação. Enviado significa que o provedor aceitou a solicitação; não confirma a entrega ou a leitura.'),
          ]),
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Fechar'))],
    );
  }
}
