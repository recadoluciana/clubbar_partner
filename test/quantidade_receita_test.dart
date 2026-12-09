import 'package:clubbar_partner/modules/receitas/quantidade_receita.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('formata sem arredondar valores existentes', () {
    expect(formatarQuantidadeReceita('0.2000'), '0,200');
    expect(formatarQuantidadeReceita('1.0000'), '1');
    expect(formatarQuantidadeReceita('2'), '2');
    expect(formatarQuantidadeReceita('0.0001'), '0,0001');
  });

  test('mostra quilos e gramas sem alterar o valor', () {
    expect(formatarQuantidadeComUnidade('1.1', 'kg'), '1 kg e 100 g');
    expect(formatarQuantidadeComUnidade('2.001', 'KG'), '2 kg e 1 g');
    expect(formatarQuantidadeComUnidade('1.0', 'kg'), '1 kg');
    expect(formatarQuantidadeComUnidade('0.2', 'kg'), '200 g');
    expect(formatarQuantidadeComUnidade('0.001', 'kg'), '1 g');
    expect(formatarQuantidadeComUnidade('1.1', 'litro'), '1,100 litro');
    expect(formatarQuantidadeComUnidade('1.0001', 'kg'), '1,0001 kg');
  });

  test('normaliza o valor enviado sem converter ou arredondar', () {
    expect(normalizarQuantidadeReceita('0,2'), '0.200');
    expect(normalizarQuantidadeReceita('1'), '1.000');
    expect(normalizarQuantidadeReceita('1,1'), '1.100');
    expect(() => normalizarQuantidadeReceita('0,0001'), throwsFormatException);
  });

  test('aceita somente valores positivos com até três casas decimais', () {
    expect(quantidadeReceitaValida('0,125'), isTrue);
    expect(quantidadeReceitaValida('1.001'), isTrue);
    expect(quantidadeReceitaValida('0,0001'), isFalse);
    expect(quantidadeReceitaValida('0'), isFalse);
  });

  test('limita a digitação e permite corrigir valor antigo', () {
    final formatter = QuantidadeReceitaFormatter();
    const antigo = TextEditingValue(text: '1,234');
    expect(
      formatter.formatEditUpdate(
        antigo,
        const TextEditingValue(text: '1,2345'),
      ),
      antigo,
    );
    expect(
      formatter
          .formatEditUpdate(
            const TextEditingValue(text: '0,0001'),
            const TextEditingValue(text: '0,000'),
          )
          .text,
      '0,000',
    );
  });
}
