@Tags(['integration'])
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

import '../support/temp.dart';

List<int> bytes(int seed, int length) => List.generate(length, (i) => (i * 11 + seed * 137 + (i >> 8)) & 0xff);
String sha(List<int> b) => sha256.convert(b).toString();

Map<String, String> files(Directory dir) => {
  if (dir.existsSync())
    for (final f in dir.listSync(recursive: true).whereType<File>())
      if (!f.path.contains('.fotoatlas-tmp'))
        p.relative(f.path, from: dir.path).replaceAll(r'\', '/'): sha(f.readAsBytesSync()),
};

/// Juntar pastas (Fase 10.6, ADR 0034) com queda de energia simulada: a CLI
/// compilada é morta em cada ponto do passo 1 (mover os únicos) e do passo 2
/// (repetidos para a Lixeira). A recuperação roda 3 vezes sem efeito
/// colateral; depois a operação continua e termina sem perder nem duplicar
/// arquivo, e a cópia que fica nunca sai.
void main() {
  late Directory buildDir;
  late String cli;

  setUpAll(() async {
    buildDir = await Directory.systemTemp.createTemp('fotoatlas_cli_merge_build_');
    final r = await Process.run(Platform.resolvedExecutable, [
      'build',
      'cli',
      '-t',
      'bin/fotoatlas_cli.dart',
      '-o',
      buildDir.path,
    ]);
    expect(r.exitCode, 0, reason: '${r.stdout}\n${r.stderr}');
    cli = p.join(buildDir.path, 'bundle', 'bin', 'fotoatlas_cli.exe');
  });
  tearDownAll(() => deleteTestDir(buildDir));

  List<String> base(String home, String bin) => ['--home', home, '--no-helper', '--test-recycle-dir', bin];

  Future<ProcessResult> run(String home, String bin, List<String> args) =>
      Process.run(cli, [...base(home, bin), ...args], stdoutEncoding: utf8, stderrEncoding: utf8);

  Future<void> runUntilCrash(String home, String bin, List<String> args, String crashpoint) async {
    final proc = await Process.start(
      cli,
      [...base(home, bin), ...args],
      environment: {'FOTOATLAS_CRASHPOINT': crashpoint},
    );
    final output = StringBuffer();
    final reached = Completer<void>();
    proc.stdout.transform(utf8.decoder).listen((s) {
      output.write(s);
      if (output.toString().contains('CRASHPOINT ${crashpoint.split(':').first}') && !reached.isCompleted) {
        reached.complete();
      }
    });
    proc.stderr.transform(utf8.decoder).listen(output.write);
    final exited = proc.exitCode.then((code) {
      if (!reached.isCompleted) reached.completeError(StateError('saiu ($code) sem chegar ao ponto:\n$output'));
    });
    await reached.future.timeout(const Duration(seconds: 60));
    proc.kill();
    await exited;
  }

  final a = bytes(1, 90 * 1024), b = bytes(2, 70 * 1024), c = bytes(3, 50 * 1024);
  final u1 = bytes(4, 80 * 1024), u2 = bytes(5, 60 * 1024), other = bytes(6, 40 * 1024);

  /// "Fotos" fica; "Antigo" sai: 3 repetidos (um com outro nome), 2 únicos (um
  /// com o nome de uma foto diferente que já está em "Fotos").
  Future<(String, Directory, Directory, List<String>)> setUp(Directory temp) async {
    final home = p.join(temp.path, 'home');
    final hd = Directory(p.join(temp.path, 'HD'));
    final bin = Directory(p.join(temp.path, 'fotoatlas_test_bin'));
    void write(String rel, List<int> data) =>
        (File(p.join(hd.path, rel))..parent.createSync(recursive: true)).writeAsBytesSync(data);
    write('Fotos/IMG_1.jpg', a);
    write('Fotos/IMG_2.jpg', b);
    write('Fotos/viagem.jpg', c);
    write('Fotos/IMG_8.jpg', other);
    write('Antigo/IMG_1.jpg', a);
    write('Antigo/IMG_2.jpg', b);
    write('Antigo/IMG-WA0003.jpg', c);
    write('Antigo/IMG_7.jpg', u1);
    write('Antigo/IMG_8.jpg', u2);
    for (final args in [
      ['sources', 'add', hd.path, '--name', 'HD'],
      ['scan', 'start', 'HD'],
      ['hash', 'run'],
    ]) {
      final r = await run(home, bin.path, args);
      expect(r.exitCode, 0, reason: '$args\n${r.stdout}${r.stderr}');
    }
    return (home, hd, bin, files(hd).values.toList()..sort());
  }

  const mergeArgs = ['HD', '--from', 'Antigo', '--into', 'Fotos', '--yes'];

  /// Nenhum conteúdo perdido nem duplicado: cada arquivo de antes está no HD ou
  /// na Lixeira de teste, exatamente uma vez.
  void expectNothingLostOrDuplicated(Directory hd, Directory bin, List<String> before) {
    final now = [...files(hd).values, ...files(bin).values]..sort();
    expect(now, before);
  }

  String snapshot(String home, Directory hd, Directory bin) {
    final db = sqlite3.open(p.join(home, 'catalog.db'), mode: OpenMode.readOnly);
    try {
      return [
        for (final r in db.select(
          'SELECT operation_id, seq, state, dst_rel_path_final, last_error_code FROM operation_items '
          'ORDER BY operation_id, seq',
        ))
          r.values.join(','),
        for (final r in db.select('SELECT kind, status FROM operations ORDER BY created_at')) r.values.join(','),
        for (final r in db.select('SELECT id, rel_path, availability FROM file_instances ORDER BY id'))
          r.values.join(','),
        ...files(hd).entries.map((e) => '${e.key}=${e.value}'),
        ...files(bin).values,
      ].join('\n');
    } finally {
      db.close();
    }
  }

  Future<void> recoverThreeTimes(String home, Directory hd, Directory bin, List<String> before) async {
    final snaps = <String>[];
    for (var i = 0; i < 3; i++) {
      final r = await run(home, bin.path, ['recover']);
      expect(r.exitCode, 0, reason: '${r.stdout}${r.stderr}');
      expect(r.stdout as String, contains('RECOVER_REORG examinados=0'), reason: 'rodada ${i + 1}: ${r.stdout}');
      expect(r.stdout as String, contains('RECOVER_DEDUPE examinados=0'), reason: 'rodada ${i + 1}: ${r.stdout}');
      snaps.add(snapshot(home, hd, bin));
    }
    expect(snaps[1], snaps[0], reason: 'a 2ª recuperação não pode mudar nada');
    expect(snaps[2], snaps[0], reason: 'a 3ª recuperação não pode mudar nada');
    expectNothingLostOrDuplicated(hd, bin, before);
  }

  String operation(String home, String kind) {
    final db = sqlite3.open(p.join(home, 'catalog.db'), mode: OpenMode.readOnly);
    try {
      return db.select('SELECT id FROM operations WHERE kind = ? ORDER BY created_at DESC LIMIT 1', [kind]).single['id']
          as String;
    } finally {
      db.close();
    }
  }

  final afterMove = {
    'Fotos/IMG_1.jpg': sha(a),
    'Fotos/IMG_2.jpg': sha(b),
    'Fotos/viagem.jpg': sha(c),
    'Fotos/IMG_8.jpg': sha(other),
    'Fotos/IMG_7.jpg': sha(u1),
    'Fotos/IMG_8_1.jpg': sha(u2),
    'Antigo/IMG_1.jpg': sha(a),
    'Antigo/IMG_2.jpg': sha(b),
    'Antigo/IMG-WA0003.jpg': sha(c),
  };
  final afterClean = {
    for (final e in afterMove.entries)
      if (!e.key.startsWith('Antigo/')) e.key: e.value,
  };

  for (final point in [
    'move.after_publishing_commit:1',
    'move.after_move:1',
    'move.after_move:2',
    'move.after_published_commit:1',
  ]) {
    test(
      'passo 1 (mover os únicos) morto em $point: recupera 3× sem efeito, termina sem perder nem duplicar',
      () async {
        final temp = await createTestTemp();
        final (home, hd, bin, before) = await setUp(temp);
        await runUntilCrash(home, bin.path, ['merge', 'move', ...mergeArgs], point);
        expect(files(bin), isEmpty, reason: 'o passo 1 nunca manda nada para a Lixeira');
        await recoverThreeTimes(home, hd, bin, before);
        final op = operation(home, 'reorganize_move');
        final r = await run(home, bin.path, ['reorg', 'resume', op]);
        expect(r.stdout as String, contains('REORG $op reorganize_move completed'), reason: '${r.stdout}${r.stderr}');
        expect(files(hd), afterMove);
        expectNothingLostOrDuplicated(hd, bin, before);
      },
    );
  }

  for (final point in [
    'dedupe.after_publishing_commit:2',
    'dedupe.after_recycle:1',
    'dedupe.after_recycle:3',
    'dedupe.after_published_commit:2',
  ]) {
    test(
      'passo 2 (repetidos para a Lixeira) morto em $point: recupera 3×, termina; a cópia que fica nunca sai',
      () async {
        final temp = await createTestTemp();
        final (home, hd, bin, before) = await setUp(temp);
        final move = await run(home, bin.path, ['merge', 'move', ...mergeArgs]);
        expect(move.stdout as String, contains('completed'), reason: '${move.stdout}${move.stderr}');
        expect(files(hd), afterMove);
        await runUntilCrash(home, bin.path, ['merge', 'clean', ...mergeArgs], point);
        await recoverThreeTimes(home, hd, bin, before);
        final op = operation(home, 'dedupe_trash');
        final r = await run(home, bin.path, ['dedupe', 'resume', op]);
        expect(
          r.stdout as String,
          contains('DEDUPE $op completed lixeira=3 ficaram=0'),
          reason: '${r.stdout}${r.stderr}',
        );
        expect(files(hd), afterClean, reason: 'só os repetidos de "Antigo" saíram; as cópias de "Fotos" ficaram');
        expect(files(bin).values.toList()..sort(), [sha(a), sha(b), sha(c)]..sort());
        expectNothingLostOrDuplicated(hd, bin, before);
      },
    );
  }
}
