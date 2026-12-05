import 'package:fotoatlas_core/fotoatlas_core.dart';

/// O que a "Saúde do backup" precisa do core (Fase 10, ADR 0030). Separado de
/// [AppBackend] para os testes antigos não precisarem implementar; sem ele, o
/// painel e a marcação "Onde fica" simplesmente não aparecem.
abstract interface class HealthBackend {
  /// Relatório reativo (recalculado quando o catálogo muda).
  Stream<HealthReport> watchHealth();

  /// "Onde fica este dispositivo?" (só a marcação no catálogo).
  Future<void> setPlace(String sourceId, SourcePlace place);

  /// "É um disco à parte" (só a marcação no catálogo).
  Future<void> confirmDisk(String sourceId);

  /// "O que já posso apagar de…" (Fase 10.3, ADR 0032; só leitura).
  Future<ReleasableReport> releasable(String sourceId, {ReleasableSettings? settings});
  Future<ReleasableSettings> releasableSettings();
  Future<void> saveReleasableSettings(ReleasableSettings settings);

  /// "E se eu apagar…?" (só leitura).
  Future<WhatIfResult> whatIf(String sourceId, {String folder = ''});
}

class CoreHealthBackend implements HealthBackend {
  CoreHealthBackend(this.core);
  final FotoAtlasCore core;

  @override
  Stream<HealthReport> watchHealth() => core.health.watch();

  @override
  Future<void> setPlace(String sourceId, SourcePlace place) => core.sources.setPlace(sourceId, place);

  @override
  Future<void> confirmDisk(String sourceId) => core.health.confirmDisk(sourceId);

  @override
  Future<ReleasableReport> releasable(String sourceId, {ReleasableSettings? settings}) =>
      core.releasable.report(sourceId, settings: settings);

  @override
  Future<ReleasableSettings> releasableSettings() => core.releasable.settings();

  @override
  Future<void> saveReleasableSettings(ReleasableSettings settings) => core.releasable.saveSettings(settings);

  @override
  Future<WhatIfResult> whatIf(String sourceId, {String folder = ''}) =>
      core.releasable.whatIf(sourceId, folder: folder);
}
