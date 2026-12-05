import 'dart:io';

import 'package:drift/drift.dart' show Variable;
import 'package:fotoatlas_core/fotoatlas_core.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/fakes.dart';
import '../support/temp.dart';
import '../support/test_core.dart';
import 'dedupe_test.dart' show bytes;

/// "Lixeira" de teste que falha do jeito do helper real: manda o arquivo para
/// a Lixeira e depois não responde (caiu ou o prazo acabou), ou o arquivo some
/// sem a Lixeira confirmar.
class _Flaky implements RecycleBin {
  _Flaky(this.inner);
  final FolderRecycleBin inner;

  /// Falhas para as próximas chamadas, na ordem.
  final failures = <RecycleRefusal>[];

  @override
  Future<RecycleOutcome> recycle(String path, {required int size, required int? mtime}) async {
    final o = await inner.recycle(path, size: size, mtime: mtime);
    if (failures.isEmpty || !o.recycled) return o;
    final f = failures.removeAt(0);
    return RecycleOutcome.refused(f, f == RecycleRefusal.unavailable ? 'O helper não respondeu.' : 'Sem confirmação.');
  }
}

/// Revisão de segurança de 2026-12-05 (Limpar repetidos, ADR 0027).
void main() {
  late TestEnv env;
  late String hd;
  late _Flaky bin;
  final a = bytes(1, 6000);

  File file(String rel) => File(p.join(env.volumeDir.path, 'HD', rel));

  setUp(() async {
    final binDir = Directory(p.join((await createTestTemp('fotoatlas_test_lixeira_')).path, 'fotoatlas_test_bin'));
    bin = _Flaky(FolderRecycleBin(binDir.path));
    env = await TestEnv.open(tools: ExternalTools.none, recycleBin: bin);
    env
      ..write('HD/Fotos/IMG_0001.jpg', a)
      ..write('HD/Bagunca/IMG_0001.jpg', a);
    hd = await env.addFolder('HD', name: 'HD');
    await env.scan(hd);
    await env.hashAll();
  });

  Future<String> start() async {
    final g = (await env.core.dedupe.groups(hd)).single;
    final keep = g.copies.firstWhere((f) => f.relPath == 'Fotos/IMG_0001.jpg').instanceId;
    final id = await env.core.dedupe.start(await env.core.dedupe.preview(hd, [DedupeChoice(g.contentId, keep)]));
    await env.core.dedupe.waitIdle();
    return id;
  }

  Future<String> instanceState() async =>
      (await env.db
              .customSelect(
                "SELECT availability FROM file_instances WHERE source_id = ? AND rel_path = 'Bagunca/IMG_0001.jpg'",
                variables: [Variable.withString(hd)],
              )
              .getSingle())
          .read<String>('availability');

  test(
    'a Lixeira não respondeu depois de mandar o arquivo: no Continuar, o disco decide (foi para a Lixeira)',
    () async {
      bin.failures.add(RecycleRefusal.unavailable);
      final id = await start();
      var o = (await env.core.copies.view(id))!;
      expect(o.status, OpStatus.paused);
      expect((await env.core.copies.items(id)).single.state, ItemState.publishing, reason: 'fica a caminho da Lixeira');
      expect(file('Bagunca/IMG_0001.jpg').existsSync(), isFalse, reason: 'já estava na Lixeira');

      await env.core.dedupe.resume(id);
      await env.core.dedupe.waitIdle();
      o = (await env.core.copies.view(id))!;
      // Antes: voltava para a fila, o Continuar achava o arquivo sumido e pulava o
      // grupo ("ficou"), com o catálogo dizendo que ele ainda estava lá.
      expect((o.status, o.published, o.failed), (OpStatus.completed, 1, 0));
      expect(await instanceState(), 'missing');
      expect(file('Fotos/IMG_0001.jpg').readAsBytesSync(), a);
    },
  );

  test('o arquivo saiu sem a Lixeira confirmar: avisado, nunca "ficou onde estava"', () async {
    bin.failures.add(RecycleRefusal.unconfirmed);
    final id = await start();
    final item = (await env.core.copies.items(id)).single;
    expect(item.state, ItemState.failed);
    expect(item.errorCode, 'recycle_unconfirmed');
    expect(item.errorMessage, contains('não confirmou'));
    expect(item.errorMessage, isNot(contains('ficou onde estava')));
    expect(await instanceState(), 'missing');
  });

  test('recuperação com o disco fora: não conta como "foi para a Lixeira"; volta o disco, termina certo', () async {
    final id = await start();
    expect((await env.core.copies.view(id))!.published, 1);
    // Simula o app fechado logo depois de mandar para a Lixeira, sem o diário
    // registrar; e, ao abrir de novo, o disco não está acessível.
    final item = (await env.core.copies.items(id)).single;
    await env.db.customStatement("UPDATE operation_items SET state = 'publishing' WHERE id = ?", [item.id]);
    await env.db.customStatement("UPDATE operations SET status = 'running' WHERE id = ?", [id]);
    await env.db.customStatement(
      "UPDATE file_instances SET availability = 'present', missing_confirmed_at = NULL WHERE source_id = ? "
      "AND rel_path = 'Bagunca/IMG_0001.jpg'",
      [hd],
    );
    final away = Directory('${env.volumeDir.path}_fora');
    await env.core.close();
    env.volumeDir.renameSync(away.path);
    await env.reopen();
    // O volume continua na lista (o reconhecimento ainda não percebeu): antes,
    // a recuperação marcava "foi para a Lixeira" sem o disco confirmar.
    expect((await env.core.copies.items(id)).single.state, ItemState.publishing);
    expect(await instanceState(), 'present');
    await env.core.dedupe.resume(id);
    await env.core.dedupe.waitIdle();
    expect((await env.core.copies.items(id)).single.state, ItemState.publishing);
    expect((await env.core.copies.view(id))!.status, OpStatus.paused);

    away.renameSync(env.volumeDir.path);
    await env.core.dedupe.resume(id);
    await env.core.dedupe.waitIdle();
    final o = (await env.core.copies.view(id))!;
    expect((o.status, o.published, o.failed), (OpStatus.completed, 1, 0));
    expect(await instanceState(), 'missing');
  });

  test('Continuar sem a Lixeira disponível (o helper não iniciou): pausa sem mexer em nada', () async {
    bin.failures.add(RecycleRefusal.unavailable);
    final id = await start();
    // O arquivo volta (o teste desfaz a ida para a Lixeira) e o app abre sem helper.
    final back = bin.inner.dir;
    final f = Directory(back).listSync().whereType<File>().single;
    f.renameSync(file('Bagunca/IMG_0001.jpg').path);
    await env.core.close();
    env.core = await FotoAtlasCore.open(
      paths: env.core.paths,
      volumes: env.volumes,
      pathResolver: FakePathResolver(env.volumes),
      useHelper: false,
    );
    await env.core.dedupe.resume(id);
    await env.core.dedupe.waitIdle();
    final o = (await env.core.copies.view(id))!;
    expect(o.status, OpStatus.paused);
    expect(o.pauseReason, contains('Lixeira do Windows não está disponível'));
    expect(file('Bagunca/IMG_0001.jpg').existsSync(), isTrue);
  });
}
