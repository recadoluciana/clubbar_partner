import 'package:flutter/material.dart';

class CampanhaCard extends StatelessWidget {
  const CampanhaCard({
    super.key,
    required this.campanha,
    required this.onAcao,
    this.onPreview,
  });

  final Map campanha;
  final VoidCallback onAcao;
  final VoidCallback? onPreview;

  @override
  Widget build(BuildContext context) {
    final status = '${campanha['status'] ?? ''}'.toUpperCase();
    final (texto, cor) = switch (status) {
      'CONCLUIDA_COM_FALHAS' => ('Concluída com falhas', Colors.orange),
      'CONCLUIDA' => ('Concluída', Colors.green),
      'EM_ENVIO' => ('Em envio', Colors.blue),
      'RASCUNHO' => ('Rascunho', Colors.grey),
      _ => ('Situação indisponível', Colors.grey),
    };
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: cor.withValues(alpha: .12),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  texto,
                  style: TextStyle(
                    color: cor.shade800,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            Text(
              '${campanha['titulo'] ?? ''}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 6),
            Text('${campanha['mensagem'] ?? ''}'),
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerRight,
              child: Wrap(
                spacing: 8,
                children: [
                  if (status == 'RASCUNHO' && onPreview != null)
                    TextButton(
                      onPressed: onPreview,
                      child: const Text('Visualizar'),
                    ),
                  OutlinedButton(
                    onPressed: onAcao,
                    child: Text(
                      status == 'RASCUNHO' ? 'Enviar' : 'Verificar resultado',
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
