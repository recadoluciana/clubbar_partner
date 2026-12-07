import 'package:clubbar_partner/modules/extrato_mercado_pago/extrato_mercado_pago_pdf.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> pagina(int inicio, int fim, {int total = 52}) => {
  'total': total,
  'resumo': {'bruto': 100.0, 'liquido': 95.0},
  'conta_extrato': {'id': 3, 'nome': 'Conta atual'},
  'possui_mais': fim < total,
  'pagamentos': [
    for (var i = inicio; i < fim; i++)
      {
        'id': '$i',
        'status': 'approved',
        'valor': 2.0,
        'estornado': 0,
        'liquido_recebido': 1.9,
      },
  ],
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'exportação reúne todas as páginas, sem depender da página visível',
    () async {
      final offsets = <int>[];
      final resultado = await coletarExtratoCompleto((offset) async {
        offsets.add(offset);
        return offset == 0 ? pagina(0, 50) : pagina(50, 52);
      });
      expect(offsets, [0, 50]);
      expect((resultado['pagamentos'] as List).length, 52);
    },
  );

  test('interrompe quando as páginas mudam durante a consulta', () async {
    await expectLater(
      coletarExtratoCompleto(
        (offset) async =>
            offset == 0 ? pagina(0, 50) : pagina(50, 53, total: 53),
      ),
      throwsException,
    );
  });

  test(
    'não gera um extrato incompleto ou com lançamentos duplicados',
    () async {
      await expectLater(
        coletarExtratoCompleto(
          (offset) async => offset == 0 ? pagina(0, 50) : pagina(49, 51),
        ),
        throwsException,
      );
    },
  );

  test('gera PDF de múltiplas páginas com os dados do extrato', () async {
    final extrato = await coletarExtratoCompleto(
      (offset) async => offset == 0 ? pagina(0, 50) : pagina(50, 52),
    );
    final dados = await ExtratoMercadoPagoPdf().gerar(
      extrato: extrato,
      titular: 'João da Silva',
      periodo: '01/12/2026 a 07/12/2026',
      lojas: {},
    );
    expect(String.fromCharCodes(dados.take(5)), '%PDF-');
    expect(dados.length, greaterThan(1000));
  });
}
