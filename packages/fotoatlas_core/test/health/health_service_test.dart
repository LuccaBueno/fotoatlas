import 'dart:io';

import 'package:drift/drift.dart' show Variable;

import 'package:fotoatlas_core/fotoatlas_core.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/test_core.dart';

/// Saúde do backup (ADR 0030): conteúdo contado em "lugares" (disco físico).
void main() {
  List<int> bytes(int seed, [int size = 300]) => List.generate(size, (i) => (seed * 31 + i) % 251);

  Future<HealthReport> settle(TestEnv env, List<String> sources) async {
    for (final s in sources) {
      await env.scan(s);
    }
    await env.hashAll();
    return env.core.health.report();
  }

  Map<HealthBand, int> bands(HealthCounts c) => {
    for (final b in HealthBand.values)
      if (c.filesIn(b) > 0) b: c.filesIn(b),
  };

  test('lugar = disco físico: duas pastas do mesmo disco e duas partições do mesmo HD contam uma vez', () async {
    final env = await TestEnv.open();
    final hd2 = env.addVolume('HD2', diskSerial: 'DISCO-HD2');
    // Outra partição do mesmo HD2 (mesmo disco físico, outro volume).
    final hd2b = env.addVolume('HD2b', diskSerial: 'DISCO-HD2', mount: r'G:\');
    final hd3 = env.addVolume('HD3', diskSerial: 'DISCO-HD3', mount: r'H:\');
    env
      ..write('PC/Fotos/a.jpg', bytes(1))
      ..write('PC/Fotos/b.jpg', bytes(2))
      ..write('PC/Fotos/c.jpg', bytes(3))
      ..write('PC/Cópia/a.jpg', bytes(1))
      ..write('Backup/a.jpg', bytes(1), volume: hd2)
      ..write('Backup/b.jpg', bytes(2), volume: hd2)
      ..write('Outra/b.jpg', bytes(2), volume: hd2b)
      ..write('Outra/d.jpg', bytes(4), volume: hd2b)
      ..write('Backup/d.jpg', bytes(4), volume: hd2)
      ..write('Fora/a.jpg', bytes(1), volume: hd3);
    final pc = await env.addFolder('PC/Fotos');
    final copia = await env.addFolder('PC/Cópia');
    final backup = await env.addFolder('Backup', volume: hd2);
    final outra = await env.addFolder('Outra', volume: hd2b);
    final fora = await env.addFolder('Fora', volume: hd3);
    var r = await settle(env, [pc, copia, backup, outra, fora]);

    // a: PC (2 pastas = 1 lugar) + HD2 + HD3 = 3 · b: PC + HD2 (2 partições = 1) = 2
    // c: só no PC = 1 · d: só no HD2 (2 partições) = 1.
    expect(bands(r.overall), {HealthBand.one: 2, HealthBand.two: 1, HealthBand.three: 1});
    expect(r.overall.full321, 0);
    expect(r.overall.mayBeMore, 0);
    expect(r.overall.bytesIn(HealthBand.one), 600);

    // HD3 guardado fora de casa: "a" ganha a cópia fora de casa (regra 3-2-1 completa).
    await env.core.sources.setPlace(fora, SourcePlace.offsite);
    r = await env.core.health.report();
    expect(bands(r.overall), {HealthBand.one: 2, HealthBand.two: 1, HealthBand.offsite: 1});
    expect(r.overall.full321, 1);
    expect((await env.core.sources.list()).firstWhere((s) => s.id == fora).place, SourcePlace.offsite);

    // Por dispositivo: os conteúdos dele, cada um na sua faixa.
    expect(bands(r.perSource[pc]!.counts), {HealthBand.one: 1, HealthBand.two: 1, HealthBand.offsite: 1});
    expect(bands(r.perSource[backup]!.counts), {HealthBand.one: 1, HealthBand.two: 1, HealthBand.offsite: 1});
    expect(bands(r.perSource[fora]!.counts), {HealthBand.offsite: 1});
    expect(r.perSource[fora]!.lastReadAt, isNotNull);
    expect(r.unknowns.isEmpty, isTrue);
    expect(r.allProtected, isFalse, reason: 'c e d estão em 1 lugar só');
  });

  test('disco de identidade incerta: o número é o mínimo garantido; confirmado pelo usuário conta', () async {
    final env = await TestEnv.open();
    final weak = env.addVolume('Fraco', diskSerial: null, diskConfidence: 'weak');
    env
      ..write('PC/a.jpg', bytes(1))
      ..write('X/a.jpg', bytes(1), volume: weak)
      ..write('X/b.jpg', bytes(2), volume: weak);
    final pc = await env.addFolder('PC');
    final x = await env.addFolder('X', volume: weak);
    var r = await settle(env, [pc, x]);
    // a: PC (confiável) + disco fraco (pode ser o mesmo disco) → mínimo 1, talvez 2.
    // b: só no disco fraco → 1.
    expect(bands(r.overall), {HealthBand.one: 2});
    expect(r.overall.mayBeMore, 1);

    // O disco incerto pode ser o mesmo que outro disco, mas nunca a nuvem marcada.
    final nuvem = await env.addFolder('Nuvem', volume: weak);
    env.write('Nuvem/b.jpg', bytes(2), volume: weak);
    await env.core.sources.setPlace(nuvem, SourcePlace.cloud);
    r = await settle(env, [nuvem]);
    expect(bands(r.overall), {HealthBand.one: 1, HealthBand.offsite: 1}, reason: 'b: disco incerto + nuvem = 2');
    await env.core.sources.forget(nuvem);
    expect(r.unknowns.uncertainDisks, contains(x));
    expect(r.unknowns.isEmpty, isTrue, reason: 'disco incerto não é pendência: o número já é o mínimo garantido');
    // "É um disco à parte" (confirmado pelo usuário): passa a contar como um lugar.
    await env.core.health.confirmDisk(x);
    r = await env.core.health.report();
    expect(bands(r.overall), {HealthBand.one: 1, HealthBand.two: 1});
    expect(r.overall.mayBeMore, 0);
    expect(r.unknowns.uncertainDisks, isEmpty);
  });

  test('celular confiável nunca é "talvez o mesmo" que um disco incerto do PC', () async {
    final env = await TestEnv.open(
      volume: (root) => VolumeInfo(guidPath: '$root\\', mountPoints: const [r'E:\'], driveType: 'fixed'),
    );
    final cel = env.addVolume('Cel', diskSerial: 'phone:ABC');
    env
      ..write('PC/a.jpg', bytes(1))
      ..write('DCIM/a.jpg', bytes(1), volume: cel);
    final pc = await env.addFolder('PC');
    final dcim = await env.addFolder('DCIM', volume: cel);
    await env.db.customStatement("UPDATE physical_disks SET bus_type = 'mtp' WHERE serial = 'phone:ABC'");
    final r = await settle(env, [pc, dcim]);
    // PC sem disco conhecido (incerto) + celular: 2 lugares garantidos.
    expect(bands(r.overall), {HealthBand.two: 1});
  });

  test(
    'não contam: faltando, só na nuvem, possivelmente corrompido e dispositivo esquecido; desconectado conta',
    () async {
      final env = await TestEnv.open();
      final hd2 = env.addVolume('HD2');
      for (final n in ['a', 'b', 'c', 'd', 'e']) {
        env
          ..write('PC/$n.jpg', bytes(n.codeUnitAt(0)))
          ..write('Backup/$n.jpg', bytes(n.codeUnitAt(0)), volume: hd2);
      }
      final pc = await env.addFolder('PC');
      final backup = await env.addFolder('Backup', volume: hd2);
      var r = await settle(env, [pc, backup]);
      expect(bands(r.overall), {HealthBand.two: 5});
      expect(r.allProtected, isTrue);

      // a: apagado do HD (faltando depois de escanear de novo).
      File(p.join(hd2.path, 'Backup', 'a.jpg')).deleteSync();
      await env.scan(backup);
      // b: só na nuvem (placeholder do OneDrive) · c: possivelmente corrompido.
      await env.db.customStatement(
        "UPDATE file_instances SET availability = 'cloud_only' WHERE source_id = ? AND name = 'b.jpg'",
        [backup],
      );
      await env.db.customStatement(
        "UPDATE file_instances SET integrity = 'possibly_corrupt' WHERE source_id = ? AND name = 'c.jpg'",
        [backup],
      );
      r = await env.core.health.report();
      expect(bands(r.overall), {HealthBand.one: 3, HealthBand.two: 2});
      expect(r.unknowns.cloudOnly, 1);
      expect(r.unknowns.corrupt, 1);
      expect(r.allProtected, isFalse);

      // HD desconectado: continua contando pelo último escaneamento (regra 9).
      env.volumes.volumes = [env.volumes.volumes.first];
      await env.core.sources.refreshConnectivity();
      expect((await env.core.sources.list()).firstWhere((s) => s.id == backup).isConnected, isFalse);
      r = await env.core.health.report();
      expect(bands(r.overall), {HealthBand.one: 3, HealthBand.two: 2});
      expect(r.perSource[backup]!.lastReadAt, isNotNull);

      // Esquecido: não conta mais.
      await env.core.sources.forget(backup);
      r = await env.core.health.report();
      expect(bands(r.overall), {HealthBand.one: 5});
    },
  );

  test('pendências: não conferido fica em "Ainda conferindo", e nunca "tudo protegido" com pendência', () async {
    final env = await TestEnv.open();
    final hd2 = env.addVolume('HD2');
    env
      ..write('PC/a.jpg', bytes(1))
      ..write('Backup/a.jpg', bytes(1), volume: hd2)
      ..write('PC/b.jpg', bytes(2))
      ..write('Backup/b.jpg', bytes(2), volume: hd2);
    final pc = await env.addFolder('PC');
    final backup = await env.addFolder('Backup', volume: hd2);
    final nunca = await env.addFolder('Nunca lida', volume: hd2);
    await env.scan(pc);
    await env.scan(backup);
    // Sem conferir: tudo em "Ainda conferindo", por arquivo.
    var r = await env.core.health.report();
    expect(bands(r.overall), {HealthBand.checking: 4});
    expect(r.unknowns.checking, 4);
    expect(r.unknowns.neverScanned, [nunca]);
    expect(r.allProtected, isFalse);

    await env.hashAll();
    r = await env.core.health.report();
    expect(bands(r.overall), {HealthBand.two: 2});
    expect(r.allProtected, isFalse, reason: '"Nunca lida" nunca foi escaneada');
    await env.scan(nunca);
    r = await env.core.health.report();
    expect(r.unknowns.isEmpty, isTrue);
    expect(r.allProtected, isTrue);

    // Um arquivo que não pôde ser conferido vira pendência (não entra nas faixas).
    await env.db.customStatement(
      "UPDATE file_instances SET hash_status = 'error' WHERE source_id = ? AND name = 'b.jpg'",
      [backup],
    );
    r = await env.core.health.report();
    expect(r.unknowns.unreadable, 1);
    expect(r.allProtected, isFalse);
  });

  test('pasta marcada "nuvem" é um lugar próprio, fora de casa', () async {
    final env = await TestEnv.open();
    env
      ..write('PC/a.jpg', bytes(1))
      ..write('OneDrive/a.jpg', bytes(1));
    final pc = await env.addFolder('PC');
    final nuvem = await env.addFolder('OneDrive');
    var r = await settle(env, [pc, nuvem]);
    expect(bands(r.overall), {HealthBand.one: 1}, reason: 'mesmo disco do PC');
    await env.core.sources.setPlace(nuvem, SourcePlace.cloud);
    r = await env.core.health.report();
    expect(bands(r.overall), {HealthBand.offsite: 1});
    expect(r.overall.full321, 0, reason: 'só 2 lugares');
    await expectLater(env.core.sources.setPlace('nao-existe', SourcePlace.home), throwsA(isA<SourceException>()));
  });

  test('filtro "Em quantos lugares" da Biblioteca: mesmos números do painel; RAW+JPEG na pior faixa', () async {
    final env = await TestEnv.open();
    final hd2 = env.addVolume('HD2');
    env
      ..write('PC/IMG_1.JPG', bytes(1))
      ..write('PC/IMG_1.DNG', bytes(2, 900))
      ..write('PC/IMG_2.JPG', bytes(3))
      ..write('PC/IMG_3.JPG', bytes(4))
      // Só o JPEG do grupo e a IMG_2 têm cópia no HD2.
      ..write('Backup/IMG_1.JPG', bytes(1), volume: hd2)
      ..write('Backup/IMG_2.JPG', bytes(3), volume: hd2);
    final pc = await env.addFolder('PC');
    final backup = await env.addFolder('Backup', volume: hd2);
    final r = await settle(env, [pc, backup]);
    await env.core.items.detect();
    expect(bands(r.overall), {HealthBand.one: 2, HealthBand.two: 2});

    Future<Set<String>> names(List<HealthBand> b) async {
      final filter = LibraryFilter([
        FilterCondition(FilterKind.places, values: [for (final x in b) x.sql]),
      ]);
      final index = await env.core.library.index(filter);
      final out = <String>{};
      for (final id in index.ids) {
        out.add(
          (await env.db
                  .customSelect(
                    'SELECT name FROM file_instances WHERE content_id = ? ORDER BY id LIMIT 1',
                    variables: [Variable.withInt(id)],
                  )
                  .getSingle())
              .read<String>('name'),
        );
      }
      return out;
    }

    // O item RAW+JPEG aparece pela foto principal (IMG_1.JPG), na pior faixa (o RAW em 1 lugar).
    expect(await names([HealthBand.two]), {'IMG_2.JPG'});
    expect(await names([HealthBand.one]), {'IMG_1.JPG', 'IMG_3.JPG'});
    expect(await names([HealthBand.three, HealthBand.offsite]), isEmpty);

    // Ainda não conferido: aparece em "Ainda conferindo" (item provisório).
    env.write('PC/IMG_4.JPG', bytes(9));
    await env.scan(pc);
    final checking = await env.core.library.index(
      LibraryFilter([
        FilterCondition(FilterKind.places, values: [HealthBand.checking.sql]),
      ]),
    );
    expect(checking.length, 1);
  });
}
