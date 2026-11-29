import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fotoatlas/features/similar/similar_page.dart';
import 'package:fotoatlas/main.dart';
import 'package:fotoatlas_core/fotoatlas_core.dart';
import 'package:fotoatlas_fixtures/fotoatlas_fixtures.dart';
import 'package:path/path.dart' as p;

import 'support/temp.dart';

class _Volume implements VolumeProvider, PathResolver {
  _Volume(this.root);
  final String root;

  @override
  Future<List<VolumeInfo>> list() async => [
    VolumeInfo(
      guidPath: '$root\\',
      mountPoints: const [r'E:\'],
      label: 'Teste',
      fileSystem: 'NTFS',
      serial: 9,
      totalBytes: 1 << 30,
      freeBytes: 1 << 29,
      driveType: 'fixed',
    ),
  ];

  @override
  ({String mountRoot, String volumeGuid}) resolve(String path) => (mountRoot: '$root\\', volumeGuid: '$root\\');
}

Future<void> _until(WidgetTester tester, bool Function() done, {int max = 150}) async {
  for (var i = 0; i < max && !done(); i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  testWidgets('Parecidas: grupo com nível, comparação lado a lado, tirar do grupo e "Não são parecidas" com Desfazer; '
      'nenhuma foto alterada', (tester) async {
    final temp = (await tester.runAsync(() => Directory.systemTemp.createTemp('fotoatlas_app_test_')))!;
    FotoAtlasCore? opened;
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 11));
      await tester.runAsync(() async {
        await opened?.close();
        await deleteTestDir(temp);
      });
    });
    final files = {
      'praia.jpg': sceneJpeg(1),
      'praia_whatsapp.jpg': sceneJpeg(1, SceneVariant.half),
      'outra.jpg': sceneJpeg(2),
    };
    late FotoAtlasCore core;
    late Directory fotos;
    await tester.runAsync(() async {
      final vol = Directory(p.join(temp.path, 'vol'))..createSync();
      fotos = Directory(p.join(vol.path, 'Fotos'))..createSync();
      for (final MapEntry(:key, :value) in files.entries) {
        File(p.join(fotos.path, key)).writeAsBytesSync(value);
      }
      final fake = _Volume(vol.path);
      core = opened = await FotoAtlasCore.open(
        paths: CorePaths(dataDir: p.join(temp.path, 'home'), localDir: p.join(temp.path, 'local')),
        volumes: fake,
        pathResolver: fake,
        useHelper: false,
        tools: ExternalTools.none,
      );
      final id = (await core.sources.addPath(fotos.path, name: 'Fotos')).sourceId;
      await core.scans.wait(await core.scans.start(id));
      await core.hashes.start();
      await core.hashes.waitIdle();
      await core.similar.start();
    });

    tester.view
      ..physicalSize = const Size(1600, 1000)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(FotoAtlasApp(firstRunGuide: false, openCore: () async => core));
    await _until(tester, () => find.text('Parecidas').evaluate().isNotEmpty);
    await tester.tap(find.text('Parecidas').first);
    await _until(tester, () => find.text('1 grupo sugerido').evaluate().isNotEmpty);
    expect(find.text('1 grupo sugerido'), findsOneWidget);
    expect(find.text('Mesma foto'), findsWidgets);
    expect(find.text('2 fotos'), findsOneWidget);
    expect(find.textContaining('3 de 3 fotos analisadas'), findsOneWidget);

    // Comparação lado a lado.
    await tester.tap(find.text('Comparar lado a lado'));
    await _until(tester, () => find.text('Tirar do grupo').evaluate().length == 2);
    expect(find.byKey(const ValueKey('similar-compare')), findsOneWidget);
    expect(find.text('Referência'), findsOneWidget);
    expect(find.textContaining('Fotos'), findsWidgets, reason: 'onde está cada uma');
    expect(find.text('Copiar para…'), findsOneWidget, reason: 'nada marcado: botão desligado');
    final checkbox = find.byWidgetPredicate(
      (w) =>
          w is Checkbox &&
          w.key is ValueKey<String> &&
          (w.key! as ValueKey<String>).value.startsWith('similar-select-'),
    );
    await tester.tap(checkbox.first);
    await tester.pump();
    expect(find.text('Copiar 1 foto marcada para…'), findsOneWidget);

