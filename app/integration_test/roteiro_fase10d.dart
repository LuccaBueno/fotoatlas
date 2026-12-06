import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fotoatlas_core/fotoatlas_core.dart';

import 'support/demo_world.dart';

/// Item d do `docs\roteiro-teste-fase-10.md` (lembretes e rodízio do HD fora
/// de casa), automático: as datas são simuladas no catálogo da demonstração.
void main() {
  testWidgets('d: lembretes — backup atrasado, rodízio do HD fora de casa, "Lembrar em 7 dias" e desligar', (
    tester,
  ) async {
    final w = (await tester.runAsync(() => DemoWorld.open(tester, [DemoWorld.saude, DemoWorld.hd2])))!;
    final pc = w.sourceIds[DemoWorld.saudePc]!;
    final hd2 = w.sourceIds[DemoWorld.hd2]!;
    await tester.runAsync(() async {
      // Um backup do PC para o HD 2 (guardado fora de casa), feito "há 100 dias";
      // depois chegou uma foto nova no PC, que não está no HD 2.
      final ids = [
        for (final n in [5001, 5002, 5003]) await w.contentId('IMG_$n.JPG', folder: DemoWorld.saudePc),
      ];
      await w.copy(ids, DemoWorld.hd2);
      await w.core.sources.setPlace(hd2, SourcePlace.offsite);
      final old = DateTime.now().subtract(const Duration(days: 100)).millisecondsSinceEpoch;
      await w.core.catalog.db.customStatement("UPDATE operations SET finished_at = ? WHERE kind = 'copy'", [old]);
      await w.core.catalog.db.customStatement('UPDATE scans SET finished_at = ? WHERE source_id = ?', [old, hd2]);
      expect(
        (await w.core.catalog.db.customSelect('SELECT COUNT(*) AS n FROM operations').getSingle()).read<int>('n'),
        1,
      );
    });
    String text(Finder f) => tester.widget<Text>(f).data!;

    await pumpDemoApp(tester, w);
    await tapAndSettle(tester, find.text('Início').first, 800);
    // d.1: os dois avisos no Início, um por dispositivo.
    final pcReminder = find.byKey(ValueKey('reminder-$pc'));
    final hdReminder = find.byKey(ValueKey('reminder-$hd2'));
    await until(tester, pcReminder);
    await until(tester, hdReminder);
    expect(
      find.descendant(of: pcReminder, matching: find.text('O último backup de "Fotos" para "HD 2" foi há 100 dias.')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: hdReminder,
        matching: find.textContaining('(guardado fora de casa) não recebe cópias há 100 dias'),
      ),
      findsOneWidget,
    );
    expect(find.descendant(of: hdReminder, matching: find.textContaining('não estão nele')), findsOneWidget);
    expect(find.byKey(ValueKey('reminder-update-$hd2')), findsOneWidget);
    await shot(tester, 'd1-lembretes-no-inicio');

    // d.2: "Lembrar em 7 dias" tira só aquele aviso.
    await tester.ensureVisible(find.byKey(ValueKey('reminder-snooze-$pc')));
    await tapAndSettle(tester, find.byKey(ValueKey('reminder-snooze-$pc')), 1000);
    await untilTrue(tester, () => pcReminder.evaluate().isEmpty);
    expect(pcReminder, findsNothing);
    expect(hdReminder, findsOneWidget);
    await shot(tester, 'd2-lembrar-em-7-dias');

    // d.3: Configurações › Lembretes: desligar tira todos.
    await tapAndSettle(tester, find.text('Configurações').first, 800);
    final card = find.byKey(const ValueKey('reminders-settings'));
    await scrollTo(tester, card, tester.getCenter(find.byType(ListView).first));
    await tester.ensureVisible(card);
    await settle(tester, 300);
    await shot(tester, 'd3-configuracoes-lembretes');
    await tapAndSettle(tester, find.byKey(const ValueKey('reminders-enabled')), 800);
    await tapAndSettle(tester, find.text('Início').first, 800);
    await untilTrue(tester, () => hdReminder.evaluate().isEmpty);
    expect(find.byKey(const ValueKey('reminders')), findsNothing);
    expect(text(find.byKey(const ValueKey('health-headline'))), isNotEmpty);
  }, timeout: const Timeout(Duration(minutes: 4)));
}
