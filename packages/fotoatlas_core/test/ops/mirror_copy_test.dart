import 'dart:io';

import 'package:fotoatlas_core/fotoatlas_core.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/test_core.dart';
import 'copy_test.dart' show bytes;

/// "Copiar um HD para outro HD (2ª cópia)" (Fase 10.2, ADR 0031): o assistente
/// pede ao planejador "o que falta", com as pastas da origem a partir da raiz
/// do destino. Aqui, o mesmo pedido com a cópia segura de verdade.
void main() {
  test('2ª cópia: só o que falta, mesma estrutura, repetido uma vez, nome igual ganha _1, nada do destino muda; '
      'a 2ª rodada não copia nada', () async {
    final env = await TestEnv.open();
    final hd1 = env.addVolume('HD1', diskSerial: 'DISCO-1');
    final hd2 = env.addVolume('HD2', diskSerial: 'DISCO-2', mount: r'F:\');
    env
      ..write('Viagens/2024/IMG_1.jpg', bytes(1, 3000), volume: hd1)
      ..write('Viagens/2024/IMG_2.jpg', bytes(2, 3100), volume: hd1)
      // Repetido na origem (mesmo conteúdo em outra pasta): copiado uma vez.
      ..write('Bagunça/IMG_2 (1).jpg', bytes(2, 3100), volume: hd1)
      ..write('Família/IMG_3.jpg', bytes(3, 3200), volume: hd1)
      // Já no HD 2, em outra pasta: não é copiado de novo.
      ..write('Antigas/foto.jpg', bytes(1, 3000), volume: hd2)
      // Mesmo caminho e nome, conteúdo diferente: não é substituído.
      ..write('Família/IMG_3.jpg', bytes(9, 3300), volume: hd2)
      // Só no HD 2: fica como está.
      ..write('Só aqui/IMG_9.jpg', bytes(8, 2000), volume: hd2);
    final origin = (await env.core.sources.addPath(hd1.path, name: 'HD1')).sourceId;
    final dest = (await env.core.sources.addPath(hd2.path, name: 'HD2')).sourceId;
    await env.scan(origin);
    await env.scan(dest);
    await env.hashAll();
    final before = {
      for (final f in hd2.listSync(recursive: true).whereType<File>())
        p.relative(f.path, from: hd2.path): f.readAsBytesSync(),
    };

    Future<CopyPreview> plan() async => env.core.copies.preview(
      CopyRequest(
        contentIds: await env.core.compare.missingContentIds(Scope([ScopeEntry(origin)]), Scope([ScopeEntry(dest)])),
        destSourceId: dest,
        // O HD inteiro de origem → a raiz do HD de destino.
        template: FolderTemplate.original.pattern,
        preferSourceIds: [origin],
        origin: 'backup',
      ),
    );

    final preview = await plan();
    expect(preview.items, hasLength(2), reason: 'IMG_2 (uma vez) e IMG_3; IMG_1 já está no HD 2');
    expect(preview.renamedForConflict, 1, reason: 'Família/IMG_3.jpg já existe com outro conteúdo');
    final id = await env.core.copies.start(preview);
    await env.core.copies.waitIdle();
    expect((await env.core.copies.view(id))!.status, OpStatus.completed);

    // O que já estava no HD 2 continua igual, byte a byte.
    for (final MapEntry(:key, :value) in before.entries) {
      expect(File(p.join(hd2.path, key)).readAsBytesSync(), value, reason: '$key intocado');
    }
    final copied = {
      for (final f in hd2.listSync(recursive: true).whereType<File>())
        if (!before.containsKey(p.relative(f.path, from: hd2.path)))
          p.relative(f.path, from: hd2.path).replaceAll(r'\', '/'),
    }..removeWhere((r) => r.startsWith('.fotoatlas-tmp'));
    // Mesma estrutura; o repetido foi copiado uma vez (por um dos dois caminhos).
    expect(copied, hasLength(2));
    expect(copied.where((r) => r == 'Família/IMG_3_1.jpg'), hasLength(1));
    expect(copied.where((r) => r == 'Viagens/2024/IMG_2.jpg' || r == 'Bagunça/IMG_2 (1).jpg'), hasLength(1));
    expect(File(p.join(hd2.path, 'Família', 'IMG_3_1.jpg')).readAsBytesSync(), bytes(3, 3200));

    // 2ª rodada: nada a copiar.
    expect((await plan()).items, isEmpty);
  });
}
