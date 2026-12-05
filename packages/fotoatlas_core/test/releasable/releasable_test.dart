import 'package:fotoatlas_core/fotoatlas_core.dart';
import 'package:test/test.dart';

import '../support/test_core.dart';

/// "O que já posso apagar de…" e "E se eu apagar…?" (Fase 10.3, ADR 0032).
void main() {
  List<int> bytes(int seed, [int size = 400]) => List.generate(size, (i) => (seed * 37 + i) % 251);

  late TestEnv env;
  late String origin;
  late Map<String, String> ids;

  Future<void> scanAll(List<String> list) async {
    for (final s in list) {
      await env.scan(s);
    }
    await env.hashAll();
  }

  Map<String, (ReleasableBucket, ReleasableReason)> byName(ReleasableReport r) => {
    for (final e in r.entries) e.relPath: (e.bucket, e.reason),
  };

  setUp(() async {
    env = await TestEnv.open();
    final hd2 = env.addVolume('HD2', diskSerial: 'DISCO-2');
    final hd3 = env.addVolume('HD3', diskSerial: 'DISCO-3', mount: r'G:\');
    final n1 = env.addVolume('N1', diskSerial: 'DISCO-4', mount: r'H:\');
    final n2 = env.addVolume('N2', diskSerial: 'DISCO-5', mount: r'I:\');
    env
      // a: em 2 HDs além da origem → pode apagar.
      ..write('Celular/a.jpg', bytes(1))
      ..write('Backup/a.jpg', bytes(1), volume: hd2)
      ..write('Fora/a.jpg', bytes(1), volume: hd3)
      // b: só em 1 HD → ainda não (com o padrão de 2 lugares).
      ..write('Celular/b.jpg', bytes(2))
      ..write('Backup/b.jpg', bytes(2), volume: hd2)
      // c: outra pasta do mesmo disco da origem não conta.
      ..write('Celular/c.jpg', bytes(3))
      ..write('Cópia no mesmo disco/c.jpg', bytes(3))
      ..write('Backup/c.jpg', bytes(3), volume: hd2)
      // e: em 2 "nuvens", nenhum HD → ainda não.
      ..write('Celular/e.jpg', bytes(5))
      ..write('Nuvem1/e.jpg', bytes(5), volume: n1)
      ..write('Nuvem2/e.jpg', bytes(5), volume: n2)
      // f: só na origem.
      ..write('Celular/2024/f.jpg', bytes(6))
      // RAW+JPEG: a foto tem cópias em 2 HDs, o RAW não.
      ..write('Celular/IMG_1.JPG', bytes(7))
      ..write('Celular/IMG_1.DNG', bytes(8, 900))
      ..write('Backup/IMG_1.JPG', bytes(7), volume: hd2)
      ..write('Fora/IMG_1.JPG', bytes(7), volume: hd3);
    origin = await env.addFolder('Celular');
    ids = {
      'mesmo': await env.addFolder('Cópia no mesmo disco'),
      'hd2': await env.addFolder('Backup', volume: hd2),
      'hd3': await env.addFolder('Fora', volume: hd3),
      'n1': await env.addFolder('Nuvem1', volume: n1),
      'n2': await env.addFolder('Nuvem2', volume: n2),
    };
    await env.core.sources.setPlace(ids['n1']!, SourcePlace.cloud);
    await env.core.sources.setPlace(ids['n2']!, SourcePlace.cloud);
    await scanAll([origin, ...ids.values]);
    await env.core.items.detect();
  });

  test(
    'cada critério: 2 lugares além da origem, um HD, mesmo disco não conta, conferido; item agrupado inteiro',
    () async {
      final r = await env.core.releasable.report(origin);
      expect(byName(r), {
        'a.jpg': (ReleasableBucket.canDelete, ReleasableReason.ok),
        'b.jpg': (ReleasableBucket.notYet, ReleasableReason.fewCopies),
        'c.jpg': (ReleasableBucket.notYet, ReleasableReason.fewCopies),
        'e.jpg': (ReleasableBucket.notYet, ReleasableReason.noHd),
        '2024/f.jpg': (ReleasableBucket.notYet, ReleasableReason.fewCopies),
        'IMG_1.JPG': (ReleasableBucket.notYet, ReleasableReason.group),
        'IMG_1.DNG': (ReleasableBucket.notYet, ReleasableReason.fewCopies),
      });
      expect(r.count(ReleasableBucket.canDelete), 1);
      expect(r.entries.firstWhere((e) => e.relPath == 'a.jpg').copies.map((c) => c.sourceName).toSet(), {
        'Backup',
        'Fora',
      });

      // Com 1 lugar: b e c entram (a cópia no mesmo disco continua não contando).
      final one = await env.core.releasable.report(origin, settings: const ReleasableSettings(minPlaces: 1));
      expect(byName(one)['b.jpg']!.$1, ReleasableBucket.canDelete);
      expect(byName(one)['c.jpg']!.$1, ReleasableBucket.canDelete);
      expect(byName(one)['2024/f.jpg']!.$1, ReleasableBucket.notYet);

      // Ainda não conferido na origem: nunca entra.
      env.write('Celular/novo.jpg', bytes(1));
      await env.scan(origin);
      final unchecked = await env.core.releasable.report(origin);
      expect(byName(unchecked)['novo.jpg'], (ReleasableBucket.notYet, ReleasableReason.notChecked));
    },
  );

  test('cópia vista há mais que o limite: "Confirme as cópias"; conectado agora conta', () async {
    // O "Fora" foi lido há 40 dias e está desconectado.
    final old = DateTime.now().subtract(const Duration(days: 40)).millisecondsSinceEpoch;
    await env.db.customStatement('UPDATE scans SET finished_at = ? WHERE source_id = ?', [old, ids['hd3']]);
    env.volumes.volumes = [
      for (final v in env.volumes.volumes)
        if (!v.guidPath.contains('volume_HD3')) v,
    ];
    await env.core.sources.refreshConnectivity();
    var r = await env.core.releasable.report(origin);
    expect(byName(r)['a.jpg'], (ReleasableBucket.confirm, ReleasableReason.stale));
    final a = r.entries.firstWhere((e) => e.relPath == 'a.jpg');
    expect(a.copies.firstWhere((c) => c.sourceName == 'Fora').recent, isFalse);
    // Com limite de 60 dias, volta para "Pode apagar".
    r = await env.core.releasable.report(origin, settings: const ReleasableSettings(maxAgeDays: 60));
    expect(byName(r)['a.jpg']!.$1, ReleasableBucket.canDelete);
  });

  test('"E se eu apagar…?" o dispositivo inteiro ou uma pasta: o que se perde e o que fica em 1 lugar', () async {
    final all = await env.core.releasable.whatIf(origin);
    expect(all.contents, 7);
    expect(all.lost, 2, reason: 'f.jpg e o RAW só existem na origem');
    expect(
      all.onePlace,
      1,
      reason: 'b.jpg fica só no HD2; c.jpg continua em 2 lugares (a outra pasta do mesmo disco e o HD2)',
    );
    final folder = await env.core.releasable.whatIf(origin, folder: '2024');
    expect((folder.contents, folder.lost, folder.onePlace), (1, 1, 0));
  });

  test('limites guardados (1 a 3 lugares) e o CSV só com o que pode apagar', () async {
    await env.core.releasable.saveSettings(const ReleasableSettings(minPlaces: 9, maxAgeDays: 0));
    final s = await env.core.releasable.settings();
    expect((s.minPlaces, s.maxAgeDays), (3, 1));
    await env.core.releasable.saveSettings(const ReleasableSettings(minPlaces: 0));
    expect((await env.core.releasable.settings()).minPlaces, 1, reason: 'nunca menos de 1');
    final csv = ReleasableService.csv(await env.core.releasable.report(origin, settings: const ReleasableSettings()));
    expect(
      csv,
      startsWith('\uFEFF# FotoAtlas — o que já pode ser apagado de "Celular" (só uma lista; nada foi apagado)'),
    );
    final rows = csv.trim().split('\n').where((l) => !l.startsWith('#') && !l.startsWith('\uFEFF')).toList();
    expect(rows.first, startsWith('situação;origem;caminho na origem'));
    expect(rows.skip(1), hasLength(1));
    expect(rows[1], startsWith('pode apagar;Celular;a.jpg;'));
  });
}
