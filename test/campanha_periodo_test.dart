import 'package:clubbar_partner/modules/beneficios_produtos/beneficios_produtos_page.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('classifica campanha pelo período e situação', () {
    final campanha = {'situacao': 'ATIVA', 'dthrinicio': '2026-12-01T10:00:00', 'dthrfim': '2026-12-01T12:00:00'};
    expect(campanhaAtivaNoHorario(campanha, DateTime(2026, 12, 1, 9, 59)), isFalse);
    expect(campanhaAtivaNoHorario(campanha, DateTime(2026, 12, 1, 10)), isTrue);
    expect(campanhaAtivaNoHorario(campanha, DateTime(2026, 12, 1, 12)), isTrue);
    expect(campanhaAtivaNoHorario(campanha, DateTime(2026, 12, 1, 12, 1)), isFalse);
    expect(campanhaAtivaNoHorario({...campanha, 'dthrfim': null}, DateTime(2027)), isTrue);
    expect(campanhaAtivaNoHorario({...campanha, 'situacao': 'INATIVA'}, DateTime(2026, 12, 1, 11)), isFalse);
  });

  test('distingue campanha encerrada, agendada e inativada manualmente', () {
    final campanha = {
      'situacao': 'ATIVA',
      'dthrinicio': '2026-12-01T10:00:00',
      'dthrfim': '2026-12-01T12:00:00',
    };
    expect(situacaoCampanhaExibida(campanha, DateTime(2026, 12, 1, 9)), SituacaoCampanhaExibida.agendada);
    expect(situacaoCampanhaExibida(campanha, DateTime(2026, 12, 1, 11)), SituacaoCampanhaExibida.ativa);
    expect(situacaoCampanhaExibida(campanha, DateTime(2026, 12, 1, 13)), SituacaoCampanhaExibida.encerrada);
    expect(situacaoCampanhaExibida({...campanha, 'situacao': 'INATIVA'}, DateTime(2026, 12, 1, 13)), SituacaoCampanhaExibida.inativa);
    expect(situacaoCampanhaExibida({'situacao': 'ATIVA', 'inicio': '2026-12-01T10:00:00', 'fim': '2026-12-01T12:00:00'}, DateTime(2026, 12, 1, 13)), SituacaoCampanhaExibida.encerrada);
  });
}
