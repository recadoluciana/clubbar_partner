import 'dart:convert';

import 'package:clubbar_partner/modules/eventos/evento_lote_list_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('informa capacidade obrigatória antes de salvar o setor', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final messenger = tester.binding.defaultBinaryMessenger;
    void simularCanal(
      String nome,
      Future<Object?> Function(MethodCall) handler,
    ) {
      final canal = MethodChannel(nome);
      messenger.setMockMethodCallHandler(canal, handler);
      addTearDown(() => messenger.setMockMethodCallHandler(canal, null));
    }

    simularCanal(
      'plugins.it_nomads.com/flutter_secure_storage',
      (_) async => null,
    );
    simularCanal('xyz.luan/audioplayers.global', (_) async => null);
    simularCanal('xyz.luan/audioplayers.global/events', (_) async => null);
    simularCanal('xyz.luan/audioplayers', (call) async {
      if (call.method == 'create') {
        final playerId = call.arguments['playerId'];
        simularCanal(
          'xyz.luan/audioplayers/events/$playerId',
          (_) async => null,
        );
      }
      return null;
    });

    final cadastros = <Map<String, dynamic>>[];
    final client = MockClient((request) async {
      final path = request.url.path;
      if (request.method == 'POST') {
        expect(path, '/eventos/31/setores');
        cadastros.add(jsonDecode(request.body) as Map<String, dynamic>);
        return http.Response('{}', 201);
      }
      if (path == '/eventos/31' || path == '/eventos/31/capacidade') {
        return http.Response('{}', 200);
      }
      return http.Response('[]', 200);
    });

    await http.runWithClient(() async {
      await tester.pumpWidget(
        const MaterialApp(
          home: EventoLoteListPage(
            eventoId: 31,
            eventoTitulo: 'Evento teste',
            organizacaoId: 1,
            lojaId: 2,
            abaInicial: 2,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Adicionar setor'));
      await tester.pumpAndSettle();

      final dialog = find.byType(AlertDialog);
      final nome = find.widgetWithText(TextField, 'Nome do setor');
      final descricao = find.widgetWithText(TextField, 'Descrição do setor');
      final capacidade = find.widgetWithText(
        TextField,
        'Capacidade máxima de pessoas',
      );
      final salvar = find.widgetWithText(FilledButton, 'Salvar');

      await tester.enterText(nome, 'B');
      await tester.enterText(descricao, 'Área ao lado do palco.');
      await tester.tap(salvar);
      await tester.pumpAndSettle();

      expect(
        find.text('Informe a capacidade máxima de pessoas.'),
        findsOneWidget,
      );
      expect(dialog, findsOneWidget);
      expect(find.text('B'), findsOneWidget);
      expect(find.text('Área ao lado do palco.'), findsOneWidget);
      expect(cadastros, isEmpty);

      await tester.enterText(capacidade, '0');
      await tester.tap(salvar);
      await tester.pumpAndSettle();

      expect(
        find.text('Informe um número inteiro maior que zero.'),
        findsOneWidget,
      );
      expect(cadastros, isEmpty);

      await tester.enterText(capacidade, '50');
      await tester.tap(salvar);
      await tester.pumpAndSettle();

      expect(dialog, findsNothing);
      expect(cadastros, hasLength(1));
      expect(cadastros.single['nmsetor'], 'B');
      expect(cadastros.single['dssetor'], 'Área ao lado do palco.');
      expect(cadastros.single['qtcapacidade'], 50);
    }, () => client);
  });
}
