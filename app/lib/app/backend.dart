import 'package:fotoatlas_core/fotoatlas_core.dart';

/// O que a interface precisa do core. A implementação real só repassa para
/// [FotoAtlasCore]; os testes de widget usam uma versão falsa.
abstract interface class AppBackend {
  Stream<List<SourceView>> watchSources();

  /// Progresso de todos os scans (o app filtra por fonte).
  Stream<ScanProgress> get scanProgress;

  /// Último progresso dos scans em andamento (para quem abre a tela depois).
  Map<int, ScanProgress> get runningScans;

  /// Unidades conectadas agora (HD, SSD, pendrive, cartão), com a fonte já
  /// cadastrada de cada uma.
  Future<List<(VolumeInfo, String?)>> listDrives();

  Future<AddSourceResult> addPath(String path, {String? name});

  /// Celulares conectados agora, com a fonte já cadastrada de cada um.
  Future<List<(DeviceInfo, String?)>> listDevices();
  Future<AddSourceResult> addPhone(String deviceId, {String? name});
  Future<void> rename(String sourceId, String name);
  Future<void> forget(String sourceId);
  Future<void> confirmVolume(String sourceId, String guidPath);

  /// [folders] vazia ou `null` = a fonte inteira.
  Future<int> startScan(String sourceId, {List<String>? folders});
  Future<int> resumeScan(int scanId);
  Future<void> pauseScan(int scanId);
  Future<void> cancelScan(int scanId);

  /// Subpastas lidas agora do dispositivo (escolher o que escanear).
  Future<List<String>> listFolders(String sourceId, String relPath);

  /// Arquivos e bytes já catalogados em cada pasta (estimativa de tamanho).
  Future<Map<String, FolderStats>> folderStats(String sourceId, List<String> relPaths);

  /// Subpastas de uma fonte segundo o catálogo (seletor de escopo).
  Future<List<String>> childFolders(String sourceId, String relPath);

  // Conferência de conteúdo (fila de hash).
  HashStatus get hashStatus;
  Stream<HashStatus> watchHashStatus();
  Future<void> startHash({List<HashPriority>? priority});
  Future<void> pauseHash();
  Future<int> retryFailedHashes();

  // Cobertura e comparação.
  Stream<CoverageReport> watchCoverage();
  Future<CompareSummary> compare(Scope a, Scope b);
  Future<List<CompareItem>> compareItems(Scope a, Scope b, CompareList list, {int offset = 0, int limit = 200});
  Stream<List<SavedScope>> watchSavedScopes();
  Future<SavedScope> saveScope(String name, Scope scope, {bool replace = false});
  Future<void> renameScope(int id, String name);
  Future<void> removeScope(int id);

  /// Situação da leitura de dispositivos (helper): `restarting` = caiu e está
  /// voltando.
  Stream<HelperStatus> watchHelperStatus();

  // Cópia segura (Fase 5).
  /// Todos os conteúdos de A que faltam em B ("Selecionar todos os resultados").
  Future<List<int>> compareMissingContentIds(Scope a, Scope b);

  /// Prévia: só lê (regra 6).
  Future<CopyPreview> previewCopy(CopyRequest request);

  /// Confirma a prévia e põe a cópia na fila. Devolve o id da operação.
  Future<String> startCopy(CopyPreview preview);
  Stream<List<OperationView>> watchOperations();
  Stream<CopyProgress> get copyProgress;
  CopyProgress? get currentCopy;
  Future<void> pauseCopy(String operationId);
  Future<void> resumeCopy(String operationId);

  /// "Continuar" com resposta: o que aconteceu (pausou de novo e por quê,
  /// copiando, na fila ou terminada).
  Future<ResumeOutcome> resumeCopyAndReport(String operationId);
  Future<void> cancelCopy(String operationId);
  Future<int> retryFailedCopies(String operationId);
  Future<void> resolveConflict(int itemId, {required bool rename});
  Future<List<OperationItemView>> operationItems(String operationId, {Set<String>? states, int limit = 500});

  /// Relatório em CSV.
  Future<String> exportOperation(String operationId);

  /// Arquivos desconhecidos na pasta temporária do destino (`null` = desconectado).
  Future<List<TempLeftover>?> tempLeftovers(String destSourceId);

  // Reorganização no mesmo disco (Fase 6).
  /// Prévia: só lê (regra 6).
  Future<ReorgPreview> previewReorg(ReorgRequest request);
  Future<String> startReorg(ReorgPreview preview);
  Stream<CopyProgress> get reorgProgress;
  Future<void> pauseReorg(String operationId);
  Future<void> resumeReorg(String operationId);
  Future<void> cancelReorg(String operationId);
  Future<int> retryFailedReorg(String operationId);

