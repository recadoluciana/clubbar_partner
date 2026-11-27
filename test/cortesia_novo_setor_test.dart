import 'dart:convert';
import 'package:clubbar_partner/core/repositories/evento_lote_repository.dart';
import 'package:clubbar_partner/models/evento_lote.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('novo setor envia cortesia zero e preserva preços pagos', () async {
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'), (_) async => null);
    Map<String, dynamic>? corpo;
    final client = MockClient((request) async {
      corpo = jsonDecode(request.body) as Map<String, dynamic>;
      return http.Response('{}', 201);
    });
    ModalidadeIngressoCatalogo modalidade(int id, String codigo, String tipo) => ModalidadeIngressoCatalogo(
      id: id, codigo: codigo, nome: codigo, tipo: tipo, aplicaCotaLegal: false,
      exigeBeneficio: false, exigeComprovante: false, permitePersonalizarNome: false, ordem: id);
    await http.runWithClient(() => EventoLoteRepository().adicionarSetorAoGlobal(
      loteGlobalId: 1, setorId: 2, limite: 10, precoInteira: 3,
      modalidades: [modalidade(1, 'INTEIRA', 'PADRAO'), modalidade(2, 'MEIA', 'LEGAL'), modalidade(3, 'CORTESIA', 'PADRAO')]), () => client);
    final precos = corpo!['precos'] as List;
    expect(precos.map((p) => p['vrpreco']).toList(), [3, 1.5, 0]);
  });
}
