import 'atracao.dart';

class Loja {
  final int lojaId;
  final int organizacaoId;
  final int? estadoId;
  final int? cidadeId;
  final String? nmestado;
  final String? sgestado;
  final String? nmcidade;
  final String nmloja;
  final String? cpfCnpjLoja;
  final String? cnpjRaiz;
  final String? tipoEstabelecimento;
  final String? razaoSocial;
  final int? titularFinanceiroId;
  final String? tipoloja;
  final String vendaprodutos;
  final String vendaingressos;
  final String permiteentrega;
  final String? dsbairroloja;
  final String? nrtelloja;
  final int? nrdiavalidade;
  final String? sitloja;
  final String? urllogoloja;
  final String? urlfachadaloja;

  final String? endloja;
  final String nrceploja;
  final String nrendeloja;
  final String complementoloja;
  final String? dsinstaloja;

  final double vrtaxaprod;
  final double vrtaxaing;
  final String aberto24x7;
  final String idvalidadeprod;
  final int? capacidadeTotal;
  final String usacashback;
  final double pccashback;
  final List<EstiloMusical> estilos;

  Loja({
    required this.lojaId,
    required this.organizacaoId,
    this.estadoId,
    this.cidadeId,
    this.nmestado,
    this.sgestado,
    this.nmcidade,
    required this.nmloja,
    this.cpfCnpjLoja,
    this.cnpjRaiz,
    this.tipoEstabelecimento,
    this.razaoSocial,
    this.titularFinanceiroId,
    this.tipoloja,
    this.vendaprodutos = 'N',
    this.vendaingressos = 'N',
    this.permiteentrega = 'N',
    this.dsbairroloja,
    this.nrtelloja,
    this.nrdiavalidade,
    this.sitloja,
    this.urllogoloja,
    this.urlfachadaloja,
    this.endloja,
    this.nrceploja = '',
    this.nrendeloja = '',
    this.complementoloja = '',
    this.dsinstaloja,
    this.vrtaxaprod = 5.0,
    this.vrtaxaing = 5.0,
    this.aberto24x7 = 'N',
    this.idvalidadeprod = 'S',
    this.capacidadeTotal,
    this.usacashback = 'N',
    this.pccashback = 0,
    this.estilos = const [],
  });

