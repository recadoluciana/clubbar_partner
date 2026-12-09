import 'package:clubbar_partner/modules/auth/login_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('senha mantém foco e aceita digitação enquanto a coruja pisca', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: LoginPage()));

    final senha = find.widgetWithText(TextField, 'Senha');
    await tester.tap(senha);
    await tester.enterText(senha, '123');
    await tester.pump(const Duration(milliseconds: 1800));
    await tester.pump(const Duration(milliseconds: 180));

    expect(tester.widget<TextField>(senha).focusNode!.hasFocus, isTrue);
    await tester.enterText(senha, '123456');
    expect(tester.widget<TextField>(senha).controller!.text, '123456');

    await tester.tap(find.byTooltip('Mostrar senha'));
    await tester.pump();
    expect(tester.widget<TextField>(senha).controller!.text, '123456');
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