  /// O que o Desfazer faria agora (antes de confirmar).
  Future<UndoPreview> undoPreview(String reorgId);
  Future<String> undoReorg(String reorgId);
  Future<void> resolveReorg(int itemId, ReorgDecision decision);
  Future<List<EmptyFolder>> emptyFolders(String operationId);
  Future<int> removeEmptyFolders(String operationId, List<String> relPaths);

  /// Conteúdos de uma pasta do dispositivo ("Copiar para outro disco…").
  Future<List<int>> contentIdsIn(String sourceId, String folder);

  /// Disco principal (destino sugerido nas cópias); `null` = nenhum.
  Future<String?> primarySourceId();
  Future<void> setPrimarySource(String? sourceId);

  // Verificação de integridade (Fase 7): só lê os arquivos.
  /// Quanto vai ler, antes de começar.
  Future<VerifyEstimate> estimateVerify(VerifyRequest request);

  /// Começa (ou põe na fila). `null` = nada a verificar agora.
  Future<int?> startVerify(VerifyRequest request);
  Future<void> pauseVerify(int runId);
  Future<void> resumeVerify(int runId);
  Future<void> cancelVerify(int runId);
  Stream<List<IntegrityRunView>> watchVerifyRuns();
  Stream<IntegrityProgress> get verifyProgress;
  IntegrityProgress? get currentVerify;
  Future<List<IntegrityCheckView>> verifyChecks(int runId, {Set<String>? results});

  /// Arquivos possivelmente corrompidos, com as outras cópias conferidas.
  Stream<List<IntegrityProblem>> watchIntegrityProblems();
  Stream<List<SourceIntegrity>> watchIntegrityOverview();

  /// Pedido de cópia segura que restaura a partir de outra cópia (prévia antes).
  Future<CopyRequest> restoreRequest(int instanceId, {required int fromInstanceId});
  Future<bool> acceptAsIs(int instanceId);

  /// "Marcar como resolvido" (só catálogo; o arquivo danificado fica).
  Future<bool> markIntegrityResolved(int instanceId);
  Future<IntegritySchedule> integritySchedule();
  Future<void> setIntegritySchedule(IntegritySchedule schedule);

  // Backup do catálogo.
  List<CatalogBackupInfo> catalogBackups();

  /// Pasta do catálogo e das configurações (o instalador nunca mexe nela).
  String get catalogFolder;

  /// O guia de primeiros passos já foi visto (ou pulado)?
  Future<bool> isFirstRunGuideDone();
  Future<void> setFirstRunGuideDone();
  Future<CatalogBackupInfo> backupCatalogNow();

  /// "Procurar versão nova ao abrir" (ligado por padrão).
  Future<bool> updateCheckEnabled();
  Future<void> setUpdateCheckEnabled(bool enabled);

  /// Versão publicada mais nova que [currentVersion], se a consulta diária
  /// estiver ligada e já for hora (no máximo uma por dia). Falha = `null`.
  Future<ReleaseInfo?> checkForUpdate(String currentVersion);

  /// "Procurar atualização agora" (mesmo com a consulta ao abrir desligada).
  Future<UpdateCheckResult> checkForUpdateNow(String currentVersion);

  /// "Atualizar agora": baixa o instalador de [release] numa pasta temporária
  /// e confere com o `.sha256` da release. Falha ou cancelamento apagam o
  /// download e lançam [UpdateDownloadException].
  Future<DownloadedInstaller> downloadUpdate(
    ReleaseInfo release, {
    void Function(int received, int? total)? onProgress,
    UpdateCancelToken? cancel,
  });

  /// Apaga instaladores baixados em vezes anteriores.
  Future<void> cleanupUpdateDownloads();

  /// O que está em andamento agora (para avisar antes de fechar).
  Future<List<RunningTask>> runningTasks();
}

class CoreBackend implements AppBackend {
  CoreBackend(this.core);
  final FotoAtlasCore core;

  @override
  Stream<List<SourceView>> watchSources() => core.sources.watch();

  @override
  Stream<ScanProgress> get scanProgress => core.scans.progress;

  @override
  Map<int, ScanProgress> get runningScans => core.scans.runningProgress;

  @override
  Future<List<(VolumeInfo, String?)>> listDrives() => core.sources.listDrives();

  @override
  Future<AddSourceResult> addPath(String path, {String? name}) => core.sources.addPath(path, name: name);

  @override
  Future<List<(DeviceInfo, String?)>> listDevices() => core.sources.listDevices();

  @override
  Future<AddSourceResult> addPhone(String deviceId, {String? name}) => core.sources.addPhone(deviceId, name: name);

