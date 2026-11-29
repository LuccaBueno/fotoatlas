import 'dart:async';
import 'dart:io';

import 'package:fotoatlas/app/backend.dart';
import 'package:fotoatlas_core/fotoatlas_core.dart';

/// Backend falso para testes de widget: guarda as chamadas e emite o que o
/// teste mandar.
class FakeBackend implements AppBackend {
  FakeBackend([List<SourceView> initial = const []]) : _sources = List.of(initial);

  List<SourceView> _sources;
  final _sourcesController = StreamController<List<SourceView>>.broadcast();
  final _progress = StreamController<ScanProgress>.broadcast();
  final calls = <String>[];
  List<(VolumeInfo, String?)> fakeDrives = const [];

  /// Prévias confirmadas (a cópia usa exatamente a prévia mostrada).
  final List<CopyPreview> started = [];
  Map<String, List<String>> liveFolders = const {};
  Map<String, FolderStats> stats = const {};
  List<(DeviceInfo, String?)> fakeDevices = const [];

  /// Id da fonte que `addPath` devolve para cada caminho (padrão `novo`).
  Map<String, String> addPathIds = const {};

  void emitSources(List<SourceView> list) {
    _sources = List.of(list);
    _sourcesController.add(_sources);
  }

  void emitProgress(ScanProgress p) => _progress.add(p);

  @override
  Stream<List<SourceView>> watchSources() async* {
    yield _sources;
    yield* _sourcesController.stream;
  }

  @override
  Stream<ScanProgress> get scanProgress => _progress.stream;

  @override
  Map<int, ScanProgress> get runningScans => const {};

  @override
  Future<List<(VolumeInfo, String?)>> listDrives() async => fakeDrives;

  @override
  Future<AddSourceResult> addPath(String path, {String? name}) async {
    calls.add('add:$path');
    return AddSourceResult(addPathIds[path] ?? 'novo', const []);
  }

  @override
  Future<List<(DeviceInfo, String?)>> listDevices() async => fakeDevices;

  @override
  Future<AddSourceResult> addPhone(String deviceId, {String? name}) async {
    calls.add('addPhone:$deviceId');
    return const AddSourceResult('celular', []);
  }

  @override
  Future<void> rename(String sourceId, String name) async => calls.add('rename:$sourceId:$name');

  @override
  Future<void> forget(String sourceId) async => calls.add('forget:$sourceId');

  @override
  Future<void> confirmVolume(String sourceId, String guidPath) async => calls.add('confirm:$sourceId');

  @override
  Future<int> startScan(String sourceId, {List<String>? folders}) async {
    calls.add(folders == null || folders.isEmpty ? 'scan:$sourceId' : 'scan:$sourceId:${folders.join('+')}');
    return 1;
  }

  @override
  Future<int> resumeScan(int scanId) async {
    calls.add('resume:$scanId');
    return scanId;
  }

  @override
  Future<List<String>> listFolders(String sourceId, String relPath) async =>
      liveFolders['$sourceId:$relPath'] ?? const [];

  @override
  Future<Map<String, FolderStats>> folderStats(String sourceId, List<String> relPaths) async => {
    for (final r in relPaths)
      if (stats['$sourceId:$r'] != null) r: stats['$sourceId:$r']!,
  };

  @override
  Future<void> pauseScan(int scanId) async => calls.add('pause:$scanId');

  @override
  Future<void> cancelScan(int scanId) async => calls.add('cancel:$scanId');

  // --- Fase 2 ---------------------------------------------------------------

  Map<String, List<String>> folders = const {};
  HashStatus fakeHashStatus = const HashStatus();
  final _hash = StreamController<HashStatus>.broadcast();
  CoverageReport? coverage;
  CompareSummary? compareResult;
  Map<CompareList, List<CompareItem>> compareLists = const {};
  final savedScopes = <SavedScope>[];
  final _scopes = StreamController<List<SavedScope>>.broadcast();
  List<CatalogBackupInfo> backups = const [];

  void emitHash(HashStatus s) {
    fakeHashStatus = s;
    _hash.add(s);
  }

  @override
  Future<List<String>> childFolders(String sourceId, String relPath) async => folders['$sourceId:$relPath'] ?? const [];

  @override
  HashStatus get hashStatus => fakeHashStatus;

  @override
  Stream<HashStatus> watchHashStatus() => _hash.stream;

  @override
  Future<void> startHash({List<HashPriority>? priority}) async =>
      calls.add('hash:${priority?.map((p) => '${p.sourceId}:${p.relPath}').join(',') ?? ''}');

