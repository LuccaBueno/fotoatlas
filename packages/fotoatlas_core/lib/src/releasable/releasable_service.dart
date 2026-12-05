import 'package:drift/drift.dart';

import '../catalog/catalog_database.dart';
import '../integrity/integrity_models.dart' show settledCorruptSql;
import '../settings/settings_store.dart';
import '../sources/media_types.dart';
import '../sources/sources_service.dart';

/// Em que aba fica um arquivo da origem (ADR 0032).
enum ReleasableBucket {
  /// Ainda não: falta cópia, falta conferir ou a cópia não é num HD.
  notYet,

  /// As cópias existem, mas foram vistas há mais tempo que o limite.
  confirm,

  /// Pode apagar: cópias conferidas em N lugares além da origem, vistas há pouco.
  canDelete,
}

/// Por que um arquivo não está em "Pode apagar".
enum ReleasableReason {
  ok,

  /// O conteúdo ainda não foi conferido na própria origem.
  notChecked,

  /// Possivelmente corrompido na origem.
  corrupt,

  /// Cópias em menos lugares que o pedido.
  fewCopies,

  /// Nenhuma das cópias está num HD (só celular ou nuvem).
  noHd,

  /// As cópias foram vistas há mais tempo que o limite.
  stale,

  /// Outro arquivo do mesmo item (RAW, vídeo da Live Photo) ainda não pode.
  group,
}

/// Limites (em `settings`; ADR 0032): lugares além da origem (1 a 3) e dias.
class ReleasableSettings {
  const ReleasableSettings({this.minPlaces = 2, this.maxAgeDays = 30});
  final int minPlaces;
  final int maxAgeDays;

  static const keyPlaces = 'releasable.minPlaces';
  static const keyDays = 'releasable.maxAgeDays';
}

/// Uma cópia que conta (ou contaria) para um arquivo da origem.
class ReleasableCopy {
  const ReleasableCopy(this.sourceId, this.sourceName, this.seenAt, {required this.recent});
  final String sourceId;
  final String sourceName;

  /// Última leitura completa do dispositivo da cópia (`null` = nunca).
  final DateTime? seenAt;

  /// Conectado agora ou visto dentro do limite de dias.
  final bool recent;
}

/// Um arquivo (foto ou vídeo) da origem.
class ReleasableEntry {
  const ReleasableEntry({
    required this.instanceId,
    required this.contentId,
    required this.relPath,
    required this.folder,
    required this.month,
    required this.sizeBytes,
    required this.bucket,
    required this.reason,
    required this.places,
    required this.copies,
  });
  final int instanceId;
  final int? contentId;
  final String relPath;

  /// Pasta na origem (com `/`; `''` = raiz).
  final String folder;

  /// `AAAA-MM` da captura (ou `null` sem data).
  final String? month;
  final int sizeBytes;
  final ReleasableBucket bucket;
  final ReleasableReason reason;

  /// Lugares garantidos com cópia (além da origem), contando as antigas.
  final int places;
  final List<ReleasableCopy> copies;
}

/// "O que já posso apagar de…" uma origem. Só leitura (ADR 0032).
class ReleasableReport {
  const ReleasableReport({
    required this.sourceId,
    required this.sourceName,
    required this.settings,
    required this.entries,
    required this.computedAt,
  });
  final String sourceId;
  final String sourceName;
  final ReleasableSettings settings;
  final List<ReleasableEntry> entries;
  final DateTime computedAt;

  Iterable<ReleasableEntry> inBucket(ReleasableBucket b) => entries.where((e) => e.bucket == b);
  int count(ReleasableBucket b) => inBucket(b).length;
  int bytes(ReleasableBucket b) => inBucket(b).fold(0, (s, e) => s + e.sizeBytes);
}

/// "E se eu apagar…?": quantos conteúdos ficariam sem cópia ou em 1 lugar.
class WhatIfResult {
  const WhatIfResult({
    required this.contents,
    required this.lost,
    required this.lostBytes,
    required this.onePlace,
    required this.unchecked,
  });

  /// Conteúdos (fotos e vídeos) na parte escolhida.
  final int contents;

  /// Ficariam sem nenhuma cópia: se perderiam.
  final int lost;
  final int lostBytes;

  /// Ficariam em 1 lugar só.
  final int onePlace;

  /// Arquivos ainda não conferidos (não dá para dizer; contam como perdidos).
  final int unchecked;
}

/// "O que já posso apagar de…" e "E se eu apagar…?" (Fase 10.3, ADR 0032).
///
/// **Nunca apaga nada**: só consulta o catálogo (e lê os limites). Um item
/// agrupado (RAW+JPEG, Live Photo) só entra em "Pode apagar" se todos os
/// arquivos dele na origem entrarem.
class ReleasableService {
  ReleasableService(this.db, this.sources);

