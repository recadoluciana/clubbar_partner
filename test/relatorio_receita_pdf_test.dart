import 'dart:convert';

import 'package:clubbar_partner/modules/receitas/relatorio_receita_pdf.dart';
import 'package:clubbar_partner/modules/receitas/receitas_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'gera fichas separadas com foto, várias páginas e custo parcial',
    () async {
      final ingredientes = List.generate(
        60,
        (i) => <String, dynamic>{
          'nome': 'Ingrediente $i',
          'quantidade': '0.250',
          'unidade': 'kg',
          if (i == 1) 'subreceita_id': 12 else 'produto_id': i,
        },
      );
      final foto = (await rootBundle.load(
        'assets/images/coruja.png',
      )).buffer.asUint8List();
      for (final custos in [false, true]) {
        final bytes = await RelatorioReceitaPdf.gerar(
          nome: 'Frango à brasileira',
          modoPreparo: List.filled(
            120,
            'Misture os ingredientes e cozinhe com cuidado.',
          ).join('\n'),
          ingredientes: ingredientes,
          produtos: const [],
          custoIngrediente: (item) =>
              item['subreceita_id'] != null ? null : 2.5,
          custos: custos,
          foto: foto,
        );
        expect(ascii.decode(bytes.take(4).toList()), '%PDF');
        expect(bytes.length, greaterThan(1000));
      }
    },
  );

  testWidgets('mostra os dois botões na receita', (tester) async {
    SharedPreferences.setMockInitialValues({});
    const canal = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      canal,
      (_) async => null,
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        canal,
        null,
      ),
    );
    final client = MockClient((_) async => http.Response('[]', 200));
    await http.runWithClient(() async {
      await tester.pumpWidget(
        MaterialApp(
          home: IngredientesReceitaPage(
            organizacaoId: 1,
            receita: {'receita_id': 1, 'nome': 'Receita de teste'},
            receitas: const [],
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Imprimir receita para produção'), findsOneWidget);
      expect(find.text('Imprimir custo da receita'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }, () => client);
  });
}
