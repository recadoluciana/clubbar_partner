import 'dart:convert';

import 'package:clubbar_partner/modules/usuarios/usuario_form_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final operacional in [true, false]) {
    testWidgets(
      'Cadastro envia e-mail somente quando exigido (operacional: $operacional)',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(800, 1050);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        SharedPreferences.setMockInitialValues({'dscargo': 'ADMIN'});
        const canal = MethodChannel(
          'plugins.it_nomads.com/flutter_secure_storage',
        );
        final mensageiro = tester.binding.defaultBinaryMessenger;
        mensageiro.setMockMethodCallHandler(canal, (_) async => null);
        addTearDown(() => mensageiro.setMockMethodCallHandler(canal, null));

        Map<String, dynamic>? cadastro;
        final cliente = MockClient((request) async {
          if (request.url.path.endsWith('/lojas_todas')) {
            return http.Response(
              jsonEncode([
                {'loja_id': 20, 'organizacao_id': 10, 'nmloja': 'Oh! Madalena'},
              ]),
              200,
              headers: {'content-type': 'application/json; charset=utf-8'},
            );
          }
          expect(request.method, 'POST');
          expect(request.url.path, '/organizacoes/10/usuarios');
          cadastro = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response('{}', 201);
        });

        await http.runWithClient(() async {
          await tester.pumpWidget(
            const MaterialApp(home: UsuarioFormPage(organizacaoId: 10)),
          );
          await tester.pumpAndSettle();
          if (operacional) {
            expect(find.text('Gerada ao salvar'), findsOneWidget);
            expect(find.widgetWithText(TextFormField, 'E-mail'), findsNothing);
            await tester.tap(find.byType(DropdownButtonFormField<int?>));
            await tester.pumpAndSettle();
            await tester.tap(find.text('Oh! Madalena').last);
          } else {
            await tester.tap(
              find.widgetWithText(DropdownButtonFormField<String>, 'Cargo'),
            );
            await tester.pumpAndSettle();
            await tester.tap(find.text('Administrador').last);
            await tester.pumpAndSettle();
            await tester.enterText(
              find.widgetWithText(TextFormField, 'E-mail'),
              'gestora@example.com',
            );
            expect(find.text('Gerada ao salvar'), findsNothing);
          }
          await tester.pumpAndSettle();
          await tester.enterText(
            find.widgetWithText(TextFormField, 'Nome do usuário'),
            'Pessoa de teste',
          );
          await tester.enterText(
            find.widgetWithText(TextFormField, 'Senha'),
            'Ab3xyz',
          );
          await tester.enterText(
            find.widgetWithText(TextFormField, 'Confirmar senha'),
            'Ab3xyz',
          );
          final salvar = find.text('Cadastrar Usuário');
          await tester.ensureVisible(salvar);
          await tester.tap(salvar);
          await tester.pumpAndSettle();

          expect(cadastro, isNotNull);
          expect(cadastro!['dscargo'], operacional ? 'BARMAN' : 'ADMIN');
          expect(cadastro!['loja_id'], operacional ? 20 : isNull);
          if (operacional) {
            expect(cadastro!.containsKey('emailuser'), isFalse);
          } else {
            expect(cadastro!['emailuser'], 'gestora@example.com');
          }
        }, () => cliente);
      },
    );
  }
}
