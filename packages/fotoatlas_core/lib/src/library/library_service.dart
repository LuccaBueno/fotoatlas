import 'dart:async';
import 'dart:typed_data';

import 'package:drift/drift.dart';

import '../catalog/catalog_database.dart';
import '../coverage/coverage_service.dart';
import '../health/health_service.dart';
import '../items/media_items_service.dart';
import '../metadata/capture_date.dart';
import '../metadata/effective_dates.dart';
import '../sources/media_types.dart';
import '../util/clock.dart';
import 'library_filter.dart';

/// Resultado de uma consulta: só IDs e chaves de ordenação (a galeria nunca
/// carrega a biblioteca inteira; os detalhes vêm por página, spec §10).
class LibraryIndex {
  LibraryIndex(this.ids, this.utc, this.day, this.moment, {this.provisionalCount = 0});

  /// IDs de conteúdo, na ordem da linha do tempo. **Negativo** = item
  /// provisório: `-id` do arquivo (`file_instances`) ainda sem conteúdo
  /// conferido, mostrado logo depois do escaneamento ([isProvisional]).
  final Int64List ids;

  /// Quantos itens provisórios ("conferindo…") há em [ids].
  final int provisionalCount;

  static bool isProvisional(int id) => id < 0;

  /// Instante efetivo (ms UTC); [noDate] = sem data.
  final Int64List utc;

  /// Dia local AAAAMMDD (0 = sem data).
  final Int32List day;

  /// Momento (0 = nenhum).
  final Int32List moment;

  static const noDate = -0x7FFFFFFFFFFFFFFF;
  static final empty = LibraryIndex(Int64List(0), Int64List(0), Int32List(0), Int32List(0));

  int get length => ids.length;
}

/// Um item da galeria (um conteúdo; cópias idênticas aparecem uma vez).
class LibraryItem {
  const LibraryItem({
    required this.contentId,
    required this.name,
    required this.ext,
    required this.mediaType,
    required this.sizeBytes,
    required this.copies,
    required this.backup,
    this.local,
    this.utcMs,
    this.confidence = DateConfidence.none,
    this.dateSource = DateSource.none,
    this.corrected = false,
    this.conflict = false,
    this.momentId,
    this.width,
    this.height,
    this.durationMs,
    this.make,
    this.model,
    this.hasGps = false,
    this.metaError,
    this.sha256Hex,
    this.places = const [],
    this.provisional = false,
    this.groupKind,
    this.groupFiles = 0,
  });

  /// Item agrupado (RAW+JPEG, Live Photo) de que este é a foto principal.
  final MediaItemKind? groupKind;

  /// Arquivos do item agrupado (0 = sozinho).
  final int groupFiles;

  /// ID do conteúdo; negativo num item [provisional] (`-id` do arquivo).
  final int contentId;

  /// Ainda conferindo: só os dados do escaneamento (nome, tamanho, data do
  /// nome ou do arquivo). Vira um item normal quando a conferência termina.
  final bool provisional;

  /// Nome de uma das cópias (a primeira encontrada).
  final String name;
  final String ext;
  final String mediaType;
  final int sizeBytes;
  final int copies;
  final BackupState backup;
  final WallTime? local;
  final int? utcMs;
  final DateConfidence confidence;
  final DateSource dateSource;
  final bool corrected;
  final bool conflict;
  final int? momentId;
  final int? width;
  final int? height;
  final int? durationMs;
  final String? make;
  final String? model;
  final bool hasGps;
  final String? metaError;
  final String? sha256Hex;

  /// Nomes dos dispositivos onde há cópia (para "só existe no Pixel").
  final List<String> places;

  /// Hora incerta: baixa confiança, não corrigida nem confirmada.
  bool get uncertain => (confidence == DateConfidence.low || confidence == DateConfidence.none) && !corrected;
}

/// Onde um conteúdo está (painel de detalhes: "todas as localizações").
class ItemLocation {
  const ItemLocation({
    required this.sourceId,
    required this.sourceName,
    required this.sourceKind,
    required this.relPath,
    required this.availability,
    required this.hashStatus,
    this.mtime,
  });
  final String sourceId;
  final String sourceName;
  final String sourceKind;
  final String relPath;
  final String availability;
  final String hashStatus;
  final DateTime? mtime;
}

/// Tudo de um item para o painel de detalhes.
class LibraryItemDetail {
  const LibraryItemDetail({
    required this.item,
    required this.locations,
    required this.candidates,
    this.extracted,
    this.extractedConfidence,
    this.extractedSource,
    this.correction,
    this.manualNote,
    this.lens,
    this.iso,
    this.aperture,
    this.exposureS,
    this.focalMm,
    this.lat,
    this.lon,
    this.fps,
    this.videoCodec,
    this.audioCodec,
    this.serial,
    this.software,
    this.extractor,
    this.offsetMin,
    this.group,
  });

  final LibraryItem item;
  final List<ItemLocation> locations;

  /// O item agrupado a que este arquivo pertence (`null` = sozinho).
  final ItemGroup? group;

  /// Todas as datas candidatas encontradas (com a origem).
  final List<DateCandidate> candidates;

