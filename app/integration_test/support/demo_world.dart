import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:fotoatlas/app/demo_mode.dart';
import 'package:fotoatlas/features/backup/backup_wizard.dart' show backupShortcutsProvider;
import 'package:fotoatlas/main.dart';
import 'package:fotoatlas_core/fotoatlas_core.dart';
import 'package:fotoatlas_fixtures/fotoatlas_fixtures.dart';
import 'package:path/path.dart' as p;

/// A demonstração do `run-app.ps1 -DemoPersistente`, gerada pelos mesmos
/// geradores (`tools\fixtures`), numa pasta nova do temp do sistema, com o
/// core de verdade (escaneamento, conferência, ExifTool, cópia segura).
///
/// As pastas ficam num "volume" simulado (uma pasta do temp, mostrada com o
/// caminho real, como na demonstração); o `C:\` simulado é outra pasta do temp, marcada como
/// disco do Windows. Nada fora do temp é lido ou gravado.
class DemoWorld {
  DemoWorld._(this.temp, this.vol, this.system, this.core, this.sourceIds);

  final Directory temp;

  /// Raiz do volume simulado (as pastas da demonstração).
  final Directory vol;

  /// Raiz do `C:\` simulado (disco do Windows).
  final Directory system;
  final FotoAtlasCore core;

  /// Nome da pasta da demonstração → id da fonte cadastrada.
  final Map<String, String> sourceIds;

  /// Atalhos Imagens, Downloads e Área de Trabalho do assistente de backup:
  /// pastas vazias do temp, nunca as do usuário.
  List<(String, String)> get shortcuts => [
    for (final name in const ['Imagens', 'Downloads', 'Área de Trabalho']) (name, p.join(temp.path, 'usuario', name)),
  ];

  /// Pastas da demonstração (relativas a [vol]).
  static const viagens = 'Viagens (mapa)';
  static const agrupadas = 'Fotos agrupadas';
  static const parecidas = 'Fotos parecidas';
  static const hd = r'celular\HD';
  static const destinoAgrupadas = 'Destino agrupadas';

  /// Saúde do backup (Fase 10): gera as três pastas e cadastra cada uma (chaves
  /// [saudePc], [saudeHd] e [saudeNuvem] em [sourceIds]).
  static const saude = 'Saúde do backup';
  static const saudePc = r'Saúde do backup\PC\Fotos';
  static const saudeHd = r'Saúde do backup\HD de backup';
  static const saudeNuvem = r'Saúde do backup\OneDrive';

  /// Outro HD, num segundo disco físico simulado, cadastrado inteiro (Fase 10.2).
  /// Já tem uma foto que só está nele: `Só no HD 2\IMG_9001.JPG`.
  static const hd2 = 'HD 2';

  /// Duas pastas quase iguais (Fase 10.6), cadastradas como uma pasta só.
  static const parecidas2 = 'Pastas parecidas';

  String path(String rel) => p.join(vol.path, rel);

  /// Gera as pastas pedidas em [folders], cadastra cada uma, escaneia, confere
  /// e lê as datas e locais (ExifTool), como a pessoa faria antes do roteiro.
  /// [similar] também calcula as fotos parecidas.
  static Future<DemoWorld> open(WidgetTester tester, List<String> folders, {bool similar = false}) async {
    final tools = ExternalTools.locate();
    if (tools.exiftool == null) {
      fail(
        'ExifTool não encontrado: rode powershell -ExecutionPolicy Bypass -File '
        r'C:\dev\fotoatlas\tools\scripts\get-tools.ps1',
      );
    }
    final temp = await Directory.systemTemp.createTemp('fotoatlas_roteiro_');
    final vol = Directory(p.join(temp.path, 'vol'))..createSync();
    final system = Directory(p.join(temp.path, 'sistema'))..createSync();
    final vol2 = Directory(p.join(temp.path, 'hd2'))..createSync();
    for (final f in folders) {
      final out = p.join(vol.path, f);
      switch (f) {
        case viagens:
          generateMapDemo(out);
        case agrupadas:
          generateItemsDemo(out);
        case parecidas:
          generateSimilarDemo(out);
        case hd:
          generatePhoneDemo(p.join(vol.path, 'celular'));
        case saude:
          generateHealthDemo(out);
        case parecidas2:
          generateMergeDemo(out);
        case hd2:
          File(p.join(vol2.path, 'Só no HD 2', 'IMG_9001.JPG'))
            ..parent.createSync(recursive: true)
            ..writeAsBytesSync(List.generate(2048, (i) => (i * 7 + 3) & 0xff));
        default:
          Directory(out).createSync(recursive: true);
      }
    }
    final volumes = _Volumes(vol.path, system.path, vol2.path);
    final core = await FotoAtlasCore.open(
      paths: CorePaths(dataDir: p.join(temp.path, 'home'), localDir: p.join(temp.path, 'local')),
      volumes: volumes,
      pathResolver: volumes,
      useHelper: false,
      tools: tools,
      autoHash: true,
      autoMetadata: true,
      autoSimilar: true,
      // Lixeira de teste: uma pasta fotoatlas_test* no temp (nunca a Lixeira do Windows).
      recycleBin: FolderRecycleBin(p.join(temp.path, 'fotoatlas_test_lixeira')),
    );
    final world = DemoWorld._(temp, vol, system, core, {});
    addTearDown(world.close);
    for (final (_, path) in world.shortcuts) {
      Directory(path).createSync(recursive: true);
    }
    for (final f in [
      for (final f in folders) ...(f == saude ? [saudePc, saudeHd, saudeNuvem] : [f]),
    ]) {
      final id =
          (f == hd2
                  ? await core.sources.addPath(vol2.path, name: hd2)
                  : await core.sources.addPath(p.join(vol.path, f)))
              .sourceId;
      world.sourceIds[f] = id;
      await core.scans.wait(await core.scans.start(id));
    }
    await core.hashes.start();
    await core.hashes.waitIdle();
    await core.metadata.start();
    await core.settleDates();
    if (similar) await core.similar.start();
    return world;
  }

