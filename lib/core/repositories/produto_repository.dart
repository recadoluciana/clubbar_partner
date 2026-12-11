import 'dart:convert';

import 'package:flutter/foundation.dart';
import '../services/http_with_timeout.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mime/mime.dart';

import '../../core/config/api_config.dart';
import '../services/api_service.dart';
import '../services/storage_service.dart';

class ProdutoRepository {
  Future<bool> traduzirPendente(int produtoId) async {
    final response = await ApiService.post('/produtos/$produtoId/traduzir-pendente', {});
    if (response.statusCode != 200) throw Exception('Não foi possível traduzir o produto.');
    return jsonDecode(response.body)['traduzido'] == true;
  }
  Future<Map<String, dynamic>> traduzir({required int organizacaoId, required String nome, required String descricao}) async {
    final response = await ApiService.post('/produtos/traduzir-ingles', {
      'organizacao_id': organizacaoId, 'nome': nome, 'descricao': descricao,
    });
    if (response.statusCode != 200) {
      throw Exception('Não foi possível traduzir. Você pode preencher em inglês.');
    }
    return Map<String, dynamic>.from(jsonDecode(response.body));
  }
  Future<List<dynamic>> listar(int lojaId) async {
    final response = await ApiService.get(
      '/lojas/$lojaId/produtos?incluir_inativos=true',
    );

    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    }

    throw Exception('Erro ao listar produtos: ${response.body}');
  }

  Future<http.MultipartFile> _montarArquivoImagem(
    String fieldName,
    XFile imagem,
  ) async {
    final mimeType =
        lookupMimeType(imagem.name) ??
        lookupMimeType(imagem.path) ??
        'image/jpeg';

    final parts = mimeType.split('/');

    if (kIsWeb) {
      final bytes = await imagem.readAsBytes();

      return http.MultipartFile.fromBytes(
        fieldName,
        bytes,
        filename: imagem.name,
        contentType: MediaType(parts[0], parts[1]),
      );
    } else {
      return await http.MultipartFile.fromPath(
        fieldName,
        imagem.path,
        contentType: MediaType(parts[0], parts[1]),
      );
    }
  }

  Future<void> criar({
    required int organizacaoId,
    required int lojaId,
    required int categoriaId,
    required String nome,
    String descricao = '',
    String nomeEn = '',
    String descricaoEn = '',
    required double preco,
    String sitproduto = 'ATIVO',
    XFile? imagem,

    // NOVOS CAMPOS
    String tipodesconto = 'NENHUM',
    double vrdesconto = 0.0,
    String? dtinidesconto,
    String? dtfimdesconto,
    double? pccashback,
    bool cashbackPersonalizado = false,
  }) async {
    final uri = Uri.parse('${ApiConfig.baseUrl}/produtos');

    final request = http.MultipartRequest('POST', uri);

    final token = await StorageService.getToken();
    if (token != null && token.isNotEmpty) {
      request.headers['Authorization'] = 'Bearer $token';
    }

    request.fields['organizacao_id'] = organizacaoId.toString();
    request.fields['loja_id'] = lojaId.toString();
    request.fields['categoria_id'] = categoriaId.toString();
    request.fields['nmproduto'] = nome;
    request.fields['dsproduto'] = descricao;
    request.fields['nmproduto_en'] = nomeEn;
    request.fields['dsproduto_en'] = descricaoEn;
    request.fields['vrprecoprod'] = preco.toString();
    request.fields['sitproduto'] = sitproduto;
    request.fields['idtipoproduto'] = 'P';

    // NOVOS CAMPOS
    request.fields['tipodesconto'] = tipodesconto;
    request.fields['vrdesconto'] = vrdesconto.toString();
    request.fields['usacashbackproduto'] = cashbackPersonalizado ? 'S' : 'N';
    if (cashbackPersonalizado && pccashback != null) {
      request.fields['pccashback'] = pccashback.toString();
    }

    if (dtinidesconto != null && dtinidesconto.trim().isNotEmpty) {
      request.fields['dtinidesconto'] = dtinidesconto.trim();
    }

    if (dtfimdesconto != null && dtfimdesconto.trim().isNotEmpty) {
      request.fields['dtfimdesconto'] = dtfimdesconto.trim();
    }

    if (imagem != null) {
      request.files.add(await _montarArquivoImagem('urlfotoproduto', imagem));
    }

    final response = await http.sendMultipart(request);
    final respStr = await response.stream.bytesToString();

    if (response.statusCode != 200 && response.statusCode != 201) {
      throw Exception('Erro ao criar produto: $respStr');
    }
  }

  Future<void> atualizar({
    required int produtoId,
    bool atualizarPrecoLojas = false,
    int? categoriaId,
    String? nome,
    String? descricao,
    String? nomeEn,
    String? descricaoEn,
    double? preco,
    String? status,
    XFile? imagem,

    // NOVOS CAMPOS
    String? tipodesconto,
    double? vrdesconto,
    String? dtinidesconto,
    String? dtfimdesconto,
    double? pccashback,
    bool? cashbackPersonalizado,
  }) async {
    final uri = Uri.parse('${ApiConfig.baseUrl}/produtos/$produtoId');

    final request = http.MultipartRequest('PUT', uri);

    final token = await StorageService.getToken();
    if (token != null && token.isNotEmpty) {
      request.headers['Authorization'] = 'Bearer $token';
    }

    if (categoriaId != null) {
      request.fields['categoria_id'] = categoriaId.toString();
    }
    if (nome != null) {
      request.fields['nmproduto'] = nome;
    }
    if (descricao != null) {
      request.fields['dsproduto'] = descricao;
    }
    if (nomeEn != null) request.fields['nmproduto_en'] = nomeEn;
    if (descricaoEn != null) request.fields['dsproduto_en'] = descricaoEn;
    if (preco != null) {
      request.fields['vrprecoprod'] = preco.toString();
    }
    request.fields['atualizar_preco_lojas'] = atualizarPrecoLojas.toString();
    if (status != null) {
      request.fields['sitproduto'] = status;
    }

    // NOVOS CAMPOS
    if (tipodesconto != null) {
      request.fields['tipodesconto'] = tipodesconto;
    }
    if (vrdesconto != null) {
      request.fields['vrdesconto'] = vrdesconto.toString();
    }
    if (cashbackPersonalizado != null) {
      request.fields['usacashbackproduto'] = cashbackPersonalizado ? 'S' : 'N';
    }
    if (cashbackPersonalizado == true && pccashback != null) {
      request.fields['pccashback'] = pccashback.toString();
    }
    if (dtinidesconto != null) {
      request.fields['dtinidesconto'] = dtinidesconto.trim();
    }
    if (dtfimdesconto != null) {
      request.fields['dtfimdesconto'] = dtfimdesconto.trim();
    }

    if (imagem != null) {
      request.files.add(await _montarArquivoImagem('urlfotoproduto', imagem));
    }

    final response = await http.sendMultipart(request);
    final respStr = await response.stream.bytesToString();

    if (response.statusCode != 200) {
      throw Exception('Erro ao atualizar produto: $respStr');
    }
  }

  Future<void> excluir(int produtoId) async {
    final response = await ApiService.delete('/produtos/$produtoId');

    if (response.statusCode != 200 && response.statusCode != 204) {
      throw Exception('Erro ao excluir produto: ${response.body}');
    }
  }
}
