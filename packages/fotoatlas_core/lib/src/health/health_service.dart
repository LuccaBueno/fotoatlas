import 'dart:async';

import 'package:drift/drift.dart';

import '../catalog/catalog_database.dart';
import '../integrity/integrity_models.dart' show settledCorruptSql;
import '../sources/media_types.dart';
import '../sources/sources_service.dart';

/// Faixa de proteção de uma foto ou vídeo no painel "Saúde do backup"
/// (ADR 0030). Cada conteúdo fica em exatamente uma faixa.
enum HealthBand {
  /// Ainda conferindo: o conteúdo ainda não foi conferido (não entra em conta
  /// nenhuma de lugares).
  checking('checking'),

  /// Só em 1 lugar.
  one('one'),

  /// Em 2 lugares, nenhum fora de casa.
  two('two'),

  /// Em 3 ou mais lugares, nenhum fora de casa.
  three('three'),

  /// Em 2 ou mais lugares, com pelo menos uma cópia fora de casa (ou na nuvem).
  offsite('offsite');

  const HealthBand(this.sql);
  final String sql;

  static HealthBand fromSql(String v) => values.firstWhere((b) => b.sql == v);

  /// Ordem do pior para o melhor (itens agrupados ficam no pior entre os membros).
  int get rank => index;
}

/// Contagem por faixa (fotos e vídeos; um conteúdo conferido conta uma vez).
class HealthCounts {
  const HealthCounts(this.files, this.bytes, {this.full321 = 0, this.mayBeMore = 0});
  final Map<HealthBand, int> files;
  final Map<HealthBand, int> bytes;

  /// Regra 3-2-1 completa: 3 ou mais lugares, um deles fora de casa.
  final int full321;

  /// Quantos podem estar em mais lugares do que o número mostrado (discos de
  /// identidade incerta: o número é o mínimo garantido).
  final int mayBeMore;

  int filesIn(HealthBand b) => files[b] ?? 0;
  int bytesIn(HealthBand b) => bytes[b] ?? 0;
  int get totalFiles => files.values.fold(0, (a, b) => a + b);

  static const empty = HealthCounts({}, {});
}

/// "O que o FotoAtlas ainda não sabe": pendências que impedem dizer "tudo seguro".
class HealthUnknowns {
  const HealthUnknowns({
    this.checking = 0,
    this.unreadable = 0,
    this.cloudOnly = 0,
    this.corrupt = 0,
    this.unreadFolders = 0,
    this.neverScanned = const [],
    this.partlyScanned = const [],
    this.uncertainDisks = const [],
  });

  /// Fotos e vídeos ainda não conferidos (fila de conferência).
  final int checking;

  /// Não puderam ser conferidos (erro de leitura ou mudaram durante a leitura).
  final int unreadable;

  /// Somente na nuvem (o arquivo não está no disco; não conta como cópia).
  final int cloudOnly;

  /// Possivelmente corrompidos (verificação de integridade): não contam.
  final int corrupt;

  /// Pastas que não puderam ser lidas no último escaneamento.
  final int unreadFolders;

  /// Dispositivos nunca escaneados (ids).
  final List<String> neverScanned;

  /// Dispositivos escaneados só em parte ("Só algumas pastas") (ids).
  final List<String> partlyScanned;

  /// Dispositivos (ids) num disco que o FotoAtlas não identifica com certeza e que
  /// o usuário ainda não confirmou: as cópias neles contam como "talvez o mesmo
  /// disco" (não impedem "tudo protegido"; o número é o mínimo garantido).
  final List<String> uncertainDisks;

  bool get isEmpty =>
      checking == 0 &&
      unreadable == 0 &&
      cloudOnly == 0 &&
      corrupt == 0 &&
      unreadFolders == 0 &&
      neverScanned.isEmpty &&
      partlyScanned.isEmpty;
}

/// Saúde de um dispositivo: os conteúdos dele, pela faixa de cada um.
class SourceHealth {
  const SourceHealth({required this.sourceId, required this.counts, this.lastReadAt});
  final String sourceId;
  final HealthCounts counts;

  /// Fim do último escaneamento concluído (desconectado conta pelo último
  /// escaneamento, regra 9: a data aparece na tela).
  final DateTime? lastReadAt;
}

/// Painel "Saúde do backup".
class HealthReport {
  const HealthReport({
    required this.overall,
    required this.perSource,
    required this.unknowns,
    required this.computedAt,
  });
  final HealthCounts overall;
  final Map<String, SourceHealth> perSource;
  final HealthUnknowns unknowns;
  final DateTime computedAt;

