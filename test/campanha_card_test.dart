import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:clubbar_partner/modules/promocoes/campanha_card.dart';

void main() {
  testWidgets('mostra situação legível e abre o resultado em tela estreita', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var acionado = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CampanhaCard(
            campanha: const {
              'titulo': 'Chá gelado',
              'mensagem': 'Venha nos visitar',
              'status': 'CONCLUIDA_COM_FALHAS',
            },
            onAcao: () => acionado = true,
          ),
        ),
      ),
    );
    expect(find.text('Concluída com falhas'), findsOneWidget);
    expect(find.text('CONCLUIDA_COM_FALHAS'), findsNothing);
    await tester.tap(find.text('Verificar resultado'));
    expect(acionado, isTrue);
    expect(tester.takeException(), isNull);
  });
}
