import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fotoatlas_core/fotoatlas_core.dart';

import 'backend.dart';
import 'library_backend.dart';
import 'dedupe_backend.dart';
import 'health_backend.dart';
import 'similar_backend.dart';
import 'takeout_backend.dart';

/// Backend do app. Sobrescrito em `main.dart` (core real) e nos testes (falso).
final backendProvider = Provider<AppBackend>((ref) => throw UnimplementedError('backendProvider não configurado'));

/// Fontes cadastradas, reativas.
final sourcesProvider = StreamProvider<List<SourceView>>((ref) => ref.watch(backendProvider).watchSources());

/// Progresso dos scans em andamento, por id de fonte.
final scanProgressProvider = StreamProvider<Map<String, ScanProgress>>((ref) {
  final backend = ref.watch(backendProvider);
  final controller = StreamController<Map<String, ScanProgress>>();
  final bySource = <String, ScanProgress>{for (final p in backend.runningScans.values) p.sourceId: p};
  controller.add(Map.of(bySource));
  final sub = backend.scanProgress.listen((p) {
    if (p.isFinal) {
      bySource.remove(p.sourceId);
    } else {
      bySource[p.sourceId] = p;
    }
    controller.add(Map.of(bySource));
  });
  ref.onDispose(() {
    sub.cancel();
    controller.close();
  });
  return controller.stream;
});

/// Situação da conferência de conteúdo (começa pelo valor atual).
final hashStatusProvider = StreamProvider<HashStatus>((ref) async* {
  final backend = ref.watch(backendProvider);
  yield backend.hashStatus;
  yield* backend.watchHashStatus();
});

/// Cobertura de backup (fotos e vídeos), recalculada enquanto o catálogo muda.
final coverageProvider = StreamProvider<CoverageReport>((ref) => ref.watch(backendProvider).watchCoverage());

/// Escopos de comparação salvos.
final savedScopesProvider = StreamProvider<List<SavedScope>>((ref) => ref.watch(backendProvider).watchSavedScopes());

/// Destino selecionado na navegação lateral.
final navigationIndexProvider = NotifierProvider<NavigationIndex, int>(NavigationIndex.new);

class NavigationIndex extends Notifier<int> {
  @override
  int build() => 0;

  void select(int index) => state = index;
}

/// Situação do helper (leitura de dispositivos), para avisar quando ele cai.
final helperStatusProvider = StreamProvider<HelperStatus>((ref) => ref.watch(backendProvider).watchHelperStatus());

/// Biblioteca, momentos e datas (Fase 4). Sobrescrito em `main.dart`.
final libraryBackendProvider = Provider<LibraryBackend>(
  (ref) => throw UnimplementedError('libraryBackendProvider não configurado'),
);

/// Avisos de mudança da Biblioteca, agrupados (no máximo um a cada 700 ms).
final libraryChangesProvider = StreamProvider<int>((ref) {
  final backend = ref.watch(libraryBackendProvider);
  final controller = StreamController<int>();
  var n = 0;
  Timer? timer;
  final sub = backend.changes().listen((_) {
    timer ??= Timer(const Duration(milliseconds: 700), () {
      timer = null;
      controller.add(++n);
    });
  });
  controller.add(n);
  ref.onDispose(() {
    timer?.cancel();
    sub.cancel();
    controller.close();
  });
  return controller.stream;
});

/// Situação da leitura de metadados (começa pelo valor atual).
final metadataStatusProvider = StreamProvider<MetadataStatus>((ref) async* {
  final backend = ref.watch(libraryBackendProvider);
  yield backend.metadataStatus;
  yield* backend.watchMetadataStatus();
});

/// Momentos (recarregam quando a Biblioteca muda).
final momentsProvider = FutureProvider<List<MomentView>>((ref) {
  ref.watch(libraryChangesProvider);
  return ref.watch(libraryBackendProvider).moments();
});

/// Contagens para os chips de filtro.
final libraryFacetsProvider = FutureProvider<LibraryFacets>((ref) {
  ref.watch(libraryChangesProvider);
  return ref.watch(libraryBackendProvider).facets();
});

