import 'package:clubbar_partner/modules/promocoes/resultado_campanha_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('resume notificações por destinatário sem afirmar entrega', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: ResultadoCampanhaDialog(dados: {
      'status': 'CONCLUIDA_COM_FALHAS',
      'entregas': {'push_falha': 1, 'push_enviado': 2, 'email_enviado': 1},
      'destinatarios': [
        {'nome': 'Cliente de teste', 'email': 'teste@example.com', 'envios': [
          {'canal': 'push', 'status': 'FALHA'},
          {'canal': 'push', 'status': 'ENVIADO'},
          {'canal': 'push', 'status': 'ENVIADO'},
          {'canal': 'email', 'status': 'ENVIADO'},
        ]},
      ],
    }))));
    expect(find.text('Situação: Concluída com falhas'), findsOneWidget);
    expect(find.text('Notificações aceitas: 2 • Falhas: 1'), findsOneWidget);
    expect(find.text('E-mails aceitos: 1 • Falhas: 0'), findsOneWidget);
    expect(find.text('Notificações: 2 enviados • 1 falhou'), findsOneWidget);
    expect(find.text('E-mail: 1 enviado'), findsOneWidget);
    expect(find.textContaining('Cada dispositivo cadastrado'), findsOneWidget);
    expect(find.textContaining('não confirma a entrega ou a leitura'), findsOneWidget);
    expect(find.textContaining('push_falha'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