  /// Data extraída do arquivo (antes das correções).
  final WallTime? extracted;
  final DateConfidence? extractedConfidence;
  final DateSource? extractedSource;
  final ClockCorrection? correction;
  final String? manualNote;
  final String? lens;
  final int? iso;
  final double? aperture;
  final double? exposureS;
  final double? focalMm;
  final double? lat;
  final double? lon;
  final double? fps;
  final String? videoCodec;
  final String? audioCodec;
  final String? serial;
  final String? software;
  final String? extractor;
  final int? offsetMin;
}

/// Pontos do mapa: conteúdo, latitude e longitude (mesma posição nos três).
class MapPoints {
  const MapPoints(this.ids, this.lat, this.lon);
  final Int64List ids;
  final Float64List lat;
  final Float64List lon;
  int get length => ids.length;
}

/// Um item agrupado, para o painel de detalhes (desagrupar).
class ItemGroup {
  const ItemGroup({required this.id, required this.kind, required this.primaryContentId, required this.files});
  final int id;
  final MediaItemKind kind;
  final int primaryContentId;

  /// (conteúdo, papel `photo`/`raw`/`video`, nome de uma cópia).
  final List<(int, String, String)> files;
}

/// Contagens para os chips de filtro.
class LibraryFacets {
  const LibraryFacets({
    required this.total,
    required this.years,
    required this.sources,
    required this.cameras,
    required this.types,
    required this.toConfirm,
    required this.noDate,
    required this.pendingContent,
    required this.pendingMetadata,
  });
  final int total;
  final Map<int, int> years;

  /// fonte → itens com cópia nela.
  final Map<String, int> sources;

  /// 'fabricante\u0001modelo' → itens.
  final Map<String, int> cameras;
  final Map<String, int> types;
  final int toConfirm;
  final int noDate;

  /// Arquivos de mídia ainda sem conteúdo conferido (não aparecem até a conferência).
  final int pendingContent;

  /// Conteúdos ainda sem metadados lidos.
  final int pendingMetadata;
}

/// Resumo da seleção (barra fixa: "523 itens · 4,2 GB · …").
class SelectionSummary {
  const SelectionSummary({
    required this.items,
    required this.bytes,
    required this.files,
    required this.backup,
    this.withVerifiedCopy = 0,
  });
  final int items;
  final int bytes;

  /// Arquivos que a cópia leva (um por conteúdo, com os do grupo: RAW+JPEG
  /// = 2), o mesmo número da prévia de cópia. As cópias que o conteúdo já
  /// tem em outros dispositivos não entram aqui (ver [withVerifiedCopy]).
  final int files;

  /// Itens que já têm cópia conferida em mais de um dispositivo.
  final int withVerifiedCopy;
  final Map<BackupState, int> backup;
}

/// Filtro salvo com nome.
class SavedFilter {
  const SavedFilter({required this.id, required this.name, required this.filter});
  final int id;
  final String name;
  final LibraryFilter filter;
}

/// Consultas da Biblioteca. Só lê o catálogo.
class LibraryService {
  LibraryService(this.db, {DateStrategy Function()? strategy}) : _strategy = strategy ?? (() => const DateStrategy());
  final CatalogDatabase db;

  /// Fuso e prioridade atuais (para a data provisória pelo nome/arquivo).
  final DateStrategy Function() _strategy;

  static const _base =
      "FROM contents c LEFT JOIN media_metadata mm ON mm.content_id = c.id "
      "WHERE c.media_type IN ('photo','raw','video') AND c.id IN (SELECT x.content_id FROM file_instances x "
      "JOIN sources xs ON xs.id = x.source_id AND xs.forgotten_at IS NULL "
      "WHERE x.availability = 'present' AND x.content_id IS NOT NULL)";

  /// Arquivos que acompanham a foto principal de um item agrupado (RAW,
  /// vídeo da Live Photo): não aparecem sozinhos na grade.
  static const _secondarySql =
      'SELECT m.content_id FROM media_item_members m JOIN media_items i ON i.id = m.item_id '
      'WHERE i.split_at IS NULL AND m.content_id <> i.primary_content_id';

  static const _grouped = '$_base AND c.id NOT IN ($_secondarySql)';

  /// Filtros por arquivo (tipo, extensão, backup) mostram cada arquivo
  /// sozinho; os outros mostram o item agrupado uma vez só.
  static String _from(LibraryFilter f) =>
      f.conditions.any((c) => const {FilterKind.types, FilterKind.extensions, FilterKind.backup}.contains(c.kind))
      ? _base
      : _grouped;

  /// Avisa quando algo que muda a Biblioteca foi gravado.
  Stream<void> get changes => db
      .tableUpdates(
        TableUpdateQuery.onAllTables([
          db.mediaMetadata,
          db.contents,
          db.fileInstances,
          db.moments,
          db.sources,
          db.mediaItems,
        ]),
      )
      .map((_) {});