  @override
  Future<void> pauseHash() async => calls.add('hash-pause');

  @override
  Future<int> retryFailedHashes() async {
    calls.add('hash-retry');
    return 0;
  }

  @override
  Stream<CoverageReport> watchCoverage() async* {
    if (coverage != null) yield coverage!;
  }

  @override
  Future<CompareSummary> compare(Scope a, Scope b) async {
    calls.add('compare:${a.entries.join('+')}|${b.entries.join('+')}|${a.types?.map((t) => t.name).join(',') ?? ''}');
    return compareResult!;
  }

  @override
  Future<List<CompareItem>> compareItems(Scope a, Scope b, CompareList list, {int offset = 0, int limit = 200}) async =>
      offset == 0 ? (compareLists[list] ?? const []) : const [];

  @override
  Stream<List<SavedScope>> watchSavedScopes() async* {
    yield List.of(savedScopes);
    yield* _scopes.stream;
  }

  @override
  Future<SavedScope> saveScope(String name, Scope scope, {bool replace = false}) async {
    calls.add('save-scope:$name');
    final saved = SavedScope(id: savedScopes.length + 1, name: name, scope: scope, updatedAt: DateTime.utc(2026));
    savedScopes.add(saved);
    _scopes.add(List.of(savedScopes));
    return saved;
  }

  @override
  Future<void> renameScope(int id, String name) async => calls.add('rename-scope:$id:$name');

  @override
  Future<void> removeScope(int id) async => calls.add('remove-scope:$id');

  final helperStatus = StreamController<HelperStatus>.broadcast();

  @override
  Stream<HelperStatus> watchHelperStatus() => helperStatus.stream;

  @override
  List<CatalogBackupInfo> catalogBackups() => backups;

  @override
  String get catalogFolder => r'C:\Users\Teste\AppData\Roaming\FotoAtlas';

  @override
  Future<CatalogBackupInfo> backupCatalogNow() async {
    calls.add('backup');
    return CatalogBackupInfo('x', DateTime.utc(2026), 1024);
  }

  // Cópia segura.
  List<int> missingIds = const [];

  /// O que falta por lado A (`entries` unidas por `+`), no lugar de [missingIds].
  Map<String, List<int>> missingIdsByScope = const {};
  int _copies = 0;
  CopyPreview Function(CopyRequest request)? onPreview;
  CopyRequest? lastRequest;
  List<OperationView> operations = [];
  Map<String, List<OperationItemView>> opItems = {};
  final _operations = StreamController<List<OperationView>>.broadcast();
  final copyProgressController = StreamController<CopyProgress>.broadcast();
  List<TempLeftover>? leftovers = const [];

  void emitOperations(List<OperationView> list) {
    operations = List.of(list);
    _operations.add(operations);
  }

  @override
  Future<List<int>> compareMissingContentIds(Scope a, Scope b) async =>
      missingIdsByScope[a.entries.join('+')] ?? missingIds;

  @override
  Future<CopyPreview> previewCopy(CopyRequest request) async {
    lastRequest = request;
    calls.add('preview:${request.contentIds.length}:${request.destSourceId}:${request.destFolder}:${request.template}');
    return onPreview!(request);
  }

  @override
  Future<String> startCopy(CopyPreview preview) async {
    started.add(preview);
    calls.add('start-copy:${preview.items.length}');
    return 'op${++_copies}';
  }

  @override
  Stream<List<OperationView>> watchOperations() async* {
    yield operations;
    yield* _operations.stream;
  }

  @override
  Stream<CopyProgress> get copyProgress => copyProgressController.stream;

  @override
  CopyProgress? currentCopy;

  @override
  Future<void> pauseCopy(String operationId) async => calls.add('pause-copy:$operationId');

  @override
  Future<void> resumeCopy(String operationId) async => calls.add('resume-copy:$operationId');

  /// Resposta do "Continuar" (os testes trocam).
  ResumeOutcome Function(String operationId) resumeOutcome = (_) => const ResumeOutcome(ResumeResult.running);

  @override
  Future<ResumeOutcome> resumeCopyAndReport(String operationId) async {
    calls.add('resume-copy:$operationId');
    return resumeOutcome(operationId);
  }

  @override
  Future<void> cancelCopy(String operationId) async => calls.add('cancel-copy:$operationId');

  @override
  Future<int> retryFailedCopies(String operationId) async {
    calls.add('retry-copy:$operationId');
    return 1;
  }

