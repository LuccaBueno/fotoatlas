import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'support/demo_world.dart';

/// Item e do `docs\roteiro-teste-fase-10.md` (pastas de entrada), automático.
void main() {
  testWidgets('e: pasta de entrada — marcar, foto nova sem backup no Início, "Fazer backup" com a origem marcada, '
      '"Dispensar"; nada é copiado sozinho', (tester) async {
    final w = (await tester.runAsync(() => DemoWorld.open(tester, [DemoWorld.saude])))!;
    final pc = w.sourceIds[DemoWorld.saudePc]!;
    String text(Finder f) => tester.widget<Text>(f).data!;
    Future<void> tapVisible(Finder f, [int ms = 600]) async {
      await tester.ensureVisible(f);
      await settle(tester, 200);
      await tapAndSettle(tester, f, ms);
    }

    await pumpDemoApp(tester, w);
    // e.1: Dispositivos › Mais opções › "Avisar quando chegarem fotos novas".
    await tapAndSettle(tester, find.text('Dispositivos').first, 800);
    await tapVisible(find.byKey(ValueKey('more-$pc')));
    await tapAndSettle(tester, find.byKey(ValueKey('inbox-toggle-$pc')), 1000);
    await until(tester, find.textContaining('Nada é copiado sozinho'));
    await shot(tester, 'e1-pasta-de-entrada-ligada');
    expect(await tester.runAsync(() => w.core.inbox.inboxes()), [pc]);

    // e.2: chega uma foto nova (que não está em nenhum outro lugar); a pasta é relida.
    final copiesBefore = await tester.runAsync(
      () async =>
          (await w.core.catalog.db.customSelect('SELECT COUNT(*) AS n FROM operations').getSingle()).read<int>('n'),
    );
    await tester.runAsync(() async {
      File(p.join(w.path(DemoWorld.saudePc), 'IMG_6001.JPG'))
          .writeAsBytesSync(List.generate(900, (i) => (i * 7) & 0xff));
      File(p.join(w.path(DemoWorld.saudePc), 'baixando.jpg.crdownload')).writeAsBytesSync(List.filled(100, 1));
      await w.core.inbox.rescanNow();
      for (final id in [...w.core.scans.runningProgress.keys]) {
        await w.core.scans.wait(id);
      }
      await w.core.hashes.start();
      await w.core.hashes.waitIdle();
    });
    await tapAndSettle(tester, find.text('Início').first, 800);
    final line = find.byKey(ValueKey('inbox-text-$pc'));
    await untilTrue(tester, () => line.evaluate().isNotEmpty && text(line).contains('sem backup'), seconds: 40);
    expect(text(line), startsWith('1 foto ou vídeo novo em "Fotos"'));
    expect(text(line), contains('1 sem backup'));
    await shot(tester, 'e2-foto-nova-sem-backup');

    // e.3: "Fazer backup" abre o assistente com a origem já marcada.
    await tapVisible(find.byKey(ValueKey('inbox-backup-$pc')), 1000);
    // Primeiro o HD (a pasta "HD de backup" da demonstração fica em "Outros lugares (avançado)"); depois as origens.
    await tapVisible(find.byKey(const ValueKey('pb-hd-advanced')));
    await tapVisible(find.byKey(ValueKey('pb-hd-${w.sourceIds[DemoWorld.saudeHd]!}')));
    await tapVisible(find.byKey(const ValueKey('backup-next')), 800);
    final origin = find.byKey(ValueKey('pb-origin-$pc'));
    await until(tester, origin);
    expect(tester.widget<Icon>(find.descendant(of: origin, matching: find.byType(Icon)).first).icon, Icons.check_box);
    await shot(tester, 'e3-assistente-com-a-origem');
    await tapAndSettle(tester, find.byKey(const ValueKey('backup-pause')), 800);

    // e.4: "Dispensar" tira o aviso; nada foi copiado.
    await tapVisible(find.byKey(ValueKey('inbox-dismiss-$pc')), 1000);
    await untilTrue(tester, () => line.evaluate().isEmpty);
    expect(line, findsNothing);
    final copiesAfter = await tester.runAsync(
      () async =>
          (await w.core.catalog.db.customSelect('SELECT COUNT(*) AS n FROM operations').getSingle()).read<int>('n'),
    );
    expect(copiesAfter, copiesBefore, reason: 'nada é copiado sozinho');
  }, timeout: const Timeout(Duration(minutes: 4)));
}