    // Tirar do grupo: o grupo de 2 acaba e a comparação fecha.
    await tester.tap(find.text('Tirar do grupo').last);
    await _until(tester, () => find.byKey(const ValueKey('similar-compare')).evaluate().isEmpty);
    await _until(tester, () => find.byKey(const ValueKey('similar-empty')).evaluate().isNotEmpty);
    expect(await tester.runAsync(() async => (await core.similar.overview()).dismissedPairs), 1);

    // Desfazer: a sugestão volta.
    await tester.tap(find.text('Desfazer'));
    await _until(tester, () => find.text('1 grupo sugerido').evaluate().isNotEmpty);
    expect(find.text('1 grupo sugerido'), findsOneWidget);

    // "Não são parecidas" pelo cartão.
    await tester.tap(find.text('Não são parecidas'));
    await _until(tester, () => find.byKey(const ValueKey('similar-empty')).evaluate().isNotEmpty);
    expect(find.byKey(const ValueKey('similar-dismissed')), findsOneWidget);
    expect(find.textContaining('Nenhuma foto foi alterada'), findsOneWidget);

    // "Mostrar de novo as descartadas".
    await tester.tap(find.byKey(const ValueKey('similar-restore')));
    await _until(tester, () => find.text('1 grupo sugerido').evaluate().isNotEmpty);
    expect(find.text('1 grupo sugerido'), findsOneWidget);

    // Nenhuma foto foi alterada nem criada na pasta.
    await tester.runAsync(() async {
      expect(fotos.listSync(), hasLength(3));
      for (final MapEntry(:key, :value) in files.entries) {
        expect(File(p.join(fotos.path, key)).readAsBytesSync(), value, reason: '$key intacta');
      }
    });