  final CatalogDatabase db;
  final SourcesService sources;

  Future<ReleasableSettings> settings() async {
    final s = SettingsStore(db);
    final places = await s.get(ReleasableSettings.keyPlaces);
    final days = await s.get(ReleasableSettings.keyDays);
    return ReleasableSettings(
      minPlaces: places is int ? places.clamp(1, 3) : 2,
      maxAgeDays: days is int && days > 0 ? days : 30,
    );
  }

  /// Guarda os limites (lugares de 1 a 3: nunca menos de 1).
  Future<void> saveSettings(ReleasableSettings s) async {
    final store = SettingsStore(db);
    await store.set(ReleasableSettings.keyPlaces, s.minPlaces.clamp(1, 3));
    await store.set(ReleasableSettings.keyDays, s.maxAgeDays < 1 ? 1 : s.maxAgeDays);
  }

  /// Lugar de uma instância (como na saúde do backup, ADR 0030): `s:` = lugar
  /// certo; `m:` = disco incerto (talvez o mesmo de outro disco). Também diz se
  /// é um HD (nem celular nem nuvem).
  static const _placeSql = '''
      CASE
        WHEN s.place = 'cloud' THEN 's:cloud:' || s.id
        WHEN (d.identity_confidence = 'reliable' OR d.user_confirmed) AND d.bus_type = 'mtp' THEN 's:phone:' || d.id
        WHEN d.identity_confidence = 'reliable' OR d.user_confirmed THEN 's:disk:' || d.id
        ELSE 'm:' || COALESCE(CAST(s.physical_disk_id AS TEXT), 'src:' || s.id)
      END''';
  static const _isHdSql = "(s.kind != 'phone' AND s.place != 'cloud')";

