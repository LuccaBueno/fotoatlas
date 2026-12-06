import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart';

import '../catalog/catalog_database.dart';
import '../scan/scan_service.dart';
import '../settings/settings_store.dart';
import '../sources/media_types.dart';
import '../sources/sources_service.dart';

/// Novidades de uma pasta de entrada (ADR 0033).
class InboxNews {
  const InboxNews({
    required this.sourceId,
    required this.sourceName,
    required this.newFiles,
    required this.noBackup,
    required this.checking,
    this.since,
  });
  final String sourceId;
  final String sourceName;

  /// Fotos e vídeos que apareceram depois do marco (presentes ainda).
  final int newFiles;

  /// Desses, os conferidos sem cópia conferida fora do disco da pasta.
  final int noBackup;

  /// Desses, os ainda não conferidos.
  final int checking;

  /// Desde quando (o marco: quando a pasta virou de entrada ou o último "Dispensar").
  final DateTime? since;
}

/// Pastas de entrada (Fase 10.5, ADR 0033): avisa quando chegam fotos novas
/// sem backup numa pasta marcada (ex.: Downloads). **Nada é copiado
/// sozinho**: só relê a pasta (o escaneamento, que só lê) e conta.
///
/// Com o app aberto ([start]): relê ao abrir, a cada [period] e quando o
/// Windows avisar mudança na pasta (`Directory.watch`, juntando avisos por
/// [debounce]); se o aviso falhar, vale a releitura periódica. Celular não pode
/// ser pasta de entrada (precisa de cabo e é lento: para ele, os lembretes).
class InboxService {
  InboxService(
    this.db,
    this.sources,
    this.scans, {
    this.period = const Duration(minutes: 30),
    this.debounce = const Duration(minutes: 1),
  });

  final CatalogDatabase db;
  final SourcesService sources;
  final ScanService scans;
  final Duration period;
  final Duration debounce;

  static const _kList = 'inbox.sources';
  static String _kBase(String id) => 'inbox.baseline.$id';

  Timer? _timer;
  Timer? _first;
  final Map<String, StreamSubscription<FileSystemEvent>> _watchers = {};
  final Map<String, Timer> _pending = {};
  bool _running = false;

  /// As pastas de entrada (ids).
  Future<List<String>> inboxes() async {
    final v = await SettingsStore(db).get(_kList);
    return [
      if (v is List)
        for (final x in v)
          if (x is String) x,
    ];
  }

  /// Marca ou desmarca [sourceId]. Ao marcar, o que já está na pasta não
  /// conta como novo (o marco é o último escaneamento).
  Future<void> setInbox(String sourceId, bool on) async {
    final row = await sources.byId(sourceId);
    if (row == null || row.forgottenAt != null) throw SourceException('Dispositivo não encontrado.');
    if (on && row.kind == 'phone') {
      throw SourceException('Celular não pode ser pasta de entrada: para ele, use os lembretes de backup.');
    }
    final list = {...await inboxes()};
    on ? list.add(sourceId) : list.remove(sourceId);
    await SettingsStore(db).set(_kList, list.toList()..sort());
    if (on) {
      await dismiss(sourceId);
      if (_running) await _watch(sourceId);
    } else {
      await _watchers.remove(sourceId)?.cancel();
      _pending.remove(sourceId)?.cancel();
    }
  }

  /// "Dispensar": o que chegou até agora deixa de ser novidade.
  Future<void> dismiss(String sourceId) async {
    final row = await db
        .customSelect(
          'SELECT COALESCE(MAX(id), 0) AS id FROM scans WHERE source_id = ?',
          variables: [Variable.withString(sourceId)],
        )
        .getSingle();
    await SettingsStore(db).set(_kBase(sourceId), row.read<int>('id'));
  }