  /// Tudo em 2 lugares ou mais e nada pendente. Nunca verdadeiro com
  /// pendência ou com o catálogo vazio (ADR 0030).
  bool get allProtected =>
      unknowns.isEmpty &&
      overall.totalFiles > 0 &&
      overall.filesIn(HealthBand.one) == 0 &&
      overall.filesIn(HealthBand.checking) == 0;
}

/// Saúde do backup (regra 3-2-1, ADR 0030). Só consulta o catálogo.
///
/// - **Lugar** = disco físico de identidade confiável ou confirmada pelo
///   usuário (o celular é um disco próprio, pelo serial); uma fonte marcada
///   "nuvem" é um lugar próprio. Discos de identidade incerta contam como
///   "talvez o mesmo disco": o número é o **mínimo garantido**.
/// - Cópia = instância `present`, conferida e não corrompida, de fonte não
///   esquecida; fonte desconectada conta pelo último escaneamento (regra 9).
/// - Conteúdo ainda não conferido fica em [HealthBand.checking], por arquivo.
class HealthService {
  HealthService(this.db, this.sources);

  final CatalogDatabase db;
  final SourcesService sources;

  /// Por conteúdo conferido: `places_min`, `places_max`, `away` e `band`.
  /// Usado também pelo filtro da Biblioteca ([FilterKind.places]).
  static String contentBandsCte({bool mediaOnly = true}) =>
      '''
      hinst AS MATERIALIZED (
        SELECT fi.id, fi.source_id, fi.content_id, fi.size_bytes,
          CASE
            WHEN s.place = 'cloud' THEN 'cloud:' || s.id
            -- Celular: um aparelho nunca é o mesmo disco de um HD ou do PC.
            WHEN (d.identity_confidence = 'reliable' OR d.user_confirmed) AND d.bus_type = 'mtp' THEN 'phone:' || d.id
            WHEN d.identity_confidence = 'reliable' OR d.user_confirmed THEN 'disk:' || d.id
          END AS sure_place,
          'maybe:' || COALESCE(CAST(s.physical_disk_id AS TEXT), 'src:' || s.id) AS any_place,
          s.place IN ('offsite', 'cloud') AS away
        FROM file_instances fi
        JOIN sources s ON s.id = fi.source_id AND s.forgotten_at IS NULL
        LEFT JOIN physical_disks d ON d.id = s.physical_disk_id
        WHERE fi.availability = 'present' AND fi.hash_status = 'done' AND fi.content_id IS NOT NULL
          AND fi.integrity != 'possibly_corrupt'
          ${mediaOnly ? 'AND fi.ext IN ${MediaTypes.sqlList(MediaTypes.media)}' : ''}
      ),
      hcontent AS MATERIALIZED (
        SELECT content_id, MAX(size_bytes) AS size_bytes,
          COUNT(DISTINCT sure_place) AS sure_n,
          COUNT(DISTINCT CASE WHEN sure_place LIKE 'disk:%' THEN sure_place END) AS sure_disks,
          COUNT(DISTINCT CASE WHEN sure_place IS NULL THEN any_place END) AS maybe_n,
          MAX(away) AS away
        FROM hinst GROUP BY content_id
      ),
      hband AS MATERIALIZED (
        SELECT content_id, size_bytes, away,
          -- Um disco incerto pode ser o mesmo que outro disco (nunca a nuvem marcada).
          sure_n + CASE WHEN sure_disks = 0 AND maybe_n > 0 THEN 1 ELSE 0 END AS places_min,
          sure_n + maybe_n AS places_max
        FROM hcontent
      ),
      content_band AS MATERIALIZED (
        SELECT content_id, size_bytes, places_min, places_max, away,
          CASE
            WHEN places_min >= 2 AND away THEN 'offsite'
            WHEN places_min >= 3 THEN 'three'
            WHEN places_min = 2 THEN 'two'
            ELSE 'one'
          END AS band
        FROM hband
      )
      ''';

  /// Arquivos presentes ainda não conferidos (faixa "Ainda conferindo").
  static String _checkingWhere(String media) =>
      "fi.availability = 'present' AND fi.hash_status = 'pending' AND fi.integrity != 'possibly_corrupt' $media";

