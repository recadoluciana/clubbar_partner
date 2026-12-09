import 'package:flutter/services.dart';

/// Mantém inteiros simples e até três casas, sem arredondar valores antigos.
String formatarQuantidadeReceita(Object? valor) {
  final texto = (valor ?? '').toString().replaceAll(',', '.');
  if (texto.isEmpty) return texto;
  final partes = texto.split('.');
  if (partes.length > 2) return texto;
  final decimal = partes.length == 1
      ? ''
      : partes[1].replaceFirst(RegExp(r'0+$'), '');
  if (decimal.isEmpty) return partes[0];
  return '${partes[0]},${decimal.padRight(3, '0')}';
}

String formatarQuantidadeComUnidade(Object? valor, String unidade) {
  final quantidade = formatarQuantidadeReceita(valor);
  final partes = quantidade.split(',');
  if (unidade.trim().toLowerCase() == 'kg' &&
      partes.length == 2 &&
      partes[1].length == 3 &&
      quantidadeReceitaValida(quantidade)) {
    final quilos = int.tryParse(partes[0]);
    final gramas = int.tryParse(partes[1]);
    if (quilos != null && gramas != null && gramas > 0) {
      return quilos == 0 ? '$gramas g' : '$quilos kg e $gramas g';
    }
  }
  return '$quantidade $unidade';
}

/// Usa sempre três casas na requisição, sem mudar a unidade selecionada.
String normalizarQuantidadeReceita(String texto) {
  if (!quantidadeReceitaValida(texto)) {
    throw const FormatException('Quantidade inválida');
  }
  final partes = texto.trim().replaceAll(',', '.').split('.');
  final decimal = partes.length == 2 ? partes[1] : '';
  return '${partes[0]}.${decimal.padRight(3, '0')}';
}

bool quantidadeReceitaValida(String texto) {
  final valor = texto.trim().replaceAll(',', '.');
  if (!RegExp(r'^\d+(\.\d{1,3})?$').hasMatch(valor)) return false;
  final numero = double.tryParse(valor);
  return numero != null && numero.isFinite && numero > 0;
}

class QuantidadeReceitaFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (RegExp(r'^\d*([.,]\d{0,3})?$').hasMatch(newValue.text)) return newValue;
    // Permite apagar gradualmente valores antigos com quatro casas significativas.
    if (newValue.text.length < oldValue.text.length &&
        RegExp(r'^\d*([.,]\d*)?$').hasMatch(newValue.text))
      return newValue;
    return oldValue;
  }
}
