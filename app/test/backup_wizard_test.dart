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

/// Atalhos de "Pastas do computador" nos testes (nunca as pastas de verdade).
const _shortcuts = [
  ('Imagens', r'C:\Users\Teste\Pictures'),
  ('Downloads', r'C:\Users\Teste\Downloads'),
  ('Área de Trabalho', r'C:\Users\Teste\Desktop'),
];

Widget _app(FakeBackend backend, {BackupStore? store, Future<String?> Function()? pick}) => ProviderScope(
  overrides: [
    backendProvider.overrideWithValue(backend),
    backupShortcutsProvider.overrideWithValue(_shortcuts),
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

    // 1) Primeiro o HD, depois as origens; o Continuar cinza diz por quê.
    expect(find.text('Passo 1 de 7: Para qual HD vai o backup?'), findsOneWidget);
    expect(find.textContaining('Nada é apagado da origem nem do HD'), findsOneWidget);
    expect(find.byKey(const ValueKey('pb-origin-p1')), findsNothing, reason: 'origens só na tela seguinte');
    String? why() {
      final f = find.byKey(const ValueKey('backup-next-why'));
      return f.evaluate().isEmpty ? null : tester.widget<Text>(f).data;
    }

    expect(tester.widget<FilledButton>(find.byKey(const ValueKey('backup-next'))).onPressed, isNull);
    expect(why(), 'Escolha para qual HD vai o backup');
    await tester.tap(find.byKey(const ValueKey('pb-hd-hd')));
    await tester.pump();
    expect(why(), isNull);
    await next();
    // Textos genéricos; as dicas de celular só quando pedidas.
    expect(find.text('Passo 2 de 7: De onde vêm as fotos?'), findsOneWidget);
    expect(find.textContaining('Transferência de arquivos'), findsNothing);
    expect(find.byKey(const ValueKey('pb-hd-hd')), findsNothing);
    expect(find.byKey(const ValueKey('pb-origin-hd')), findsNothing, reason: 'o HD escolhido não aparece');
    expect(why(), 'Escolha pelo menos uma origem');
    await tester.tap(find.byKey(const ValueKey('pb-origin-p1')));
    await tester.pump();
    await next();

    // 2) O HD não foi escaneado inteiro: explica e escaneia.
    expect(find.textContaining('Senão posso copiar fotos que você já tem nele'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byKey(const ValueKey('backup-next'))).onPressed, isNull);
    expect(why(), 'Escaneie o HD inteiro para continuar');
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
    expect(find.text('Passo 3 de 7: Conhecer o HD inteiro'), findsOneWidget);
    await next();

    // 3) Ler a origem (celular: o aviso de desbloquear aparece aqui).
    expect(find.text('Passo 4 de 7: Ler as origens'), findsOneWidget);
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
      find.textContaining(
        r'Vou copiar 2 fotos e vídeos (2,0 KB) de "Pixel 7" para E:\Backup do celular (HD "HD Fotos")',
      ),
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

    await tester.tap(find.byKey(const ValueKey('pb-hd-hd')));
    await tester.pump();
    await next();
    await tester.tap(find.byKey(const ValueKey('pb-origin-p1')));
    await tester.tap(find.byKey(const ValueKey('pb-origin-pc')));
    await tester.pump();
    await next();
    await next(); // O HD já foi escaneado inteiro.

    // 3) Ler as duas origens: só continua com as duas lidas.
    expect(find.textContaining('Agora leio as 2 origens'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('pb-scan-p1')));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(find.byKey(const ValueKey('backup-next'))).onPressed, isNull);
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('backup-next-why'))).data,
      'Leia e confira todas as origens para continuar',
    );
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
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('backup-next-why'))).data,
      'Use uma pasta diferente para cada origem.',
    );
    await tester.enterText(find.byKey(const ValueKey('pb-folder-pc')), 'Backup do PC – Pictures');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    await next();

    // 6) Prévia somada e uma cópia por origem.
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.textContaining('Vou copiar 3 fotos e vídeos (2,9 KB) para o HD "HD Fotos"'), findsOneWidget);
    expect(find.textContaining(r'"Pictures" → E:\Backup do PC – Pictures: 1 arquivo'), findsOneWidget);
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
    // HD novo, com nome amigável (sem "Unidade sem nome").
    expect(find.text('Backup (F:)'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey(r'pb-hd-vol:F:\')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('backup-next')));
    await tester.pumpAndSettle();
    expect(find.text('Celular · Conectado — vai ser cadastrado ao continuar'), findsOneWidget);
    expect(find.byKey(const ValueKey(r'pb-origin-vol:F:\')), findsNothing, reason: 'é o HD escolhido');
    await tester.tap(find.byKey(const ValueKey('pb-origin-dev:d9')));
    // Escolher a pasta Imagens pelo seletor marca o atalho (não aparece duas vezes).
    await tester.tap(find.byKey(const ValueKey('pb-pick-folder')));
    await tester.pumpAndSettle();
    final pictures = find.byKey(const ValueKey(r'pb-origin-dir:C:\Users\Teste\Pictures'));
    expect(pictures, findsOneWidget);
    expect(find.descendant(of: pictures, matching: find.text('Imagens')), findsOneWidget);
    expect(find.descendant(of: pictures, matching: find.byIcon(Icons.check_box)), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('backup-next')));
    await tester.pumpAndSettle();
    expect(backend.calls, containsAll(['addPhone:d9', r'add:F:\', r'add:C:\Users\Teste\Pictures']));
    expect(find.text('Passo 3 de 7: Conhecer o HD inteiro'), findsOneWidget);
  });

  testWidgets('uma pasta dentro do HD de destino: cinza, com o motivo curto (não vermelho) e o completo no tooltip', (
    tester,
  ) async {
    final backend = FakeBackend([_hd(whole: DateTime.utc(2026, 11, 27, 10))]);
    await tester.pumpWidget(_app(backend, pick: () async => r'E:\Fotos antigas'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('home-backup')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('pb-hd-hd')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('backup-next')));
    await tester.pumpAndSettle();
    // O próprio HD não aparece como origem.
    expect(find.byKey(const ValueKey('pb-origin-hd')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('pb-pick-folder')));
    await tester.pumpAndSettle();
    final inside = find.byKey(const ValueKey(r'pb-origin-dir:E:\Fotos antigas'));
    expect(tester.widget<ListTile>(inside).enabled, isFalse);
    final note = tester.widget<Text>(find.byKey(const ValueKey(r'pb-origin-dir:E:\Fotos antigas-note')));
    expect(note.data, 'Fica dentro do HD do backup');
    expect(note.style?.color, isNull, reason: 'texto normal (cinza do item desligado), não vermelho');
    final tip = tester.widget<Tooltip>(find.descendant(of: inside, matching: find.byType(Tooltip)));
    expect(tip.message, contains(r'"E:\Fotos antigas" fica dentro do HD de destino "HD Fotos (E:)"'));
    await tester.tap(inside);
    await tester.pump();
    expect(tester.widget<FilledButton>(find.byKey(const ValueKey('backup-next'))).onPressed, isNull);
    expect(tester.widget<Text>(find.byKey(const ValueKey('backup-next-why'))).data, 'Escolha pelo menos uma origem');
    expect(backend.calls.where((c) => c.startsWith('add')), isEmpty);
  });

  testWidgets('passo 1 em duas telas: o disco do Windows nunca é destino; origens em grupos, sem o HD escolhido, '
      'sem repetidos e o disco inteiro do PC em "Avançado"', (tester) async {
    const lucca = SourceView(
      id: 'lucca',
      name: 'LuccaHD',
      kind: 'external_hd',
      rootRelPath: '',
      state: SourceState.connected,
      mountPath: r'E:\',
      freeBytes: 1 << 40,
    );
    const hd2 = SourceView(
      id: 'hd2',
      name: 'HD2',
      kind: 'external_hd',
      rootRelPath: '',
      state: SourceState.connected,
      mountPath: r'F:\',
      freeBytes: 1 << 40,
    );
    const old = SourceView(
      id: 'old',
      name: 'HD antigo',
      kind: 'external_hd',
      rootRelPath: '',
      state: SourceState.disconnected,
      mountPath: r'H:\',
    );
    final windows = SourceView(
      id: 'c',
      name: 'Disco local',
      kind: 'internal',
      rootRelPath: '',
      state: SourceState.connected,
      mountPath: systemDrive,
    );
    const pasta = SourceView(
      id: 'tb',
      name: 'tem backup',
      kind: 'folder',
      rootRelPath: 'Users/Teste/Desktop/tem backup',
      state: SourceState.connected,
      mountPath: r'C:\',
    );
    // A mesma pasta do atalho "Imagens", já cadastrada: aparece uma vez só.
    final pictures = _pictures();
    const longPath = r'C:\Users\Teste\Documents\Fotos da família antigas\Digitalizadas em 2019\Álbum da vovó\Parte 2';
    final backend = FakeBackend([lucca, hd2, old, windows, pasta, pictures])
      // O C:\ sem o aviso de sistema e sem nome (o bug: "Unidade sem nome (C:\)" em HD de destino).
      ..fakeDrives = [
        (
          VolumeInfo(
            guidPath: r'\?\Volume{c}\',
            mountPoints: [systemDrive],
            fileSystem: 'NTFS',
            serial: 3,
            totalBytes: 1 << 40,
            freeBytes: 1 << 39,
            driveType: 'fixed',
          ),
          null,
        ),
      ];
    var pick = systemDrive;
    await tester.pumpWidget(_app(backend, pick: () async => pick));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('home-backup')));
    await tester.pumpAndSettle();
    ListTile tile(String key) => tester.widget<ListTile>(find.byKey(ValueKey(key)));
    bool checked(String key) =>
        (tester.widget<Icon>(find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(Icon)).first)).icon ==
        Icons.check_box;
    Future<void> next() async {
      await tester.tap(find.byKey(const ValueKey('backup-next')));
      await tester.pumpAndSettle();
    }

    // 1a) Só os HDs: o disco do Windows não aparece (nem cadastrado, nem como unidade nova), e diz por quê.
    expect(find.byKey(const ValueKey('pb-hd-c')), findsNothing);
    expect(find.byKey(ValueKey('pb-hd-vol:$systemDrive')), findsNothing);
    expect(find.textContaining('Unidade sem nome'), findsNothing);
    expect(find.textContaining('Este computador'), findsNothing);
    expect(find.byKey(const ValueKey('pb-no-system-dest')), findsOneWidget);
    expect(find.byKey(const ValueKey('pb-origin-lucca')), findsNothing, reason: 'nada de origem nesta tela');
    // Desconectado: cinza, com o motivo em texto normal.
    expect(tile('pb-hd-old').enabled, isFalse);
    expect(tester.widget<Text>(find.byKey(const ValueKey('pb-hd-old-note'))).style?.color, isNull);
    // Pastas que nunca receberam cópia ficam em "Outros lugares (avançado)".
    expect(find.byKey(const ValueKey('pb-hd-tb')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('pb-hd-advanced')));
    await tester.pump();
    expect(find.byKey(const ValueKey('pb-hd-tb')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('pb-hd-lucca')));
    await tester.pump();
    await next();

    // 1b) Grupos; o HD escolhido não aparece; o C:\ inteiro só em "Avançado".
    expect(find.text('Celular'), findsOneWidget);
    expect(find.text('Pastas do computador'), findsOneWidget);
    expect(find.text('Outros HDs e pendrives'), findsOneWidget);
    expect(find.byKey(const ValueKey('pb-origin-lucca')), findsNothing);
    expect(tile('pb-origin-hd2').enabled, isTrue);
    expect(tile('pb-origin-old').enabled, isFalse);
    for (final id in ['hd2', 'tb', 'pc']) {
      expect(checked('pb-origin-$id'), isFalse, reason: 'nada vem marcado: $id');
    }
    // Atalhos: Imagens é a pasta já cadastrada (uma vez só); Downloads e Área de Trabalho, pastas novas.
    expect(find.byKey(const ValueKey(r'pb-origin-dir:C:\Users\Teste\Pictures')), findsNothing);
    expect(
      find.descendant(of: find.byKey(const ValueKey('pb-origin-pc')), matching: find.text('Imagens (Pictures)')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey(r'pb-origin-dir:C:\Users\Teste\Downloads')), findsOneWidget);
    expect(find.byKey(const ValueKey(r'pb-origin-dir:C:\Users\Teste\Desktop')), findsOneWidget);
    expect(find.byKey(const ValueKey('pb-origin-c')), findsNothing, reason: 'escondido em "Avançado"');
    expect(find.byKey(ValueKey('pb-origin-vol:$systemDrive')), findsNothing, reason: 'nem repetido como unidade');
    await tester.tap(find.byKey(const ValueKey('pb-origin-advanced')));
    await tester.pump();
    expect(
      find.descendant(of: find.byKey(const ValueKey('pb-origin-c')), matching: find.text('Este computador (C:)')),
      findsOneWidget,
    );
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('pb-origin-c-note'))).data,
      contains('Vai ler o disco do computador inteiro'),
    );
    expect(find.byKey(ValueKey('pb-origin-vol:$systemDrive')), findsNothing, reason: 'o C:\\ aparece uma vez só');

    // Escolher a raiz do C:\ pelo seletor marca o disco cadastrado (não cria outro item).
    await tester.tap(find.byKey(const ValueKey('pb-pick-folder')));
    await tester.pumpAndSettle();
    expect(checked('pb-origin-c'), isTrue);
    await tester.tap(find.byKey(const ValueKey('pb-origin-c')));
    await tester.pump();
    expect(checked('pb-origin-c'), isFalse);

    // Caminho longo: encurtado, com o completo no tooltip.
    pick = longPath;
    await tester.tap(find.byKey(const ValueKey('pb-pick-folder')));
    await tester.pumpAndSettle();
    final long = find.byKey(const ValueKey('pb-origin-dir:$longPath'));
    expect(find.descendant(of: long, matching: find.textContaining(longPath)), findsNothing);
    expect(
      find.descendant(of: long, matching: find.textContaining(r'C:\…\Digitalizadas em 2019\Álbum da vovó\Parte 2')),
      findsOneWidget,
    );
    expect(tester.widget<Tooltip>(find.descendant(of: long, matching: find.byType(Tooltip))).message, longPath);
    await tester.tap(long);
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('pb-origin-tb')));
    await tester.pump();
    expect(tester.widget<FilledButton>(find.byKey(const ValueKey('backup-next'))).onPressed, isNotNull);
    expect(find.byKey(const ValueKey('backup-next-why')), findsNothing);

    // Voltar e trocar o HD: o LuccaHD volta como origem (sem vir marcado) e o HD2 some.
    await tester.tap(find.byKey(const ValueKey('backup-back')));
    await tester.pumpAndSettle();
    expect(find.text('Passo 1 de 7: Para qual HD vai o backup?'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('pb-hd-hd2')));
    await tester.pump();
    await next();
    expect(tile('pb-origin-lucca').enabled, isTrue);
    expect(checked('pb-origin-lucca'), isFalse);
    expect(find.byKey(const ValueKey('pb-origin-hd2')), findsNothing);
    expect(checked('pb-origin-tb'), isTrue);
  });

  testWidgets('o último HD usado num backup já vem escolhido', (tester) async {
    const hd2 = SourceView(
      id: 'hd2',
      name: 'HD2',
      kind: 'external_hd',
      rootRelPath: '',
      state: SourceState.connected,
      mountPath: r'F:\',
    );
    OperationView copy(String id, String dest, DateTime at, {String? origin}) => OperationView(
      id: id,
      kind: 'copy',
      status: OpStatus.completed,
      destSourceId: dest,
      destName: dest,
      destFolder: '',
      template: '{original}',
      createdAt: at,
      counts: const {},
      totalItems: 1,
      totalBytes: 1,
      doneBytes: 1,
      origin: origin,
    );
    final backend = FakeBackend([_phone(), _hd(), hd2])
      ..operations = [
        copy('a', 'hd', DateTime.utc(2026, 12, 1), origin: 'backup'),
        copy('b', 'hd2', DateTime.utc(2026, 12, 7), origin: 'backup'),
        copy('c', 'hd', DateTime.utc(2026, 12, 8)), // cópia comum, não backup
      ];
    await tester.pumpWidget(_app(backend));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('home-backup')));
    await tester.pumpAndSettle();
    final chosen = find.byKey(const ValueKey('pb-hd-hd2'));
    expect(find.descendant(of: chosen, matching: find.byIcon(Icons.radio_button_checked)), findsOneWidget);
    expect(find.descendant(of: chosen, matching: find.textContaining('usado no último backup')), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byKey(const ValueKey('backup-next'))).onPressed, isNotNull);
  });

  test('nomes amigáveis e caminhos encurtados', () {
    expect(friendlyDriveName(mount: r'C:\', kind: 'internal', system: true), 'Este computador (C:)');
    expect(friendlyDriveName(mount: r'E:\', label: 'Backup', kind: 'external_hd'), 'Backup (E:)');
    expect(friendlyDriveName(mount: r'F:\', kind: 'usb_stick'), 'Pendrive (F:)');
    expect(friendlyDriveName(mount: r'G:\', kind: 'memory_card'), 'Cartão de memória (G:)');
    expect(friendlyDriveName(mount: r'H:\', kind: 'external_hd'), 'HD externo (H:)');
    expect(driveTitle('HD Fotos', r'E:\'), 'HD Fotos (E:)');
    expect(driveTitle('Unidade E:', r'E:\'), 'Unidade E:');
    expect(driveTitle('HD 2', r'C:\Montagens\HD 2\'), r'HD 2 (C:\Montagens\HD 2)');
    expect(
      driveTitle('HD 2', r'C:\Montagens de discos externos\Backups da família\HD 2\'),
      r'HD 2 (C:\…\Backups da família\HD 2)',
    );
    expect(shortPath(r'C:\Fotos'), r'C:\Fotos');
    final short = shortPath(r'C:\Users\Teste\Documents\Muito longo mesmo\Pasta de fotos\2024\Julho', max: 30);
    expect(short, r'C:\…\Pasta de fotos\2024\Julho');
    expect(short.length, lessThanOrEqualTo(30));
    expect(shortPath('C:\\${'x' * 80}', max: 20).length, 20);
    expect(sameLocationShort(originPath: r'E:\Fotos', hdPath: r'E:\'), 'Fica dentro do HD do backup');
    expect(sameLocationShort(originPath: r'E:\', hdPath: r'E:\Backup'), 'O HD do backup fica dentro dela');
    expect(sameLocationShort(originPath: r'E:\', hdPath: r'e:'), sameLocationSame);
    expect(sameLocationShort(originPath: r'C:\Fotos', hdPath: r'E:\'), isNull);
  });

  testWidgets('"Pasta no HD" que não existe: prévia e passo 6 com o caminho completo, as pastas novas e a cópia com '
      'a mesma prévia; pausada mostra o motivo e Continuar responde', (tester) async {
    const lucca = SourceView(
      id: 'lucca',
      name: 'LuccaHD',
      kind: 'external_hd',
      rootRelPath: '',
      state: SourceState.connected,
      mountPath: r'E:\',
      freeBytes: 1 << 40,
      mediaCount: 0,
    );
    final hd = SourceView(
      id: 'lucca',
      name: lucca.name,
      kind: lucca.kind,
      rootRelPath: '',
      state: SourceState.connected,
      mountPath: r'E:\',
      freeBytes: 1 << 40,
      wholeScannedAt: DateTime.utc(2026, 11, 29, 10),
      lastScan: completedScan(sourceId: 'lucca'),
    );
    const pasta = SourceView(
      id: 'tb',
      name: 'tem backup',
      kind: 'folder',
      rootRelPath: 'Users/Teste/Desktop/tem backup',
      state: SourceState.connected,
      mountPath: r'C:\',
      mediaCount: 3,
    );
    // Como o planejador do core: pasta escolhida + as pastas da origem.
    CopyPreview plan(CopyRequest r) {
      final base = r.destFolder;
      String at(String rel) => base.isEmpty ? rel : '$base/$rel';
      final items = [
        for (final (i, rel) in [
          (1, 'Pedra Selada_19_07_2025/IMG_1.jpg'),
          (2, 'Pedra Selada_19_07_2025/dia 2/IMG_2.jpg'),
          (3, 'Itatiaia/IMG_3.jpg'),
        ])
          PlannedCopy(
            contentId: i,
            instanceId: i,
            srcSourceId: 'tb',
            srcRelPath: rel,
            size: 1000,
            sha256: null,
            mtime: null,
            dstRelPath: at(rel),
          ),
      ];
      return CopyPreview(
        request: r,
        destName: 'LuccaHD',
        destDisplay: base.isEmpty ? r'E:\' : 'E:\\${base.replaceAll('/', r'\')}',
        destFileSystem: 'NTFS',
        items: items,
        alreadyThere: 0,
        alreadyThereBytes: 0,
        unavailable: const [],
        tooLargeForFat32: const [],
        freeBytes: 1 << 40,
        reserveBytes: 0,
        folders: [
          PlannedFolder(at('Pedra Selada_19_07_2025'), 1, 1000),
          PlannedFolder(at('Pedra Selada_19_07_2025/dia 2'), 1, 1000),
          PlannedFolder(at('Itatiaia'), 1, 1000),
        ],
        foldersToCreate: [
          if (base.isNotEmpty) base,
          at('Itatiaia'),
          at('Pedra Selada_19_07_2025'),
          at('Pedra Selada_19_07_2025/dia 2'),
        ],
      );
    }

    final backend = FakeBackend([pasta, hd])
      ..compareResult = _summary(CompareVerdict.missing, 3)
      ..missingIds = [1, 2, 3]
      ..onPreview = plan;
    await tester.pumpWidget(_app(backend));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('home-backup')));
    await tester.pumpAndSettle();
    Future<void> next() async {
      await tester.tap(find.byKey(const ValueKey('backup-next')));
      await tester.pumpAndSettle();
    }

    await tester.tap(find.byKey(const ValueKey('pb-hd-lucca')));
    await tester.pump();
    await next();
    await tester.tap(find.byKey(const ValueKey('pb-origin-tb')));
    await tester.pump();
    await next();
    await next(); // HD já escaneado inteiro
    await tester.tap(find.byKey(const ValueKey('pb-scan-tb')));
    await tester.pumpAndSettle();
    await next();
    await next(); // comparar

    // 5) "Trilhas" + "Manter as pastas da origem".
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    final folder = find.byKey(const ValueKey('pb-folder-tb'));
    String finalPath() => tester.widget<Text>(find.byKey(const ValueKey('pb-final-path-tb'))).data!;
    await tester.enterText(folder, 'Trilh');
    await tester.pump();
    expect(finalPath(), r'as fotos vão para E:\Trilh', reason: 'muda a cada tecla, antes da prévia');
    await tester.enterText(folder, 'Trilhas');
    await tester.pump();
    expect(finalPath(), r'as fotos vão para E:\Trilhas');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(backend.lastRequest!.destFolder, 'Trilhas');
    expect(backend.lastRequest!.template, FolderTemplate.original.pattern);
    // O desenho mostra Trilhas (pasta nova) e as pastas da origem dentro dela.
    final trilhas = find.byKey(const ValueKey('pb-tree-Trilhas'));
    expect(trilhas, findsOneWidget, reason: 'antes as pastas apareciam direto na raiz do HD');
    expect(find.descendant(of: trilhas, matching: find.textContaining('3 arquivos')), findsOneWidget);
    expect(find.descendant(of: trilhas, matching: find.textContaining('pasta nova')), findsOneWidget);
    final child = find.byKey(const ValueKey('pb-tree-Trilhas/Pedra Selada_19_07_2025'));
    Offset icon(Finder row) => tester.getTopLeft(find.descendant(of: row, matching: find.byType(Icon)));
    expect(icon(child).dx, greaterThan(icon(trilhas).dx), reason: 'dentro de Trilhas (mais recuada)');
    expect(tester.getTopLeft(child).dy, greaterThan(tester.getTopLeft(trilhas).dy));
    expect(find.byKey(const ValueKey('pb-tree-Pedra Selada_19_07_2025')), findsNothing);
    expect(find.textContaining(r'LuccaHD (E:\)'), findsOneWidget);
    await next();

    // 6) Caminho completo e as pastas que vão ser criadas.
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.textContaining(r'para E:\Trilhas (HD "LuccaHD")'), findsOneWidget);
    final created = tester.widget<Text>(find.byKey(const ValueKey('pb-new-folders'))).data!;
    expect(created, contains(r'E:\Trilhas,'));
    expect(created, contains(r'E:\Trilhas\Pedra Selada_19_07_2025\dia 2'));
    await tester.tap(find.byKey(const ValueKey('backup-next')));
    await tester.pump();
    await tester.pump();
    // A cópia usa exatamente a prévia mostrada: mesmo pedido, mesmos caminhos.
    final started = backend.started.single;
    expect(started.request.destFolder, 'Trilhas');
    expect(started.items.map((i) => i.dstRelPath), everyElement(startsWith('Trilhas/')));
    expect(started.destDisplay, r'E:\Trilhas');

    // Pausou (ex.: o bug da beta.8): o motivo aparece, e Continuar responde.
    const reason = 'O disco de destino está conectado, mas não foi possível criar a pasta de trabalho.';
    final paused = OperationView(
      id: 'op1',
      kind: 'copy',
      status: OpStatus.paused,
      destSourceId: 'lucca',
      destName: 'LuccaHD',
      destFolder: 'Trilhas',
      template: '{original}',
      createdAt: DateTime.utc(2026, 11, 29, 12),
      counts: const {ItemState.pending: 3},
      totalItems: 3,
      totalBytes: 3000,
      doneBytes: 0,
      pauseReason: reason,
    );
    backend.resumeOutcome = (_) => ResumeOutcome(ResumeResult.pausedAgain, paused);
    backend.emitOperations([paused]);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('pb-pause-reason')), findsOneWidget);
    expect(find.text(reason), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('pb-copy-resume')));
    await tester.pumpAndSettle();
    expect(backend.calls, contains('resume-copy:op1'));
    final answer = tester.widget<Text>(find.byKey(const ValueKey('pb-resume-result'))).data!;
    expect(answer, startsWith('Tentei de novo às '));
    expect(answer, contains(reason));
  });
}
