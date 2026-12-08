import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

/// A CLI compilada para os testes que rodam o programa de verdade (falha por
/// kill, celular, verificação…).
///
/// Com `FOTOATLAS_TEST_CLI` (o `.exe` compilado **uma vez, antes** da suíte,
/// pela CI e pelo `tools\scripts\test-all.ps1`) ela é reaproveitada: são 6
/// compilações (e 6 executáveis novos para o antivírus conferir) a menos
/// durante a suíte. Não é a correção do travamento de ~40 s do run
/// 47930957848, que veio da lentidão da máquina inteira: ver ADR 0007,
/// atualização de 2026-12-08.
///
/// Sem a variável (rodada avulsa de um arquivo), compila numa pasta
/// temporária própria, como antes. Devolve o `.exe` e a pasta a apagar no fim
/// (`null` quando reaproveitou).
Future<(String, Directory?)> testCli(String prefix) async {
  final prebuilt = Platform.environment['FOTOATLAS_TEST_CLI'];
  if (prebuilt != null && prebuilt.isNotEmpty) {
    expect(File(prebuilt).existsSync(), isTrue, reason: 'FOTOATLAS_TEST_CLI aponta para "$prebuilt", que não existe');
    return (prebuilt, null);
  }
  final buildDir = await Directory.systemTemp.createTemp(prefix);
  final r = await Process.run(Platform.resolvedExecutable, [
    'build',
    'cli',
    '-t',
    'bin/fotoatlas_cli.dart',
    '-o',
    buildDir.path,
  ]);
  expect(r.exitCode, 0, reason: '${r.stdout}\n${r.stderr}');
  return (p.join(buildDir.path, 'bundle', 'bin', 'fotoatlas_cli.exe'), buildDir);
}