  Future<HealthReport> report() async {
    final media = 'AND fi.ext IN ${MediaTypes.sqlList(MediaTypes.media)}';
    final cte = contentBandsCte();
    final readsFrom = <ResultSetImplementation<dynamic, dynamic>>{db.fileInstances, db.sources, db.physicalDisks};

    // Uma consulta só (o cálculo por conteúdo roda uma vez): o geral (source_id
    // nulo) e cada dispositivo.
    final rows = await db
        .customSelect(
          'WITH $cte, per AS (SELECT DISTINCT source_id, content_id FROM hinst) '
          'SELECT NULL AS source_id, band, COUNT(*) AS n, COALESCE(SUM(size_bytes), 0) AS b, '
          'SUM(CASE WHEN places_min >= 3 AND away THEN 1 ELSE 0 END) AS full321, '
          'SUM(CASE WHEN places_max > places_min THEN 1 ELSE 0 END) AS more '
          'FROM content_band GROUP BY band '
          'UNION ALL '
          'SELECT per.source_id, cb.band, COUNT(*), COALESCE(SUM(cb.size_bytes), 0), '
          'SUM(CASE WHEN cb.places_min >= 3 AND cb.away THEN 1 ELSE 0 END), '
          'SUM(CASE WHEN cb.places_max > cb.places_min THEN 1 ELSE 0 END) '
          'FROM per JOIN content_band cb ON cb.content_id = per.content_id GROUP BY per.source_id, cb.band',
          readsFrom: readsFrom,
        )
        .get();
    final overallRows = [
      for (final r in rows)
        if (r.readNullable<String>('source_id') == null) r,
    ];
    final perRows = [
      for (final r in rows)
        if (r.readNullable<String>('source_id') != null) r,
    ];
    final checkingRows = await db
        .customSelect(
          'SELECT fi.source_id, COUNT(*) AS n, COALESCE(SUM(fi.size_bytes), 0) AS b FROM file_instances fi '
          'JOIN sources s ON s.id = fi.source_id AND s.forgotten_at IS NULL '
          'WHERE ${_checkingWhere(media)} GROUP BY fi.source_id',
          readsFrom: readsFrom,
        )
        .get();
    final extra = await db
        .customSelect(
          '''
          SELECT
            (SELECT COUNT(*) FROM file_instances fi JOIN sources s ON s.id = fi.source_id AND s.forgotten_at IS NULL
              WHERE fi.availability = 'present' AND fi.hash_status IN ('error', 'changed_during_read') $media) AS unreadable,
            (SELECT COUNT(*) FROM file_instances fi JOIN sources s ON s.id = fi.source_id AND s.forgotten_at IS NULL
              WHERE fi.availability = 'cloud_only' $media) AS cloud,
            (SELECT COUNT(*) FROM file_instances fi JOIN sources s ON s.id = fi.source_id AND s.forgotten_at IS NULL
              WHERE fi.availability = 'present' AND fi.integrity = 'possibly_corrupt' AND NOT ${settledCorruptSql('fi')}
              $media) AS corrupt,
            (SELECT COUNT(DISTINCT se.scan_id || '|' || se.rel_path) FROM scan_errors se
              JOIN scans sc ON sc.id = se.scan_id
              JOIN sources s ON s.id = sc.source_id AND s.forgotten_at IS NULL
              WHERE se.kind != 'reparse_point_skipped'
                AND sc.id = (SELECT MAX(x.id) FROM scans x WHERE x.source_id = sc.source_id AND x.status = 'completed'))
              AS unread_folders
          ''',
          readsFrom: {...readsFrom, db.scans, db.scanErrors},
        )
        .getSingle();
    final lastRead = {
      for (final r
          in await db
              .customSelect(
                "SELECT source_id, MAX(finished_at) AS at FROM scans WHERE status = 'completed' GROUP BY source_id",
                readsFrom: {db.scans},
              )
              .get())
        r.read<String>('source_id'): r.readNullable<int>('at'),
    };
    final views = await sources.list();

    HealthCounts counts(Iterable<QueryRow> rows, [QueryRow? checking]) {
      final files = <HealthBand, int>{};
      final bytes = <HealthBand, int>{};
      var full321 = 0, more = 0;
      for (final r in rows) {
        final band = HealthBand.fromSql(r.read<String>('band'));
        files[band] = (files[band] ?? 0) + r.read<int>('n');
        bytes[band] = (bytes[band] ?? 0) + r.read<int>('b');
        full321 += r.read<int>('full321');
        more += r.read<int>('more');
      }
      if (checking != null && checking.read<int>('n') > 0) {
        files[HealthBand.checking] = checking.read<int>('n');
        bytes[HealthBand.checking] = checking.read<int>('b');
      }
      return HealthCounts(files, bytes, full321: full321, mayBeMore: more);
    }

    final bySource = <String, List<QueryRow>>{};
    for (final r in perRows) {
      (bySource[r.read<String>('source_id')] ??= []).add(r);
    }
    final checkingBySource = {for (final r in checkingRows) r.read<String>('source_id'): r};
    var checkingN = 0, checkingB = 0;
    for (final r in checkingRows) {
      checkingN += r.read<int>('n');
      checkingB += r.read<int>('b');
    }
    final overall = counts(overallRows);
    return HealthReport(
      overall: HealthCounts(
        {...overall.files, if (checkingN > 0) HealthBand.checking: checkingN},
        {...overall.bytes, if (checkingN > 0) HealthBand.checking: checkingB},
        full321: overall.full321,
        mayBeMore: overall.mayBeMore,
      ),
      perSource: {
        for (final v in views)
          v.id: SourceHealth(
            sourceId: v.id,
            counts: counts(bySource[v.id] ?? const [], checkingBySource[v.id]),
            lastReadAt: lastRead[v.id] == null
                ? null
                : DateTime.fromMillisecondsSinceEpoch(lastRead[v.id]!, isUtc: true),
          ),
      },
      unknowns: HealthUnknowns(
        checking: checkingN,
        unreadable: extra.read<int>('unreadable'),
        cloudOnly: extra.read<int>('cloud'),
        corrupt: extra.read<int>('corrupt'),
        unreadFolders: extra.read<int>('unread_folders'),
        neverScanned: [
          for (final v in views)
            if (v.wholeScannedAt == null && !v.partlyScanned) v.id,
        ],
        partlyScanned: [
          for (final v in views)
            if (v.partlyScanned) v.id,
        ],
        uncertainDisks: [
          for (final r
              in await db
                  .customSelect(
                    'SELECT s.id FROM sources s JOIN physical_disks d ON d.id = s.physical_disk_id '
                    "WHERE s.forgotten_at IS NULL AND d.identity_confidence != 'reliable' AND NOT d.user_confirmed "
                    'ORDER BY s.name',
                    readsFrom: {db.sources, db.physicalDisks},
                  )
                  .get())
            r.read<String>('id'),
        ],
      ),
      computedAt: DateTime.now(),
    );
  }