  /// Nenhuma fonte cadastrada está dentro de outra (mesmo volume, pasta
  /// dentro de pasta)? Então cada cópia é um arquivo físico diferente.
  Future<bool> _sourcesDisjoint() async {
    final rows = await db
        .customSelect(
          'SELECT lower(volume_guid) AS v, lower(root_rel_path) AS r FROM sources '
          'WHERE forgotten_at IS NULL AND volume_guid IS NOT NULL',
        )
        .get();
    final byVolume = <String, List<String>>{};
    for (final r in rows) {
      (byVolume[r.read<String>('v')] ??= []).add(r.read<String>('r'));
    }
    for (final roots in byVolume.values) {
      for (var i = 0; i < roots.length; i++) {
        for (var j = 0; j < roots.length; j++) {
          if (i == j) continue;
          final a = roots[i], b = roots[j];
          if (a.isEmpty || a == b || b.startsWith('$a/')) return false;
        }
      }
    }
    return true;
  }

  Future<LibraryIndex> index(LibraryFilter filter, {bool ascending = false}) async {
    final (where, vars) = filter.toSql(simpleCopies: await _sourcesDisjoint());
    final dir = ascending ? 'ASC' : 'DESC';
    // Uma linha só, com o índice inteiro em texto: 100 mil linhas soltas
    // custariam caro para atravessar do isolate do catálogo até aqui.
    final row = await db
        .customSelect(
          "SELECT group_concat(c.id || ',' || COALESCE(mm.eff_utc_ms, '') || ',' || "
          "COALESCE(replace(mm.eff_day, '-', ''), '') || ',' || COALESCE(mm.moment_id, ''), ';' "
          'ORDER BY (mm.eff_utc_ms IS NULL), mm.eff_utc_ms $dir, c.id $dir) AS idx, COUNT(*) AS n '
          '${_from(filter)} AND $where',
          variables: vars,
        )
        .getSingle();
    final n = row.read<int>('n');
    final ids = Int64List(n), utc = Int64List(n);
    final day = Int32List(n), moment = Int32List(n);
    final text = row.readNullable<String>('idx') ?? '';
    var pos = 0;
    int? next(String sep) {
      final end = text.indexOf(sep, pos);
      final s = text.substring(pos, end < 0 ? text.length : end);
      pos = end < 0 ? text.length : end + 1;
      return s.isEmpty ? null : int.parse(s);
    }

    for (var i = 0; i < n; i++) {
      ids[i] = next(',')!;
      utc[i] = next(',') ?? LibraryIndex.noDate;
      day[i] = next(',') ?? 0;
      moment[i] = next(';') ?? 0;
    }
    _momentsOnStartDay(day, moment);
    final index = LibraryIndex(ids, utc, day, moment);
    final provisional = await _provisional(filter);
    return provisional.isEmpty ? index : _merge(index, provisional, ascending: ascending);
  }

  // --- Itens provisórios ("conferindo…") -------------------------------------

  static const _provisionalKinds = {
    FilterKind.sources,
    FilterKind.types,
    FilterKind.extensions,
    FilterKind.coverage,
    FilterKind.places,
  };

  static const _provisionalSql =
      'SELECT fi.id, fi.source_id, fi.name, fi.ext, fi.size_bytes, fi.mtime, s.name AS source_name '
      'FROM file_instances fi JOIN sources s ON s.id = fi.source_id AND s.forgotten_at IS NULL '
      "WHERE fi.availability = 'present' AND fi.content_id IS NULL AND fi.hash_status = 'pending' "
      "AND fi.integrity != 'possibly_corrupt'";

  /// Fotos e vídeos escaneados que ainda esperam a conferência (spec §10):
  /// aparecem logo, com a data do nome ou do arquivo. Só sem filtro ou com
  /// filtros que o escaneamento já responde (dispositivo, tipo, extensão);
  /// com os outros (data efetiva, backup, câmera…) esperam a conferência.
  Future<List<_Provisional>> _provisional(LibraryFilter filter) async {
    if (filter.any || filter.conditions.any((c) => !_provisionalKinds.contains(c.kind))) return const [];
    final rows = await db.customSelect('$_provisionalSql AND fi.ext IN ${MediaTypes.sqlList(MediaTypes.media)}').get();
    if (rows.isEmpty) return const [];
    // Situação de backup (como nos cartões): a mesma classificação da cobertura.
    final states = filter.conditions.where((c) => c.kind == FilterKind.coverage).toList();
    final inState = <int, Set<String>>{};
    if (states.isNotEmpty) {
      for (final r
          in await db
              .customSelect(
                'WITH ${CoverageService.instancesCte(mediaOnly: true)} SELECT id, state FROM classified '
                "WHERE content_id IS NULL OR hash_status != 'done'",
              )
              .get()) {
        (inState[r.read<int>('id')] ??= {}).add(r.read<String>('state'));
      }
    }
    final strategy = _strategy();
    final out = <_Provisional>[];
    for (final r in rows) {
      final ext = r.read<String>('ext');
      final source = r.read<String>('source_id');
      final type = MediaTypes.mediaTypeOf(ext);
      var keep = true;
      for (final c in filter.conditions) {
        final hit = switch (c.kind) {
          FilterKind.sources => c.values.map((v) => '$v').contains(source),
          FilterKind.types => c.values.map((v) => '$v').contains(type),
          FilterKind.coverage => c.values.map((v) => '$v').any((inState[r.read<int>('id')] ?? const {}).contains),
          // Provisório = ainda não conferido.
          FilterKind.places => c.values.map((v) => '$v').contains(HealthBand.checking.sql),
          _ => c.values.map((v) => '$v'.toLowerCase()).contains(ext),
        };
        if (hit == c.negate) keep = false;
      }
      if (keep) out.add(_Provisional.of(r, strategy));
    }
    return out;
  }

