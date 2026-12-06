import 'package:drift/drift.dart';

import '../catalog/catalog_database.dart';
import '../settings/settings_store.dart';
import '../sources/media_types.dart';
import '../sources/sources_service.dart';

/// De que é o lembrete (ADR 0033).
enum ReminderKind {
  /// O celular não é lido há tempo (as fotos novas dele não foram vistas).
  notRead,

  /// O último backup desta origem para um HD foi há tempo.
  backupOverdue,

  /// O HD guardado fora de casa não recebe cópias há tempo (rodízio).
  offsiteRotation,
}

/// Um lembrete: no máximo um por dispositivo, só no Início.
class Reminder {
  const Reminder({
    required this.sourceId,
    required this.sourceName,
    required this.kind,
    required this.days,
    required this.limitDays,
    this.lastAt,
    this.destId,
    this.destName,
    this.missing = 0,
    this.failedLast = 0,
  });
  final String sourceId;
  final String sourceName;
  final ReminderKind kind;

  /// Dias desde [lastAt].
  final int days;
  final int limitDays;
  final DateTime? lastAt;

  /// Backup atrasado: o HD de destino do último backup.
  final String? destId;
  final String? destName;

  /// Rodízio: fotos e vídeos conferidos noutros dispositivos que não estão neste HD.
  final int missing;

  /// Último backup concluído com erros: quantos arquivos ficaram de fora.
  final int failedLast;
}

/// Preferências dos lembretes (`settings`; ADR 0033).
class ReminderSettings {
  const ReminderSettings({
    this.enabled = true,
    this.days = const {},
    this.off = const {},
    this.snoozedUntil = const {},
  });
  final bool enabled;

  /// Prazo por dispositivo (padrão: 30 dias; HD fora de casa: 90).
  final Map<String, int> days;

  /// Dispositivos sem lembrete.
  final Set<String> off;

  /// "Lembrar em 7 dias": até quando cada dispositivo fica quieto.
  final Map<String, DateTime> snoozedUntil;

  static const defaultDays = 30;
  static const defaultOffsiteDays = 90;

  int daysFor(String sourceId, SourcePlace place) =>
      days[sourceId] ?? (place == SourcePlace.offsite ? defaultOffsiteDays : defaultDays);
}

/// Lembretes de backup e rodízio do HD fora de casa (Fase 10.4, ADR 0033).
/// Só consulta o catálogo (e guarda as preferências); [now] é injetável.
///
/// - **Rodízio:** HD marcado "fora de casa" que não recebe cópias (nem é lido)
///   há mais que o prazo (padrão 90 dias), com quantas fotos não estão nele.
/// - **Backup atrasado:** origem com backup (cópia concluída, com ou sem
///   erros; cancelada não conta) cujo último foi há mais que o prazo (30).
/// - **Não lido:** celular lido por inteiro há mais que o prazo e sem backup.
/// Dispositivo nunca lido nem copiado não ganha lembrete (a Saúde do backup
/// já mostra "nunca escaneado").
class ReminderService {
  ReminderService(this.db, this.sources);

  final CatalogDatabase db;
  final SourcesService sources;

  static const _kEnabled = 'reminders.enabled';
  static const _kDays = 'reminders.days';
  static const _kOff = 'reminders.off';
  static const _kSnooze = 'reminders.snooze';

  Future<ReminderSettings> settings() async {
    final s = SettingsStore(db);
    final enabled = await s.get(_kEnabled);
    final days = await s.get(_kDays);
    final off = await s.get(_kOff);
    final snooze = await s.get(_kSnooze);
    return ReminderSettings(
      enabled: enabled is bool ? enabled : true,
      days: {
        if (days is Map)
          for (final MapEntry(:key, :value) in days.entries)
            if (key is String && value is int && value > 0) key: value,
      },
      off: {
        if (off is List)
          for (final v in off)
            if (v is String) v,
      },
      snoozedUntil: {
        if (snooze is Map)
          for (final MapEntry(:key, :value) in snooze.entries)
            if (key is String && value is int) key: DateTime.fromMillisecondsSinceEpoch(value, isUtc: true),
      },
    );
  }

  Future<void> setEnabled(bool enabled) => SettingsStore(db).set(_kEnabled, enabled);

  Future<void> setDeviceEnabled(String sourceId, bool enabled) async {
    final off = {...(await settings()).off};
    enabled ? off.remove(sourceId) : off.add(sourceId);
    await SettingsStore(db).set(_kOff, off.toList()..sort());
  }

  /// Prazo de um dispositivo (1 a 365 dias); `null` volta ao padrão.
  Future<void> setDays(String sourceId, int? days) async {
    final map = {...(await settings()).days};
    days == null ? map.remove(sourceId) : map[sourceId] = days.clamp(1, 365);
    await SettingsStore(db).set(_kDays, map);
  }

  /// "Lembrar em 7 dias".
  Future<void> snooze(String sourceId, {int days = 7, DateTime? now}) async {
    final until = (now ?? DateTime.now()).toUtc().add(Duration(days: days));
    final map = {
      for (final MapEntry(:key, :value) in (await settings()).snoozedUntil.entries) key: value.millisecondsSinceEpoch,
      sourceId: until.millisecondsSinceEpoch,
    };
    await SettingsStore(db).set(_kSnooze, map);
  }