  /// `content_id` de um arquivo pelo nome (nomes fixos da demonstração).
  Future<int> contentId(String name, {String? folder}) async {
    String quoted(String s) => "'${s.replaceAll("'", "''")}'";
    final rows = await core.catalog.db
        .customSelect(
          'SELECT content_id FROM file_instances WHERE name = ${quoted(name)}'
          '${folder == null ? '' : ' AND source_id = ${quoted(sourceIds[folder]!)}'}',
        )
        .get();
    return rows.first.read<int>('content_id');
  }

  /// Copia [contentIds] para [dest] pela cópia segura (sem a tela) e espera.
  Future<void> copy(List<int> contentIds, String dest, {String folder = ''}) async {
    final preview = await core.copies.preview(
      CopyRequest(contentIds: contentIds, destSourceId: sourceIds[dest]!, destFolder: folder),
    );
    await core.copies.start(preview);
    await core.copies.waitIdle();
  }

  bool _closed = false;
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    await core.close();
    final tempRoot = p.canonicalize(Directory.systemTemp.path);
    if (!p.isWithin(tempRoot, p.canonicalize(temp.path))) throw StateError('fora do temp: ${temp.path}');
    for (var i = 0; i < 50 && temp.existsSync(); i++) {
      try {
        temp.deleteSync(recursive: true);
      } on FileSystemException {
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }
    }
  }
}

/// O volume das pastas da demonstração, o "HD 2" e o `C:\` (disco do Windows), simulados.
class _Volumes implements VolumeProvider, PathResolver {
  _Volumes(this.e, this.c, this.f);
  final String e;
  final String c;

  /// O "HD 2" (outro disco físico).
  final String f;

