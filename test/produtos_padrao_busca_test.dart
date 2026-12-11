import 'dart:convert';

import 'package:clubbar_partner/modules/cardapio/cardapio_padrao_empresa_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('busca produtos com e sem acentos', (tester) async {
    tester.view.physicalSize = const Size(590, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    const canal = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, (_) async => null);
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, null));
    final client = MockClient((request) async => http.Response(
      jsonEncode([
        {'produto_id': 1, 'nmproduto': 'São Francisco', 'sitproduto': 'ATIVO', 'vrprecopadrao': 10, 'urlfotoproduto': '/foto.jpg'},
        {'produto_id': 2, 'nmproduto': 'São João', 'sitproduto': 'ATIVO', 'vrprecopadrao': 10},
        {'produto_id': 3, 'nmproduto': 'Acai', 'sitproduto': 'ATIVO', 'vrprecopadrao': 10},
        {'produto_id': 4, 'nmproduto': 'Cebola', 'produto_venda': false, 'sitproduto': 'ATIVO', 'vrprecopadrao': 8},
      ]), 200, headers: {'content-type': 'application/json; charset=utf-8'},
    ));
    await http.runWithClient(() async {
      await tester.pumpWidget(const MaterialApp(home: MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(0.8)),
        child: CardapioPadraoEmpresaPage(
          organizacaoId: 6, nomeOrganizacao: 'Copo a Copo',
        ),
      )));
      await tester.pumpAndSettle();
      expect(find.text('Cebola'), findsNothing);
      await tester.enterText(find.byType(TextField), 'cebola');
      await tester.pumpAndSettle();
      expect(find.text('Cebola'), findsNothing);
      for (final busca in ['Sao', 'São', 'SÃO']) {
        await tester.enterText(find.byType(TextField), busca);
        await tester.pumpAndSettle();
        expect(find.text('São Francisco'), findsOneWidget);
        expect(find.text('São João'), findsOneWidget);
        expect(find.text('Acai'), findsNothing);
      }
      await tester.enterText(find.byType(TextField), 'açaí');
      await tester.pumpAndSettle();
      expect(find.text('Acai'), findsOneWidget);
      expect(find.text('São Francisco'), findsNothing);
      await tester.tap(find.byTooltip('Limpar pesquisa'));
      await tester.pumpAndSettle();
      expect(find.text('São Francisco'), findsOneWidget);
      expect(find.text('Acai'), findsOneWidget);
      expect(find.text('Todos'), findsOneWidget);
      await tester.tap(find.text('Todos'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sem foto').last);
      await tester.pumpAndSettle();
      expect(find.text('São Francisco'), findsNothing);
      expect(find.text('São João'), findsOneWidget);
      expect(find.text('Acai'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'sao');
      await tester.pumpAndSettle();
      expect(find.text('São João'), findsOneWidget);
      expect(find.text('Acai'), findsNothing);
      expect(find.text('São Francisco'), findsNothing);
      await tester.tap(find.text('Sem foto'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Todos').last);
      await tester.pumpAndSettle();
      expect(find.text('São Francisco'), findsOneWidget);
      expect(find.text('São João'), findsOneWidget);
    }, () => client);
  });
}