    // Desmonta aqui: o fechamento dos streams do catálogo agenda um timer.
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 11));
  });

  testWidgets('Parecidas: opções com nome, número e exemplo; "Maior qualidade"; Desfazer visível sobre a comparação', (
    tester,
  ) async {
    final temp = (await tester.runAsync(() => Directory.systemTemp.createTemp('fotoatlas_app_test_')))!;
    FotoAtlasCore? opened;
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 11));
      await tester.runAsync(() async {
        await opened?.close();
        await deleteTestDir(temp);
      });
    });
    final files = {
      'praia.jpg': sceneJpeg(1),
      'praia_whatsapp.jpg': sceneJpeg(1, SceneVariant.half),
      'praia_ruim.jpg': sceneJpeg(1, SceneVariant.lowQuality),
      'outra.jpg': sceneJpeg(2),
    };
    late FotoAtlasCore core;
    late Directory fotos;
    final ids = <String, int>{};
    await tester.runAsync(() async {
      final vol = Directory(p.join(temp.path, 'vol'))..createSync();
      fotos = Directory(p.join(vol.path, 'Fotos'))..createSync();
      for (final MapEntry(:key, :value) in files.entries) {
        File(p.join(fotos.path, key)).writeAsBytesSync(value);
      }
      final fake = _Volume(vol.path);
      core = opened = await FotoAtlasCore.open(
        paths: CorePaths(dataDir: p.join(temp.path, 'home'), localDir: p.join(temp.path, 'local')),
        volumes: fake,
        pathResolver: fake,
        useHelper: false,
        tools: ExternalTools.none,
      );
      final id = (await core.sources.addPath(fotos.path, name: 'Fotos')).sourceId;
      await core.scans.wait(await core.scans.start(id));
      await core.hashes.start();
      await core.hashes.waitIdle();
      await core.similar.start();
      for (final name in files.keys) {
        // Nomes fixos do teste: dá para pôr direto no SQL.
        ids[name] =
            (await core.catalog.db
                    .customSelect("SELECT content_id FROM file_instances WHERE name = '$name'")
                    .getSingle())
                .read<int>('content_id');
      }
    });

    tester.view
      ..physicalSize = const Size(1600, 1000)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(FotoAtlasApp(firstRunGuide: false, openCore: () async => core));
    await _until(tester, () => find.text('Parecidas').evaluate().isNotEmpty);
    await tester.tap(find.text('Parecidas').first);
    await _until(tester, () => find.text('1 grupo sugerido').evaluate().isNotEmpty);

    // 13. Os botões dizem o que se encontra, com o número de grupos de cada um,
    // e a linha de baixo explica a opção escolhida com um exemplo.
    String text(String key) => tester.widget<Text>(find.byKey(ValueKey(key))).data!;
    await _until(tester, () => text('similar-level-maybe').contains('·'));
    expect(text('similar-level-nearIdentical'), 'Mesma foto (cópias) · 1');
    expect(text('similar-level-high'), 'Mesma cena · 1');
    expect(text('similar-level-maybe'), 'Todas, até as duvidosas · 1');
    expect(find.textContaining('Só quase idênticas'), findsNothing);
    expect(text('similar-level-hint'), contains('fotos em sequência'), reason: 'padrão: Mesma cena');
    expect(text('similar-level-hint'), contains('Ex.:'));
    await tester.tap(find.byKey(const ValueKey('similar-level-nearIdentical')));
    await tester.pump();
    expect(text('similar-level-hint'), contains('WhatsApp'));
    await tester.tap(find.byKey(const ValueKey('similar-level-maybe')));
    await tester.pump();
    expect(text('similar-level-hint'), contains('não tem certeza'));
    await _until(tester, () => find.text('1 grupo sugerido').evaluate().isNotEmpty);
    expect(find.text('Mesma foto'), findsWidgets, reason: 'selo do grupo com o nome novo');

    // 7. "Maior qualidade" só na original (maior resolução; no empate, o maior arquivo).
    await tester.tap(find.text('Comparar lado a lado'));
    await _until(tester, () => find.text('Tirar do grupo').evaluate().length == 3);
    expect(find.text('Maior qualidade'), findsOneWidget);
    expect(find.byKey(ValueKey('similar-best-${ids['praia.jpg']}')), findsOneWidget);

    // 6. Tirar do grupo com a comparação aberta: o aviso com Desfazer aparece
    // dentro dela, por cima (antes ficava escondido atrás do diálogo).
    await tester.tap(find.byKey(ValueKey('similar-remove-${ids['praia_ruim.jpg']}')));
    await _until(tester, () => find.byKey(const ValueKey('similar-removed')).evaluate().isNotEmpty);
    await tester.pump(const Duration(milliseconds: 500));
    final dialog = find.byKey(const ValueKey('similar-compare'));
    expect(dialog, findsOneWidget, reason: 'ainda há 2 fotos: a comparação continua aberta');
    expect(find.descendant(of: dialog, matching: find.byKey(const ValueKey('similar-removed'))), findsOneWidget);
    final undo = find.descendant(of: find.byKey(const ValueKey('similar-removed')), matching: find.text('Desfazer'));
    expect(undo.hitTestable(), findsOneWidget, reason: 'dá para clicar em Desfazer');
    await tester.tap(undo);
    await _until(tester, () => find.byKey(const ValueKey('similar-removed')).evaluate().isEmpty);
    expect(await tester.runAsync(() async => (await core.similar.overview()).dismissedPairs), 0);
    // 3 (beta.10). A janela aberta mostra a foto de volta na hora (antes
    // continuava com 2 até fechar e abrir).
    await _until(tester, () => find.text('Tirar do grupo').evaluate().length == 3);
    expect(find.text('Tirar do grupo'), findsNWidgets(3));
    expect(find.byKey(ValueKey('similar-photo-${ids['praia_ruim.jpg']}')), findsOneWidget);

    // Tirar a de maior qualidade: o selo vai para outra; Desfazer: volta para ela.
    await tester.tap(find.byKey(ValueKey('similar-remove-${ids['praia.jpg']}')));
    await _until(tester, () => find.text('Tirar do grupo').evaluate().length == 2);
    expect(find.byKey(ValueKey('similar-best-${ids['praia.jpg']}')), findsNothing);
    await _until(tester, () => find.byKey(const ValueKey('similar-removed')).evaluate().isNotEmpty);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(
      find.descendant(of: find.byKey(const ValueKey('similar-removed')), matching: find.text('Desfazer')),
    );
    await _until(tester, () => find.text('Tirar do grupo').evaluate().length == 3);
    expect(find.byKey(ValueKey('similar-best-${ids['praia.jpg']}')), findsOneWidget, reason: 'selo recalculado');
    expect(await tester.runAsync(() async => (await core.similar.overview()).dismissedPairs), 0);

    // "Não são parecidas" na comparação: ela fecha e o aviso aparece na tela, clicável.
    await tester.tap(find.byKey(const ValueKey('similar-compare-dismiss')));
    await _until(tester, () => dialog.evaluate().isEmpty);
    await _until(tester, () => find.byKey(const ValueKey('similar-dismissed')).evaluate().isNotEmpty);
    await tester.pump(const Duration(milliseconds: 500));
    expect(
      find
          .descendant(of: find.byKey(const ValueKey('similar-dismissed')), matching: find.text('Desfazer'))
          .hitTestable(),
      findsOneWidget,
    );

    // Nenhuma foto foi alterada nem criada na pasta.
    await tester.runAsync(() async {
      expect(fotos.listSync(), hasLength(4));
      for (final MapEntry(:key, :value) in files.entries) {
        expect(File(p.join(fotos.path, key)).readAsBytesSync(), value, reason: '$key intacta');
      }
    });
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 11));
  });

  test('"Maior qualidade": maior resolução, no empate o maior arquivo; nada quando empatam ou faltam dados', () {
    LibraryItem item(int id, int? w, int? h, int bytes) => LibraryItem(
      contentId: id,
      name: 'f$id.jpg',
      ext: 'jpg',
      mediaType: 'photo',
      sizeBytes: bytes,
      copies: 1,
      backup: BackupState.single,
      width: w,
      height: h,
    );
    expect(bestQualityId({1: item(1, 480, 360, 100), 2: item(2, 240, 180, 900)}), 1, reason: 'resolução primeiro');
    expect(bestQualityId({1: item(1, 480, 360, 100), 2: item(2, 480, 360, 900)}), 2, reason: 'empate: maior arquivo');
    expect(bestQualityId({1: item(1, 480, 360, 100), 2: item(2, 480, 360, 100)}), isNull, reason: 'iguais');
    expect(bestQualityId({1: item(1, 480, 360, 100), 2: null}), isNull, reason: 'faltam os dados de uma');
    expect(bestQualityId({1: item(1, 480, 360, 100)}), isNull, reason: 'uma foto só');
  });

  test('"Maior qualidade" no empate de resolução: a original da câmera, não a editada', () {
    LibraryItem item(int id, String name, int bytes, {int w = 480}) => LibraryItem(
      contentId: id,
      name: name,
      ext: 'jpg',
      mediaType: 'photo',
      sizeBytes: bytes,
      copies: 1,
      backup: BackupState.single,
      width: w,
      height: 360,
    );
    // O caso da demonstração: a editada é maior (14,8 KB) que a original (14,0 KB).
    final original = item(1, 'IMG_0101.jpg', 14000), edited = item(2, 'IMG_0101_editada.jpg', 14800);
    expect(bestQualityId({1: original, 2: edited}), 1);
    expect(bestQualityId({2: edited, 1: original}), 1, reason: 'a ordem não importa');
    expect(bestQualityId({1: original, 2: item(2, 'IMG_E0101.JPG', 20000)}), 1, reason: 'editada do iPhone');
    // Mais resolução continua ganhando, mesmo editada.
    expect(bestQualityId({1: original, 2: item(2, 'IMG_0101_editada.jpg', 9000, w: 960)}), 2);
    // Entre originais, o tamanho desempata; entre editadas, não.
    expect(bestQualityId({1: original, 2: edited, 3: item(3, 'IMG_0102.jpg', 15000)}), 3);
    expect(bestQualityId({2: edited, 3: item(3, 'IMG_0102-edited.jpg', 20000)}), isNull);
  });
}