  /// Lembretes de agora (no máximo um por dispositivo).
  Future<List<Reminder>> due({DateTime? now}) async {
    final at = (now ?? DateTime.now()).toUtc();
    final cfg = await settings();
    if (!cfg.enabled) return const [];
    final views = await sources.list();
    final names = {for (final v in views) v.id: v.name};
    final lastRead = await _dates(
      "SELECT source_id AS id, MAX(finished_at) AS at FROM scans WHERE status = 'completed' "
      "AND (coverage IS NULL OR coverage = 'complete') GROUP BY source_id",
    );
    // Cópias concluídas (com ou sem erros) recebidas por cada destino.
    final lastReceived = await _dates(
      "SELECT dest_source_id AS id, MAX(finished_at) AS at FROM operations WHERE kind = 'copy' "
      "AND status IN ('completed', 'completed_with_errors') AND finished_at IS NOT NULL GROUP BY dest_source_id",
    );
    // Último backup de cada origem: a cópia concluída mais recente com itens dela.
    final lastBackup = <String, ({DateTime at, String dest, int failed})>{};
    for (final r
        in await db
            .customSelect(
              "SELECT i.src_source_id AS src, o.dest_source_id AS dest, o.finished_at AS at, "
              "(SELECT COUNT(*) FROM operation_items x WHERE x.operation_id = o.id AND x.state = 'failed') AS failed "
              'FROM operations o JOIN operation_items i ON i.operation_id = o.id '
              "WHERE o.kind = 'copy' AND o.status IN ('completed', 'completed_with_errors') AND o.finished_at IS NOT NULL "
              'GROUP BY i.src_source_id, o.id ORDER BY o.finished_at',
              readsFrom: {db.operations, db.operationItems},
            )
            .get()) {
      lastBackup[r.read<String>('src')] = (
        at: DateTime.fromMillisecondsSinceEpoch(r.read<int>('at'), isUtc: true),
        dest: r.read<String>('dest'),
        failed: r.read<int>('failed'),
      );
    }
    int daysSince(DateTime d) => at.difference(d).inHours ~/ 24;
    final out = <Reminder>[];
    for (final v in views) {
      if (cfg.off.contains(v.id)) continue;
      final snoozed = cfg.snoozedUntil[v.id];
      if (snoozed != null && snoozed.isAfter(at)) continue;
      final limit = cfg.daysFor(v.id, v.place);
      if (v.place == SourcePlace.offsite && !v.isPhone) {
        final received = lastReceived[v.id], read = lastRead[v.id];
        final last = [?received, ?read].fold<DateTime?>(null, (a, b) => a == null || b.isAfter(a) ? b : a);
        if (last != null && daysSince(last) >= limit) {
          out.add(
            Reminder(
              sourceId: v.id,
              sourceName: v.name,
              kind: ReminderKind.offsiteRotation,
              days: daysSince(last),
              limitDays: limit,
              lastAt: last,
              missing: await _notIn(v.id),
            ),
          );
        }
        continue;
      }
      final backup = lastBackup[v.id];
      if (backup != null) {
        if (daysSince(backup.at) >= limit) {
          out.add(
            Reminder(
              sourceId: v.id,
              sourceName: v.name,
              kind: ReminderKind.backupOverdue,
              days: daysSince(backup.at),
              limitDays: limit,
              lastAt: backup.at,
              destId: backup.dest,
              destName: names[backup.dest],
              failedLast: backup.failed,
            ),
          );
        }
        continue;
      }
      final read = lastRead[v.id];
      if (v.isPhone && read != null && daysSince(read) >= limit) {
        out.add(
          Reminder(
            sourceId: v.id,
            sourceName: v.name,
            kind: ReminderKind.notRead,
            days: daysSince(read),
            limitDays: limit,
            lastAt: read,
          ),
        );
      }
    }
    return out;
  }

  /// Fotos e vídeos conferidos em outros dispositivos que não estão em [sourceId].
  Future<int> _notIn(String sourceId) async =>
      (await db
              .customSelect(
                '''
            SELECT COUNT(DISTINCT fi.content_id) AS n FROM file_instances fi
            JOIN sources s ON s.id = fi.source_id AND s.forgotten_at IS NULL
            WHERE fi.source_id != ? AND fi.availability = 'present' AND fi.hash_status = 'done'
              AND fi.content_id IS NOT NULL AND fi.ext IN ${MediaTypes.sqlList(MediaTypes.media)}
              AND fi.content_id NOT IN (SELECT content_id FROM file_instances
                WHERE source_id = ? AND availability = 'present' AND content_id IS NOT NULL)
            ''',
                variables: [Variable.withString(sourceId), Variable.withString(sourceId)],
              )
              .getSingle())
          .read<int>('n');

  Future<Map<String, DateTime>> _dates(String sql) async => {
    for (final r in await db.customSelect(sql).get())
      if ((r.readNullable<String>('id'), r.readNullable<int>('at')) case (final id?, final ms?))
        id: DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true),
  };
}