  /// Junta os provisórios ao índice, na mesma ordem (sem data no fim).
  static LibraryIndex _merge(LibraryIndex index, List<_Provisional> extra, {required bool ascending}) {
    final n = index.length + extra.length;
    final order = List<int>.generate(n, (i) => i);
    int utcOf(int i) => i < index.length ? index.utc[i] : extra[i - index.length].utc;
    int idOf(int i) => i < index.length ? index.ids[i] : -extra[i - index.length].instanceId;
    order.sort((a, b) {
      final ua = utcOf(a), ub = utcOf(b);
      final na = ua == LibraryIndex.noDate, nb = ub == LibraryIndex.noDate;
      if (na != nb) return na ? 1 : -1;
      final byTime = ascending ? ua.compareTo(ub) : ub.compareTo(ua);
      if (byTime != 0) return byTime;
      // Mesmo instante: a ordem original do índice; provisórios depois.
      if ((a < index.length) != (b < index.length)) return a < index.length ? -1 : 1;
      return a < index.length ? a.compareTo(b) : idOf(b).compareTo(idOf(a));
    });
    final ids = Int64List(n), utc = Int64List(n);
    final day = Int32List(n), moment = Int32List(n);
    for (var k = 0; k < n; k++) {
      final i = order[k];
      if (i < index.length) {
        ids[k] = index.ids[i];
        utc[k] = index.utc[i];
        day[k] = index.day[i];
        moment[k] = index.moment[i];
      } else {
        final p = extra[i - index.length];
        ids[k] = -p.instanceId;
        utc[k] = p.utc;
        day[k] = p.day;
      }
    }
    // Provisórios que caem no meio de um momento ficam nele (senão o momento
    // apareceria partido em dois cabeçalhos).
    var k = 0;
    while (k < n) {
      if (ids[k] >= 0) {
        k++;
        continue;
      }
      var e = k;
      while (e < n && ids[e] < 0) {
        e++;
      }
      if (k > 0 && e < n && moment[k - 1] != 0 && moment[k - 1] == moment[e]) {
        for (var x = k; x < e; x++) {
          moment[x] = moment[k - 1];
        }
      }
      k = e;
    }
    _momentsOnStartDay(day, moment);
    return LibraryIndex(ids, utc, day, moment, provisionalCount: extra.length);
  }

  Future<List<LibraryItem>> _provisionalItems(List<int> instanceIds) async {
    if (instanceIds.isEmpty) return const [];
    final rows = await db.customSelect('$_provisionalSql AND fi.id IN (${instanceIds.join(',')})').get();
    final strategy = _strategy();
    return [
      for (final r in rows)
        () {
          final p = _Provisional.of(r, strategy);
          return LibraryItem(
            contentId: -p.instanceId,
            name: r.read<String>('name'),
            ext: r.read<String>('ext'),
            mediaType: MediaTypes.mediaTypeOf(r.read<String>('ext')),
            sizeBytes: r.read<int>('size_bytes'),
            copies: 1,
            backup: BackupState.unknown,
            local: p.wall,
            utcMs: p.utc == LibraryIndex.noDate ? null : p.utc,
            confidence: p.confidence,
            dateSource: p.source,
            places: [r.read<String>('source_name')],
            provisional: true,
          );
        }(),
    ];
  }

  /// Um momento que atravessa a meia-noite (23:30–00:15) aparece uma vez só,
  /// no dia em que começa: cada sequência seguida do mesmo momento fica com o
  /// menor dia dela (vale nas duas ordens da linha do tempo).
  static void _momentsOnStartDay(Int32List day, Int32List moment) {
    var i = 0;
    while (i < moment.length) {
      final m = moment[i];
      var j = i + 1;
      while (j < moment.length && moment[j] == m) {
        j++;
      }
      if (m != 0 && j - i > 1) {
        var first = day[i];
        for (var k = i + 1; k < j; k++) {
          if (day[k] != 0 && (first == 0 || day[k] < first)) first = day[k];
        }
        for (var k = i; k < j; k++) {
          if (day[k] != 0) day[k] = first;
        }
      }
      i = j;
    }
  }

  /// Fotos e vídeos com local que o filtro encontra, para o mapa (só o
  /// catálogo; nada sai do computador). Itens agrupados aparecem uma vez.
  Future<MapPoints> mapPoints(LibraryFilter filter) async {
    final (where, vars) = filter.toSql(simpleCopies: await _sourcesDisjoint());
    final row = await db
        .customSelect(
          "SELECT group_concat(c.id || ',' || mm.lat || ',' || mm.lon, ';') AS pts, COUNT(*) AS n "
          '${_from(filter)} AND mm.lat IS NOT NULL AND mm.lon IS NOT NULL AND $where',
          variables: vars,
        )
        .getSingle();
    final n = row.read<int>('n');
    final ids = Int64List(n);
    final lat = Float64List(n), lon = Float64List(n);
    final text = row.readNullable<String>('pts') ?? '';
    var i = 0;
    for (final p in text.isEmpty ? const <String>[] : text.split(';')) {
      final parts = p.split(',');
      ids[i] = int.parse(parts[0]);
      lat[i] = double.parse(parts[1]);
      lon[i] = double.parse(parts[2]);
      i++;
    }
    return MapPoints(ids, lat, lon);
  }