  /// "É um disco à parte": o usuário confirma que o disco de [sourceId] (de
  /// identidade incerta) é diferente dos outros. Só o catálogo muda; a partir
  /// daí as cópias nele contam como um lugar próprio (ADR 0030).
  Future<void> confirmDisk(String sourceId) async {
    final n = await db.customUpdate(
      'UPDATE physical_disks SET user_confirmed = 1 WHERE id = (SELECT physical_disk_id FROM sources WHERE id = ?)',
      variables: [Variable.withString(sourceId)],
      updates: {db.physicalDisks},
    );
    if (n == 0) throw SourceException('O disco deste dispositivo não é conhecido.');
  }

  /// Relatório reativo, recalculado no máximo a cada [interval] enquanto o
  /// catálogo muda (a conferência grava em lotes).
  Stream<HealthReport> watch({Duration interval = const Duration(seconds: 2)}) {
    late StreamController<HealthReport> controller;
    StreamSubscription<Object?>? sub;
    Timer? timer;
    var dirty = false;
    var computing = false;

    Future<void> compute() async {
      if (computing) {
        dirty = true;
        return;
      }
      computing = true;
      try {
        do {
          dirty = false;
          final r = await report();
          if (!controller.isClosed) controller.add(r);
        } while (dirty && !controller.isClosed);
      } catch (e, st) {
        if (!controller.isClosed) controller.addError(e, st);
      } finally {
        computing = false;
      }
    }

    controller = StreamController<HealthReport>(
      onListen: () {
        compute();
        sub = db
            .tableUpdates(
              TableUpdateQuery.onAllTables([
                db.fileInstances,
                db.sources,
                db.physicalDisks,
                db.scans,
                db.integrityChecks,
              ]),
            )
            .listen((_) {
              if (timer?.isActive ?? false) {
                dirty = true;
                return;
              }
              compute();
              timer = Timer(interval, () {
                if (dirty) compute();
              });
            });
      },
      onCancel: () async {
        timer?.cancel();
        await sub?.cancel();
      },
    );
    return controller.stream;
  }
}
