import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fotoatlas/app/backend.dart';
import 'package:fotoatlas/app/dedupe_backend.dart';
import 'package:fotoatlas/app/library_backend.dart';
import 'package:fotoatlas/app/providers.dart';
import 'package:fotoatlas/app/shell.dart';
import 'package:fotoatlas/app/similar_backend.dart';
import 'package:fotoatlas/app/theme.dart';
import 'package:fotoatlas/features/library/library_strings.dart';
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

/// O core de verdade, com um escaneamento "em andamento" na fonte [scanning]
/// (a tela não sabe a diferença; o teste não depende do tempo de um scan real).
class _ScanningBackend extends CoreBackend {
  _ScanningBackend(super.core, this.scanning);
  final String scanning;

  @override
  Map<int, ScanProgress> get runningScans => {
    99: ScanProgress(
      scanId: 99,
      sourceId: scanning,
      status: 'running',
      dirsDone: 1,
      dirsPending: 3,
      filesSeen: 0,
      bytesSeen: 0,
      errorCount: 0,
    ),
  };
}

Future<void> _until(WidgetTester tester, bool Function() done, {int max = 150}) async {
  for (var i = 0; i < max && !done(); i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  test('textos do filtro Tipo e do Dispositivo escaneando', () {
    expect(mediaTypeCount('raw', 2), '2 arquivos RAW');
    expect(mediaTypeCount('raw', 1), '1 arquivo RAW');
    expect(mediaTypeCount('video', 2), '2 vídeos');
    expect(mediaTypeCount('video', 0), '0 vídeos');
    expect(mediaTypeCount('photo', 1), '1 foto');
    expect(mediaTypeCount('photo', 3), '3 fotos');
    expect(sourceCountLabel(0, scanning: true), 'escaneando…');
    expect(sourceCountLabel(12, scanning: true), '12 fotos e vídeos · escaneando…');
    expect(sourceCountLabel(0, scanning: false), '0 fotos e vídeos');
  });

  testWidgets('seleção com RAW+JPEG conta os arquivos do grupo e se atualiza depois da cópia; '
      'filtros Tipo e Dispositivo com os textos certos', (tester) async {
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
    late Directory vol;
    late String viagens;
    final primary = <int>[];
    final files = <String, List<int>>{};
    await tester.runAsync(() async {
      vol = Directory(p.join(temp.path, 'vol'))..createSync();
      var n = 0;
      for (final (stamp, at) in [
        ('20240501_140312', DateTime(2024, 5, 1, 14, 3, 12)),
        ('20240502_090000', DateTime(2024, 5, 2, 9)),
      ]) {
        for (final ext in ['JPG', 'DNG']) {
          final bytes = jpegWithExif(ExifSpec(dateTimeOriginal: at, uniqueId: 'sel-${n++}', color: n));
          files['IMG_$stamp.$ext'] = bytes;
          File(p.join(vol.path, 'Camera', 'IMG_$stamp.$ext'))
            ..parent.createSync(recursive: true)
            ..writeAsBytesSync(bytes);
        }
      }
      Directory(p.join(vol.path, 'Viagens')).createSync();
      final fake = _Volume(vol.path);
      core = opened = await FotoAtlasCore.open(
        paths: CorePaths(dataDir: p.join(temp.path, 'home'), localDir: p.join(temp.path, 'local')),
        volumes: fake,
        pathResolver: fake,
        useHelper: false,
        tools: ExternalTools.none,
      );
      final id = (await core.sources.addPath(p.join(vol.path, 'Camera'), name: 'Camera')).sourceId;
      viagens = (await core.sources.addPath(p.join(vol.path, 'Viagens'), name: 'Viagens (mapa)')).sourceId;
      await core.scans.wait(await core.scans.start(id));
      await core.hashes.start();
      await core.hashes.waitIdle();
      await core.metadata.start();
      await core.settleDates();
      final items = await core.items.all();
      expect(items, hasLength(2), reason: 'dois RAW+JPEG');
      primary.addAll([for (final i in items) i.primaryContentId]);
    });

    tester.view
      ..physicalSize = const Size(1600, 1000)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          backendProvider.overrideWithValue(_ScanningBackend(core, viagens)),
          libraryBackendProvider.overrideWithValue(CoreLibraryBackend(core)),
          similarBackendProvider.overrideWithValue(CoreSimilarBackend(core)),
          dedupeBackendProvider.overrideWithValue(CoreDedupeBackend(core)),
        ],
        child: MaterialApp(theme: AppTheme.light(), home: const AppShell()),
      ),
    );
    await _until(tester, () => find.text('Biblioteca').evaluate().isNotEmpty);
    await tester.tap(find.text('Biblioteca').first);
    final tiles = [for (final id in primary) find.byKey(ValueKey('tile-$id'))];
    await _until(tester, () => tiles.every((t) => t.evaluate().isNotEmpty));
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(milliseconds: 100));
    }

    // 8. Tipo: "2 fotos", "2 arquivos RAW", "0 vídeos" (antes: "2 fotos e vídeos" em todos).
    await tester.tap(find.byKey(const ValueKey('chip-type')));
    await _until(tester, () => find.text('2 arquivos RAW').evaluate().isNotEmpty);
    expect(find.text('2 fotos'), findsOneWidget);
    expect(find.text('2 arquivos RAW'), findsOneWidget);
    expect(find.text('0 vídeos'), findsOneWidget);
    expect(find.textContaining('fotos e vídeos'), findsNothing);
    await tester.tap(find.text('Cancelar'));
    await _until(tester, () => find.byType(AlertDialog).evaluate().isEmpty);

    // 10. Dispositivo escaneando: "escaneando…" no lugar do 0.
    await tester.tap(find.byKey(const ValueKey('chip-source')));
    await _until(tester, () => find.text('escaneando…').evaluate().isNotEmpty);
    expect(find.text('escaneando…'), findsOneWidget);
    expect(find.text('0 fotos e vídeos'), findsNothing);
    await tester.tap(find.text('Cancelar'));
    await _until(tester, () => find.byType(AlertDialog).evaluate().isEmpty);

    // 9. Os dois itens marcados: 4 arquivos (os do grupo), 4 sem backup.
    await tester.tap(tiles[0]);
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.tap(tiles[1]);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    final summary = find.byKey(const ValueKey('selection-summary'));
    String text() => tester.widget<Text>(summary).data!;
    await _until(tester, () => summary.evaluate().isNotEmpty && text().contains('arquivos'));
    expect(text(), startsWith('2 itens · '));
    expect(text(), endsWith(' · 4 arquivos'), reason: 'antes: 2 arquivos (só as fotos principais)');
    expect(find.text('4 arquivos sem backup (só em 1 lugar)'), findsOneWidget);

    // Depois da cópia (aqui: as cópias aparecem num disco escaneado), o rodapé
    // se atualiza sozinho, sem desmarcar e marcar de novo.
    await tester.runAsync(() async {
      for (final MapEntry(:key, :value) in files.entries) {
        File(p.join(vol.path, 'Backup', key))
          ..parent.createSync(recursive: true)
          ..writeAsBytesSync(value);
      }
      final backup = (await core.sources.addPath(p.join(vol.path, 'Backup'), name: 'Backup')).sourceId;
      await core.scans.wait(await core.scans.start(backup));
      await core.hashes.start();
      await core.hashes.waitIdle();
    });
    final noBackup = find.textContaining('sem backup');
    await _until(tester, () => noBackup.evaluate().isEmpty);
    expect(noBackup, findsNothing, reason: 'antes: o "sem backup" continuava depois da cópia');
    expect(find.text('4 arquivos com cópia conferida'), findsOneWidget);
    // 5 (beta.10): continua "4 arquivos", o que o "Copiar para…" leva (a
    // beta.9 dizia 8: os 4 da origem + as 4 cópias), e as cópias que já
    // existem viram uma frase à parte.
    expect(text(), endsWith(' · 4 arquivos'));
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('selection-copies'))).data,
      'cada um já tem cópia conferida em outro lugar',
    );

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });
}