  /// Só a contagem (para os chips e o Início).
  Future<int> count(LibraryFilter filter) async {
    final (where, vars) = filter.toSql(simpleCopies: await _sourcesDisjoint());
    return (await db.customSelect('SELECT COUNT(*) AS n ${_from(filter)} AND $where', variables: vars).getSingle())
        .read<int>('n');
  }

  /// Detalhes de uma página de itens, na ordem de [ids].
  Future<List<LibraryItem>> items(List<int> ids) async {
    if (ids.isEmpty) return const [];
    if (ids.any(LibraryIndex.isProvisional)) {
      final real = await items([
        for (final id in ids)
          if (id >= 0) id,
      ]);
      final extra = await _provisionalItems([
        for (final id in ids)
          if (id < 0) -id,
      ]);
      final byId = {
        for (final i in [...real, ...extra]) i.contentId: i,
      };
      return [for (final id in ids) ?byId[id]];
    }
    final list = ids.join(',');
    final rows = await db.customSelect('''
          SELECT c.id, c.media_type, c.size_bytes, hex(c.sha256) AS sha,
            mm.eff_local, mm.eff_utc_ms, mm.eff_confidence, mm.eff_source, mm.clock_correction_id, mm.date_conflict,
            mm.moment_id, mm.width, mm.height, mm.duration_ms, mm.make, mm.model, mm.lat, mm.meta_status, mm.meta_error,
            (SELECT fi.name FROM file_instances fi WHERE fi.content_id = c.id AND fi.availability != 'missing' ORDER BY fi.id LIMIT 1) AS name,
            (SELECT fi.ext FROM file_instances fi WHERE fi.content_id = c.id ORDER BY fi.id LIMIT 1) AS ext,
            (SELECT group_concat(name, char(31)) FROM (SELECT DISTINCT s.name FROM file_instances fi
              JOIN sources s ON s.id = fi.source_id AND s.forgotten_at IS NULL
              WHERE fi.content_id = c.id AND fi.availability = 'present' ORDER BY s.name)) AS places,
            b.copies, b.state
          FROM contents c
          LEFT JOIN media_metadata mm ON mm.content_id = c.id
          LEFT JOIN (${LibraryFilter.backupStatesSql(onlyIds: list)}) b ON b.content_id = c.id
          WHERE c.id IN ($list)
          ''').get();
    final groups = await _groupsOf(list);
    final byId = {for (final r in rows) r.read<int>('id'): _item(r, groups[r.read<int>('id')])};
    return [for (final id in ids) ?byId[id]];
  }

  /// Itens agrupados cuja foto principal está em [list]: tipo, quantos
  /// arquivos e a pior situação de backup entre eles (o RAW sem backup não
  /// some atrás de um JPEG com backup).
  Future<Map<int, (MediaItemKind, int, BackupState)>> _groupsOf(String list) async {
    final rows = await db.customSelect('''
      SELECT i.primary_content_id AS p, i.kind, m.content_id FROM media_items i
      JOIN media_item_members m ON m.item_id = i.id
      WHERE i.split_at IS NULL AND i.primary_content_id IN ($list)
      ''').get();
    if (rows.isEmpty) return const {};
    final members = <int, List<int>>{};
    final kinds = <int, MediaItemKind>{};
    for (final r in rows) {
      (members[r.read<int>('p')] ??= []).add(r.read<int>('content_id'));
      kinds[r.read<int>('p')] = MediaItemKind.fromSql(r.read<String>('kind'));
    }
    final all = {for (final m in members.values) ...m}.join(',');
    final states = {
      for (final r
          in await db
              .customSelect('SELECT content_id, state FROM (${LibraryFilter.backupStatesSql(onlyIds: all)})')
              .get())
        r.read<int>('content_id'): _backup(r.readNullable<String>('state')),
    };
    int rank(BackupState s) => switch (s) {
      BackupState.corrupt => -1,
      BackupState.single => 0,
      BackupState.unknown => 1,
      BackupState.probable => 2,
      BackupState.verified => 3,
      BackupState.independent => 4,
    };
    return {
      for (final MapEntry(key: p, value: ids) in members.entries)
        p: (
          kinds[p]!,
          ids.length,
          ids.map((id) => states[id] ?? BackupState.single).reduce((a, b) => rank(a) <= rank(b) ? a : b),
        ),
    };
  }

  static BackupState _backup(String? state) => switch (state) {
    'independent' => BackupState.independent,
    'verified' => BackupState.verified,
    'single' => BackupState.single,
    _ => BackupState.unknown,
  };

