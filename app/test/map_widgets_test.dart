import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fotoatlas/features/library/details_panel.dart';
import 'package:fotoatlas/features/library/library_map.dart';
import 'package:fotoatlas/features/settings/settings_page.dart';
import 'package:fotoatlas/main.dart';
import 'package:fotoatlas_core/fotoatlas_core.dart';
import 'package:fotoatlas_fixtures/media_fixtures.dart';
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

Future<void> _until(WidgetTester tester, bool Function() done, {int max = 100}) async {
  for (var i = 0; i < max && !done(); i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await _until(tester, () => finder.evaluate().isNotEmpty);
  await tester.pump(const Duration(milliseconds: 100));
  await tester.tap(finder.first);
  await tester.pump();
}

void main() {
  testWidgets('Mapa: pontos sem internet, detalhes, filtro pela área e mapa online só com confirmação', (tester) async {
    final temp = (await tester.runAsync(() => Directory.systemTemp.createTemp('fotoatlas_app_test_')))!;
    FotoAtlasCore? opened;
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 5));
      await tester.runAsync(() async {
        await opened?.close();
        await deleteTestDir(temp);
      });
    });
    late FotoAtlasCore core;
    final ids = <String, int>{};
    const places = {'rio1.jpg': (-22.90, -43.20), 'rio2.jpg': (-22.91, -43.18), 'lisboa.jpg': (38.72, -9.14)};
    await tester.runAsync(() async {
      final vol = Directory(p.join(temp.path, 'vol'))..createSync();
      var n = 0;
      for (final name in [...places.keys, 'semlocal.jpg']) {
        File(p.join(vol.path, 'Fotos', name))
          ..parent.createSync(recursive: true)
          ..writeAsBytesSync(baseJpeg(++n))
          ..setLastModifiedSync(DateTime.utc(2024, 5, n, 12));
      }
      final fake = _Volume(vol.path);
      core = opened = await FotoAtlasCore.open(
        paths: CorePaths(dataDir: p.join(temp.path, 'home'), localDir: p.join(temp.path, 'local')),
        volumes: fake,
        pathResolver: fake,
        useHelper: false,
        tools: ExternalTools.none,
      );
      final id = (await core.sources.addPath(p.join(vol.path, 'Fotos'), name: 'Fotos')).sourceId;
      await core.scans.wait(await core.scans.start(id));
      await core.hashes.start();
      await core.hashes.waitIdle();
      await core.metadata.start();
      await core.settleDates();
      final db = core.catalog.db;
      for (final name in [...places.keys, 'semlocal.jpg']) {
        // Nomes fixos do teste: dá para pôr direto no SQL.
        ids[name] = (await db.customSelect("SELECT content_id FROM file_instances WHERE name = '$name'").getSingle())
            .read<int>('content_id');
      }
      for (final MapEntry(key: name, value: (lat, lon)) in places.entries) {
        await db.customStatement('UPDATE media_metadata SET lat = ?, lon = ? WHERE content_id = ?', [
          lat,
          lon,
          ids[name],
        ]);
      }
    });

    tester.view
      ..physicalSize = const Size(1600, 1000)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(FotoAtlasApp(firstRunGuide: false, openCore: () async => core));
    await _until(tester, () => find.text('Biblioteca').evaluate().isNotEmpty);
    await tester.tap(find.text('Biblioteca').first);
    await _until(tester, () => find.byKey(const ValueKey('tile-1')).evaluate().isNotEmpty);
    await _tap(tester, find.text('Mapa'));

    final summary = find.byKey(const ValueKey('map-summary'));
    await _until(tester, () => summary.evaluate().isNotEmpty && !tester.widget<Text>(summary).data!.contains('…'));
    expect(tester.widget<Text>(summary).data, '3 fotos e vídeos com local · 1 sem local (não aparecem)');
    expect(find.byKey(const ValueKey('map-offline-note')), findsOneWidget, reason: 'padrão: sem internet');
    expect(find.byKey(const ValueKey('map-attribution')), findsNothing);
    // Contornos embutidos carregados (o mapa não fica em branco sem internet).
    await _until(tester, () => find.byKey(ValueKey('map-cluster-${ids['lisboa.jpg']}')).evaluate().isNotEmpty);

    // Lisboa sozinha: abre os detalhes.
    await _tap(tester, find.byKey(ValueKey('map-cluster-${ids['lisboa.jpg']}')));
    await _until(tester, () => find.byType(DetailsPanel).evaluate().isNotEmpty);
    expect(find.byType(DetailsPanel), findsOneWidget);

    // As duas do Rio aproximam até se separar.
    await _tap(tester, find.byKey(const ValueKey('map-fit')));
    Finder rio(String name) => find.byKey(ValueKey('map-cluster-${ids[name]}'));
    bool both() => rio('rio1.jpg').evaluate().isNotEmpty && rio('rio2.jpg').evaluate().isNotEmpty;
    for (var i = 0; i < 12 && !both(); i++) {
      await _tap(tester, rio('rio1.jpg').evaluate().isNotEmpty ? rio('rio1.jpg') : rio('rio2.jpg'));
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(rio('rio1.jpg'), findsOneWidget);
    expect(rio('rio2.jpg'), findsOneWidget);

    // "Ver as fotos desta área": só as do Rio (Lisboa e a sem local ficam de fora).
    await _tap(tester, find.byKey(const ValueKey('map-filter-area')));
    await _until(tester, () => find.text('2 itens').evaluate().isNotEmpty);
    expect(find.text('2 itens'), findsOneWidget);
    expect(find.text('Área do mapa'), findsOneWidget);

    // Configurações › Mapa: cancelar não liga; confirmar liga e fica guardado.
    await tester.tap(find.text('Configurações').first);
    final toggle = find.byKey(const ValueKey('map-online'));
    Future<void> showToggle() async {
      await tester.scrollUntilVisible(
        toggle,
        200,
        scrollable: find.descendant(of: find.byType(SettingsPage), matching: find.byType(Scrollable)).first,
      );
      await tester.pump();
    }

    await _until(tester, () => find.byType(SettingsPage).evaluate().isNotEmpty);
    await showToggle();
    await _tap(tester, toggle);
    await _until(tester, () => find.text('Ligar o mapa online?').evaluate().isNotEmpty);
    expect(
      find.textContaining('Os locais das fotos, os nomes dos arquivos e o catálogo nunca são enviados'),
      findsWidgets,
    );
    await _tap(tester, find.descendant(of: find.byType(AlertDialog), matching: find.text('Cancelar')));
    await _until(tester, () => find.text('Ligar o mapa online?').evaluate().isEmpty);
    await tester.pump(const Duration(milliseconds: 500));
    await showToggle();
    expect(tester.widget<SwitchListTile>(toggle).value, isFalse);
    expect(await tester.runAsync(() => SettingsStore(core.catalog.db).get(MapSettingKeys.online)), isNull);
    await _tap(tester, toggle);
    await _tap(tester, find.byKey(const ValueKey('map-online-confirm')));
    await _until(tester, () => find.byType(AlertDialog).evaluate().isEmpty);
    await tester.pump(const Duration(milliseconds: 500));
    await showToggle();
    await _until(tester, () => tester.widget<SwitchListTile>(toggle).value);
    expect(tester.widget<SwitchListTile>(toggle).value, isTrue);
    expect(await tester.runAsync(() => SettingsStore(core.catalog.db).get(MapSettingKeys.online)), isTrue);
    // Volta a desligar (o teste não faz pedidos à internet).
    await _tap(tester, toggle);
    await _until(tester, () => !tester.widget<SwitchListTile>(toggle).value);
    expect(await tester.runAsync(() => SettingsStore(core.catalog.db).get(MapSettingKeys.online)), isFalse);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('Mapa: recortado na própria área, mundo uma vez só, Fiji agrupada e rodinha centrada no cursor', (
    tester,
  ) async {
    final (core, ids) = await _openWithPlaces(tester, _demoPlaces);
    tester.view
      ..physicalSize = const Size(1600, 1000)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(FotoAtlasApp(firstRunGuide: false, openCore: () async => core));
    await _until(tester, () => find.text('Biblioteca').evaluate().isNotEmpty);
    await tester.tap(find.text('Biblioteca').first);
    await _until(tester, () => find.byKey(const ValueKey('tile-1')).evaluate().isNotEmpty);
    await _tap(tester, find.text('Mapa'));
    await _until(tester, () => _bubbles.evaluate().isNotEmpty);

    // 1. O desenho do mapa fica preso na própria área (antes passava por cima
    // da barra lateral e dos filtros).
    final clip = find.byKey(const ValueKey('map-clip'));
    expect(clip, findsOneWidget);
    expect(
      find.descendant(of: clip, matching: find.byKey(const ValueKey('library-map'))),
      findsOneWidget,
      reason: 'o mapa inteiro (contornos e bolhas) dentro do recorte',
    );
    final area = tester.getRect(clip);

    // 2. Afastar ao máximo mostra o mundo uma vez, preenchendo a largura.
    final state = tester.state<LibraryMapViewState>(find.byType(LibraryMapView));
    for (var i = 0; i < 12; i++) {
      await tester.tap(find.byKey(const ValueKey('map-zoom-out')));
      await tester.pump();
    }
    // O mundo uma vez só: a largura menos a folga dos lados, onde cabe a
    // maior bolha (beta.10; antes era a largura exata e Fiji ficava cortada).
    final minWorld = area.width - 2 * mapEdgeMargin;
    expect(state.world, closeTo(minWorld, 0.5), reason: 'antes: mundo de 256 px repetido 7 vezes');
    final wheel = TestPointer(1, PointerDeviceKind.mouse);
    await tester.sendEventToBinding(wheel.hover(area.center));
    for (var i = 0; i < 5; i++) {
      await tester.sendEventToBinding(wheel.scroll(const Offset(0, 300)));
      await tester.pump();
    }
    expect(state.world, closeTo(minWorld, 0.5), reason: 'a rodinha também para no mundo inteiro');
    _expectAllInside(tester, area, 'zoom mínimo');

    // 2 (beta.10). Arrastar para os lados sem fim: o mundo dá a volta, cada
    // foto continua uma vez só e nenhuma bolha fica cortada.
    final lons = [state.centerLon];
    final count0 = _bubbles.evaluate().length;
    // 8 × 250 px: mais que a largura do mundo, então ele precisa dar a volta.
    for (var i = 0; i < 8; i++) {
      await tester.dragFrom(area.center, const Offset(-250, 0));
      await tester.pump();
      lons.add(state.centerLon);
      expect(_bubbles.evaluate().length, count0, reason: 'arrasto $i: nem some nem repete');
      _expectAllInside(tester, area, 'arrasto $i');
      _expectNoOverlap(tester, 'arrasto $i');
    }
    for (var i = 1; i < lons.length; i++) {
      expect(lons[i], isNot(closeTo(lons[i - 1], 1)), reason: 'arrasto $i: o centro andou (antes ficava preso)');
    }
    expect(
      [for (var i = 1; i < lons.length; i++) (lons[i] - lons[i - 1]).abs() > 180].contains(true),
      isTrue,
      reason: 'passou pela linha de data sem parar: o mundo deu a volta ($lons)',
    );
    await tester.tap(find.byKey(const ValueKey('map-fit')));
    await tester.pump();
    for (var i = 0; i < 12; i++) {
      await tester.tap(find.byKey(const ValueKey('map-zoom-out')));
      await tester.pump();
    }

    // 3 e 4. Cada item uma vez só; as duas de Fiji (uma de cada lado da linha
    // de data) viram um grupo de 2; nenhuma bolha encosta em outra.
    Finder bubble(String name) => find.byKey(ValueKey('map-cluster-${ids[name]}'));
    final fiji = [bubble('fiji_leste.jpg'), bubble('fiji_oeste.jpg')].where((f) => f.evaluate().isNotEmpty).toList();
    expect(fiji, hasLength(1), reason: 'Fiji: um grupo só');
    expect(fiji.single, findsOneWidget, reason: 'sem cópia do outro lado do mapa');
    expect(_bubbleText(tester, fiji.single), '2');
    expect(_bubbles, findsNWidgets(4), reason: 'Brasil 5, Lisboa 2, Tóquio e Fiji 2');
    _expectNoOverlap(tester, 'mundo inteiro');

    // Aproximando Fiji pela rodinha: nunca duas bolhas sobrepostas.
    var at = tester.getCenter(fiji.single);
    await tester.sendEventToBinding(wheel.hover(at));
    bool fijiApart() =>
        bubble('fiji_leste.jpg').evaluate().isNotEmpty && bubble('fiji_oeste.jpg').evaluate().isNotEmpty;
    for (var i = 0; i < 40 && !fijiApart(); i++) {
      await tester.sendEventToBinding(wheel.scroll(const Offset(0, -100)));
      await tester.pump();
      _expectNoOverlap(tester, 'Fiji, passo $i');
    }
    expect(bubble('fiji_leste.jpg'), findsOneWidget, reason: 'mais perto, cada uma sozinha, as duas na tela');
    expect(bubble('fiji_oeste.jpg'), findsOneWidget);

    // 5. A rodinha aproxima centrada no cursor: o Brasil fica sob o mouse e o 5
    // se divide em Rio 3 e São Paulo 2.
    await tester.tap(find.byKey(const ValueKey('map-fit')));
    for (var i = 0; i < 12; i++) {
      await tester.tap(find.byKey(const ValueKey('map-zoom-out')));
      await tester.pump();
    }
    final brasilNames = ['rio1.jpg', 'rio2.jpg', 'rio3.jpg', 'sp1.jpg', 'sp2.jpg'];
    List<Finder> brasil() => [
      for (final n in brasilNames)
        if (bubble(n).evaluate().isNotEmpty) bubble(n),
    ];
    expect(brasil(), hasLength(1));
    expect(_bubbleText(tester, brasil().single), '5');
    at = tester.getCenter(brasil().single);
    await tester.sendEventToBinding(wheel.hover(at));
    var split = <String>[];
    for (var i = 0; i < 40 && split.isEmpty; i++) {
      await tester.sendEventToBinding(wheel.scroll(const Offset(0, -100)));
      await tester.pump();
      _expectNoOverlap(tester, 'Brasil, passo $i');
      final found = brasil();
      // O centro dos 5 (média pesada pelo número de cada grupo) não sai de baixo do cursor.
      var sum = Offset.zero, n = 0;
      for (final f in found) {
        final t = _bubbleText(tester, f);
        final k = t.isEmpty ? 1 : int.parse(t);
        sum += tester.getCenter(f) * k.toDouble();
        n += k;
      }
      expect(n, 5);
      expect((sum / n.toDouble() - at).distance, lessThan(1.5), reason: 'passo $i: o zoom andou para longe do cursor');
      if (found.length > 1) split = [for (final f in found) _bubbleText(tester, f)]..sort();
    }
    expect(split, ['2', '3'], reason: 'Rio 3 e São Paulo 2');
    expect(state.world, greaterThan(area.width * 2), reason: 'a divisão só vem ao aproximar');
    await tester.sendEventToBinding(wheel.removePointer());
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('Mapa: ⛶ escolhe o melhor centro (Japão + Fiji → Pacífico) e enquadra as bolhas inteiras', (
    tester,
  ) async {
    final (core, ids) = await _openWithPlaces(tester, const {
      'toquio.jpg': (35.6586, 139.7454),
      'fiji_leste.jpg': (-16.78, 179.33),
      'fiji_oeste.jpg': (-16.98, -179.88),
    });
    tester.view
      ..physicalSize = const Size(1600, 1000)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(FotoAtlasApp(firstRunGuide: false, openCore: () async => core));
    await _until(tester, () => find.text('Biblioteca').evaluate().isNotEmpty);
    await tester.tap(find.text('Biblioteca').first);
    await _until(tester, () => find.byKey(ValueKey('tile-${ids['toquio.jpg']}')).evaluate().isNotEmpty);
    await _tap(tester, find.text('Mapa'));
    await _until(tester, () => _bubbles.evaluate().isNotEmpty);
    final state = tester.state<LibraryMapViewState>(find.byType(LibraryMapView));
    final area = tester.getRect(find.byKey(const ValueKey('map-clip')));

    // Afasta tudo, arrasta para longe (Europa no centro) e pede ⛶.
    for (var i = 0; i < 12; i++) {
      await tester.tap(find.byKey(const ValueKey('map-zoom-out')));
      await tester.pump();
    }
    await tester.dragFrom(area.center, Offset(state.world / 2.5, 0));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('map-fit')));
    await tester.pump();
    expect(state.centerLon, inInclusiveRange(150, 175), reason: 'centro no Pacífico, entre o Japão e Fiji');
    expect(state.world, greaterThan(area.width), reason: 'aproximou: só os dois lugares');
    _expectAllInside(tester, area, '⛶');
    final tokyo = find.byKey(ValueKey('map-cluster-${ids['toquio.jpg']}'));
    expect(tokyo, findsOneWidget);
    final fiji = [
      for (final n in ['fiji_leste.jpg', 'fiji_oeste.jpg'])
        if (find.byKey(ValueKey('map-cluster-${ids[n]}')).evaluate().isNotEmpty) n,
    ];
    expect(fiji, isNotEmpty, reason: 'Fiji na tela, inteira');
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });
}