  @override
  Future<void> rename(String sourceId, String name) => core.sources.rename(sourceId, name);

  @override
  Future<void> forget(String sourceId) => core.sources.forget(sourceId);

  @override
  Future<void> confirmVolume(String sourceId, String guidPath) => core.sources.confirmVolume(sourceId, guidPath);

  @override
  Future<int> startScan(String sourceId, {List<String>? folders}) => core.scans.start(sourceId, folders: folders);

  @override
  Future<int> resumeScan(int scanId) => core.scans.resume(scanId);

  @override
  Future<List<String>> listFolders(String sourceId, String relPath) => core.scans.listFolders(sourceId, relPath);

  @override
  Future<Map<String, FolderStats>> folderStats(String sourceId, List<String> relPaths) =>
      core.sources.folderStats(sourceId, relPaths);

  @override
  Future<void> pauseScan(int scanId) => core.scans.pause(scanId);

  @override
  Future<void> cancelScan(int scanId) => core.scans.cancel(scanId);

  @override
  Future<List<String>> childFolders(String sourceId, String relPath) => core.sources.childFolders(sourceId, relPath);

  @override
  HashStatus get hashStatus => core.hashes.current;

  @override
  Stream<HashStatus> watchHashStatus() => core.hashes.status;

  @override
  Future<void> startHash({List<HashPriority>? priority}) => core.hashes.start(priority: priority);

  @override
  Future<void> pauseHash() => core.hashes.pause();

  @override
  Future<int> retryFailedHashes() async {
    final n = await core.hashes.retryFailed();
    await core.hashes.start();
    return n;
  }

  @override
  Stream<CoverageReport> watchCoverage() => core.coverage.watch();

  @override
  Future<CompareSummary> compare(Scope a, Scope b) => core.compare.compare(a, b);

  @override
  Future<List<CompareItem>> compareItems(Scope a, Scope b, CompareList list, {int offset = 0, int limit = 200}) =>
      core.compare.items(a, b, list, offset: offset, limit: limit);

  @override
  Stream<List<SavedScope>> watchSavedScopes() => core.compare.watchSavedScopes();

  @override
  Future<SavedScope> saveScope(String name, Scope scope, {bool replace = false}) =>
      core.compare.saveScope(name, scope, replace: replace);

  @override
  Future<void> renameScope(int id, String name) => core.compare.renameScope(id, name);

  @override
  Future<void> removeScope(int id) => core.compare.removeScope(id);

  @override
  Stream<HelperStatus> watchHelperStatus() => core.helperStatus;

  @override
  Future<List<int>> compareMissingContentIds(Scope a, Scope b) => core.compare.missingContentIds(a, b);

  @override
  Future<CopyPreview> previewCopy(CopyRequest request) => core.copies.preview(request);

  @override
  Future<String> startCopy(CopyPreview preview) => core.copies.start(preview);

  @override
  Stream<List<OperationView>> watchOperations() => core.copies.watch();

  @override
  Stream<CopyProgress> get copyProgress => core.copies.progress;

  @override
  CopyProgress? get currentCopy => core.copies.current;

  @override
  Future<void> pauseCopy(String operationId) => core.copies.pause(operationId);

  @override
  Future<void> resumeCopy(String operationId) => core.copies.resume(operationId);

  @override
  Future<ResumeOutcome> resumeCopyAndReport(String operationId) => core.copies.resumeAndReport(operationId);

  @override
  Future<void> cancelCopy(String operationId) => core.copies.cancel(operationId);

  @override
  Future<int> retryFailedCopies(String operationId) => core.copies.retryFailed(operationId);

  @override
  Future<void> resolveConflict(int itemId, {required bool rename}) =>
      core.copies.resolveConflict(itemId, rename: rename);

  @override
  Future<List<OperationItemView>> operationItems(String operationId, {Set<String>? states, int limit = 500}) =>
      core.copies.items(operationId, states: states, limit: limit);

  @override
  Future<String> exportOperation(String operationId) async =>
      await core.dedupe.isDedupe(operationId) ? core.dedupe.exportCsv(operationId) : core.copies.exportCsv(operationId);

  @override
  Future<List<TempLeftover>?> tempLeftovers(String destSourceId) => core.copies.tempLeftovers(destSourceId);

  @override
  Future<ReorgPreview> previewReorg(ReorgRequest request) => core.reorg.preview(request);

  @override
  Future<String> startReorg(ReorgPreview preview) => core.reorg.start(preview);

  @override
  Stream<CopyProgress> get reorgProgress => core.reorg.progress;

  @override
  Future<void> pauseReorg(String operationId) => core.reorg.pause(operationId);

  @override
  Future<void> resumeReorg(String operationId) => core.reorg.resume(operationId);