  static LibraryItem _item(QueryRow r, [(MediaItemKind, int, BackupState)? group]) => LibraryItem(
    contentId: r.read<int>('id'),
    name: r.readNullable<String>('name') ?? '',
    ext: r.readNullable<String>('ext') ?? '',
    mediaType: r.read<String>('media_type'),
    sizeBytes: r.read<int>('size_bytes'),
    copies: r.readNullable<int>('copies') ?? 0,
    backup: group?.$3 ?? _backup(r.readNullable<String>('state')),
    local: parseWall(r.readNullable<String>('eff_local')),
    utcMs: r.readNullable<int>('eff_utc_ms'),
    confidence: DateConfidence.fromSql(r.readNullable<String>('eff_confidence')),
    dateSource: DateSource.fromSql(r.readNullable<String>('eff_source')),
    corrected: r.readNullable<int>('clock_correction_id') != null || r.readNullable<String>('eff_source') == 'manual',
    conflict: (r.readNullable<int>('date_conflict') ?? 0) == 1,
    momentId: r.readNullable<int>('moment_id'),
    width: r.readNullable<int>('width'),
    height: r.readNullable<int>('height'),
    durationMs: r.readNullable<int>('duration_ms'),
    make: r.readNullable<String>('make'),
    model: r.readNullable<String>('model'),
    hasGps: r.readNullable<double>('lat') != null,
    metaError: r.readNullable<String>('meta_status') == 'error' ? r.readNullable<String>('meta_error') : null,
    sha256Hex: r.readNullable<String>('sha')?.toLowerCase(),
    places: r.readNullable<String>('places')?.split(String.fromCharCode(31)) ?? const [],
    groupKind: group?.$1,
    groupFiles: group?.$2 ?? 0,
  );

  static ItemLocation _location(QueryRow l) => ItemLocation(
    sourceId: l.read<String>('source_id'),
    sourceName: l.read<String>('name'),
    sourceKind: l.read<String>('kind'),
    relPath: l.read<String>('rel_path'),
    availability: l.read<String>('availability'),
    hashStatus: l.read<String>('hash_status'),
    mtime: switch (l.readNullable<int>('mtime')) {
      final ft? when ft > 0 => DateTime.fromMillisecondsSinceEpoch((ft - 116444736000000000) ~/ 10000, isUtc: true),
      _ => null,
    },
  );

  Future<LibraryItemDetail?> detail(int contentId) async {
    final item = (await items([contentId])).firstOrNull;
    if (item == null) return null;
    if (item.provisional) {
      final l = await db
          .customSelect(
            'SELECT fi.source_id, s.name, s.kind, fi.rel_path, fi.availability, fi.hash_status, fi.mtime '
            'FROM file_instances fi JOIN sources s ON s.id = fi.source_id WHERE fi.id = ?',
            variables: [Variable.withInt(-contentId)],
          )
          .getSingleOrNull();
      return LibraryItemDetail(item: item, locations: [?l == null ? null : _location(l)], candidates: const []);
    }
    final mm = await db
        .customSelect('SELECT * FROM media_metadata WHERE content_id = ?', variables: [Variable.withInt(contentId)])
        .getSingleOrNull();
    final locs = await db
        .customSelect(
          'SELECT fi.source_id, s.name, s.kind, fi.rel_path, fi.availability, fi.hash_status, fi.mtime '
          'FROM file_instances fi JOIN sources s ON s.id = fi.source_id AND s.forgotten_at IS NULL '
          'WHERE fi.content_id = ? ORDER BY s.name, fi.rel_path',
          variables: [Variable.withInt(contentId)],
        )
        .get();
    ClockCorrection? correction;
    final cid = mm?.readNullable<int>('clock_correction_id');
    if (cid != null) {
      final r = await db
          .customSelect('SELECT * FROM clock_corrections WHERE id = ?', variables: [Variable.withInt(cid)])
          .getSingleOrNull();
      if (r != null) correction = ClockCorrection.fromRow(r);
    }
    final manual = await db
        .customSelect(
          'SELECT note FROM date_corrections WHERE content_id = ? AND superseded_at IS NULL',
          variables: [Variable.withInt(contentId)],
        )
        .getSingleOrNull();
    return LibraryItemDetail(
      item: item,
      locations: [for (final l in locs) _location(l)],
      candidates: DateStrategy.candidatesFromJson(mm?.readNullable<String>('candidates_json')),
      extracted: parseWall(mm?.readNullable<String>('capture_local')),
      extractedConfidence: mm == null ? null : DateConfidence.fromSql(mm.readNullable<String>('date_confidence')),
      extractedSource: mm == null ? null : DateSource.fromSql(mm.readNullable<String>('date_source')),
      correction: correction,
      manualNote: manual?.readNullable<String>('note'),
      lens: mm?.readNullable<String>('lens'),
      iso: mm?.readNullable<int>('iso'),
      aperture: mm?.readNullable<double>('aperture'),
      exposureS: mm?.readNullable<double>('exposure_s'),
      focalMm: mm?.readNullable<double>('focal_mm'),
      lat: mm?.readNullable<double>('lat'),
      lon: mm?.readNullable<double>('lon'),
      fps: mm?.readNullable<double>('fps'),
      videoCodec: mm?.readNullable<String>('video_codec'),
      audioCodec: mm?.readNullable<String>('audio_codec'),
      serial: mm?.readNullable<String>('body_serial'),
      software: mm?.readNullable<String>('software'),
      extractor: mm?.readNullable<String>('extractor'),
      offsetMin: mm?.readNullable<int>('eff_offset_min'),
      group: await _groupDetail(contentId),
    );
  }

