import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fotoatlas/app/providers.dart';
import 'package:fotoatlas/app/shell.dart';
import 'package:fotoatlas/app/theme.dart';
import 'package:fotoatlas/features/backup/backup_store.dart';
import 'package:fotoatlas/features/backup/backup_wizard.dart';
import 'package:fotoatlas_core/fotoatlas_core.dart';

import 'support/fake_backend.dart';

SourceView _phone() =>
    SourceView(id: 'p1', name: 'Pixel 7', kind: 'phone', rootRelPath: '', state: SourceState.connected, mediaCount: 5);

SourceView _pictures() => SourceView(
  id: 'pc',
  name: 'Pictures',
  kind: 'folder',
  rootRelPath: 'Users/Teste/Pictures',
  state: SourceState.connected,
  mountPath: r'C:\',
  mediaCount: 4,
);

SourceView _hd({DateTime? whole}) => SourceView(
  id: 'hd',
  name: 'HD Fotos',
  kind: 'external_hd',
  rootRelPath: '',
  state: SourceState.connected,
  mountPath: r'E:\',
  freeBytes: 1 << 34,
  mediaCount: 3,
  wholeScannedAt: whole,
  lastScan: whole == null ? null : completedScan(sourceId: 'hd'),
);

CompareSummary _summary(CompareVerdict verdict, int missing) => CompareSummary(
  verdict: verdict,
  aFiles: 5,
  aBytes: 5000,
  bFiles: 3,
  bBytes: 3000,
  aContents: 5,
  aRepeated: 0,
  bContents: 3,
  bRepeated: 0,
  missing: ContentTotals(missing, missing * 1000, missing),
  onlyInB: ContentTotals.zero,
  inBoth: const ContentTotals(3, 3000, 3),
  issues: const [],
  warnings: const [],
  computedAt: DateTime.now(),
);

CopyPreview _preview(CopyRequest r) => CopyPreview(
  request: r,
  destName: 'HD Fotos',
  destDisplay: 'E:\\${r.destFolder}',
  destFileSystem: 'NTFS',
  items: [
    for (final id in r.contentIds)
      PlannedCopy(
        contentId: id,
        instanceId: id,
        srcSourceId: r.preferSourceIds.first,
        srcRelPath: 'DCIM/Camera/IMG_$id.jpg',
        size: 1000,
        sha256: null,
        mtime: null,
        dstRelPath: '${r.destFolder}/DCIM/Camera/IMG_$id.jpg',
      ),
  ],
  alreadyThere: 0,
  alreadyThereBytes: 0,
  unavailable: const [],
  tooLargeForFat32: const [],
  freeBytes: 1 << 34,
  reserveBytes: 0,
  folders: [
    PlannedFolder(r.destFolder, 0, 0),
    PlannedFolder('${r.destFolder}/DCIM/Camera', r.contentIds.length, r.contentIds.length * 1000),
  ],
);

OperationView _op(String id, String status, Map<String, int> counts, {String folder = 'Backup do celular'}) =>
    OperationView(
      id: id,
      kind: 'copy',
      status: status,
      destSourceId: 'hd',
      destName: 'HD Fotos',
      destFolder: folder,
      template: '{original}',
      createdAt: DateTime.utc(2026, 11, 27, 12),
      counts: counts,
      totalItems: 2,
      totalBytes: 2000,
      doneBytes: 0,
    );

