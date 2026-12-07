import 'dart:io';

import 'package:drift/drift.dart' show Variable;
import 'package:fotoatlas_core/fotoatlas_core.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/temp.dart';
import '../support/test_core.dart';

/// Pastas parecidas e juntar em dois passos (Fase 10.6, ADR 0034).
void main() {
  List<int> bytes(int seed) => List.generate(600, (i) => (seed * 29 + i) % 251);

  late TestEnv env;
  late String hd;
  late Directory binDir;

  File file(String rel) => File(p.join(env.volumeDir.path, 'HD', rel));
  Map<String, List<int>> tree() => {
    for (final f in Directory(p.join(env.volumeDir.path, 'HD')).listSync(recursive: true).whereType<File>())
      if (!f.path.contains('.fotoatlas-tmp'))
        p.relative(f.path, from: p.join(env.volumeDir.path, 'HD')).replaceAll(r'\', '/'): f.readAsBytesSync(),
  };

  setUp(() async {
    binDir = Directory(p.join((await createTestTemp('fotoatlas_test_lixeira_')).path, 'fotoatlas_test_bin'));
    env = await TestEnv.open(tools: ExternalTools.none, recycleBin: FolderRecycleBin(binDir.path));
    // "WhatsApp antigo" tem 4 fotos: 3 já estão em "Fotos" (uma com outro nome) e 1 é única,
    // com o mesmo nome de uma foto diferente de "Fotos".
    env
      ..write('HD/Fotos/IMG_1.jpg', bytes(1))
      ..write('HD/Fotos/IMG_2.jpg', bytes(2))
      ..write('HD/Fotos/viagem.jpg', bytes(3))
      ..write('HD/Fotos/IMG_9.jpg', bytes(90))
      ..write('HD/WhatsApp antigo/IMG_1.jpg', bytes(1))
      ..write('HD/WhatsApp antigo/IMG_2.jpg', bytes(2))
      ..write('HD/WhatsApp antigo/IMG-WA0003.jpg', bytes(3))
      ..write('HD/WhatsApp antigo/IMG_9.jpg', bytes(9))
      ..write('HD/WhatsApp antigo/leia.txt', bytes(50))
      ..write('HD/Outra/x.jpg', bytes(70));
    hd = await env.addFolder('HD');
    await env.scan(hd);
    await env.hashAll();
  });

  test('pares: só leem; prévia completa com únicos (origem → destino) e repetidos (cópia que fica) e CSV', () async {
    final pairs = await env.core.merge.pairs(hd);
    expect(pairs, hasLength(1));
    expect(
      (pairs.single.a, pairs.single.b, pairs.single.common, pairs.single.onlyA, pairs.single.onlyB),
      ('Fotos', 'WhatsApp antigo', 3, 1, 1),
    );
    final plan = await env.core.merge.plan(hd, from: 'WhatsApp antigo', into: 'Fotos');
    expect(plan.blocker, isNull);
    expect(
      [for (final m in plan.unique) '${m.srcRelPath} → ${m.dstRelPath}'],
      ['WhatsApp antigo/IMG_9.jpg → Fotos/IMG_9_1.jpg'],
    );
    expect(plan.renamedForConflict, 1);
    expect(
      {for (final r in plan.repeated) r.relPath: r.keepRelPath},
      {
        'WhatsApp antigo/IMG_1.jpg': 'Fotos/IMG_1.jpg',
        'WhatsApp antigo/IMG_2.jpg': 'Fotos/IMG_2.jpg',
        'WhatsApp antigo/IMG-WA0003.jpg': 'Fotos/viagem.jpg',
      },
    );
    expect((plan.uniqueBytes, plan.repeatedBytes, plan.otherFiles), (600, 1800, 1));
    final csv = FolderMergeService.csv(plan);
    expect(csv, contains('1;único (nome já existia: ganha sufixo);WhatsApp antigo/IMG_9.jpg;Fotos/IMG_9_1.jpg;600'));
    expect(csv, contains('2;repetido;WhatsApp antigo/IMG-WA0003.jpg;Fotos/viagem.jpg;600'));
    expect(await env.count('SELECT COUNT(*) FROM operations'), 0, reason: 'nada mudou');
  });

  test('passo 1 move só os únicos (desfazível); passo 2, separado, manda só os repetidos da pasta que sai', () async {
    final before = tree();
    final plan = await env.core.merge.plan(hd, from: 'WhatsApp antigo', into: 'Fotos');
    final start = await env.core.merge.startMove(plan);
    expect(start.changed, isEmpty);
    await env.core.reorg.waitIdle();
    expect((await env.core.copies.view(start.operationId!))!.status, OpStatus.completed);
    expect(file('Fotos/IMG_9_1.jpg').readAsBytesSync(), bytes(9));
    expect(file('WhatsApp antigo/IMG_9.jpg').existsSync(), isFalse);
    // O passo 1 não mandou nada para a Lixeira.
    expect(binDir.existsSync() ? binDir.listSync() : const [], isEmpty);
    expect(file('WhatsApp antigo/IMG_1.jpg').existsSync(), isTrue);

    // Passo 2: nada marcado = nada sai; marcando 2 dos 3, só eles saem (e só da pasta que sai).
    final fresh = await env.core.merge.plan(hd, from: 'WhatsApp antigo', into: 'Fotos');
    expect(fresh.unique, isEmpty);
    final none = await env.core.merge.cleanupPreview(hd, from: 'WhatsApp antigo', into: 'Fotos', instanceIds: {});
    expect(none.removals, isEmpty);
    final picked = {
      for (final r in fresh.repeated)
        if (r.relPath.endsWith('IMG_1.jpg') || r.relPath.endsWith('WA0003.jpg')) r.instanceId,
    };
    final preview = await env.core.merge.cleanupPreview(
      hd,
      from: 'WhatsApp antigo',
      into: 'Fotos',
      instanceIds: picked,
    );
    expect(
      {for (final r in preview.removals) r.relPath},
      {'WhatsApp antigo/IMG_1.jpg', 'WhatsApp antigo/IMG-WA0003.jpg'},
    );
    await env.core.dedupe.start(preview);
    await env.core.dedupe.waitIdle();
    expect(file('WhatsApp antigo/IMG_1.jpg').existsSync(), isFalse);
    expect(file('WhatsApp antigo/IMG_2.jpg').existsSync(), isTrue, reason: 'não marcado');
    expect(file('Fotos/IMG_1.jpg').readAsBytesSync(), bytes(1), reason: 'a cópia que fica');
    expect(file('Fotos/viagem.jpg').readAsBytesSync(), bytes(3));
    expect(binDir.listSync(), hasLength(2));

    // Nenhum conteúdo perdido: cada um continua no disco ou na Lixeira.
    final now = {...tree().values.map((b) => b.toString())};
    for (final b in before.values) {
      final inBin = binDir.listSync().whereType<File>().any((f) => f.readAsBytesSync().toString() == b.toString());
      expect(now.contains(b.toString()) || inBin, isTrue);
    }

    // Desfazer o passo 1 devolve o único para onde estava.
    await env.core.reorg.undo(start.operationId!);
    await env.core.reorg.waitIdle();
    expect(file('WhatsApp antigo/IMG_9.jpg').readAsBytesSync(), bytes(9));
    expect(file('Fotos/IMG_9_1.jpg').existsSync(), isFalse);
  });

  test('único que mudou depois da prévia: fica de fora e explica; nada é movido sem conferir', () async {
    final plan = await env.core.merge.plan(hd, from: 'WhatsApp antigo', into: 'Fotos');
    file('WhatsApp antigo/IMG_9.jpg').writeAsBytesSync(bytes(10));
    final start = await env.core.merge.startMove(plan);
    expect(start.operationId, isNull);
    expect(start.changed.single, contains('mudou ou sumiu desde a prévia'));
    expect(file('WhatsApp antigo/IMG_9.jpg').readAsBytesSync(), bytes(10));
    expect(await env.count('SELECT COUNT(*) FROM operations'), 0);
  });

  test('nunca a última cópia: se a cópia que fica sumiu, o repetido não vai para a Lixeira', () async {
    await env.core.merge.startMove(await env.core.merge.plan(hd, from: 'WhatsApp antigo', into: 'Fotos'));
    await env.core.reorg.waitIdle();
    final plan = await env.core.merge.plan(hd, from: 'WhatsApp antigo', into: 'Fotos');
    final preview = await env.core.merge.cleanupPreview(
      hd,
      from: 'WhatsApp antigo',
      into: 'Fotos',
      instanceIds: {for (final r in plan.repeated) r.instanceId},
    );
    // A cópia que ia ficar some antes da limpeza.
    file('Fotos/IMG_2.jpg').deleteSync();
    await env.core.dedupe.start(preview);
    await env.core.dedupe.waitIdle();
    expect(file('WhatsApp antigo/IMG_2.jpg').readAsBytesSync(), bytes(2), reason: 'a única cópia que sobrou fica');
    expect(file('WhatsApp antigo/IMG_1.jpg').existsSync(), isFalse, reason: 'os outros grupos seguem');
  });

  test('bloqueios: ainda conferindo, mesma pasta, celular', () async {
    env.write('HD/WhatsApp antigo/nova.jpg', bytes(77));
    await env.scan(hd);
    var plan = await env.core.merge.plan(hd, from: 'WhatsApp antigo', into: 'Fotos');
    expect(plan.blocker, contains('ainda não foram conferidos'));
    expect(plan.canMove, isFalse);
    await env.hashAll();
    plan = await env.core.merge.plan(hd, from: 'Fotos', into: 'Fotos');
    expect(plan.blocker, 'Escolha duas pastas diferentes.');
    await env.db.customStatement("UPDATE sources SET kind = 'phone' WHERE id = ?", [hd]);
    plan = await env.core.merge.plan(hd, from: 'WhatsApp antigo', into: 'Fotos');
    expect(plan.blocker, contains('Celular'));
  });

  // --- Correções da revisão da 10.6 ---------------------------------------

  test('passo 2: só o arquivo marcado sai; o irmão não marcado (mesmo conteúdo, mesma pasta) fica', () async {
    env.write('HD/WhatsApp antigo/IMG_1 (1).jpg', bytes(1));
    await env.scan(hd);
    await env.hashAll();
    await env.core.merge.startMove(await env.core.merge.plan(hd, from: 'WhatsApp antigo', into: 'Fotos'));
    await env.core.reorg.waitIdle();
    final plan = await env.core.merge.plan(hd, from: 'WhatsApp antigo', into: 'Fotos');
    final one = plan.repeated.firstWhere((r) => r.relPath == 'WhatsApp antigo/IMG_1.jpg');
    expect(plan.repeated.where((r) => r.contentId == one.contentId), hasLength(2));
    final preview = await env.core.merge.cleanupPreview(
      hd,
      from: 'WhatsApp antigo',
      into: 'Fotos',
      instanceIds: {one.instanceId},
    );
    expect([for (final r in preview.removals) r.relPath], ['WhatsApp antigo/IMG_1.jpg']);
    expect(preview.groups, 1);
    await env.core.dedupe.start(preview);
    await env.core.dedupe.waitIdle();
    expect(file('WhatsApp antigo/IMG_1.jpg').existsSync(), isFalse);
    expect(file('WhatsApp antigo/IMG_1 (1).jpg').readAsBytesSync(), bytes(1), reason: 'não marcado: fica');
    expect(binDir.listSync(), hasLength(1));
  });

  test(
    'passo 2 trancado até o passo 1 terminar (pelo diário, não pela tela); reorganização aberta tranca os dois',
    () async {
      var plan = await env.core.merge.plan(hd, from: 'WhatsApp antigo', into: 'Fotos');
      expect((plan.moveDone, plan.canClean), (false, false));
      final early = await env.core.merge.cleanupPreview(
        hd,
        from: 'WhatsApp antigo',
        into: 'Fotos',
        instanceIds: {for (final r in plan.repeated) r.instanceId},
      );
      expect(early.canStart, isFalse);
      expect(early.blocker, contains('depois que o passo 1 terminar'));

      // Um passo 1 aberto (ex.: pausado depois de uma queda) tranca tudo, numa tela nova.
      await env.db.customStatement(
        "INSERT INTO operations (id, kind, status, dest_source_id, dest_root_rel, template, conflict_policy, params_json, "
        "created_at, confirmed_at) VALUES ('op-aberta', 'reorganize_move', 'paused', ?, 'Fotos', ?, 'suffix', "
        "'{\"folder\":\"WhatsApp antigo\"}', 1, 1)",
        [hd, FolderMergeService.mergeTemplate],
      );
      plan = await env.core.merge.plan(hd, from: 'WhatsApp antigo', into: 'Fotos');
      expect(plan.openMoveId, 'op-aberta');
      expect(plan.blocker, contains('ainda aberta'));
      expect((plan.canMove, plan.canClean), (false, false));
      await env.db.customStatement("UPDATE operations SET status = 'cancelled' WHERE id = 'op-aberta'");

      // Passo 1 terminado com um arquivo que ficou (completed_with_errors) também libera o passo 2.
      plan = await env.core.merge.plan(hd, from: 'WhatsApp antigo', into: 'Fotos');
      final start = await env.core.merge.startMove(plan);
      await env.core.reorg.waitIdle();
      await env.db.customStatement("UPDATE operations SET status = 'completed_with_errors' WHERE id = ?", [
        start.operationId,
      ]);
      plan = await env.core.merge.plan(hd, from: 'WhatsApp antigo', into: 'Fotos');
      expect((plan.moveDone, plan.canClean), (true, true));
    },
  );

  test('passo 1 com plano velho é recusado (outra reorganização aberta): nada é movido', () async {
    final plan = await env.core.merge.plan(hd, from: 'WhatsApp antigo', into: 'Fotos');
    final first = await env.core.merge.startMove(plan);
    // A mesma prévia de novo, antes de o primeiro terminar (ou depois): nunca cria um segundo.
    await expectLater(env.core.merge.startMove(plan), throwsA(isA<StateError>()));
    await env.core.reorg.waitIdle();
    expect(await env.count("SELECT COUNT(*) FROM operations WHERE kind = 'reorganize_move'"), 1);
    expect(first.operationId, isNotNull);
  });

  test('acompanhantes: o .xmp do único vai junto (com o nome novo); repetido com .xmp fica, com o motivo', () async {
    env
      ..write('HD/WhatsApp antigo/IMG_9.xmp', bytes(91))
      ..write('HD/WhatsApp antigo/IMG_2.xmp', bytes(92));
    await env.scan(hd);
    await env.hashAll();
    final plan = await env.core.merge.plan(hd, from: 'WhatsApp antigo', into: 'Fotos');
    expect(
      {for (final m in plan.unique) m.srcRelPath: m.dstRelPath},
      {'WhatsApp antigo/IMG_9.jpg': 'Fotos/IMG_9_1.jpg', 'WhatsApp antigo/IMG_9.xmp': 'Fotos/IMG_9_1.xmp'},
    );
    expect(plan.uniqueCount, 1);
    expect(plan.repeated.map((r) => r.relPath), isNot(contains('WhatsApp antigo/IMG_2.jpg')));
    expect(plan.kept.single, contains('IMG_2.jpg'));
    await env.core.merge.startMove(plan);
    await env.core.reorg.waitIdle();
    expect(file('Fotos/IMG_9_1.xmp').readAsBytesSync(), bytes(91));
    expect(file('WhatsApp antigo/IMG_2.xmp').existsSync(), isTrue);
  });

  test(
    'RAW+JPEG (ou Live Photo) com os dois arquivos na pasta que sai: ficam juntos onde estão, com o motivo',
    () async {
      env
        ..write('HD/WhatsApp antigo/DSC_5.jpg', bytes(55))
        ..write('HD/WhatsApp antigo/DSC_5.cr2', bytes(56));
      await env.scan(hd);
      await env.hashAll();
      Future<int> contentOf(String rel) async =>
          (await env.db
                  .customSelect(
                    'SELECT content_id FROM file_instances WHERE rel_path = ?',
                    variables: [Variable.withString(rel)],
                  )
                  .getSingle())
              .read<int>('content_id');
      await env.core.items.group([
        await contentOf('WhatsApp antigo/DSC_5.jpg'),
        await contentOf('WhatsApp antigo/DSC_5.cr2'),
      ]);
      final plan = await env.core.merge.plan(hd, from: 'WhatsApp antigo', into: 'Fotos');
      expect(plan.unique.map((m) => m.srcRelPath), ['WhatsApp antigo/IMG_9.jpg']);
      expect(plan.kept, hasLength(2));
      expect(plan.kept, everyElement(contains('RAW+JPEG ou Live Photo')));
    },
  );

  test('pastas escritas de outro jeito são normalizadas; pasta que fica inexistente é recusada', () async {
    final plan = await env.core.merge.plan(hd, from: r'WhatsApp antigo\', into: ' Fotos/ ');
    expect((plan.from, plan.into, plan.blocker), ('WhatsApp antigo', 'Fotos', null));
    expect(plan.unique, hasLength(1));
    final typo = await env.core.merge.plan(hd, from: 'WhatsApp antigo', into: 'Fotso');
    expect(typo.blocker, contains('não tem arquivos no catálogo'));
    expect(typo.canMove, isFalse);
  });

  test('conferência do passo 1 cancelada: nada é movido nem gravado', () async {
    final plan = await env.core.merge.plan(hd, from: 'WhatsApp antigo', into: 'Fotos');
    final progress = <(int, int)>[];
    final start = await env.core.merge.startMove(
      plan,
      stop: Future.value(),
      onProgress: (d, t) => progress.add((d, t)),
    );
    expect(start.cancelled, isTrue);
    expect(start.operationId, isNull);
    expect(await env.count('SELECT COUNT(*) FROM operations'), 0);
    expect(file('WhatsApp antigo/IMG_9.jpg').existsSync(), isTrue);
  });

  test('muitos conteúdos de uma vez (acima do limite de variáveis do SQLite): sem erro', () async {
    final groups = await env.core.dedupe.groups(hd, contentIds: {for (var i = 1; i <= 40000; i++) i});
    expect(groups.map((g) => g.copies.length), everyElement(greaterThanOrEqualTo(2)));
    expect(groups, hasLength(3));
  });
}