  Future<ItemGroup?> _groupDetail(int contentId) async {
    final rows = await db
        .customSelect(
          '''
          SELECT i.id, i.kind, i.primary_content_id, m.content_id, m.role,
            (SELECT fi.name FROM file_instances fi WHERE fi.content_id = m.content_id AND fi.availability != 'missing'
             ORDER BY fi.id LIMIT 1) AS name
          FROM media_items i JOIN media_item_members m ON m.item_id = i.id
          WHERE i.split_at IS NULL AND i.id IN (SELECT item_id FROM media_item_members WHERE content_id = ?)
          ORDER BY i.id, m.content_id = i.primary_content_id DESC, m.role, m.content_id
          ''',
          variables: [Variable.withInt(contentId)],
        )
        .get();
    if (rows.isEmpty) return null;
    final first = rows.first;
    return ItemGroup(
      id: first.read<int>('id'),
      kind: MediaItemKind.fromSql(first.read<String>('kind')),
      primaryContentId: first.read<int>('primary_content_id'),
      files: [
        for (final r in rows)
          if (r.read<int>('id') == first.read<int>('id'))
            (r.read<int>('content_id'), r.read<String>('role'), r.readNullable<String>('name') ?? ''),
      ],
    );
  }

  Future<LibraryFacets> facets() async {
    Future<Map<K, int>> group<K>(String sql, K Function(QueryRow) key) async => {
      for (final r in await db.customSelect(sql).get()) key(r): r.read<int>('n'),
    };
    final total = await count(LibraryFilter.empty);
    final years = await group<int>(
      'SELECT mm.eff_year AS y, COUNT(*) AS n $_grouped AND mm.eff_year IS NOT NULL GROUP BY mm.eff_year',
      (r) => r.read<int>('y'),
    );
    final cameras = await group<String>(
      "SELECT COALESCE(mm.make, '') || char(1) || COALESCE(mm.model, '') AS k, COUNT(*) AS n $_grouped "
      'AND (mm.make IS NOT NULL OR mm.model IS NOT NULL) GROUP BY k',
      (r) => r.read<String>('k'),
    );
    final types = await group<String>(
      'SELECT c.media_type AS k, COUNT(*) AS n $_base GROUP BY c.media_type',
      (r) => r.read<String>('k'),
    );
    final sources = await group<String>(
      "SELECT fi.source_id AS k, COUNT(DISTINCT fi.content_id) AS n FROM file_instances fi "
      "JOIN contents c ON c.id = fi.content_id AND c.media_type IN ('photo','raw','video') "
      "WHERE fi.availability = 'present' GROUP BY fi.source_id",
      (r) => r.read<String>('k'),
    );
    final (tc, tv) = const LibraryFilter([FilterCondition(FilterKind.toConfirm)]).toSql();
    final toConfirm = (await db.customSelect('SELECT COUNT(*) AS n $_grouped AND $tc', variables: tv).getSingle())
        .read<int>('n');
    final noDate = (await db.customSelect('SELECT COUNT(*) AS n $_grouped AND mm.eff_utc_ms IS NULL').getSingle())
        .read<int>('n');
    final media = "('photo','raw','video')";
    final pendingContent =
        (await db
                .customSelect(
                  "SELECT COUNT(*) AS n FROM file_instances fi JOIN sources s ON s.id = fi.source_id AND s.forgotten_at IS NULL "
                  "WHERE fi.availability = 'present' AND fi.hash_status = 'pending' "
                  "AND fi.ext IN ${MediaTypes.sqlList(MediaTypes.media)}",
                )
                .getSingle())
            .read<int>('n');
    final pendingMetadata =
        (await db
                .customSelect(
                  'SELECT COUNT(*) AS n FROM contents c LEFT JOIN media_metadata mm ON mm.content_id = c.id '
                  "WHERE c.media_type IN $media AND (mm.content_id IS NULL OR mm.meta_status = 'partial')",
                )
                .getSingle())
            .read<int>('n');
    return LibraryFacets(
      total: total,
      years: years,
      sources: sources,
      cameras: cameras,
      types: types,
      toConfirm: toConfirm,
      noDate: noDate,
      pendingContent: pendingContent,
      pendingMetadata: pendingMetadata,
    );
  }

