import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fotoatlas/features/releasable/releasable_ui.dart';
import 'package:fotoatlas_core/fotoatlas_core.dart';
import 'package:path/path.dart' as p;

import 'support/demo_world.dart';

/// Item c do `docs\roteiro-teste-fase-10.md` ("O que já posso apagar de…" e
/// "E se eu apagar…?"), automático: o app de verdade, a demonstração e capturas.
void main() {
  testWidgets('c: o que já posso apagar — critério de 2 lugares, motivos, "este mês", limite 1, CSV novo e '
      '"E se eu apagar…?"; nada é apagado', (tester) async {
    final w = (await tester.runAsync(() => DemoWorld.open(tester, [DemoWorld.saude, DemoWorld.hd2])))!;
    final pc = w.sourceIds[DemoWorld.saudePc]!;
    final csvPath = p.join(w.temp.path, 'lista.csv');
    late Map<String, List<int>> before;
    await tester.runAsync(() async {
      // OneDrive = nuvem (outro lugar, não HD) e as 6 fotos do PC copiadas para o HD 2 (outro disco).
      await w.core.sources.setPlace(w.sourceIds[DemoWorld.saudeNuvem]!, SourcePlace.cloud);
      final ids = [
        for (final n in [5001, 5002, 5003, 5004, 5005, 5006])
          await w.contentId('IMG_$n.JPG', folder: DemoWorld.saudePc),
      ];
      await w.copy(ids, DemoWorld.hd2);
      before = {
        for (final f in Directory(w.path(DemoWorld.saudePc)).listSync().whereType<File>())
          p.basename(f.path): f.readAsBytesSync(),
      };
    });
    String text(Finder f) => tester.widget<Text>(f).data!;
    Future<void> tapVisible(Finder f, [int ms = 600]) async {
      await tester.ensureVisible(f);
      await settle(tester, 200);
      await tapAndSettle(tester, f, ms);
    }

    await pumpDemoApp(tester, w, overrides: [releasableSaveLocationProvider.overrideWithValue((_) async => csvPath)]);
    await tapAndSettle(tester, find.text('Dispositivos').first, 800);
    // c.1: Mais opções › "O que já posso apagar daqui?".
    await tapVisible(find.byKey(ValueKey('more-$pc')));
    await tapAndSettle(tester, find.byKey(ValueKey('releasable-open-$pc')), 1000);
    final summary = find.byKey(const ValueKey('releasable-summary'));
    await until(tester, summary);
    expect(find.byKey(const ValueKey('releasable-never')), findsOneWidget);
    // IMG_5001 e 5002: HD 2 + nuvem = 2 lugares, um deles HD. As outras: só o HD 2
    // (o "HD de backup" fica no mesmo disco do PC e não conta).
    expect(text(summary), startsWith('2 fotos e vídeos'));
    expect(text(find.byKey(const ValueKey('rel-month-note-2024-10'))), contains('faltam 4 deste mês'));
    await shot(tester, 'c1-pode-apagar');

    // c.2: "Ainda não", com o motivo de cada um.
    await tapAndSettle(tester, find.byKey(const ValueKey('rel-tab-not')));
    await until(tester, find.textContaining('Cópia em só 1 lugar (pede 2)'));
    await shot(tester, 'c2-ainda-nao-com-motivo');

    // c.3: com 1 lugar, as 6 entram; o mês inteiro pode ser apagado.
    await tapAndSettle(tester, find.byKey(const ValueKey('releasable-places')));
    await tapAndSettle(tester, find.text('1 lugar').last, 1200);
    await untilTrue(tester, () => text(summary).startsWith('6 '));
    expect(text(summary), startsWith('6 fotos e vídeos'));
    await tapAndSettle(tester, find.byKey(const ValueKey('rel-tab-can')));
    await until(tester, find.byKey(const ValueKey('rel-month-note-2024-10')));
    expect(text(find.byKey(const ValueKey('rel-month-note-2024-10'))), contains('este mês inteiro pode ser apagado'));
    await shot(tester, 'c3-limite-1-lugar');

    // c.4: exportar a lista (arquivo novo; nunca sobrescreve).
    await tapAndSettle(tester, find.byKey(const ValueKey('releasable-export')), 1000);
    await until(tester, find.byKey(const ValueKey('releasable-message')));
    expect(text(find.byKey(const ValueKey('releasable-message'))), startsWith('Lista salva em'));
    final csv = (await tester.runAsync(() => File(csvPath).readAsString()))!;
    expect(csv, contains('pode apagar;Fotos;IMG_5001.JPG;2024-10;'));
    await tapAndSettle(tester, find.byKey(const ValueKey('releasable-export')), 1000);
    expect(text(find.byKey(const ValueKey('releasable-message'))), contains('Já existe um arquivo com esse nome'));
    expect((await tester.runAsync(() => File(csvPath).readAsString()))!, csv, reason: 'o CSV não foi substituído');

    // c.5: "E se eu apagar…?": nada se perderia (tudo está no HD 2).
    await tapVisible(find.byKey(const ValueKey('releasable-whatif')), 1000);
    final lost = find.byKey(const ValueKey('whatif-lost'));
    await until(tester, lost);
    expect(text(lost), startsWith('Nenhuma foto ou vídeo se perderia'));
    await shot(tester, 'c5-e-se-eu-apagar');
    await tapAndSettle(tester, find.text('Fechar'));

    // Nada foi apagado nem mudou na origem.
    await tester.runAsync(() async {
      for (final MapEntry(:key, :value) in before.entries) {
        expect(File(p.join(w.path(DemoWorld.saudePc), key)).readAsBytesSync(), value, reason: key);
      }
    });
  }, timeout: const Timeout(Duration(minutes: 4)));
}