  Future<ReleasableReport> report(String sourceId, {ReleasableSettings? settings, DateTime? now}) async {
    final cfg = settings ?? await this.settings();
    final at = now ?? DateTime.now();
    final views = {for (final v in await sources.list()) v.id: v};
    final origin = views[sourceId];
    if (origin == null) throw SourceException('Dispositivo não encontrado.');
    final lastRead = await _lastRead();
    bool recent(String id) {
      if (views[id]?.isConnected ?? false) return true;
      final r = lastRead[id];
      return r != null && at.difference(r).inDays < cfg.maxAgeDays;
    }

    final media = MediaTypes.sqlList(MediaTypes.media);
    final originPlace =
        (await db
                .customSelect(
                  'SELECT $_placeSql AS place FROM sources s LEFT JOIN physical_disks d ON d.id = s.physical_disk_id '
                  'WHERE s.id = ?',
                  variables: [Variable.withString(sourceId)],
                )
                .getSingle())
            .read<String>('place');
    final rows = await db
        .customSelect(
          '''
          SELECT fi.id, fi.content_id, fi.rel_path, fi.dir_rel_path, fi.size_bytes, fi.hash_status,
            (fi.integrity = 'possibly_corrupt' AND NOT ${settledCorruptSql('fi')}) AS corrupt,
            mm.eff_year, mm.eff_month
          FROM file_instances fi
          LEFT JOIN media_metadata mm ON mm.content_id = fi.content_id
          WHERE fi.source_id = ? AND fi.availability = 'present' AND fi.ext IN $media
          ORDER BY fi.rel_path
          ''',
          variables: [Variable.withString(sourceId)],
        )
        .get();
    // Cópias dos conteúdos da origem em outros dispositivos (presentes, conferidas, não corrompidas).
    final copyRows = await db
        .customSelect(
          '''
          SELECT DISTINCT fi.content_id, fi.source_id, s.name, $_placeSql AS place, $_isHdSql AS hd
          FROM file_instances fi
          JOIN sources s ON s.id = fi.source_id AND s.forgotten_at IS NULL
          LEFT JOIN physical_disks d ON d.id = s.physical_disk_id
          WHERE fi.source_id != ? AND fi.availability = 'present' AND fi.hash_status = 'done'
            AND fi.integrity != 'possibly_corrupt'
            AND fi.content_id IN (SELECT content_id FROM file_instances WHERE source_id = ? AND content_id IS NOT NULL)
          ''',
          variables: [Variable.withString(sourceId), Variable.withString(sourceId)],
        )
        .get();
    final copies = <int, List<({String source, String name, String place, bool hd})>>{};
    for (final r in copyRows) {
      final place = r.read<String>('place');
      if (place == originPlace) continue; // no mesmo lugar da origem: não protege
      (copies[r.read<int>('content_id')] ??= []).add((
        source: r.read<String>('source_id'),
        name: r.read<String>('name'),
        place: place,
        hd: r.read<bool>('hd'),
      ));
    }

    /// Lugares garantidos (disco incerto conta só se não houver disco certo).
    int placesOf(Iterable<({String source, String name, String place, bool hd})> list) {
      final sure = {for (final c in list.where((c) => c.place.startsWith('s:'))) c.place};
      final sureDisk = sure.any((p) => p.startsWith('s:disk:'));
      final maybe = list.any((c) => c.place.startsWith('m:'));
      return sure.length + (!sureDisk && maybe ? 1 : 0);
    }

    final entries = <int, ReleasableEntry>{};
    for (final r in rows) {
      final id = r.read<int>('id');
      final content = r.readNullable<int>('content_id');
      final y = r.readNullable<int>('eff_year'), m = r.readNullable<int>('eff_month');
      final all = content == null
          ? const <({String source, String name, String place, bool hd})>[]
          : copies[content] ?? const [];
      final fresh = all.where((c) => recent(c.source)).toList();
      final places = placesOf(all);
      final (bucket, reason) = switch (null) {
        _ when r.read<String>('hash_status') != 'done' || content == null => (
          ReleasableBucket.notYet,
          ReleasableReason.notChecked,
        ),
        _ when r.read<bool>('corrupt') => (ReleasableBucket.notYet, ReleasableReason.corrupt),
        _ when placesOf(fresh) >= cfg.minPlaces && fresh.any((c) => c.hd) => (
          ReleasableBucket.canDelete,
          ReleasableReason.ok,
        ),
        _ when places >= cfg.minPlaces && all.any((c) => c.hd) => (ReleasableBucket.confirm, ReleasableReason.stale),
        _ when places >= cfg.minPlaces => (ReleasableBucket.notYet, ReleasableReason.noHd),
        _ => (ReleasableBucket.notYet, ReleasableReason.fewCopies),
      };
      entries[id] = ReleasableEntry(
        instanceId: id,
        contentId: content,
        relPath: r.read<String>('rel_path'),
        folder: r.read<String>('dir_rel_path'),
        month: y == null || m == null ? null : '$y-${m.toString().padLeft(2, '0')}',
        sizeBytes: r.read<int>('size_bytes'),
        bucket: bucket,
        reason: reason,
        places: places,
        copies: [
          for (final c in {for (final c in all) c.source: c}.values)
            ReleasableCopy(c.source, c.name, lastRead[c.source], recent: recent(c.source)),
        ],
      );
    }

    // Item agrupado: todos os arquivos dele na origem ficam na pior aba.
    final members = await db
        .customSelect(
          'SELECT m.item_id, fi.id AS instance_id FROM media_item_members m '
          'JOIN media_items i ON i.id = m.item_id AND i.split_at IS NULL '
          'JOIN file_instances fi ON fi.content_id = m.content_id AND fi.source_id = ? '
          "AND fi.availability = 'present'",
          variables: [Variable.withString(sourceId)],
        )
        .get();
    final byItem = <int, List<int>>{};
    for (final r in members) {
      (byItem[r.read<int>('item_id')] ??= []).add(r.read<int>('instance_id'));
    }
    for (final ids in byItem.values) {
      final group = [for (final id in ids) ?entries[id]];
      if (group.length < 2) continue;
      final worst = group.map((e) => e.bucket).reduce((a, b) => a.index <= b.index ? a : b);
      for (final e in group) {
        if (e.bucket.index > worst.index) {
          entries[e.instanceId] = ReleasableEntry(
            instanceId: e.instanceId,
            contentId: e.contentId,
            relPath: e.relPath,
            folder: e.folder,
            month: e.month,
            sizeBytes: e.sizeBytes,
            bucket: worst,
            reason: ReleasableReason.group,
            places: e.places,
            copies: e.copies,
          );
        }
      }
    }
    return ReleasableReport(
      sourceId: sourceId,
      sourceName: origin.name,
      settings: cfg,
      entries: entries.values.toList(),
      computedAt: at,
    );
  }

