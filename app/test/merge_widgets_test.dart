import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fotoatlas/app/providers.dart';
import 'package:fotoatlas/app/theme.dart';
import 'package:fotoatlas/features/merge/merge_ui.dart';
import 'package:fotoatlas_core/fotoatlas_core.dart';

const _hd = SourceView(id: 'hd', name: 'HD Fotos', kind: 'external_hd', rootRelPath: '', state: SourceState.connected);

MergePlan _plan() => const MergePlan(
  sourceId: 'hd',
  sourceName: 'HD Fotos',
  from: 'WhatsApp antigo',
  into: 'Fotos',
  unique: [
    PlannedMove(
      instanceId: 1,
      srcRelPath: 'WhatsApp antigo/a.jpg',
      dstRelPath: 'Fotos/a.jpg',
      size: 10,
      mtime: 0,
      contentId: 1,
    ),
  ],
  repeated: [
    MergeRepeated(
      instanceId: 2,
      contentId: 2,
      relPath: 'WhatsApp antigo/b.jpg',
      sizeBytes: 10,
      keepInstanceId: 3,
      keepRelPath: 'Fotos/b.jpg',
    ),
  ],
  notReady: 0,
  otherFiles: 0,
  moveDone: true, // libera o passo 2 para o teste da Lixeira
);

/// Um core de mentira: o passo 1 confere devagar (até o "Cancelar") ou falha;
/// o passo 2 falha ao começar.
class _Fake implements MergeBackend {
  _Fake({this.moveError});
  final Object? moveError;
  var moveCalls = 0;
  var cleanupCalls = 0;

  @override
  Future<List<FolderPair>> pairs(String sourceId) async => const [];

  @override
  Future<MergePlan> plan(String sourceId, {required String from, required String into}) async => _plan();

  @override
  Future<MergeMoveStart> startMove(MergePlan plan, {Future<void>? stop, void Function(int, int)? onProgress}) async {
    moveCalls++;
    if (moveError != null) throw moveError!;
    onProgress?.call(0, 1);
    await stop; // "conferindo" até cancelar
    return const MergeMoveStart(null, [], cancelled: true);
  }

  @override
  Future<DedupePreview> cleanupPreview(
    String sourceId, {
    required String from,
    required String into,
    required Set<int> instanceIds,
  }) async => const DedupePreview(
    sourceId: 'hd',
    sourceName: 'HD Fotos',
    groups: 1,
    removals: [
      DedupeRemoval(
        contentId: 2,
        instanceId: 2,
        relPath: 'WhatsApp antigo/b.jpg',
        sizeBytes: 10,
        mtime: 0,
        keepInstanceId: 3,
        keepRelPath: 'Fotos/b.jpg',
      ),
    ],
  );

  @override
  Future<String> startCleanup(DedupePreview preview) async {
    cleanupCalls++;
    throw StateError('Um escaneamento de "HD Fotos" começou depois da prévia.');
  }
}

Future<void> _open(WidgetTester tester, _Fake fake, Widget dialog) async {
  tester.view.physicalSize = const Size(1400, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        mergeBackendProvider.overrideWithValue(fake),
        operationsProvider.overrideWith((ref) => Stream.value(const <OperationView>[])),
      ],
      child: MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showDialog<void>(context: context, builder: (_) => dialog),
              child: const Text('abrir'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('abrir'));
  await tester.pumpAndSettle();
}

String _text(WidgetTester tester, String key) => (tester.widget(find.byKey(ValueKey(key))) as Text).data!;

void main() {
  testWidgets('passo 1 que falha ao começar: a tela diz o motivo e que nada foi movido; dá para tentar de novo', (
    tester,
  ) async {
    final fake = _Fake(moveError: StateError('O disco "HD Fotos" não está conectado.'));
    await _open(tester, fake, const MergePlanDialog(source: _hd, from: 'WhatsApp antigo', into: 'Fotos'));
    await tester.tap(find.byKey(const ValueKey('merge-move')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('merge-move-confirm')));
    await tester.pumpAndSettle();

    expect(fake.moveCalls, 1);
    expect(
      _text(tester, 'merge-message'),
      'O passo 1 não começou: O disco "HD Fotos" não está conectado. Nada foi movido.',
    );
    final move = tester.widget<ButtonStyleButton>(find.byKey(const ValueKey('merge-move')));
    expect(move.onPressed, isNotNull, reason: 'depois da falha, o botão volta');
  });

  testWidgets('passo 1: "Conferindo… N de M" com Cancelar; cancelar não move nada', (tester) async {
    final fake = _Fake();
    await _open(tester, fake, const MergePlanDialog(source: _hd, from: 'WhatsApp antigo', into: 'Fotos'));
    await tester.tap(find.byKey(const ValueKey('merge-move')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('merge-move-confirm')));
    await tester.pump();

    expect(_text(tester, 'merge-checking'), 'Conferindo pelo conteúdo antes de mover: 0 de 1…');
    // Enquanto confere, o passo 1 não pode começar de novo.
    expect(tester.widget<ButtonStyleButton>(find.byKey(const ValueKey('merge-move'))).onPressed, isNull);

    await tester.tap(find.byKey(const ValueKey('merge-move-cancel')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('merge-checking')), findsNothing);
    expect(_text(tester, 'merge-message'), 'Conferência cancelada: nada foi movido.');
  });

  testWidgets('passo 2 que falha ao começar: a tela diz o motivo e que nada foi para a Lixeira', (tester) async {
    final fake = _Fake();
    await _open(tester, fake, const MergeCleanupDialog(source: _hd, from: 'WhatsApp antigo', into: 'Fotos'));
    await tester.tap(find.byKey(const ValueKey('merge-pick-2')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('merge-clean-preview-btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('merge-clean-start')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('merge-clean-confirm')));
    await tester.pumpAndSettle();

    expect(fake.cleanupCalls, 1);
    expect(
      _text(tester, 'merge-clean-error'),
      'Nada foi para a Lixeira: Um escaneamento de "HD Fotos" começou depois da prévia. Veja a prévia de novo.',
    );
    expect(find.byKey(const ValueKey('merge-clean-started')), findsNothing);
    expect(find.byKey(const ValueKey('merge-clean-preview')), findsNothing, reason: 'a prévia antiga sai da tela');
  });
}