  factory Loja.fromJson(Map<String, dynamic> json) {
    return Loja(
      lojaId: _toInt(json['loja_id']),
      organizacaoId: _toInt(json['organizacao_id']),
      estadoId: _toNullableInt(json['estado_id']),
      cidadeId: _toNullableInt(json['cidade_id']),
      nmestado: json['nmestado']?.toString(),
      sgestado: json['sgestado']?.toString(),
      nmcidade: json['nmcidade']?.toString(),
      nmloja: (json['nmloja'] ?? '').toString(),
      cpfCnpjLoja: json['cpfcnpjloja']?.toString(),
      cnpjRaiz: json['cnpjraiz']?.toString(),
      tipoEstabelecimento: json['tipoestabelecimento']?.toString(),
      razaoSocial: json['nmrazaosocial']?.toString(),
      titularFinanceiroId: _toNullableInt(json['titularfinanceiro_id']),
      tipoloja: json['tipoloja']?.toString(),
      vendaprodutos: _normalizarSimNao(json['vendaprodutos']),
      vendaingressos: _normalizarSimNao(json['vendaingressos']),
      permiteentrega: _normalizarSimNao(json['permiteentrega']),
      dsbairroloja: json['dsbairroloja']?.toString(),
      nrtelloja: json['nrtelloja']?.toString(),
      nrdiavalidade: json['nrdiavalidade'],
      sitloja: json['sitloja']?.toString(),
      urllogoloja: json['urllogoloja']?.toString(),
      urlfachadaloja: json['urlfachadaloja']?.toString(),
      endloja: json['endloja']?.toString(),
      nrceploja: json['nrceploja']?.toString() ?? '',
      nrendeloja: json['nrendeloja']?.toString() ?? '',
      complementoloja: json['complementoloja']?.toString() ?? '',
      dsinstaloja: json['dsinstaloja']?.toString(),
      vrtaxaprod: (json['vrtaxaprod'] ?? 5).toDouble(),
      vrtaxaing: (json['vrtaxaing'] ?? 5).toDouble(),
      aberto24x7: _normalizarSimNao(json['aberto24x7']),
      idvalidadeprod: _normalizarSimNao(
        json['idvalidadeprod'],
        valorPadrao: 'S',
      ),
      capacidadeTotal: _toNullableInt(json['qtcpdloja']),
      usacashback: _normalizarSimNao(json['usacashback']),
      pccashback: double.tryParse('${json['pccashback'] ?? 0}') ?? 0,
      estilos: (json['estilos'] as List? ?? const [])
          .whereType<Map>()
          .map(
            (item) => EstiloMusical.fromJson(Map<String, dynamic>.from(item)),
          )
          .toList(growable: false),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'loja_id': lojaId,
      'organizacao_id': organizacaoId,
      'estado_id': estadoId,
      'cidade_id': cidadeId,
      'nmestado': nmestado,
      'sgestado': sgestado,
      'nmcidade': nmcidade,
      'nmloja': nmloja,
      'cpfcnpjloja': cpfCnpjLoja,
      'cnpjraiz': cnpjRaiz,
      'tipoestabelecimento': tipoEstabelecimento,
      'nmrazaosocial': razaoSocial,
      'titularfinanceiro_id': titularFinanceiroId,
      'tipoloja': tipoloja,
      'vendaprodutos': vendaprodutos,
      'vendaingressos': vendaingressos,
      'permiteentrega': permiteentrega,
      'dsbairroloja': dsbairroloja,
      'nrtelloja': nrtelloja,
      'nrdiavalidade': nrdiavalidade,
      'sitloja': sitloja,
      'urllogoloja': urllogoloja,
      'urlfachadaloja': urlfachadaloja,
      'endloja': endloja,
      'nrceploja': nrceploja,
      'nrendeloja': nrendeloja,
      'complementoloja': complementoloja,
      'dsinstaloja': dsinstaloja,
      'vrtaxaprod': vrtaxaprod,
      'vrtaxaing': vrtaxaing,
      'aberto24x7': aberto24x7,
      'idvalidadeprod': idvalidadeprod,
      'qtcpdloja': capacidadeTotal,
      'usacashback': usacashback,
      'pccashback': pccashback,
      'estilos': estilos
          .map(
            (estilo) => {
              'estilomusical_id': estilo.id,
              'nmestilomusical': estilo.nome,
            },
          )
          .toList(growable: false),
    };
  }

  Loja copyWith({
    int? lojaId,
    int? organizacaoId,
    int? estadoId,
    int? cidadeId,
    String? nmestado,
    String? sgestado,
    String? nmcidade,
    String? nmloja,
    String? cpfCnpjLoja,
    String? cnpjRaiz,
    String? tipoEstabelecimento,
    String? razaoSocial,
    int? titularFinanceiroId,
    String? tipoloja,
    String? vendaprodutos,
    String? vendaingressos,
    String? permiteentrega,
    String? dsbairroloja,
    String? nrtelloja,
    int? nrdiavalidade,
    String? sitloja,
    String? urllogoloja,
    String? urlfachadaloja,
    String? endloja,
    String? nrceploja,
    String? nrendeloja,
    String? complementoloja,
    String? dsinstaloja,
    double? vrtaxaprod,
    double? vrtaxaing,
    String? aberto24x7,
    String? idvalidadeprod,
    int? capacidadeTotal,
    String? usacashback,
    double? pccashback,
    List<EstiloMusical>? estilos,
  }) {
    return Loja(
      lojaId: lojaId ?? this.lojaId,
      organizacaoId: organizacaoId ?? this.organizacaoId,
      estadoId: estadoId ?? this.estadoId,
      cidadeId: cidadeId ?? this.cidadeId,
      nmestado: nmestado ?? this.nmestado,
      sgestado: sgestado ?? this.sgestado,
      nmcidade: nmcidade ?? this.nmcidade,
      nmloja: nmloja ?? this.nmloja,
      cpfCnpjLoja: cpfCnpjLoja ?? this.cpfCnpjLoja,
      cnpjRaiz: cnpjRaiz ?? this.cnpjRaiz,
      tipoEstabelecimento: tipoEstabelecimento ?? this.tipoEstabelecimento,
      razaoSocial: razaoSocial ?? this.razaoSocial,
      titularFinanceiroId: titularFinanceiroId ?? this.titularFinanceiroId,
      tipoloja: tipoloja ?? this.tipoloja,
      vendaprodutos: vendaprodutos ?? this.vendaprodutos,
      vendaingressos: vendaingressos ?? this.vendaingressos,
      permiteentrega: permiteentrega ?? this.permiteentrega,
      dsbairroloja: dsbairroloja ?? this.dsbairroloja,
      nrtelloja: nrtelloja ?? this.nrtelloja,
      nrdiavalidade: nrdiavalidade ?? this.nrdiavalidade,
      sitloja: sitloja ?? this.sitloja,
      urllogoloja: urllogoloja ?? this.urllogoloja,
      urlfachadaloja: urlfachadaloja ?? this.urlfachadaloja,
      endloja: endloja ?? this.endloja,
      nrceploja: nrceploja ?? this.nrceploja,
      nrendeloja: nrendeloja ?? this.nrendeloja,
      complementoloja: complementoloja ?? this.complementoloja,
      dsinstaloja: dsinstaloja ?? this.dsinstaloja,
      vrtaxaprod: vrtaxaprod ?? this.vrtaxaprod,
      vrtaxaing: vrtaxaing ?? this.vrtaxaing,
      aberto24x7: aberto24x7 ?? this.aberto24x7,
      idvalidadeprod: idvalidadeprod ?? this.idvalidadeprod,
      capacidadeTotal: capacidadeTotal ?? this.capacidadeTotal,
      usacashback: usacashback ?? this.usacashback,
      pccashback: pccashback ?? this.pccashback,
      estilos: estilos ?? this.estilos,
    );
  }