Widget _app(FakeBackend backend, {BackupStore? store, Future<String?> Function()? pick}) => ProviderScope(
  overrides: [
    backendProvider.overrideWithValue(backend),
    if (store != null) backupStoreProvider.overrideWithValue(store),
    if (pick != null) backupFolderPickerProvider.overrideWithValue(pick),
  ],
  child: MaterialApp(theme: AppTheme.light(), home: const AppShell()),
);

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized().platformDispatcher.views.first
      ..physicalSize = const Size(1400, 1400)
      ..devicePixelRatio = 1;
  });

  test('pasta sugerida pelo nome da origem e origem no mesmo lugar do destino', () {
    expect(suggestedBackupFolder(_phone()), 'Backup do celular');
    expect(suggestedBackupFolder(_pictures()), 'Backup do PC – Pictures');
    expect(suggestedBackupFolder(_pictures(), driveName: 'HD Antigo'), 'Backup de HD Antigo – Pictures');
    expect(
      suggestedBackupFolder(
        const SourceView(id: 'u', name: 'KINGSTON', kind: 'usb_stick', rootRelPath: '', state: SourceState.connected),
      ),
      'Backup do pendrive – KINGSTON',
    );
    expect(
      suggestedBackupFolder(
        const SourceView(id: 'c', name: 'SD', kind: 'memory_card', rootRelPath: '', state: SourceState.connected),
      ),
      'Backup do cartão – SD',
    );

    String? check(String? origin, String? hd, {bool same = false}) =>
        sameLocationProblem(originName: 'O', originPath: origin, hdName: 'H', hdPath: hd, sameDevice: same);
    expect(check(r'C:\Users\Teste\Pictures', r'E:\'), isNull);
    expect(check(null, r'E:\'), isNull, reason: 'celular não tem caminho');
    expect(check(r'E:\Fotos', r'E:\'), contains('fica dentro do HD de destino'));
    expect(check(r'e:/fotos/2024', r'E:'), contains('fica dentro do HD de destino'));
    expect(check(r'E:\', r'E:\'), contains('é o próprio HD de destino'));
    expect(check(null, null, same: true), contains('é o próprio HD de destino'));
    expect(check(r'E:\', r'E:\Montado\HD'), contains('fica dentro de "O"'));
    // Nome parecido não é "dentro": E:\Fotos2 não está em E:\Fotos.
    expect(check(r'E:\Fotos2', r'E:\Fotos'), isNull);
  });

  test('sessão: várias origens e a sessão antiga (só celular) continua valendo', () {
    const s = BackupSession(
      originIds: ['p1', 'pc'],
      hdId: 'hd',
      step: 4,
      folders: {'p1': 'Backup do celular', 'pc': 'Backup do PC – Pictures'},
      copyOperationIds: ['op1', 'op2'],
    );
    final back = BackupSession.fromJson(s.toJson())!;
    expect(back.originIds, ['p1', 'pc']);
    expect(back.folders['pc'], 'Backup do PC – Pictures');
    expect(back.copyOperationIds, ['op1', 'op2']);

    final legacy = BackupSession.fromJson({
      'phoneId': 'p1',
      'hdId': 'hd',
      'step': 5,
      'folder': 'Fotos do Pixel',
      'template': '{original}',
      'copyOperationId': 'op9',
    })!;
    expect(legacy.originIds, ['p1']);
    expect(legacy.folders, {'p1': 'Fotos do Pixel'});
    expect(legacy.copyOperationIds, ['op9']);
    expect(BackupSession.fromJson({'hdId': 'hd'}), isNull);
  });

  testWidgets('backup do celular: escolher, HD inteiro, ler a origem, comparar, onde guardar, copiar e '
      '"Comparar de novo" com 100%; pausar e continuar de onde parou', (tester) async {
    final backend = FakeBackend([_phone(), _hd()])
      ..compareResult = _summary(CompareVerdict.missing, 2)
      ..compareLists = {
        CompareList.missing: const [
          CompareItem(sizeBytes: 1000, sourceId: 'p1', relPath: 'Armazenamento interno/DCIM/Camera/IMG_0.jpg'),
          CompareItem(sizeBytes: 1000, sourceId: 'p1', relPath: 'Armazenamento interno/DCIM/Camera/IMG_1.jpg'),
        ],
      }
      ..missingIds = [10, 11]
      ..onPreview = _preview;
    final store = MemoryBackupStore();
    await tester.pumpWidget(_app(backend, store: store));
    await tester.pumpAndSettle();
    expect(find.text('Fazer backup para um HD'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('home-backup')));
    await tester.pumpAndSettle();
    Future<void> next() async {
      await tester.tap(find.byKey(const ValueKey('backup-next')));
      await tester.pumpAndSettle();
    }

    // 1) Escolher: textos genéricos; as dicas de celular só quando pedidas.
    expect(find.text('Passo 1 de 6: Escolher as origens e o HD'), findsOneWidget);
    expect(find.textContaining('Nada é apagado da origem nem do HD'), findsOneWidget);
    expect(find.textContaining('Transferência de arquivos'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('pb-origin-p1')));
    await tester.tap(find.byKey(const ValueKey('pb-hd-hd')));
    await tester.pump();
    await next();

    // 2) O HD não foi escaneado inteiro: explica e escaneia.
    expect(find.textContaining('Senão posso copiar fotos que você já tem nele'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byKey(const ValueKey('backup-next'))).onPressed, isNull);
    await tester.tap(find.byKey(const ValueKey('pb-scan')));
    await tester.pumpAndSettle();
    expect(backend.calls, contains('scan:hd'));
    backend.emitSources([_phone(), _hd(whole: DateTime.utc(2026, 11, 27, 10))]);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('pb-ready')), findsOneWidget);

    // Pausar e continuar depois: fecha e volta no mesmo passo.
    await tester.tap(find.byKey(const ValueKey('backup-pause')));
    await tester.pumpAndSettle();
    expect(find.text('Continuar o backup'), findsOneWidget);
    expect((await store.load())!.step, 1);
    await tester.tap(find.byKey(const ValueKey('home-backup')));
    await tester.pumpAndSettle();
    expect(find.text('Passo 2 de 6: Conhecer o HD inteiro'), findsOneWidget);
    await next();

    // 3) Ler a origem (celular: o aviso de desbloquear aparece aqui).
    expect(find.text('Passo 3 de 6: Ler as origens'), findsOneWidget);
    expect(find.textContaining('mantenha-o desbloqueado'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('pb-scan-p1')));
    await tester.pumpAndSettle();
    expect(backend.calls, contains('scan:p1'));
    await next();

    // 4) Comparar pelo conteúdo.
    expect(
      find.text('3 fotos de "Pixel 7" já estão no HD (não serão copiadas) · 2 fotos ainda não estão (2,0 KB).'),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('pb-full-list')));
    await tester.pumpAndSettle();
    expect(find.text('Armazenamento interno › DCIM › Camera › IMG_1.jpg'), findsOneWidget);
    await tester.tap(find.text('Fechar'));
    await tester.pumpAndSettle();
    await next();

    // 5) Onde guardar: "Backup do celular" e as pastas da origem, com o desenho.
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('Backup do celular'), findsWidgets);
    expect(find.text('Manter as pastas da origem (recomendado)'), findsOneWidget);
    expect(find.byKey(const ValueKey('pb-tree')), findsOneWidget);
    expect(find.text('Camera — 2 arquivos (2,0 KB)'), findsOneWidget);
    expect(backend.calls.where((c) => c.startsWith('preview:')).last, 'preview:2:hd:Backup do celular:{original}');
    expect(backend.lastRequest!.preferSourceIds, ['p1']);
    await next();

    // 6) Prévia e cópia segura.
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Vou copiar 2 fotos e vídeos (2,0 KB) de "Pixel 7" para "HD Fotos › Backup do celular"'),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('backup-next')));
    await tester.pump();
    await tester.pump();
    expect(backend.calls, contains('start-copy:2'));
    backend.emitOperations([
      _op('op1', OpStatus.running, {ItemState.pending: 2}),
    ]);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('pb-copying')), findsOneWidget);
    backend.emitOperations([
      _op('op1', OpStatus.completed, {ItemState.published: 2}),
    ]);
    await tester.pumpAndSettle();
    expect(find.text('Pronto: 2 arquivos copiados e conferidos.'), findsOneWidget);

    // "Comparar de novo": Sim, 100%.
    backend.compareResult = _summary(CompareVerdict.complete, 0);
    await tester.tap(find.byKey(const ValueKey('pb-compare-again')));
    await tester.pumpAndSettle();
    expect(find.text('Sim, 100%: tudo de "Pixel 7" está no HD.'), findsOneWidget);
    await next();
    expect(await store.load(), isNull);
    expect(find.text('Fazer backup para um HD'), findsOneWidget);
  });

  testWidgets('várias origens (celular + pasta do PC): uma pasta por origem, a mesma foto copiada uma vez só e '
      'uma cópia por origem', (tester) async {
    final backend = FakeBackend([_phone(), _pictures(), _hd(whole: DateTime.utc(2026, 11, 27, 10))])
      ..compareResult = _summary(CompareVerdict.missing, 3)
      // A foto 11 está no celular e na pasta: vai só na cópia do celular.
      ..missingIdsByScope = {
        'p1': [10, 11],
        'pc': [11, 12],
      }
      ..onPreview = _preview;
    await tester.pumpWidget(_app(backend));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('home-backup')));
    await tester.pumpAndSettle();
    Future<void> next() async {
      await tester.tap(find.byKey(const ValueKey('backup-next')));
      await tester.pumpAndSettle();
    }

    await tester.tap(find.byKey(const ValueKey('pb-origin-p1')));
    await tester.tap(find.byKey(const ValueKey('pb-origin-pc')));
    await tester.tap(find.byKey(const ValueKey('pb-hd-hd')));
    await tester.pump();
    await next();
    await next(); // O HD já foi escaneado inteiro.

    // 3) Ler as duas origens: só continua com as duas lidas.
    expect(find.textContaining('Agora leio as 2 origens'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('pb-scan-p1')));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(find.byKey(const ValueKey('backup-next'))).onPressed, isNull);
    await tester.tap(find.byKey(const ValueKey('pb-scan-pc')));
    await tester.pumpAndSettle();
    expect(backend.calls, containsAll(['scan:p1', 'scan:pc']));
    await next();

    // 4) Compara as duas juntas com o HD inteiro.
    expect(backend.calls.where((c) => c.startsWith('compare:')).last, 'compare:p1+pc|hd|photo,raw,video');
    expect(find.textContaining('fotos das 2 origens já estão no HD'), findsOneWidget);
    await next();

    // 5) Uma pasta sugerida por origem.
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, 'Backup do celular'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Backup do PC – Pictures'), findsOneWidget);
    expect(backend.calls.where((c) => c.startsWith('preview:')).toList().reversed.take(2).toList().reversed, [
      'preview:2:hd:Backup do celular:{original}',
      'preview:1:hd:Backup do PC – Pictures:{original}',
    ]);
    expect(find.byKey(const ValueKey('pb-tree')), findsNWidgets(2));

    // A mesma pasta para as duas não pode.
    await tester.enterText(find.byKey(const ValueKey('pb-folder-pc')), 'Backup do celular');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('pb-folder-problem')), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byKey(const ValueKey('backup-next'))).onPressed, isNull);
    await tester.enterText(find.byKey(const ValueKey('pb-folder-pc')), 'Backup do PC – Pictures');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    await next();

    // 6) Prévia somada e uma cópia por origem.
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.textContaining('Vou copiar 3 fotos e vídeos (2,9 KB) para o HD "HD Fotos"'), findsOneWidget);
    expect(find.textContaining('"Pictures" → "HD Fotos › Backup do PC – Pictures": 1 arquivo'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('backup-next')));
    await tester.pump();
    await tester.pump();
    expect(backend.calls.where((c) => c.startsWith('start-copy:')), ['start-copy:2', 'start-copy:1']);
    backend.emitOperations([
      _op('op1', OpStatus.completed, {ItemState.published: 2}),
      _op('op2', OpStatus.running, {ItemState.pending: 1}, folder: 'Backup do PC – Pictures'),
    ]);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('pb-copying')), findsOneWidget);
    backend.emitOperations([
      _op('op1', OpStatus.completed, {ItemState.published: 2}),
      _op('op2', OpStatus.completed, {ItemState.published: 2}, folder: 'Backup do PC – Pictures'),
    ]);
    await tester.pumpAndSettle();
    expect(find.text('Pronto: 4 arquivos copiados e conferidos.'), findsOneWidget);
    expect(find.text('Exportar relatório de "Backup do PC – Pictures" (CSV)'), findsOneWidget);
    backend.compareResult = _summary(CompareVerdict.complete, 0);
    await tester.tap(find.byKey(const ValueKey('pb-compare-again')));
    await tester.pumpAndSettle();
    expect(find.text('Sim, 100%: tudo das 2 origens está no HD.'), findsOneWidget);
  });

  testWidgets('passo 1 cadastra na hora o celular, a pasta escolhida e o HD novos', (tester) async {
    final backend = FakeBackend()
      ..fakeDevices = [(const DeviceInfo(deviceId: 'd9', friendlyName: 'Galaxy S21', platform: 'android'), null)]
      ..addPathIds = {r'F:\': 'hdnovo', r'C:\Users\Teste\Pictures': 'pasta'}
      ..fakeDrives = [
        (
          const VolumeInfo(
            guidPath: r'\?\Volume{1}\',
            mountPoints: [r'F:\'],
            label: 'Backup',
            fileSystem: 'NTFS',
            serial: 1,
            totalBytes: 1 << 40,
            freeBytes: 1 << 39,
            driveType: 'fixed',
          ),
          null,
        ),
      ];
    await tester.pumpWidget(_app(backend, pick: () async => r'C:\Users\Teste\Pictures'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('home-backup')));
    await tester.pumpAndSettle();
    expect(find.text('Celular · Conectado — vai ser cadastrado agora'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('pb-origin-dev:d9')));
    await tester.tap(find.byKey(const ValueKey('pb-pick-folder')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey(r'pb-origin-dir:C:\Users\Teste\Pictures')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey(r'pb-hd-vol:F:\')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('backup-next')));
    await tester.pumpAndSettle();
    expect(backend.calls, containsAll(['addPhone:d9', r'add:F:\', r'add:C:\Users\Teste\Pictures']));
    expect(find.text('Passo 2 de 6: Conhecer o HD inteiro'), findsOneWidget);
  });

  testWidgets('uma pasta dentro do HD de destino não pode ser origem', (tester) async {
    final backend = FakeBackend([_hd(whole: DateTime.utc(2026, 11, 27, 10))]);
    await tester.pumpWidget(_app(backend, pick: () async => r'E:\Fotos antigas'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('home-backup')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('pb-pick-folder')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('pb-hd-hd')));
    await tester.pump();
    expect(find.textContaining(r'"E:\Fotos antigas" fica dentro do HD de destino "HD Fotos"'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byKey(const ValueKey('backup-next'))).onPressed, isNull);

    // O próprio HD como origem também não.
    await tester.tap(find.byKey(const ValueKey(r'pb-origin-dir:E:\Fotos antigas')));
    await tester.tap(find.byKey(const ValueKey('pb-origin-hd')));
    await tester.pump();
    expect(find.text('"HD Fotos" é o próprio HD de destino. Escolha outra origem ou outro HD.'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byKey(const ValueKey('backup-next'))).onPressed, isNull);
    expect(backend.calls.where((c) => c.startsWith('add')), isEmpty);
  });
}
