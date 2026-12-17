import 'dart:convert';

import 'package:flutter/foundation.dart';
import '../services/http_with_timeout.dart' as http;
import 'package:image_picker/image_picker.dart';

import '../../core/config/api_config.dart';
import '../../models/loja.dart';
import '../services/api_service.dart';
import '../services/storage_service.dart';

class LojaRepository {
  Future<List<Loja>> listar(int organizacaoId) async {
    final response = await ApiService.get(
      '/lojas/organizacoes/$organizacaoId/lojas_todas',
    );

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);

      if (data is List) {
        return data.map((e) => Loja.fromJson(e)).toList();
      }

      return [];
    }

    throw Exception('Erro ao listar estabelecimentos: ${response.body}');
  }

  Future<http.MultipartFile> _montarArquivoImagem(
    String fieldName,
    XFile imagem,
  ) async {
    if (kIsWeb) {
      final bytes = await imagem.readAsBytes();
      return http.MultipartFile.fromBytes(
        fieldName,
        bytes,
        filename: imagem.name,
      );
    } else {
      return await http.MultipartFile.fromPath(fieldName, imagem.path);
    }
  }

  Future<int> criar({
    required int organizacaoId,
    required int estadoId,
    required int cidadeId,
    required String nome,
    String? bairro,
    String? telefone,
    int? diasValidade,
    String? endereco,
    required String cep,
    required String numeroEndereco,
    String? instagram,
    String aberto24x7 = 'N',
    String idvalidadeprod = 'S',
    XFile? imagem,
    XFile? imagemFachada,
    int? capacidadeTotal,
    String usacashback = 'N',
    double pccashback = 0,
    String permiteentrega = 'N',
    List<int> estilosIds = const [],
  }) async {
    final uri = Uri.parse('${ApiConfig.baseUrl}/lojas');

    final request = http.MultipartRequest('POST', uri);

    final token = await StorageService.getToken();
    if (token != null && token.isNotEmpty) {
      request.headers['Authorization'] = 'Bearer $token';
    }

    request.fields['organizacao_id'] = organizacaoId.toString();
    request.fields['estado_id'] = estadoId.toString();
    request.fields['cidade_id'] = cidadeId.toString();
    request.fields['nmloja'] = nome;
    request.fields['dsbairroloja'] = bairro ?? '';
    request.fields['nrtelloja'] = telefone ?? '';

    request.fields['endloja'] = endereco ?? '';
    request.fields['nrceploja'] = cep;
    request.fields['nrendeloja'] = numeroEndereco;
    request.fields['dsinstaloja'] = instagram ?? '';
    request.fields['aberto24x7'] = aberto24x7 == 'S' ? 'S' : 'N';
    request.fields['idvalidadeprod'] = idvalidadeprod == 'N' ? 'N' : 'S';
    if (capacidadeTotal != null) {
      request.fields['qtcpdloja'] = capacidadeTotal.toString();
    }
    request.fields['usacashback'] = usacashback == 'S' ? 'S' : 'N';
    request.fields['pccashback'] = pccashback.toStringAsFixed(2);
    request.fields['permiteentrega'] = permiteentrega == 'S' ? 'S' : 'N';
    request.fields['estilos_ids'] = jsonEncode(estilosIds);

    if (diasValidade != null) {
      request.fields['nrdiavalidade'] = diasValidade.toString();
    }

    if (imagem != null) {
      request.files.add(await _montarArquivoImagem('urllogoloja', imagem));
    }
    if (imagemFachada != null) {
      request.files.add(
        await _montarArquivoImagem('urlfachadaloja', imagemFachada),
      );
    }

    final response = await http.sendMultipart(request);
    final responseBody = await response.stream.bytesToString();

    if (response.statusCode != 200 && response.statusCode != 201) {
      throw Exception('Erro ao criar estabelecimento: $responseBody');
    }

    try {
      final data = jsonDecode(responseBody);
      if (data is Map) {
        final lojaId = data['loja_id'];
        if (lojaId is int && lojaId > 0) return lojaId;

        final lojaIdConvertido = int.tryParse(lojaId?.toString() ?? '');
        if (lojaIdConvertido != null && lojaIdConvertido > 0) {
          return lojaIdConvertido;
        }
      }
    } catch (_) {
      // A mensagem abaixo explicita o contrato esperado do endpoint.
    }

    throw Exception('A API criou a loja, mas não retornou um loja_id válido.');
  }

  Future<void> atualizar({
    required int lojaId,
    required int organizacaoId,
    required int estadoId,
    required int cidadeId,
    required String nome,
    String? cpfCnpjLoja,
    String? tipoEstabelecimento,
    String? razaoSocial,
    int? titularFinanceiroId,
    String? bairro,
    String? telefone,
    int? diasValidade,
    String? endereco,
    required String cep,
    required String numeroEndereco,
    String? complemento,
    String? instagram,
    String aberto24x7 = 'N',
    String idvalidadeprod = 'S',
    XFile? imagem,
    XFile? imagemFachada,
    int? capacidadeTotal,
    String usacashback = 'N',
    double pccashback = 0,
    String permiteentrega = 'N',
    List<int>? estilosIds,
  }) async {
    final uri = Uri.parse('${ApiConfig.baseUrl}/lojas/$lojaId');

    final request = http.MultipartRequest('PUT', uri);

    final token = await StorageService.getToken();
    if (token != null && token.isNotEmpty) {
      request.headers['Authorization'] = 'Bearer $token';
    }

    request.fields['organizacao_id'] = organizacaoId.toString();
    request.fields['estado_id'] = estadoId.toString();
    request.fields['cidade_id'] = cidadeId.toString();
    request.fields['nmloja'] = nome;
    if (cpfCnpjLoja != null) request.fields['cpfcnpjloja'] = cpfCnpjLoja;
    if (tipoEstabelecimento != null) {
      request.fields['tipoestabelecimento'] = tipoEstabelecimento;
    }
    if (razaoSocial != null) request.fields['nmrazaosocial'] = razaoSocial;
    if (titularFinanceiroId != null) {
      request.fields['titularfinanceiro_id'] = titularFinanceiroId.toString();
    }
    request.fields['dsbairroloja'] = bairro ?? '';
    request.fields['nrtelloja'] = telefone ?? '';

    request.fields['endloja'] = endereco ?? '';
    request.fields['nrceploja'] = cep;
    request.fields['nrendeloja'] = numeroEndereco;
    if (complemento != null) {
      request.fields['complementoloja'] = complemento.isEmpty ? ' ' : complemento;
    }
    request.fields['dsinstaloja'] = instagram ?? '';
    request.fields['aberto24x7'] = aberto24x7 == 'S' ? 'S' : 'N';
    request.fields['idvalidadeprod'] = idvalidadeprod == 'N' ? 'N' : 'S';
    if (capacidadeTotal != null) {
      request.fields['qtcpdloja'] = capacidadeTotal.toString();
    }
    request.fields['usacashback'] = usacashback == 'S' ? 'S' : 'N';
    request.fields['pccashback'] = pccashback.toStringAsFixed(2);
    request.fields['permiteentrega'] = permiteentrega == 'S' ? 'S' : 'N';
    if (estilosIds != null) {
      request.fields['estilos_ids'] = jsonEncode(estilosIds);
    }

    if (diasValidade != null) {
      request.fields['nrdiavalidade'] = diasValidade.toString();
    }

    if (imagem != null) {
      request.files.add(await _montarArquivoImagem('urllogoloja', imagem));
    }
    if (imagemFachada != null) {
      request.files.add(
        await _montarArquivoImagem('urlfachadaloja', imagemFachada),
      );
    }

    final response = await http.sendMultipart(request);
    final responseBody = await response.stream.bytesToString();

    if (response.statusCode != 200) {
      throw Exception('Erro ao atualizar estabelecimento: $responseBody');
    }
  }

  Future<void> atualizarAberto24x7(Loja loja, String aberto24x7) async {
    final estadoId = loja.estadoId;
    final cidadeId = loja.cidadeId;
    if (estadoId == null || cidadeId == null) {
      throw Exception(
        'Estado e cidade do estabelecimento não foram identificados.',
      );
    }

    await atualizar(
      lojaId: loja.lojaId,
      organizacaoId: loja.organizacaoId,
      estadoId: estadoId,
      cidadeId: cidadeId,
      nome: loja.nmloja,
      bairro: loja.dsbairroloja,
      telefone: loja.nrtelloja,
      diasValidade: loja.nrdiavalidade,
      endereco: loja.endloja,
      cep: loja.nrceploja,
      numeroEndereco: loja.nrendeloja,
      instagram: loja.dsinstaloja,
      aberto24x7: aberto24x7,
      idvalidadeprod: loja.idvalidadeprod,
      capacidadeTotal: loja.capacidadeTotal,
      usacashback: loja.usacashback,
      pccashback: loja.pccashback,
    );
  }

  Future<Map<String, dynamic>> buscarConfigCashback(int lojaId) async {
    final response = await ApiService.get('/cashback/config/$lojaId');
    final data = response.body.isEmpty
        ? <String, dynamic>{}
        : Map<String, dynamic>.from(jsonDecode(response.body) as Map);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(data['detail'] ?? 'Erro ao consultar o cashback.');
    }
    return data;
  }

  Future<void> salvarConfigCashback({
    required int lojaId,
    required Map<String, dynamic> configuracao,
  }) async {
    final response = await ApiService.put(
      '/cashback/config/$lojaId',
      configuracao,
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final data = response.body.isEmpty
          ? <String, dynamic>{}
          : Map<String, dynamic>.from(jsonDecode(response.body) as Map);
      throw Exception(data['detail'] ?? 'Erro ao salvar o cashback.');
    }
  }

  Future<void> atualizarImagens({
    required Loja loja,
    XFile? logo,
    XFile? fachada,
  }) async {
    final estadoId = loja.estadoId;
    final cidadeId = loja.cidadeId;
    if (estadoId == null || cidadeId == null) {
      throw Exception(
        'Estado e cidade do estabelecimento não foram identificados.',
      );
    }

    await atualizar(
      lojaId: loja.lojaId,
      organizacaoId: loja.organizacaoId,
      estadoId: estadoId,
      cidadeId: cidadeId,
      nome: loja.nmloja,
      bairro: loja.dsbairroloja,
      telefone: loja.nrtelloja,
      diasValidade: loja.nrdiavalidade,
      endereco: loja.endloja,
      cep: loja.nrceploja,
      numeroEndereco: loja.nrendeloja,
      instagram: loja.dsinstaloja,
      aberto24x7: loja.aberto24x7,
      idvalidadeprod: loja.idvalidadeprod,
      capacidadeTotal: loja.capacidadeTotal,
      usacashback: loja.usacashback,
      pccashback: loja.pccashback,
      imagem: logo,
      imagemFachada: fachada,
    );
  }

  Future<void> excluir(int lojaId) async {
    final response = await ApiService.delete('/lojas/$lojaId');

    if (response.statusCode != 200 && response.statusCode != 204) {
      throw Exception('Erro ao excluir estabelecimento: ${response.body}');
    }
  }

  Future<void> inativar(int lojaId) async {
    final response = await ApiService.patch('/lojas/$lojaId/inativar');

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception('Erro ao inativar estabelecimento: ${response.body}');
    }
  }

  Future<void> reativar(int lojaId) async {
    final response = await ApiService.patch('/lojas/$lojaId/reativar');

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception('Erro ao reativar estabelecimento: ${response.body}');
    }
  }

  Future<Map<String, dynamic>> solicitarCancelamento(
    int lojaId,
    String justificativa,
  ) async {
    final response = await ApiService.post(
      '/lojas/$lojaId/cancelamento-parceria',
      {'justificativa': justificativa},
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception('Erro ao solicitar cancelamento: ${response.body}');
    }
    return jsonDecode(response.body) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> consultarCancelamento(int lojaId) async {
    final response = await ApiService.get(
      '/lojas/$lojaId/cancelamento-parceria',
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception('Erro ao consultar cancelamento: ${response.body}');
    }
    return jsonDecode(response.body) as Map<String, dynamic>;
  }

  Future<void> retirarCancelamento(int lojaId) async {
    final response = await ApiService.delete(
      '/lojas/$lojaId/cancelamento-parceria',
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
        'Erro ao retirar solicitação de cancelamento: ${response.body}',
      );
    }
  }
}