  static int _toInt(dynamic value) {
    if (value is int) return value;
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  static int? _toNullableInt(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    return int.tryParse(value.toString());
  }

  static String _normalizarSimNao(dynamic value, {String valorPadrao = 'N'}) {
    final texto = value?.toString().trim().toUpperCase() ?? '';
    if (texto != 'S' && texto != 'N') return valorPadrao;
    return texto;
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is Loja &&
            other.lojaId == lojaId &&
            other.organizacaoId == organizacaoId &&
            other.estadoId == estadoId &&
            other.cidadeId == cidadeId &&
            other.nmestado == nmestado &&
            other.sgestado == sgestado &&
            other.nmcidade == nmcidade &&
            other.nmloja == nmloja &&
            other.cpfCnpjLoja == cpfCnpjLoja &&
            other.tipoEstabelecimento == tipoEstabelecimento &&
            other.titularFinanceiroId == titularFinanceiroId &&
            other.dsbairroloja == dsbairroloja &&
            other.nrtelloja == nrtelloja &&
            other.nrdiavalidade == nrdiavalidade &&
            other.sitloja == sitloja &&
            other.urllogoloja == urllogoloja &&
            other.urlfachadaloja == urlfachadaloja &&
            other.endloja == endloja &&
            other.nrceploja == nrceploja &&
            other.nrendeloja == nrendeloja &&
            other.complementoloja == complementoloja &&
            other.dsinstaloja == dsinstaloja &&
            other.vrtaxaprod == vrtaxaprod &&
            other.vrtaxaing == vrtaxaing &&
            other.aberto24x7 == aberto24x7 &&
            other.idvalidadeprod == idvalidadeprod &&
            other.permiteentrega == permiteentrega &&
            other.capacidadeTotal == capacidadeTotal &&
            other.usacashback == usacashback &&
            other.pccashback == pccashback;
  }

  @override
  int get hashCode => Object.hashAll([
    lojaId,
    organizacaoId,
    estadoId,
    cidadeId,
    nmestado,
    sgestado,
    nmcidade,
    nmloja,
    cpfCnpjLoja,
    tipoEstabelecimento,
    titularFinanceiroId,
    dsbairroloja,
    nrtelloja,
    nrdiavalidade,
    sitloja,
    urllogoloja,
    urlfachadaloja,
    endloja,
    nrceploja,
    nrendeloja,
    complementoloja,
    dsinstaloja,
    vrtaxaprod,
    vrtaxaing,
    aberto24x7,
    idvalidadeprod,
    permiteentrega,
    capacidadeTotal,
    usacashback,
    pccashback,
  ]);
}