/// Filtros salvos (recarregados com [ref.invalidate] depois de salvar/apagar).
final savedFiltersProvider = FutureProvider<List<SavedFilter>>(
  (ref) => ref.watch(libraryBackendProvider).savedFilters(),
);

/// Operações de cópia (tela Tarefas), reativas.
final operationsProvider = StreamProvider<List<OperationView>>((ref) => ref.watch(backendProvider).watchOperations());

/// Progresso da cópia em andamento (começa pelo valor atual).
final copyProgressProvider = StreamProvider<CopyProgress?>((ref) async* {
  final backend = ref.watch(backendProvider);
  yield backend.currentCopy;
  yield* backend.copyProgress;
});

/// Progresso da reorganização em andamento (ou do Desfazer).
final reorgProgressProvider = StreamProvider<CopyProgress?>((ref) => ref.watch(backendProvider).reorgProgress);

/// Disco principal (destino sugerido nas cópias); recarregado com [ref.invalidate].
final primarySourceProvider = FutureProvider<String?>((ref) => ref.watch(backendProvider).primarySourceId());

/// Rodadas de verificação de integridade (tela Tarefas), reativas.
final verifyRunsProvider = StreamProvider<List<IntegrityRunView>>(
  (ref) => ref.watch(backendProvider).watchVerifyRuns(),
);

/// Progresso da verificação em andamento (começa pelo valor atual).
final verifyProgressProvider = StreamProvider<IntegrityProgress?>((ref) async* {
  final backend = ref.watch(backendProvider);
  yield backend.currentVerify;
  yield* backend.verifyProgress;
});

/// Arquivos possivelmente corrompidos, com as outras cópias conferidas.
final integrityProblemsProvider = StreamProvider<List<IntegrityProblem>>(
  (ref) => ref.watch(backendProvider).watchIntegrityProblems(),
);

/// Situação da verificação por fonte (Início e Dispositivos).
final integrityOverviewProvider = StreamProvider<List<SourceIntegrity>>(
  (ref) => ref.watch(backendProvider).watchIntegrityOverview(),
);

/// Verificação periódica; recarregada com [ref.invalidate] depois de mudar.
final integrityScheduleProvider = FutureProvider<IntegritySchedule>(
  (ref) => ref.watch(backendProvider).integritySchedule(),
);

/// "Limpar repetidos" (Fase 9). Sobrescrito em `main.dart`.
final dedupeBackendProvider = Provider<DedupeBackend>(
  (ref) => throw UnimplementedError('dedupeBackendProvider não configurado'),
);

/// Avisos de mudança para a tela Repetidos, agrupados (no máximo um a cada 700 ms).
final dedupeChangesProvider = StreamProvider<int>((ref) {
  final backend = ref.watch(dedupeBackendProvider);
  final controller = StreamController<int>();
  var n = 0;
  Timer? timer;
  final sub = backend.changes().listen((_) {
    timer ??= Timer(const Duration(milliseconds: 700), () {
      timer = null;
      controller.add(++n);
    });
  });
  controller.add(n);
  ref.onDispose(() {
    timer?.cancel();
    sub.cancel();
    controller.close();
  });
  return controller.stream;
});

/// Progresso da limpeza em andamento.
final dedupeProgressProvider = StreamProvider<CopyProgress>((ref) => ref.watch(dedupeBackendProvider).progress);

/// Fotos parecidas (Fase 9). Sobrescrito em `main.dart`.
/// Zips do Google Takeout (Fase 9). Sobrescrito em `main.dart`.
final takeoutBackendProvider = Provider<TakeoutBackend>(
  (ref) => throw UnimplementedError('takeoutBackendProvider não configurado'),
);
final similarBackendProvider = Provider<SimilarBackend>(
  (ref) => throw UnimplementedError('similarBackendProvider não configurado'),
);

/// Avisos de mudança nas sugestões, agrupados (no máximo um a cada 700 ms).
final similarChangesProvider = StreamProvider<int>((ref) {
  final backend = ref.watch(similarBackendProvider);
  final controller = StreamController<int>();
  var n = 0;
  Timer? timer;
  final sub = backend.changes().listen((_) {
    timer ??= Timer(const Duration(milliseconds: 700), () {
      timer = null;
      controller.add(++n);
    });
  });
  controller.add(n);
  ref.onDispose(() {
    timer?.cancel();
    sub.cancel();
    controller.close();
  });
  return controller.stream;
});