  Future<SelectionSummary> summarize(Iterable<int> contentIds) async {
    final selected = contentIds.toSet();
    if (selected.isEmpty) return const SelectionSummary(items: 0, bytes: 0, files: 0, backup: {});
    // Item agrupado (RAW+JPEG, Live Photo): tamanho, arquivos e backup contam
    // o grupo inteiro, como a cópia (que leva todos os arquivos do grupo).
    final ids = {...selected, ...await _groupMembers(selected.toList())}.toList();
    var bytes = 0, files = 0, withCopy = 0;
    final backup = <BackupState, int>{};
    const chunk = 20000;
    final selectedList = selected.toList();
    for (var i = 0; i < selectedList.length; i += chunk) {
      final part = selectedList.sublist(i, (i + chunk).clamp(0, selectedList.length)).join(',');
      withCopy +=
          (await db
                  .customSelect(
                    'SELECT COUNT(*) AS n FROM (SELECT content_id FROM file_instances fi '
                    'JOIN sources s ON s.id = fi.source_id AND s.forgotten_at IS NULL '
                    "WHERE fi.content_id IN ($part) AND fi.availability = 'present' AND fi.hash_status = 'done' "
                    'GROUP BY content_id HAVING COUNT(DISTINCT fi.source_id) > 1)',
                  )
                  .getSingle())
              .read<int>('n');
    }
    for (var i = 0; i < ids.length; i += chunk) {
      final part = ids.sublist(i, (i + chunk).clamp(0, ids.length)).join(',');
      // Um arquivo por conteúdo (como a cópia), não um por cópia catalogada.
      final r = await db
          .customSelect(
            'SELECT COALESCE(SUM(size_bytes), 0) AS b, COUNT(*) AS f FROM contents WHERE id IN ($part) '
            "AND id IN (SELECT content_id FROM file_instances WHERE content_id IN ($part) AND availability = 'present')",
          )
          .getSingle();
      bytes += r.read<int>('b');
      files += r.read<int>('f');
      for (final s
          in await db
              .customSelect(
                'SELECT state, COUNT(*) AS n FROM (${LibraryFilter.backupStatesSql(onlyIds: part)}) GROUP BY state',
              )
              .get()) {
        final st = BackupState.values.byName(s.read<String>('state'));
        backup[st] = (backup[st] ?? 0) + s.read<int>('n');
      }
    }
    return SelectionSummary(
      items: selected.length,
      bytes: bytes,
      files: files,
      backup: backup,
      withVerifiedCopy: withCopy,
    );
  }

  /// Conteúdos dos itens agrupados ativos que têm algum de [ids].
  Future<List<int>> _groupMembers(List<int> ids) async {
    final out = <int>[];
    for (var i = 0; i < ids.length; i += 20000) {
      final part = ids.sublist(i, (i + 20000).clamp(0, ids.length)).join(',');
      for (final r in await db.customSelect('''
        SELECT m.content_id FROM media_item_members m JOIN media_items i ON i.id = m.item_id
        WHERE i.split_at IS NULL AND i.id IN (SELECT item_id FROM media_item_members WHERE content_id IN ($part))
        ''').get()) {
        out.add(r.read<int>('content_id'));
      }
    }
    return out;
  }

  // --- Filtros salvos ---------------------------------------------------------

  Future<List<SavedFilter>> savedFilters() async => [
    for (final r in await db.customSelect('SELECT id, name, definition_json FROM saved_filters ORDER BY name').get())
      SavedFilter(
        id: r.read<int>('id'),
        name: r.read<String>('name'),
        filter: LibraryFilter.fromJson(r.read<String>('definition_json')),
      ),
  ];

  /// Salva (ou substitui, pelo nome) um filtro. Só catálogo.
  Future<int> saveFilter(String name, LibraryFilter filter) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) throw ArgumentError('Dê um nome ao filtro.');
    final now = nowMs();
    return db.customInsert(
      'INSERT INTO saved_filters (name, definition_json, created_at, updated_at) VALUES (?, ?, ?, ?) '
      'ON CONFLICT(name) DO UPDATE SET definition_json = excluded.definition_json, updated_at = excluded.updated_at',
      variables: [
        Variable.withString(trimmed),
        Variable.withString(filter.toJson()),
        Variable.withInt(now),
        Variable.withInt(now),
      ],
      updates: {db.savedFilters},
    );
  }

  Future<void> deleteFilter(int id) => db.customUpdate(
    'DELETE FROM saved_filters WHERE id = ?',
    variables: [Variable.withInt(id)],
    updates: {db.savedFilters},
    updateKind: UpdateKind.delete,
  );
}

/// Arquivo escaneado ainda sem conteúdo conferido, com a data provisória
/// (nome do arquivo ou data de modificação; nunca lê o arquivo).
class _Provisional {
  const _Provisional(this.instanceId, this.utc, this.day, this.wall, this.confidence, this.source);

  final int instanceId;
  final int utc;
  final int day;
  final WallTime? wall;
  final DateConfidence confidence;
  final DateSource source;

  factory _Provisional.of(QueryRow r, DateStrategy strategy) {
    final id = r.read<int>('id');
    final ft = r.readNullable<int>('mtime');
    final ms = ft == null || ft <= 0 ? 0 : (ft - 116444736000000000) ~/ 10000;
    final resolved = strategy.resolve([
      ?filenameDate(r.read<String>('name')),
      if (ms > 0) DateCandidate(source: DateSource.filesystem, utcMs: ms),
    ]);
    if (resolved == null) return _Provisional(id, LibraryIndex.noDate, 0, null, DateConfidence.none, DateSource.none);
    final w = resolved.wall;
    return _Provisional(
      id,
      resolved.utcMs,
      w.year * 10000 + w.month * 100 + w.day,
      w,
      resolved.confidence,
      resolved.source,
    );
  }
}
