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
}
