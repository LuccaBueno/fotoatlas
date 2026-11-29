import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show Variable;
import 'package:fotoatlas_core/fotoatlas_core.dart';
import 'package:fotoatlas_core/src/platform/win_fs.dart' show Win32Exception;
import 'package:fotoatlas_core/src/safe_io/dest_writer.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/temp.dart';
import '../support/test_core.dart';
import 'copy_test.dart' show bytes, sha, tree;

/// Pastas de destino que ainda não existem (bug da 1.3.0-beta.8: cópia para
/// a raiz de um HD pausava como "disco desconectado"), resposta do
/// "Continuar" e a tarefa pausada da beta.8 retomada sem duplicar nada.
class _Hd {
  _Hd(this.env, this.hd, this.origin, this.dest);
  final TestEnv env;

  /// A raiz do HD de destino (cadastrado inteiro, como o LuccaHD = E:\).
  final Directory hd;
  final String origin;
  final String dest;
  CopyService get copies => env.core.copies;

  /// Origem com pastas em vários níveis e um HD vazio cadastrado inteiro.
  static Future<_Hd> create() async {
    final env = await TestEnv.open();
    final hd = env.addVolume('LuccaHD', mount: r'E:\');
    env
      ..write('tem backup/Pedra Selada_19_07_2025/IMG_0001.jpg', bytes(1, 3000))
      ..write('tem backup/Pedra Selada_19_07_2025/dia 2/IMG_0002.jpg', bytes(2, 4000))
      ..write('tem backup/Pedra Selada_19_07_2025/dia 2/tarde/VID_0003.mp4', bytes(3, 9000))
      ..write('tem backup/Itatiaia/IMG_0004.jpg', bytes(4, 700));
    final origin = await env.addFolder('tem backup', name: 'tem backup');
    final dest = (await env.core.sources.addPath(hd.path, name: 'LuccaHD')).sourceId;
    expect((await env.core.sources.byId(dest))!.rootRelPath, '', reason: 'o HD inteiro, como no caso real');
    await env.scan(origin);
    await env.scan(dest);
    await env.hashAll();
    return _Hd(env, hd, origin, dest);
  }

  Future<List<int>> missing() =>
      env.core.compare.missingContentIds(Scope([ScopeEntry(origin)]), Scope([ScopeEntry(dest)]));

  /// O pedido do jeito que cada tela monta.
  Future<CopyPreview> preview(String flow, String folder) async => copies.preview(switch (flow) {
    // Assistente "Fazer backup para um HD": uma cópia por origem.
    'assistente' => CopyRequest(
      contentIds: await missing(),
      destSourceId: dest,
      destFolder: folder,
      template: FolderTemplate.original.pattern,
      preferSourceIds: [origin],
      origin: 'backup',
    ),
    // Comparar → "Copiar o que falta": os resultados da comparação.
    'comparar' => CopyRequest(
      contentIds: await missing(),
      destSourceId: dest,
      destFolder: folder,
      template: FolderTemplate.byMonth.pattern,
      preferSourceIds: [origin],
      origin: 'compare',
    ),
    // Biblioteca → "Copiar para…": a seleção (aqui, duas fotos).
    _ => CopyRequest(
      contentIds: (await missing()).take(2).toList(),
      destSourceId: dest,
      destFolder: folder,
      template: FolderTemplate.flat.pattern,
      origin: 'library',
    ),
  });

  Future<OperationView> run(CopyPreview preview) async {
    final id = await copies.start(preview);
    await copies.waitIdle();
    return (await copies.view(id))!;
  }

  /// Arquivos no HD (fora da pasta de trabalho), caminho relativo → sha.
  Map<String, String> files() => {
    for (final e in tree(hd).entries)
      if (!e.key.startsWith('.fotoatlas-tmp/')) e.key: e.value,
  };
}

void main() {
  group('raiz de volume', () {
    test('reconhece as formas da raiz (sem subpasta)', () {
      for (final root in [
        'E:',
        r'E:\',
        r'\\?\E:',
        r'\\?\E:\',
        r'\\?\Volume{a161489d-da12-11e8-ae17-1866dafd9b77}',
        r'\\?\Volume{a161489d-da12-11e8-ae17-1866dafd9b77}\',
        r'\\?\GLOBALROOT\Device\HarddiskVolumeShadowCopy3',
      ]) {
        expect(isVolumeRootPath(root), isTrue, reason: root);
      }
      for (final notRoot in [
        r'E:\Trilhas',
        r'\\?\Volume{a161489d-da12-11e8-ae17-1866dafd9b77}\.fotoatlas-tmp',
        r'\\?\Volume{a161489d-da12-11e8-ae17-1866dafd9b77}\Trilhas\Sub',
        r'C:\Users',
        'relativo',
      ]) {
        expect(isVolumeRootPath(notRoot), isFalse, reason: notRoot);
      }
    });

    test('ensureDirectory nunca tenta criar a raiz de um volume que não existe', () {
      // Volume inexistente: antes subia até a raiz e chamava CreateDirectoryW
      // nela; agora confere a raiz com a barra e diz "caminho não encontrado".
      const gone = r'\\?\Volume{00000000-0000-0000-0000-000000000000}';
      expect(
        () => ensureDirectory('$gone\\Trilhas\\Sub'),
        throwsA(isA<Win32Exception>().having((e) => e.code, 'code', 3).having((e) => e.path, 'path', gone)),
      );
    });

    test('ensureDirectory cria vários níveis de uma vez, sem mexer no que já existe', () async {
      final temp = await createTestTemp();
      final keep = File(p.join(temp.path, 'A', 'ja_existia.txt'))
        ..parent.createSync()
        ..writeAsStringSync('não mexer');
      ensureDirectory(p.join(temp.path, 'A', 'B', 'C', 'D'));
      ensureDirectory(p.join(temp.path, 'A', 'B', 'C', 'D')); // de novo: nada muda
      expect(Directory(p.join(temp.path, 'A', 'B', 'C', 'D')).existsSync(), isTrue);
      expect(keep.readAsStringSync(), 'não mexer');
      // Um arquivo no lugar de uma pasta do caminho: erro claro, nada é apagado.
      File(p.join(temp.path, 'X')).writeAsStringSync('arquivo');
      expect(() => ensureDirectory(p.join(temp.path, 'X', 'Y')), throwsA(isA<Win32Exception>()));
      expect(File(p.join(temp.path, 'X')).readAsStringSync(), 'arquivo');
    });
  });

  group('pasta de destino que não existe', () {
    for (final flow in ['assistente', 'copiar para', 'comparar']) {
      test('$flow: cria as pastas em vários níveis e a cópia cai exatamente onde a prévia mostrou', () async {
        final s = await _Hd.create();
        const folder = r'Trilhas\2025\Serra da Mantiqueira';
        expect(Directory(p.join(s.hd.path, 'Trilhas')).existsSync(), isFalse);
        final preview = await s.preview(flow, folder);
        expect(preview.canStart, isTrue, reason: preview.blocker);
        expect(preview.destDisplay, r'E:\Trilhas\2025\Serra da Mantiqueira');
        final planned = {for (final i in preview.items) i.dstRelPath};
        expect(planned, everyElement(startsWith('Trilhas/2025/Serra da Mantiqueira/')));
        // Pastas que a prévia diz que vão ser criadas (nenhuma existe ainda).
        expect(preview.foldersToCreate, contains('Trilhas'));
        expect(preview.foldersToCreate, contains('Trilhas/2025/Serra da Mantiqueira'));

        final op = await s.run(preview);
        expect(op.status, OpStatus.completed, reason: op.pauseReason);
        expect(op.published, preview.items.length);
        final items = await s.copies.items(op.id);
        expect({for (final i in items) i.dstRelPath}, planned, reason: 'prévia e cópia usam o mesmo caminho');
        expect(s.files().keys.toSet(), planned);
        // Conteúdo conferido igual ao da origem.
        for (final i in items) {
          final src = File(p.join(s.env.volumeDir.path, 'tem backup', i.srcRelPath));
          expect(s.files()[i.dstRelPath], sha(src.readAsBytesSync()));
        }
        if (flow == 'assistente') {
          // "Manter as pastas da origem": subpastas de vários níveis criadas.
          expect(
            planned,
            contains('Trilhas/2025/Serra da Mantiqueira/Pedra Selada_19_07_2025/dia 2/tarde/VID_0003.mp4'),
          );
        }
      });
    }

    test('a pasta escolhida já existe em parte: cria só o que falta e não toca no que estava lá', () async {
      final s = await _Hd.create();
      final old = File(p.join(s.hd.path, 'Trilhas', 'notas.txt'))
        ..parent.createSync()
        ..writeAsStringSync('já estava aqui');
      final op = await s.run(await s.preview('assistente', 'Trilhas'));
      expect(op.status, OpStatus.completed, reason: op.pauseReason);
      expect(old.readAsStringSync(), 'já estava aqui');
      expect(s.files().keys, contains('Trilhas/Pedra Selada_19_07_2025/dia 2/tarde/VID_0003.mp4'));
    });
  });

  group('"disco desconectado" só quando é verdade', () {
    test('outro erro no destino mostra qual foi, e Continuar responde', () async {
      final s = await _Hd.create();
      // Um arquivo (nosso, do teste) no lugar da pasta de trabalho.
      final blocker = File(p.join(s.hd.path, '.fotoatlas-tmp'))..writeAsStringSync('não é pasta');
      final op = await s.run(await s.preview('assistente', 'Trilhas'));
      expect(op.status, OpStatus.paused);
      expect(op.pauseReason, isNot(contains('desconectado')));
      expect(op.pauseReason, contains('está conectado'));
      expect(op.pauseReason, contains('já existe um arquivo'));
      expect(op.pausedAt, isNotNull);

      // Continuar sem resolver: pausa de novo e diz por quê (com a hora nova).
      final again = await s.copies.resumeAndReport(op.id);
      expect(again.result, ResumeResult.pausedAgain);
      expect(again.view!.pauseReason, contains('já existe um arquivo'));
      expect(again.view!.pausedAt!.isAfter(op.pausedAt!) || again.view!.pausedAt == op.pausedAt, isTrue);

      blocker.deleteSync();
      final done = await s.copies.resumeAndReport(op.id, settle: const Duration(seconds: 10));
      await s.copies.waitIdle();
      expect(done.result, anyOf(ResumeResult.finished, ResumeResult.running));
      final end = (await s.copies.view(op.id))!;
      expect(end.status, OpStatus.completed);
      expect(end.published, end.totalItems);
    });

    test('destino desconectado de verdade: diz desconectado e Continuar responde na hora', () async {
      final s = await _Hd.create();
      final preview = await s.preview('assistente', 'Trilhas');
      s.env.volumes.volumes = [s.env.volumes.volumes.first];
      await s.env.core.sources.refreshConnectivity();
      final id = await s.copies.start(preview);
      await s.copies.waitIdle();
      final op = (await s.copies.view(id))!;
      expect(op.status, OpStatus.paused);
      expect(op.pauseReason, contains('desconectado'));
      final events = await s.env.count('SELECT COUNT(*) FROM operation_events WHERE operation_id = ?', [id]);
      final r = await s.copies.resumeAndReport(id);
      expect(r.result, ResumeResult.pausedAgain);
      expect(r.view!.pauseReason, contains('desconectado'));
      expect(
        await s.env.count('SELECT COUNT(*) FROM operation_events WHERE operation_id = ?', [id]),
        events,
        reason: 'a mesma pausa não enche o diário',
      );
    });
  });

  test(
    'reproduz o caso real: tarefa da beta.8 pausada como "desconectado" retoma sem recomeçar nem duplicar',
    () async {
      final s = await _Hd.create();
      // A tarefa nasce pausada antes do primeiro arquivo, como no catálogo real:
      // todos os itens "pending", sem .part, tentativas no primeiro.
      final blocker = File(p.join(s.hd.path, '.fotoatlas-tmp'))..writeAsStringSync('x');
      final preview = await s.preview('assistente', 'Trilhas');
      final id = await s.copies.start(preview);
      await s.copies.waitIdle();
      blocker.deleteSync();
      // Exatamente o estado gravado pela beta.8 (sem `pausedAt`, texto antigo).
      await s.env.db.customUpdate(
        'UPDATE operations SET summary_json = ? WHERE id = ?',
        variables: [
          Variable.withString(
            jsonEncode({
              'pausedReason':
                  'O disco de destino não está acessível (foi desconectado?). Conecte-o e toque em Continuar.',
            }),
          ),
          Variable.withString(id),
        ],
      );
      await s.env.db.customUpdate(
        'UPDATE operation_items SET attempts = 27 WHERE operation_id = ? AND seq = 1',
        variables: [Variable.withString(id)],
      );
      expect(
        await s.env.count("SELECT COUNT(*) FROM operation_items WHERE operation_id = ? AND state = 'pending'", [id]),
        preview.items.length,
      );
      expect(Directory(p.join(s.hd.path, 'Trilhas')).existsSync(), isFalse, reason: 'como E:\\Trilhas, apagada');

      // A versão nova abre o mesmo catálogo (reiniciar o app) e continua.
      await s.env.reopen();
      final before = (await s.env.core.copies.view(id))!;
      expect(before.status, OpStatus.paused);
      expect(before.pausedAt, isNull);
      await s.env.core.copies.resumeAndReport(id, settle: const Duration(seconds: 10));
      await s.env.core.copies.waitIdle();
      final done = (await s.env.core.copies.view(id))!;
      expect(done.status, OpStatus.completed, reason: done.pauseReason);
      expect(done.published, preview.items.length);
      final first = s.files();
      expect(first.keys.toSet(), {for (final i in preview.items) i.dstRelPath}, reason: 'nada a mais, nada com _1');

      // Continuar de novo (ou reabrir) não copia nada outra vez.
      final again = await s.env.core.copies.resumeAndReport(id);
      expect(again.result, ResumeResult.finished);
      await s.env.reopen();
      await s.env.core.copies.waitIdle();
      expect(s.files(), first);
      expect(
        await s.env.count('SELECT COUNT(*) FROM file_instances WHERE source_id = ? AND availability = ?', [
          s.dest,
          'present',
        ]),
        preview.items.length,
      );
    },
  );
}