  @override
  Future<void> cancelReorg(String operationId) => core.reorg.cancel(operationId);

  @override
  Future<int> retryFailedReorg(String operationId) => core.reorg.retryFailed(operationId);

  @override
  Future<UndoPreview> undoPreview(String reorgId) => core.reorg.undoPreview(reorgId);

  @override
  Future<String> undoReorg(String reorgId) => core.reorg.undo(reorgId);

  @override
  Future<void> resolveReorg(int itemId, ReorgDecision decision) => core.reorg.resolve(itemId, decision);

  @override
  Future<List<EmptyFolder>> emptyFolders(String operationId) => core.reorg.emptyFolders(operationId);

  @override
  Future<int> removeEmptyFolders(String operationId, List<String> relPaths) =>
      core.reorg.removeEmptyFolders(operationId, relPaths);

  @override
  Future<List<int>> contentIdsIn(String sourceId, String folder) => core.reorg.planner.contentIdsIn(sourceId, folder);

  static const _primaryKey = 'library.primarySourceId';

  @override
  Future<String?> primarySourceId() async => await SettingsStore(core.catalog.db).get(_primaryKey) as String?;

  @override
  Future<void> setPrimarySource(String? sourceId) => SettingsStore(core.catalog.db).set(_primaryKey, sourceId);

  @override
  Future<VerifyEstimate> estimateVerify(VerifyRequest request) => core.integrity.estimate(request);

  @override
  Future<int?> startVerify(VerifyRequest request) => core.integrity.start(request);

  @override
  Future<void> pauseVerify(int runId) => core.integrity.pause(runId);

  @override
  Future<void> resumeVerify(int runId) => core.integrity.resume(runId);

  @override
  Future<void> cancelVerify(int runId) => core.integrity.cancel(runId);

  @override
  Stream<List<IntegrityRunView>> watchVerifyRuns() => core.integrity.watchRuns();

  @override
  Stream<IntegrityProgress> get verifyProgress => core.integrity.progress;

  @override
  IntegrityProgress? get currentVerify => core.integrity.current;

  @override
  Future<List<IntegrityCheckView>> verifyChecks(int runId, {Set<String>? results}) =>
      core.integrity.checks(runId, results: results);

  @override
  Stream<List<IntegrityProblem>> watchIntegrityProblems() => core.integrity.watchProblems();

  @override
  Stream<List<SourceIntegrity>> watchIntegrityOverview() => core.integrity.watchOverview();

  @override
  Future<CopyRequest> restoreRequest(int instanceId, {required int fromInstanceId}) =>
      core.integrity.restoreRequest(instanceId, fromInstanceId: fromInstanceId);

  @override
  Future<bool> acceptAsIs(int instanceId) => core.integrity.acceptAsIs(instanceId);

  @override
  Future<bool> markIntegrityResolved(int instanceId) => core.integrity.markResolved(instanceId);

  @override
  Future<IntegritySchedule> integritySchedule() => core.integrity.schedule();

  @override
  Future<void> setIntegritySchedule(IntegritySchedule schedule) => core.integrity.setSchedule(schedule);

  @override
  List<CatalogBackupInfo> catalogBackups() => core.backups.list();

  @override
  String get catalogFolder => core.paths.dataDir;

  static const _guideKey = 'ui.firstRunGuideDone';

  @override
  Future<bool> isFirstRunGuideDone() async => await SettingsStore(core.catalog.db).get(_guideKey) == true;

  @override
  Future<void> setFirstRunGuideDone() => SettingsStore(core.catalog.db).set(_guideKey, true);

  @override
  Future<CatalogBackupInfo> backupCatalogNow() => core.backups.backupNow();

  late final _updates = UpdateChecker(SettingsStore(core.catalog.db));

  @override
  Future<bool> updateCheckEnabled() => _updates.isEnabled();

  @override
  Future<void> setUpdateCheckEnabled(bool enabled) => _updates.setEnabled(enabled);

  @override
  Future<ReleaseInfo?> checkForUpdate(String currentVersion) => _updates.checkIfDue(currentVersion);

  @override
  Future<UpdateCheckResult> checkForUpdateNow(String currentVersion) => _updates.checkNow(currentVersion);

  final _downloader = UpdateDownloader();

  @override
  Future<DownloadedInstaller> downloadUpdate(
    ReleaseInfo release, {
    void Function(int received, int? total)? onProgress,
    UpdateCancelToken? cancel,
  }) => _downloader.download(release, onProgress: onProgress, cancel: cancel);

  @override
  Future<void> cleanupUpdateDownloads() => _downloader.cleanup();

  @override
  Future<List<RunningTask>> runningTasks() => core.runningTasks();
}
