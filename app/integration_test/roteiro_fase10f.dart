import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fotoatlas/features/releasable/releasable_ui.dart';
import 'package:path/path.dart' as p;

import 'support/demo_world.dart';

/// Item f do `docs\roteiro-teste-fase-10.md` (pastas parecidas e juntar em dois
/// passos), automático: o app de verdade, a demonstração e capturas.
void main() {
  testWidgets('f: pastas parecidas — prévia completa e CSV, passo 1 (mover únicos) confirmado sozinho, passo 2 '
      '(Lixeira) só depois, em outra tela, nada marcado; a cópia que fica nunca sai', (tester) async {
    final w = (await tester.runAsync(() => DemoWorld.open(tester, [DemoWorld.parecidas2])))!;
    final src = w.sourceIds[DemoWorld.parecidas2]!;
    final root = w.path(DemoWorld.parecidas2);
    final csvPath = p.join(w.temp.path, 'previa.csv');
    final bin = Directory(p.join(w.temp.path, 'fotoatlas_test_lixeira'));
    File f(String rel) => File(p.join(root, rel));
    final keep = (await tester.runAsync(() async => f('Fotos/viagem.JPG').readAsBytesSync()))!;
    String text(Finder x) => tester.widget<Text>(x).data!;
    bool enabled(String key) {
      final b = tester.widget<ButtonStyleButton>(find.byKey(ValueKey(key)));
      return b.onPressed != null;
    }

    Future<void> tapVisible(Finder x, [int ms = 600]) async {
      await tester.ensureVisible(x);
      await settle(tester, 200);
      await tapAndSettle(tester, x, ms);
    }

    await pumpDemoApp(tester, w, overrides: [releasableSaveLocationProvider.overrideWithValue((_) async => csvPath)]);
    await tapAndSettle(tester, find.text('Dispositivos').first, 800);
    await tapVisible(find.byKey(ValueKey('more-$src')));
    await tapAndSettle(tester, find.byKey(ValueKey('merge-open-$src')), 1000);
    // f.1: o par achado (só leitura).
    await until(tester, find.byKey(const ValueKey('merge-pair-0')));
    expect(find.textContaining('iguais 3'), findsOneWidget);
    await shot(tester, 'f1-pastas-parecidas');

    // f.2: "Juntar em Fotos": prévia completa (únicos com origem → destino, repetidos com a cópia que fica).
    await tapAndSettle(tester, find.byKey(const ValueKey('merge-into-a-0')), 1000);
    final unique = find.byKey(const ValueKey('merge-unique-summary'));
    await until(tester, unique);
    expect(text(unique), startsWith('Passo 1: 2 arquivos únicos'));
    expect(text(unique), contains('(1 com sufixo, por nome igual)'));
    expect(
      text(find.byKey(const ValueKey('merge-repeated-summary'))),
      startsWith('Passo 2 (depois, separado): 3 repetidos'),
    );
    expect(find.textContaining(r'WhatsApp antigo\IMG_0009.JPG  →  Fotos\IMG_0009_1.JPG'), findsOneWidget);
    expect(enabled('merge-clean'), isFalse, reason: 'o passo 2 só depois do passo 1');
    await tapAndSettle(tester, find.byKey(const ValueKey('merge-export')), 1000);
    expect(
      (await tester.runAsync(() => File(csvPath).readAsString()))!,
      contains('2;repetido;WhatsApp antigo/IMG-WA0003.JPG;Fotos/viagem.JPG'),
    );
    await shot(tester, 'f2-previa-completa');

    // f.3: passo 1 com a confirmação própria; nada vai para a Lixeira.
    await tapAndSettle(tester, find.byKey(const ValueKey('merge-move')), 800);
    await shot(tester, 'f3-confirmar-passo-1');
    await tapAndSettle(tester, find.byKey(const ValueKey('merge-move-confirm')), 1000);
    final status = find.byKey(const ValueKey('merge-move-status'));
    await untilTrue(
      tester,
      () => status.evaluate().isNotEmpty && text(status).startsWith('Passo 1 terminado'),
      seconds: 60,
    );
    expect(text(status), startsWith('Passo 1 terminado: 2 arquivos movidos'));
    await tester.runAsync(() async {
      expect(f('Fotos/IMG_0009_1.JPG').existsSync(), isTrue);
      expect(f('Fotos/IMG_0010.JPG').existsSync(), isTrue);
      expect(f('WhatsApp antigo/IMG_0010.JPG').existsSync(), isFalse);
      expect(f('WhatsApp antigo/IMG_0001.JPG').existsSync(), isTrue, reason: 'o passo 1 não mexe nos repetidos');
      expect(bin.existsSync() ? bin.listSync() : const [], isEmpty);
    });
    await untilTrue(tester, () => enabled('merge-clean'));
    await shot(tester, 'f3-passo-1-terminado');

    // f.4: passo 2 numa tela própria: nada marcado; prévia; confirmação.
    await tapAndSettle(tester, find.byKey(const ValueKey('merge-clean')), 1000);
    await until(tester, find.byKey(const ValueKey('merge-pick-all')));
    expect(enabled('merge-clean-preview-btn'), isFalse, reason: 'nada vem marcado');
    await tapAndSettle(tester, find.byKey(const ValueKey('merge-pick-all')));
    await tapAndSettle(tester, find.byKey(const ValueKey('merge-clean-preview-btn')), 1000);
    final preview = find.byKey(const ValueKey('merge-clean-preview'));
    await until(tester, preview);
    expect(text(preview), startsWith('Prévia: 3 arquivos vão para a Lixeira'));
    await shot(tester, 'f4-passo-2-previa');
    await tapAndSettle(tester, find.byKey(const ValueKey('merge-clean-start')), 800);
    await tapAndSettle(tester, find.byKey(const ValueKey('merge-clean-confirm')), 1000);
    await until(tester, find.byKey(const ValueKey('merge-clean-started')));
    await tester.runAsync(() => w.core.dedupe.waitIdle());
    await tester.runAsync(() async {
      for (final n in ['IMG_0001.JPG', 'IMG_0002.JPG', 'IMG-WA0003.JPG']) {
        expect(f('WhatsApp antigo/$n').existsSync(), isFalse, reason: n);
      }
      expect(f('WhatsApp antigo/leia.txt').existsSync(), isTrue, reason: 'não é foto: fica');
      expect(f('Fotos/viagem.JPG').readAsBytesSync(), keep, reason: 'a cópia que fica');
      expect(bin.listSync().whereType<File>(), hasLength(3));
    });
    await shot(tester, 'f4-passo-2-iniciado');
  }, timeout: const Timeout(Duration(minutes: 4)));
}