/// Toda bolha inteira dentro da área do mapa (nenhuma cortada na borda).
void _expectAllInside(WidgetTester tester, Rect area, String when) {
  for (final e in _bubbles.evaluate()) {
    final r = tester.getRect(find.byWidget(e.widget));
    expect(
      r.left >= area.left - 0.01 && r.right <= area.right + 0.01 && r.top >= area.top - 0.01,
      isTrue,
      reason: '$when: bolha cortada na borda ($r, área $area)',
    );
  }
}

/// Os pontos da demonstração "Viagens (mapa)" (roteiro d), postos direto no
/// catálogo: o teste não depende do ExifTool.
const _demoPlaces = {
  'rio1.jpg': (-22.9519, -43.2105),
  'rio2.jpg': (-22.9522, -43.2110),
  'rio3.jpg': (-22.9711, -43.1822),
  'sp1.jpg': (-23.5614, -46.6559),
  'sp2.jpg': (-23.5630, -46.6543),
  'lisboa1.jpg': (38.6916, -9.2160),
  'lisboa2.jpg': (38.7139, -9.1334),
  'toquio.jpg': (35.6586, 139.7454),
  'fiji_leste.jpg': (-16.78, 179.33),
  'fiji_oeste.jpg': (-16.98, -179.88),
};

