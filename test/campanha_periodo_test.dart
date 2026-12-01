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
}
