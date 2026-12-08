@TestOn('windows')
library;

import 'package:fotoatlas_core/fotoatlas_core.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  // Só o caminho que o Windows informa: nada dentro das pastas é lido.
  test('Imagens, Downloads e Área de Trabalho: caminhos absolutos e diferentes', () {
    final paths = {for (final f in KnownFolder.values) f: knownFolderPath(f)};
    for (final MapEntry(:key, :value) in paths.entries) {
      expect(value, isNotNull, reason: key.name);
      expect(p.isAbsolute(value!), isTrue, reason: key.name);
    }
    expect(paths.values.toSet(), hasLength(KnownFolder.values.length));
  });
}