Future<(FotoAtlasCore, Map<String, int>)> _openWithPlaces(
  WidgetTester tester,
  Map<String, (double, double)> places,
) async {
  final temp = (await tester.runAsync(() => Directory.systemTemp.createTemp('fotoatlas_app_test_')))!;
  FotoAtlasCore? opened;
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
    await tester.runAsync(() async {
      await opened?.close();
      await deleteTestDir(temp);
    });
  });
  final ids = <String, int>{};
  await tester.runAsync(() async {
    final vol = Directory(p.join(temp.path, 'vol'))..createSync();
    var n = 0;
    for (final name in places.keys) {
      File(p.join(vol.path, 'Fotos', name))
        ..parent.createSync(recursive: true)
        ..writeAsBytesSync(jpegWithExif(ExifSpec(uniqueId: 'mapa-${++n}', color: n)))
        ..setLastModifiedSync(DateTime.utc(2024, 5, n, 12));
    }
    final fake = _Volume(vol.path);
    final core = opened = await FotoAtlasCore.open(
      paths: CorePaths(dataDir: p.join(temp.path, 'home'), localDir: p.join(temp.path, 'local')),
      volumes: fake,
      pathResolver: fake,
      useHelper: false,
      tools: ExternalTools.none,
    );
    final id = (await core.sources.addPath(p.join(vol.path, 'Fotos'), name: 'Fotos')).sourceId;
    await core.scans.wait(await core.scans.start(id));
    await core.hashes.start();
    await core.hashes.waitIdle();
    await core.metadata.start();
    await core.settleDates();
    final db = core.catalog.db;
    for (final MapEntry(key: name, value: (lat, lon)) in places.entries) {
      // Nomes fixos do teste: dá para pôr direto no SQL.
      ids[name] = (await db.customSelect("SELECT content_id FROM file_instances WHERE name = '$name'").getSingle())
          .read<int>('content_id');
      await db.customStatement('UPDATE media_metadata SET lat = ?, lon = ? WHERE content_id = ?', [
        lat,
        lon,
        ids[name],
      ]);
    }
  });
  return (opened!, ids);
}

final _bubbles = find.byWidgetPredicate(
  (w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('map-cluster-'),
);

/// Número escrito na bolha (vazio quando é um item só).
String _bubbleText(WidgetTester tester, Finder bubble) =>
    tester.widget<Text>(find.descendant(of: bubble, matching: find.byType(Text))).data!;

void _expectNoOverlap(WidgetTester tester, String when) {
  final rects = [for (final e in _bubbles.evaluate()) tester.getRect(find.byWidget(e.widget))];
  for (var i = 0; i < rects.length; i++) {
    for (var j = i + 1; j < rects.length; j++) {
      final a = rects[i], b = rects[j];
      final dist = (a.center - b.center).distance;
      expect(dist, greaterThanOrEqualTo(a.width / 2 + b.width / 2 - 0.01), reason: '$when: bolhas sobrepostas');
    }
  }
}