  /// Novidades de cada pasta de entrada (só as que têm alguma).
  Future<List<InboxNews>> news() async {
    final ids = await inboxes();
    if (ids.isEmpty) return const [];
    final views = {for (final v in await sources.list()) v.id: v};
    final media = MediaTypes.sqlList(MediaTypes.media);
    final out = <InboxNews>[];
    for (final id in ids) {
      final view = views[id];
      if (view == null) continue;
      final base = await SettingsStore(db).get(_kBase(id));
      final baseline = base is int ? base : 0;
      // "Sem backup" = sem cópia conferida fora do disco da própria pasta.
      final r = await db
          .customSelect(
            '''
            WITH novos AS (
              SELECT fi.id, fi.content_id, fi.hash_status FROM file_instances fi
              WHERE fi.source_id = ?1 AND fi.availability = 'present' AND fi.ext IN $media
                AND fi.first_seen_scan_id > ?2
            ),
            me AS (SELECT COALESCE(CAST(physical_disk_id AS TEXT), 'src:' || id) AS disk FROM sources WHERE id = ?1)
            SELECT
              (SELECT COUNT(*) FROM novos) AS n,
              (SELECT COUNT(*) FROM novos WHERE content_id IS NULL OR hash_status != 'done') AS checking,
              (SELECT COUNT(*) FROM novos nv WHERE nv.content_id IS NOT NULL AND nv.hash_status = 'done'
                AND NOT EXISTS (
                  SELECT 1 FROM file_instances o JOIN sources s ON s.id = o.source_id AND s.forgotten_at IS NULL
                  WHERE o.content_id = nv.content_id AND o.availability = 'present' AND o.hash_status = 'done'
                    AND COALESCE(CAST(s.physical_disk_id AS TEXT), 'src:' || s.id) != (SELECT disk FROM me)
                )) AS no_backup,
              (SELECT finished_at FROM scans WHERE id = ?2) AS since
            ''',
            variables: [Variable.withString(id), Variable.withInt(baseline)],
            readsFrom: {db.fileInstances, db.sources, db.scans},
          )
          .getSingle();
      final n = r.read<int>('n');
      if (n == 0) continue;
      final since = r.readNullable<int>('since');
      out.add(
        InboxNews(
          sourceId: id,
          sourceName: view.name,
          newFiles: n,
          noBackup: r.read<int>('no_backup'),
          checking: r.read<int>('checking'),
          since: since == null ? null : DateTime.fromMillisecondsSinceEpoch(since, isUtc: true),
        ),
      );
    }
    return out;
  }

  /// Começa a vigiar (só com o app aberto): relê agora, a cada [period] e
  /// quando o Windows avisar mudança.
  Future<void> start() async {
    if (_running) return;
    _running = true;
    _timer = Timer.periodic(period, (_) => unawaited(rescanNow()));
    for (final id in await inboxes()) {
      await _watch(id);
    }
    // Ao abrir: espera os dispositivos serem reconhecidos (o monitor checa a cada 3 s).
    _first = Timer(const Duration(seconds: 5), () => unawaited(rescanNow()));
  }

  Future<void> stop() async {
    _running = false;
    _timer?.cancel();
    _timer = null;
    _first?.cancel();
    for (final t in _pending.values) {
      t.cancel();
    }
    _pending.clear();
    for (final w in _watchers.values) {
      await w.cancel();
    }
    _watchers.clear();
  }

  /// Relê cada pasta de entrada conectada que não está sendo escaneada.
  Future<void> rescanNow() async {
    for (final id in await inboxes()) {
      await _rescan(id);
    }
  }

  Future<void> _rescan(String id) async {
    if (scans.runningProgress.values.any((p) => p.sourceId == id)) return;
    final row = await sources.byId(id);
    if (row == null || row.forgottenAt != null || sources.accessRoot(row) == null) return;
    try {
      await scans.start(id);
    } on SourceException {
      // Desconectou ou há um escaneamento por terminar: fica para a próxima.
    }
  }

  Future<void> _watch(String id) async {
    if (_watchers.containsKey(id)) return;
    final row = await sources.byId(id);
    // O caminho de acesso (o mesmo do escaneamento), não a letra mostrada.
    final path = row == null ? null : sources.accessRoot(row);
    if (path == null || !Directory(path).existsSync()) return;
    try {
      _watchers[id] = Directory(path)
          .watch(recursive: true)
          .listen(
            (e) {
              // Arquivo em download não conta (o escaneamento também ignora o que não é foto ou vídeo).
              if (_downloading(e.path)) return;
              _pending[id]?.cancel();
              _pending[id] = Timer(debounce, () {
                _pending.remove(id);
                unawaited(_rescan(id));
              });
            },
            // Aviso do Windows falhou (pasta enorme, rede): vale a releitura periódica.
            onError: (Object _) => _watchers.remove(id)?.cancel(),
            cancelOnError: true,
          );
    } on FileSystemException {
      // Sem aviso de mudança: só a releitura periódica.
    }
  }

  static bool _downloading(String path) {
    final p = path.toLowerCase();
    return p.endsWith('.crdownload') || p.endsWith('.part') || p.endsWith('.tmp') || p.endsWith('.partial');
  }
}
