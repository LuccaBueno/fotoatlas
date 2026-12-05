import 'package:flutter_test/flutter_test.dart';
import 'package:fotoatlas/features/health/health_ui.dart';
import 'package:fotoatlas_core/fotoatlas_core.dart';

/// Frase principal do painel "Saúde do backup" (ADR 0030).
void main() {
  HealthReport report(Map<HealthBand, int> files, {HealthUnknowns unknowns = const HealthUnknowns()}) => HealthReport(
    overall: HealthCounts(files, {for (final e in files.entries) e.key: e.value * 1000}),
    perSource: const {},
    unknowns: unknowns,
    computedAt: DateTime(2026, 12, 5),
  );

  test('a próxima ação: 1 lugar → backup; só em casa → marcar fora de casa; nunca "tudo seguro" com pendência', () {
    expect(healthHeadline(report({})).text, contains('Escaneie'));
    final one = healthHeadline(report({HealthBand.one: 3, HealthBand.offsite: 5}));
    expect(one.text, startsWith('3 fotos e vídeos estão só em 1 lugar'));
    expect(one.kind, HealthAction.backup);
    final home = healthHeadline(report({HealthBand.two: 2, HealthBand.three: 1}));
    expect(home.text, contains('só em casa'));
    expect(home.kind, HealthAction.devices);
    expect(healthHeadline(report({HealthBand.checking: 4})).text, contains('Ainda conferindo'));

    final safe = healthHeadline(report({HealthBand.offsite: 5}));
    expect(safe.text, contains('têm backup, com cópia fora de casa'));
    expect(report({HealthBand.offsite: 5}).allProtected, isTrue);
    // Com qualquer pendência, nunca a frase de tudo protegido.
    for (final u in const [
      HealthUnknowns(checking: 1),
      HealthUnknowns(unreadable: 1),
      HealthUnknowns(cloudOnly: 1),
      HealthUnknowns(corrupt: 1),
      HealthUnknowns(unreadFolders: 1),
      HealthUnknowns(neverScanned: ['x']),
      HealthUnknowns(partlyScanned: ['x']),
    ]) {
      final r = report({HealthBand.offsite: 5}, unknowns: u);
      expect(r.allProtected, isFalse);
      expect(healthHeadline(r).text, contains('ainda há o que o FotoAtlas não sabe'));
    }
  });
}
