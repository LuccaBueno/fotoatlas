import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fotoatlas_core/fotoatlas_core.dart';
import 'package:path/path.dart' as p;

import 'support/demo_world.dart';

/// Item b do `docs\roteiro-teste-fase-10.md` (Copiar um HD para outro HD, 2ª
/// cópia), automático: o app de verdade, a demonstração e capturas de tela.
void main() {
  testWidgets('b: 2ª cópia — mesmo disco bloqueado, só o que falta com as mesmas pastas, nada do HD 2 muda, '
      '"fora de casa" no fim e a 2ª rodada não copia nada', (tester) async {
    final w = (await tester.runAsync(() => DemoWorld.open(tester, [DemoWorld.saude, DemoWorld.hd2])))!;
    final origin = w.sourceIds[DemoWorld.saudeHd]!;
    final sameDisk = w.sourceIds[DemoWorld.saudePc]!;
    final hd2 = w.sourceIds[DemoWorld.hd2]!;
    final hd2Dir = Directory(p.join(w.temp.path, 'hd2'));
    final onlyThere = File(p.join(hd2Dir.path, 'Só no HD 2', 'IMG_9001.JPG'));
    final onlyThereBytes = (await tester.runAsync(onlyThere.readAsBytes))!;
    ListTile tile(String key) => tester.widget<ListTile>(find.byKey(ValueKey(key)));
    bool checked(String key) =>
        tester.widget<Icon>(find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(Icon)).first).icon ==
        Icons.check_box;
    Future<void> tapVisible(Finder f, [int ms = 500]) async {
      await tester.ensureVisible(f);
      await settle(tester, 200);
      await tapAndSettle(tester, f, ms);
    }

    await pumpDemoApp(tester, w);
    await tapAndSettle(tester, find.text('Início').first);
    final next = find.byKey(const ValueKey('backup-next'));
    // Uma opção da 1ª tela do passo 1; as pastas da demonstração ficam em "Outros lugares (avançado)".
    Future<void> chooseHd(String id) async {
      final option = find.byKey(ValueKey('pb-hd-$id'));
      if (option.evaluate().isEmpty) await tapVisible(find.byKey(const ValueKey('pb-hd-advanced')));
      await tapVisible(option);
    }

    // b.1: "Copiar um HD para outro HD" abre o assistente nessa opção (sem celulares).
    await tapVisible(find.byKey(const ValueKey('home-mirror')), 800);
    await until(tester, find.byKey(const ValueKey('pb-mirror-help')));
    await shot(tester, 'b1-assistente-2a-copia');

    // b.2: origem e destino no mesmo disco físico: a origem fica em cinza, com o motivo.
    await chooseHd(origin);
    await tapVisible(next, 800);
    expect(find.text('Celular'), findsNothing, reason: 'sem celulares na 2ª cópia');
    expect(find.byKey(ValueKey('pb-origin-$origin')), findsNothing, reason: 'o HD escolhido não aparece');
    expect(tile('pb-origin-$sameDisk').enabled, isFalse);
    expect(checked('pb-origin-$sameDisk'), isFalse);
    expect(
      tester.widget<Text>(find.byKey(ValueKey('pb-origin-$sameDisk-note'))).data,
      'No mesmo disco físico do HD do backup',
    );
    await tester.ensureVisible(find.byKey(ValueKey('pb-origin-$sameDisk')));
    await shot(tester, 'b2-mesmo-disco-bloqueado');

    // b.3: origem "HD de backup", destino "HD 2" (outro disco).
    await tapVisible(find.byKey(const ValueKey('backup-back')));
    await chooseHd(hd2);
    await tapVisible(next, 800);
    await tapVisible(find.byKey(ValueKey('pb-origin-$origin')));
    expect(checked('pb-origin-$origin'), isTrue);
    Future<void> goOn(String step) async {
      await untilTrue(tester, () => tester.widget<FilledButton>(next).onPressed != null, seconds: 60);
      if (tester.widget<FilledButton>(next).onPressed == null) await shot(tester, 'FALHA-b-$step');
      expect(tester.widget<FilledButton>(next).onPressed, isNotNull, reason: step);
      await tapVisible(next, 800);
    }

    await goOn('passo 1');
    await goOn('passo 2');
    final read = find.byKey(ValueKey('pb-scan-$origin'));
    await until(tester, read);
    await tapVisible(read, 800);
    await goOn('passo 3');
    await until(tester, find.byKey(const ValueKey('pb-compare-result')), seconds: 60);
    await goOn('passo 4');

    // b.4: passo 5 — as mesmas pastas, a partir da raiz do HD 2.
    final folder = find.byKey(ValueKey('pb-folder-$origin'));
    await until(tester, folder);
    expect(tester.widget<TextField>(folder).controller!.text, r'Saúde do backup\HD de backup');
    await shot(tester, 'b4-mesmas-pastas');
    await goOn('passo 5');

    // b.5: passo 6 — o que só está no HD 2 fica; nada é substituído.
    final onlyDest = find.byKey(const ValueKey('pb-mirror-only-dest'));
    await until(tester, onlyDest);
    expect(tester.widget<Text>(onlyDest).data, startsWith('Só no HD "HD 2": 1 arquivo — fica como está'));
    await shot(tester, 'b5-previa-so-no-hd2');
    await tapVisible(next, 800);
    await until(tester, find.textContaining('Pronto: 5 arquivos copiados e conferidos'), seconds: 120);

    // b.6: oferta de marcar o HD 2 como guardado fora de casa.
    final mark = find.byKey(const ValueKey('pb-mark-offsite'));
    await until(tester, mark);
    await tapVisible(mark, 800);
    await until(tester, find.byKey(const ValueKey('pb-offsite-done')));
    await shot(tester, 'b6-pronto-fora-de-casa');
    expect(
      await tester.runAsync(() async => (await w.core.sources.list()).firstWhere((s) => s.id == hd2).place),
      SourcePlace.offsite,
    );

    // No disco: as 5 fotos nas mesmas pastas, iguais; o que já estava no HD 2, intocado.
    await tester.runAsync(() async {
      final src = Directory(w.path(DemoWorld.saudeHd));
      final base = p.join(hd2Dir.path, 'Saúde do backup', 'HD de backup');
      final files = src.listSync(recursive: true).whereType<File>().toList();
      expect(files, hasLength(5));
      for (final f in files) {
        final copy = File(p.join(base, p.relative(f.path, from: src.path)));
        expect(copy.readAsBytesSync(), f.readAsBytesSync(), reason: copy.path);
      }
      expect(onlyThere.readAsBytesSync(), onlyThereBytes);
      // 2ª rodada: nada falta.
      final missing = await w.core.compare.missingContentIds(Scope([ScopeEntry(origin)]), Scope([ScopeEntry(hd2)]));
      expect(missing, isEmpty);
    });
  }, timeout: const Timeout(Duration(minutes: 4)));
}
