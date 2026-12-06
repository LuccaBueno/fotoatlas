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

  /// Lembretes (Fase 10.4, ADR 0033).
  Future<List<Reminder>> reminders();
  Future<ReminderSettings> reminderSettings();
  Future<void> snoozeReminder(String sourceId);
  Future<void> setRemindersEnabled(bool enabled);
  Future<void> setReminderDevice(String sourceId, bool enabled);
  Future<void> setReminderDays(String sourceId, int? days);

  /// Pastas de entrada (Fase 10.5, ADR 0033).
  Future<List<String>> inboxes();
  Future<void> setInbox(String sourceId, bool on);
  Future<void> dismissInbox(String sourceId);
  Future<List<InboxNews>> inboxNews();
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

  @override
  Future<List<Reminder>> reminders() => core.reminders.due();

  @override
  Future<ReminderSettings> reminderSettings() => core.reminders.settings();

  @override
  Future<void> snoozeReminder(String sourceId) => core.reminders.snooze(sourceId);

  @override
  Future<void> setRemindersEnabled(bool enabled) => core.reminders.setEnabled(enabled);

  @override
  Future<void> setReminderDevice(String sourceId, bool enabled) => core.reminders.setDeviceEnabled(sourceId, enabled);

  @override
  Future<void> setReminderDays(String sourceId, int? days) => core.reminders.setDays(sourceId, days);

  @override
  Future<List<String>> inboxes() => core.inbox.inboxes();

  @override
  Future<void> setInbox(String sourceId, bool on) => core.inbox.setInbox(sourceId, on);

  @override
  Future<void> dismissInbox(String sourceId) => core.inbox.dismiss(sourceId);

  @override
  Future<List<InboxNews>> inboxNews() => core.inbox.news();
}