  /// "E se eu apagar…?" [sourceId] inteiro ou só [folder] (com `/`) dele:
  /// desconta as cópias dessa parte e conta quantos conteúdos ficariam sem
  /// cópia ou em 1 lugar. Nada é alterado.
  Future<WhatIfResult> whatIf(String sourceId, {String folder = ''}) async {
    final media = MediaTypes.sqlList(MediaTypes.media);
    final scope = folder.isEmpty ? '' : "AND (fi.rel_path LIKE ? ESCAPE '\\' )";
    final vars = [
      Variable.withString(sourceId),
      if (folder.isNotEmpty)
        Variable.withString('${folder.replaceAll(r'\', r'\\').replaceAll('%', r'\%').replaceAll('_', r'\_')}/%'),
    ];
    final rows = await db.customSelect('''
          WITH removed AS (
            SELECT fi.id, fi.content_id, fi.size_bytes, fi.hash_status FROM file_instances fi
            WHERE fi.source_id = ? AND fi.availability = 'present' AND fi.ext IN $media $scope
          ),
          rest AS (
            SELECT fi.content_id, $_placeSql AS place
            FROM file_instances fi
            JOIN sources s ON s.id = fi.source_id AND s.forgotten_at IS NULL
            LEFT JOIN physical_disks d ON d.id = s.physical_disk_id
            WHERE fi.availability = 'present' AND fi.hash_status = 'done' AND fi.integrity != 'possibly_corrupt'
              AND fi.id NOT IN (SELECT id FROM removed)
              AND fi.content_id IN (SELECT content_id FROM removed WHERE content_id IS NOT NULL)
          ),
          per AS (
            SELECT r.content_id, MAX(r.size_bytes) AS size,
              (SELECT COUNT(DISTINCT place) FROM rest x WHERE x.content_id = r.content_id AND x.place LIKE 's:%') AS sure,
              (SELECT COUNT(*) FROM rest x WHERE x.content_id = r.content_id AND x.place LIKE 's:disk:%') AS sure_disks,
              (SELECT COUNT(*) FROM rest x WHERE x.content_id = r.content_id AND x.place LIKE 'm:%') AS maybe
            FROM removed r WHERE r.content_id IS NOT NULL AND r.hash_status = 'done' GROUP BY r.content_id
          )
          SELECT
            (SELECT COUNT(*) FROM per) AS contents,
            (SELECT COUNT(*) FROM per WHERE sure = 0 AND maybe = 0) AS lost,
            (SELECT COALESCE(SUM(size), 0) FROM per WHERE sure = 0 AND maybe = 0) AS lost_bytes,
            (SELECT COUNT(*) FROM per WHERE sure + CASE WHEN sure_disks = 0 AND maybe > 0 THEN 1 ELSE 0 END = 1)
              AS one_place,
            (SELECT COUNT(*) FROM removed WHERE content_id IS NULL OR hash_status != 'done') AS unchecked
          ''', variables: vars).getSingle();
    return WhatIfResult(
      contents: rows.read<int>('contents'),
      lost: rows.read<int>('lost'),
      lostBytes: rows.read<int>('lost_bytes'),
      onePlace: rows.read<int>('one_place'),
      unchecked: rows.read<int>('unchecked'),
    );
  }

  /// Lista em CSV (`;`, UTF-8 com BOM). Quem grava é o app, num arquivo novo
  /// escolhido pelo usuário (nunca sobrescreve).
  static String csv(ReleasableReport r, {Set<ReleasableBucket> buckets = const {ReleasableBucket.canDelete}}) {
    String q(Object? v) {
      final s = v?.toString() ?? '';
      return s.contains(';') || s.contains('"') || s.contains('\n') ? '"${s.replaceAll('"', '""')}"' : s;
    }

    String date(DateTime? d) => d == null ? 'nunca' : d.toLocal().toIso8601String().substring(0, 10);
    final b = StringBuffer('﻿')
      ..writeln('# FotoAtlas — o que já pode ser apagado de "${r.sourceName}" (só uma lista; nada foi apagado)')
      ..writeln(
        '# Critério: cópias conferidas em ${r.settings.minPlaces} lugar(es) além da origem, uma num HD, vistas há '
        'até ${r.settings.maxAgeDays} dias.',
      )
      ..writeln(
        'situação;origem;caminho na origem;mês;tamanho (bytes);lugares com cópia;cópias (dispositivo e quando foi visto)',
      );
    for (final e in r.entries.where((e) => buckets.contains(e.bucket))) {
      b.writeln(
        [
          switch (e.bucket) {
            ReleasableBucket.canDelete => 'pode apagar',
            ReleasableBucket.confirm => 'confirme as cópias',
            ReleasableBucket.notYet => 'ainda não',
          },
          r.sourceName,
          e.relPath,
          e.month ?? 'sem data',
          e.sizeBytes,
          e.places,
          e.copies.map((c) => '${c.sourceName} (${date(c.seenAt)})').join(', '),
        ].map(q).join(';'),
      );
    }
    return b.toString();
  }

  Future<Map<String, DateTime>> _lastRead() async => {
    for (final r
        in await db
            .customSelect(
              "SELECT source_id, MAX(finished_at) AS at FROM scans WHERE status = 'completed' GROUP BY source_id",
            )
            .get())
      if (r.readNullable<int>('at') case final ms?)
        r.read<String>('source_id'): DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true),
  };
}