  @override
  Future<void> resolveConflict(int itemId, {required bool rename}) async =>
      calls.add('conflict:$itemId:${rename ? 'rename' : 'skip'}');

  @override
  Future<List<OperationItemView>> operationItems(String operationId, {Set<String>? states, int limit = 500}) async => [
    for (final i in opItems[operationId] ?? const <OperationItemView>[])
      if (states == null || states.contains(i.state)) i,
  ];

  @override
  Future<String> exportOperation(String operationId) async => 'item;estado\n1;published\n';

  @override
  Future<List<TempLeftover>?> tempLeftovers(String destSourceId) async => leftovers;

  // Reorganização.
  ReorgPreview Function(ReorgRequest request)? onReorgPreview;
  ReorgRequest? lastReorgRequest;
  UndoPreview? undoCheck;
  List<EmptyFolder> emptyFolderList = const [];
  String? primary;
  List<int> contentsInFolder = const [];
  final reorgProgressController = StreamController<CopyProgress>.broadcast();

  @override
  Future<ReorgPreview> previewReorg(ReorgRequest request) async {
    lastReorgRequest = request;
    calls.add('preview-reorg:${request.sourceId}:${request.folder}:${request.template}');
    return onReorgPreview!(request);
  }

  @override
  Future<String> startReorg(ReorgPreview preview) async {
    calls.add('start-reorg:${preview.moves.length}');
    return 'reorg1';
  }

  @override
  Stream<CopyProgress> get reorgProgress => reorgProgressController.stream;

  @override
  Future<void> pauseReorg(String operationId) async => calls.add('pause-reorg:$operationId');

  @override
  Future<void> resumeReorg(String operationId) async => calls.add('resume-reorg:$operationId');

  @override
  Future<void> cancelReorg(String operationId) async => calls.add('cancel-reorg:$operationId');

  @override
  Future<int> retryFailedReorg(String operationId) async {
    calls.add('retry-reorg:$operationId');
    return 1;
  }

  @override
  Future<UndoPreview> undoPreview(String reorgId) async => undoCheck!;

  @override
  Future<String> undoReorg(String reorgId) async {
    calls.add('undo:$reorgId');
    return 'undo1';
  }

  @override
  Future<void> resolveReorg(int itemId, ReorgDecision decision) async => calls.add('resolve:$itemId:${decision.name}');

  @override
  Future<List<EmptyFolder>> emptyFolders(String operationId) async => emptyFolderList;

  @override
  Future<int> removeEmptyFolders(String operationId, List<String> relPaths) async {
    calls.add('remove-folders:$operationId:${relPaths.join('|')}');
    return relPaths.length;
  }

  @override
  Future<List<int>> contentIdsIn(String sourceId, String folder) async => contentsInFolder;

  @override
  Future<String?> primarySourceId() async => primary;

  @override
  Future<void> setPrimarySource(String? sourceId) async {
    calls.add('primary:$sourceId');
    primary = sourceId;
  }

  bool guideDone = true;

  bool updateEnabled = true;
  ReleaseInfo? latestRelease;

  @override
  Future<bool> updateCheckEnabled() async => updateEnabled;

  @override
  Future<void> setUpdateCheckEnabled(bool enabled) async {
    calls.add('update-enabled:$enabled');
    updateEnabled = enabled;
  }

  @override
  Future<ReleaseInfo?> checkForUpdate(String currentVersion) async {
    calls.add('update-check:$currentVersion');
    return updateEnabled ? latestRelease : null;
  }

  UpdateCheckResult checkNowResult = const UpdateCheckFailed();

  @override
  Future<UpdateCheckResult> checkForUpdateNow(String currentVersion) async {
    calls.add('update-check-now:$currentVersion');
    return checkNowResult;
  }

  /// Download falso (nada é gravado): padrão, 3 passos de progresso e sucesso.
  Future<DownloadedInstaller> Function(
    ReleaseInfo release,
    void Function(int received, int? total)? onProgress,
    UpdateCancelToken? cancel,
  )?
  downloadImpl;

  @override
  Future<DownloadedInstaller> downloadUpdate(
    ReleaseInfo release, {
    void Function(int received, int? total)? onProgress,
    UpdateCancelToken? cancel,
  }) async {
    calls.add('update-download:${release.version}');
    final impl = downloadImpl;
    if (impl != null) return impl(release, onProgress, cancel);
    for (final r in [0, 50, 100]) {
      onProgress?.call(r, 100);
    }
    return DownloadedInstaller(
      file: File('FotoAtlas-${release.version}-instalador.exe'),
      version: release.version,
      sha256: '00' * 32,
    );
  }