  @override
  Future<List<VolumeInfo>> list() async => [
    VolumeInfo(
      guidPath: '$e\\',
      // Mostrado com o caminho real (como uma pasta do C:\ na demonstração):
      // o seletor de pasta devolve caminhos reais, que precisam bater.
      mountPoints: ['$e\\'],
      label: 'Demonstração',
      fileSystem: 'NTFS',
      serial: 0x1E,
      totalBytes: 1 << 40,
      freeBytes: 1 << 39,
      driveType: 'fixed',
      // Um disco físico identificado: todas as pastas da demonstração são um lugar só.
      physicalDisks: const [
        PhysicalDiskInfo(
          diskNumber: 1,
          serial: 'DEMO-DISCO-1',
          model: 'Disco da demonstração',
          sizeBytes: 1 << 40,
          busType: 'nvme',
          identityConfidence: 'reliable',
        ),
      ],
    ),
    VolumeInfo(
      guidPath: '$f\\',
      mountPoints: ['$f\\'],
      label: 'HD 2',
      fileSystem: 'NTFS',
      serial: 0x2F,
      totalBytes: 1 << 40,
      freeBytes: 1 << 39,
      driveType: 'fixed',
      physicalDisks: const [
        PhysicalDiskInfo(
          diskNumber: 2,
          serial: 'DEMO-DISCO-2',
          model: 'HD externo da demonstração',
          sizeBytes: 1 << 40,
          busType: 'usb',
          identityConfidence: 'reliable',
        ),
      ],
    ),
    VolumeInfo(
      guidPath: '$c\\',
      mountPoints: const [r'C:\'],
      label: 'Windows',
      fileSystem: 'NTFS',
      serial: 0x1C,
      totalBytes: 1 << 40,
      freeBytes: 1 << 39,
      driveType: 'fixed',
      isSystem: true,
      isBoot: true,
    ),
  ];

  @override
  ({String mountRoot, String volumeGuid}) resolve(String path) {
    bool under(String root) => p.isWithin(root, path) || p.equals(root, path);
    final root = under(c) ? c : (under(f) ? f : e);
    return (mountRoot: '$root\\', volumeGuid: '$root\\');
  }
}

final _shotKey = GlobalKey();

/// Abre o app de verdade sobre [world] (com a faixa da demonstração) e espera a
/// tela principal.
Future<void> pumpDemoApp(WidgetTester tester, DemoWorld world, {List<Override> overrides = const []}) async {
  await tester.pumpWidget(
    RepaintBoundary(
      key: _shotKey,
      child: FotoAtlasApp(
        firstRunGuide: false,
        demoMode: DemoMode.persistent,
        openCore: () async => world.core,
        testOverrides: [backupShortcutsProvider.overrideWithValue(world.shortcuts), ...overrides],
      ),
    ),
  );
  await until(tester, find.text('Biblioteca'));
}

/// Espera [finder] aparecer (até [seconds] s), com quadros de verdade.
Future<void> until(WidgetTester tester, Finder finder, {int seconds = 30, String? reason}) async {
  await untilTrue(tester, () => finder.evaluate().isNotEmpty, seconds: seconds);
  if (finder.evaluate().isEmpty) await shot(tester, 'FALHA-${tester.testDescription.split(':').first}');
  expect(finder, findsWidgets, reason: reason);
}

/// Espera [condition] ficar verdadeira (até [seconds] s).
Future<void> untilTrue(WidgetTester tester, bool Function() condition, {int seconds = 30}) async {
  final deadline = DateTime.now().add(Duration(seconds: seconds));
  while (!condition() && DateTime.now().isBefore(deadline)) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Alguns quadros com tempo de verdade (animações, consultas ao catálogo).
Future<void> settle(WidgetTester tester, [int ms = 600]) async {
  for (var i = 0; i < ms ~/ 100; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Toca e deixa a tela reagir.
Future<void> tapAndSettle(WidgetTester tester, Finder finder, [int ms = 400]) async {
  await tester.tap(finder);
  await settle(tester, ms);
}

/// Rola a lista em [scrollFrom] (ponto da tela) até [finder] aparecer inteiro.
Future<void> scrollTo(WidgetTester tester, Finder finder, Offset scrollFrom, {double step = 250}) async {
  final view = tester.getRect(find.byType(Scaffold).first);
  bool visible() {
    if (finder.evaluate().isEmpty) return false;
    final r = tester.getRect(finder.first);
    return r.top >= view.top && r.bottom <= view.bottom - 60;
  }

  for (var i = 0; i < 40 && !visible(); i++) {
    await tester.dragFrom(scrollFrom, Offset(0, -step));
    await settle(tester, 300);
  }
  await until(tester, finder);
}

/// Na Biblioteca: filtro Dispositivo = [name] (como a pessoa faz no roteiro).
Future<void> filterBySource(WidgetTester tester, String name) async {
  await tapAndSettle(tester, find.byKey(const ValueKey('chip-source')));
  final dialog = find.byType(AlertDialog);
  await until(tester, dialog);
  await tapAndSettle(
    tester,
    find.descendant(
      of: find.descendant(of: dialog, matching: find.byType(CheckboxListTile)),
      matching: find.text(name),
    ),
  );
  await tapAndSettle(tester, find.descendant(of: dialog, matching: find.text('Aplicar')), 800);
}

/// Pasta das capturas: `FOTOATLAS_CAPTURAS` (a CI guarda como artefato) ou
/// `app\build\capturas-roteiro`.
String get shotsDir {
  final env = Platform.environment['FOTOATLAS_CAPTURAS'];
  if (env != null && env.isNotEmpty) return env;
  return p.join(Directory.current.path, 'build', 'capturas-roteiro');
}

/// Guarda a tela inteira (com diálogos) em `<shotsDir>\<name>.png`.
Future<void> shot(WidgetTester tester, String name) async {
  await settle(tester, 300);
  final boundary = _shotKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final image = await boundary.toImage();
  final png = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  final safe = name.replaceAll(RegExp(r'[<>:"/\\|?*]'), '-');
  final file = File(p.join(shotsDir, '$safe.png'));
  file.parent.createSync(recursive: true);
  file.writeAsBytesSync(png!.buffer.asUint8List());
}
