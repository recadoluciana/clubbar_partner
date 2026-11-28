import 'package:clubbar_partner/core/widgets/app_snackbar.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';

void main() {
  testWidgets('mostra sucesso, advertência e erro nas cores previstas', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => Column(
              children: [
                TextButton(
                  onPressed: () => AppSnackBar.sucesso(context, 'Salvo'),
                  child: const Text('sucesso'),
                ),
                TextButton(
                  onPressed: () => AppSnackBar.aviso(context, 'Atenção'),
                  child: const Text('aviso'),
                ),
                TextButton(
                  onPressed: () => AppSnackBar.erro(context, 'Falhou'),
                  child: const Text('erro'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    for (final (botao, cor, mensagem) in [
      ('sucesso', Colors.green.shade700, 'Salvo'),
      ('aviso', Colors.orange.shade800, 'Atenção'),
      ('erro', Colors.red.shade700, 'Falhou'),
    ]) {
      await tester.tap(find.text(botao));
      await tester.pumpAndSettle();
      expect(
        tester.widget<SnackBar>(find.byType(SnackBar)).backgroundColor,
        cor,
      );
      expect(find.text(mensagem), findsOneWidget);
    }
  });
  group('AppSnackBar.mensagemSegura', () {
    test('preserva mensagem clara de regra de negócio', () {
      expect(
        AppSnackBar.mensagemSegura('Este produto não está mais disponível.'),
        'Este produto não está mais disponível.',
      );
    });

    test('oculta detalhe técnico da infraestrutura', () {
      expect(
        AppSnackBar.mensagemSegura('MySQL server has gone away'),
        'Não foi possível concluir a operação agora. Tente novamente em instantes.',
      );
    });

    test('oculta respostas JSON brutas', () {
      expect(
        AppSnackBar.mensagemSegura('{"detail":"Internal Server Error"}'),
        'Não foi possível concluir a operação agora. Tente novamente em instantes.',
      );
    });

    test('traduz tempo limite de conexão', () {
      expect(
        AppSnackBar.mensagemSegura('TimeoutException: Tempo limite'),
        'O servidor demorou para responder. Tente novamente.',
      );
    });

    test('oculta falha de comunicação do navegador', () {
      expect(
        AppSnackBar.mensagemSegura(
          'ClientFailed to fetch, uri=https://api.clubbar.com.br/eventos-modelos',
        ),
        'Sem conexão com a internet ou servidor indisponível.',
      );
    });
  });
}