  @override
  Future<void> cleanupUpdateDownloads() async => calls.add('update-cleanup');

  List<RunningTask> running = const [];

  @override
  Future<List<RunningTask>> runningTasks() async => running;

  @override
  Future<bool> isFirstRunGuideDone() async => guideDone;

  @override
  Future<void> setFirstRunGuideDone() async {
    calls.add('guide-done');
    guideDone = true;
  }

  // Verificação de integridade.
  VerifyEstimate estimate = const VerifyEstimate(files: 3, bytes: 3000);
  VerifyRequest? lastVerifyRequest;
  final verifyRunsController = StreamController<List<IntegrityRunView>>.broadcast();
  List<IntegrityRunView> verifyRuns = const [];
  final verifyProgressController = StreamController<IntegrityProgress>.broadcast();
  final problemsController = StreamController<List<IntegrityProblem>>.broadcast();
  List<IntegrityProblem> problems = const [];
  List<SourceIntegrity> overview = const [];
  List<IntegrityCheckView> checksList = const [];
  IntegritySchedule schedule = const IntegritySchedule();
  CopyRequest Function(int instanceId, int fromInstanceId)? onRestoreRequest;

  void emitRuns(List<IntegrityRunView> runs) {
    verifyRuns = runs;
    verifyRunsController.add(runs);
  }

  void emitProblems(List<IntegrityProblem> list) {
    problems = list;
    problemsController.add(list);
  }

  @override
  Future<VerifyEstimate> estimateVerify(VerifyRequest request) async {
    lastVerifyRequest = request;
    calls.add('estimate-verify:${request.olderThanDays ?? 'tudo'}');
    return estimate;
  }

  @override
  Future<int?> startVerify(VerifyRequest request) async {
    lastVerifyRequest = request;
    calls.add(
      'start-verify:${request.entries.map((e) => e.sourceId).join('+')}:${request.contentIds.length}:'
      '${request.olderThanDays ?? 'tudo'}',
    );
    return 1;
  }

  @override
  Future<void> pauseVerify(int runId) async => calls.add('pause-verify:$runId');

  @override
  Future<void> resumeVerify(int runId) async => calls.add('resume-verify:$runId');

  @override
  Future<void> cancelVerify(int runId) async => calls.add('cancel-verify:$runId');

  @override
  Stream<List<IntegrityRunView>> watchVerifyRuns() async* {
    yield verifyRuns;
    yield* verifyRunsController.stream;
  }

  @override
  Stream<IntegrityProgress> get verifyProgress => verifyProgressController.stream;

  @override
  IntegrityProgress? get currentVerify => null;

  @override
  Future<List<IntegrityCheckView>> verifyChecks(int runId, {Set<String>? results}) async => checksList;

  @override
  Stream<List<IntegrityProblem>> watchIntegrityProblems() async* {
    yield problems;
    yield* problemsController.stream;
  }

  @override
  Stream<List<SourceIntegrity>> watchIntegrityOverview() async* {
    yield overview;
  }

  @override
  Future<CopyRequest> restoreRequest(int instanceId, {required int fromInstanceId}) async {
    calls.add('restore-request:$instanceId:$fromInstanceId');
    return onRestoreRequest!(instanceId, fromInstanceId);
  }

  @override
  Future<bool> acceptAsIs(int instanceId) async {
    calls.add('accept:$instanceId');
    return true;
  }

  @override
  Future<bool> markIntegrityResolved(int instanceId) async {
    calls.add('resolved:$instanceId');
    return true;
  }

  @override
  Future<IntegritySchedule> integritySchedule() async => schedule;

  @override
  Future<void> setIntegritySchedule(IntegritySchedule s) async {
    calls.add('schedule:${s.enabled}:${s.everyDays}');
    schedule = s;
  }
}

ScanRow completedScan({int id = 1, String sourceId = 's1', String coverage = 'complete', int errors = 0}) => ScanRow(
  id: id,
  sourceId: sourceId,
  kind: 'full',
  status: 'completed',
  coverage: coverage,
  startedAt: DateTime.utc(2026, 10, 1, 12).millisecondsSinceEpoch,
  finishedAt: DateTime.utc(2026, 10, 1, 12, 5).millisecondsSinceEpoch,
  dirsDone: 10,
  filesSeen: 1500,
  bytesSeen: 5 * 1024 * 1024 * 1024,
  errorCount: errors,
);