/// Situação da análise de fotos parecidas (começa pelo valor atual).
final similarStatusProvider = StreamProvider<SimilarStatus>((ref) async* {
  final backend = ref.watch(similarBackendProvider);
  yield backend.status;
  yield* backend.watchStatus();
});

/// Saúde do backup (Fase 10). Sobrescrito em `main.dart`; sem ele (testes
/// antigos), o painel e a marcação "Onde fica" não aparecem.
final healthBackendProvider = Provider<HealthBackend?>((ref) => null);

/// Relatório da saúde do backup (`null` = sem backend ou ainda calculando).
final healthProvider = StreamProvider<HealthReport?>((ref) {
  final backend = ref.watch(healthBackendProvider);
  return backend == null ? Stream.value(null) : backend.watchHealth();
});

/// Muda quando um lembrete é adiado ou as preferências mudam (recalcula).
final remindersRevisionProvider = NotifierProvider<RemindersRevision, int>(RemindersRevision.new);

class RemindersRevision extends Notifier<int> {
  @override
  int build() => 0;
  void bump() => state++;
}

/// Lembretes de agora (Fase 10.4): recalculados quando dispositivos ou
/// tarefas mudam. Vazio sem o backend da saúde.
final remindersProvider = FutureProvider<List<Reminder>>((ref) async {
  ref.watch(remindersRevisionProvider);
  ref.watch(sourcesProvider);
  ref.watch(operationsProvider);
  final backend = ref.watch(healthBackendProvider);
  return backend == null ? const [] : backend.reminders();
});

/// Pastas de entrada marcadas (ids).
final inboxesProvider = FutureProvider<List<String>>((ref) async {
  ref.watch(remindersRevisionProvider);
  final backend = ref.watch(healthBackendProvider);
  return backend == null ? const [] : backend.inboxes();
});

/// Novidades das pastas de entrada: recalculadas quando o catálogo muda
/// (a cobertura já agrupa as mudanças) ou quando algo é dispensado.
final inboxNewsProvider = FutureProvider<List<InboxNews>>((ref) async {
  ref.watch(remindersRevisionProvider);
  ref.watch(coverageProvider);
  final backend = ref.watch(healthBackendProvider);
  return backend == null ? const [] : backend.inboxNews();
});

/// Pastas parecidas e juntar (Fase 10.6). Sobrescrito em `main.dart`; sem
/// ele (testes antigos), a opção não aparece.
final mergeBackendProvider = Provider<MergeBackend?>((ref) => null);

/// O que "juntar pastas" precisa do core: dois passos separados (ADR 0034).
abstract interface class MergeBackend {
  Future<List<FolderPair>> pairs(String sourceId);
  Future<MergePlan> plan(String sourceId, {required String from, required String into});
  Future<MergeMoveStart> startMove(
    MergePlan plan, {
    Future<void>? stop,
    void Function(int done, int total)? onProgress,
  });
  Future<DedupePreview> cleanupPreview(
    String sourceId, {
    required String from,
    required String into,
    required Set<int> instanceIds,
  });
  Future<String> startCleanup(DedupePreview preview);
}

class CoreMergeBackend implements MergeBackend {
  CoreMergeBackend(this.core);
  final FotoAtlasCore core;

  @override
  Future<List<FolderPair>> pairs(String sourceId) => core.merge.pairs(sourceId);

  @override
  Future<MergePlan> plan(String sourceId, {required String from, required String into}) =>
      core.merge.plan(sourceId, from: from, into: into);

  @override
  Future<MergeMoveStart> startMove(
    MergePlan plan, {
    Future<void>? stop,
    void Function(int done, int total)? onProgress,
  }) => core.merge.startMove(plan, stop: stop, onProgress: onProgress);

  @override
  Future<DedupePreview> cleanupPreview(
    String sourceId, {
    required String from,
    required String into,
    required Set<int> instanceIds,
  }) => core.merge.cleanupPreview(sourceId, from: from, into: into, instanceIds: instanceIds);

  @override
  Future<String> startCleanup(DedupePreview preview) => core.dedupe.start(preview);
}
