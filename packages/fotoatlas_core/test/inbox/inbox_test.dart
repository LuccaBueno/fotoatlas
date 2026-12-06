import 'dart:async';

import 'package:fotoatlas_core/fotoatlas_core.dart';
import 'package:test/test.dart';

import '../support/test_core.dart';

/// Pastas de entrada (Fase 10.5, ADR 0033): avisa fotos novas sem backup;
/// nada é copiado sozinho.
void main() {
  List<int> bytes(int seed) => List.generate(500, (i) => (seed * 17 + i) % 251);

  test('novas desde o marco; sem backup = sem cópia fora do disco da pasta; conferindo; dispensar', () async {
    final env = await TestEnv.open();
    final hd2 = env.addVolume('HD2');
    env.write('Downloads/antiga.jpg', bytes(1));
    final downloads = await env.addFolder('Downloads');
    await env.scan(downloads);
    await env.hashAll();
    final inbox = env.core.inbox;

    await inbox.setInbox(downloads, true);
    expect(await inbox.inboxes(), [downloads]);
    expect(await inbox.news(), isEmpty, reason: 'o que já estava na pasta não é novidade');

    // Chegam 3 fotos e um arquivo em download (não é foto ainda).
    env
      ..write('Downloads/nova1.jpg', bytes(2))
      ..write('Downloads/nova2.jpg', bytes(3))
      ..write('Downloads/nova3.jpg', bytes(4))
      ..write('Downloads/baixando.jpg.crdownload', bytes(5));
    await env.scan(downloads);
    var n = (await inbox.news()).single;
    expect((n.newFiles, n.checking, n.noBackup), (3, 3, 0), reason: 'ainda conferindo');
    await env.hashAll();
    n = (await inbox.news()).single;
    expect((n.newFiles, n.checking, n.noBackup), (3, 0, 3));
    expect(n.sourceName, 'Downloads');

    // Uma tem cópia em outro disco (backup); outra só em outra pasta do mesmo disco (não é backup).
    env
      ..write('Backup/nova1.jpg', bytes(2), volume: hd2)
      ..write('Mesmo disco/nova2.jpg', bytes(3));
    final backup = await env.addFolder('Backup', volume: hd2);
    final same = await env.addFolder('Mesmo disco');
    await env.scan(backup);
    await env.scan(same);
    await env.hashAll();
    n = (await inbox.news()).single;
    expect((n.newFiles, n.noBackup), (3, 2));

    // Dispensar: deixa de ser novidade.
    await inbox.dismiss(downloads);
    expect(await inbox.news(), isEmpty);
    // Nada foi copiado nem mexido: só as 4 fotos e o arquivo em download.
    expect(await env.count('SELECT COUNT(*) FROM operations'), 0);
  });

  test('celular não pode ser pasta de entrada; desmarcar para de avisar', () async {
    final env = await TestEnv.open();
    final cel = await env.addFolder('Celular');
    await env.db.customStatement("UPDATE sources SET kind = 'phone' WHERE id = ?", [cel]);
    await expectLater(env.core.inbox.setInbox(cel, true), throwsA(isA<SourceException>()));
    final pasta = await env.addFolder('Pasta');
    await env.core.inbox.setInbox(pasta, true);
    await env.core.inbox.setInbox(pasta, false);
    expect(await env.core.inbox.inboxes(), isEmpty);
  });

  test('com o app aberto: o aviso de mudança do Windows relê a pasta sozinho', () async {
    final env = await TestEnv.open();
    final pasta = await env.addFolder('Entrada');
    await env.scan(pasta);
    await env.core.sources.refreshConnectivity();
    final inbox = InboxService(
      env.db,
      env.core.sources,
      env.core.scans,
      period: const Duration(hours: 1),
      debounce: const Duration(milliseconds: 300),
    );
    addTearDown(inbox.stop);
    await inbox.setInbox(pasta, true);
    await inbox.start();
    env.write('Entrada/chegou.jpg', bytes(9));
    final deadline = DateTime.now().add(const Duration(seconds: 20));
    List<InboxNews> news = const [];
    while (DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
      news = await inbox.news();
      if (news.isNotEmpty) break;
    }
    expect(news.single.newFiles, 1, reason: 'relido sozinho, sem escanear à mão');
  });
}
