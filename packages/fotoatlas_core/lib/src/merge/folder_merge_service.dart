import 'dart:async';

import 'package:drift/drift.dart';

import '../catalog/catalog_database.dart';
import '../dedupe/dedupe_models.dart';
import '../dedupe/dedupe_service.dart';
import '../ops/copy_models.dart';
import '../ops/copy_pump.dart';
import '../ops/names.dart' show cleanFolder;
import '../ops/reorg_models.dart';
import '../ops/reorg_service.dart';
import '../platform/win_fs.dart' show joinNative;
import '../scan/scan_service.dart';
import '../sources/media_types.dart';
import '../sources/sources_service.dart';

/// Duas pastas do mesmo dispositivo com muito conteúdo em comum (ADR 0034).
class FolderPair {
  const FolderPair({
    required this.a,
    required this.b,
    required this.aCount,
    required this.bCount,
    required this.common,
  });

  /// Pastas (relativas à raiz do dispositivo, com `/`; `''` = a raiz).
  final String a;
  final String b;

  /// Conteúdos conferidos diretamente em cada pasta.
  final int aCount;
  final int bCount;
  final int common;
  int get onlyA => aCount - common;
  int get onlyB => bCount - common;

  /// Quanto da pasta menor também está na outra (0 a 1).
  double get share => common / (aCount < bCount ? aCount : bCount);
}

/// Um arquivo da pasta que sai que já está na pasta que fica.
class MergeRepeated {
  const MergeRepeated({
    required this.instanceId,
    required this.contentId,
    required this.relPath,
    required this.sizeBytes,
    required this.keepInstanceId,
    required this.keepRelPath,
  });
  final int instanceId;
  final int contentId;
  final String relPath;
  final int sizeBytes;
  final int keepInstanceId;
  final String keepRelPath;
}

/// Prévia completa de "juntar a pasta [from] em [into]" (nada muda antes de
/// confirmar cada passo).
class MergePlan {
  const MergePlan({
    required this.sourceId,
    required this.sourceName,
    required this.from,
    required this.into,
    required this.unique,
    required this.repeated,
    required this.notReady,
    required this.otherFiles,
    this.kept = const [],
    this.openMoveId,
    this.moveDone = false,
    this.blocker,
  });
  final String sourceId;
  final String sourceName;
  final String from;
  final String into;

  /// Passo 1: os únicos, que vão para [into] (nome igual com outro conteúdo ganha sufixo).
  final List<PlannedMove> unique;

  /// Passo 2: os repetidos, que podem ir para a Lixeira (fica a cópia de [into]).
  final List<MergeRepeated> repeated;

  /// Fotos e vídeos de [from] ainda não conferidos (bloqueiam: não dá para saber).
  final int notReady;

  /// Arquivos que não são foto nem vídeo: ficam onde estão.
  final int otherFiles;

  /// Fotos e vídeos de [from] que ficam onde estão nos dois passos, com o
  /// motivo (ex.: parte de um RAW+JPEG ou Live Photo nesta pasta; repetido com
  /// arquivo acompanhante): nada é separado.
  final List<String> kept;

  /// Reorganização ainda aberta (em andamento, pausada ou com atenção) neste
  /// dispositivo: nenhum dos dois passos começa até ela terminar (Tarefas).
  final String? openMoveId;

  /// O passo 1 deste par já terminou (registro no diário, não na tela).
  final bool moveDone;

  /// Motivo para não poder juntar.
  final String? blocker;

  /// Só os arquivos principais (fotos e vídeos), sem os acompanhantes.
  Iterable<PlannedMove> get _principals => unique.where((m) => m.sidecarOf == null);
  int get uniqueCount => _principals.length;
  int get uniqueBytes => unique.fold(0, (s, m) => s + m.size);
  int get repeatedBytes => repeated.fold(0, (s, r) => s + r.sizeBytes);
  int get renamedForConflict => _principals.where((m) => m.renamedForConflict).length;
  bool get canMove => blocker == null && unique.isNotEmpty;

  /// O passo 2 só depois do 1: quando ele terminou (mesmo com arquivos que
  /// ficaram) ou quando não havia nada único para mover.
  bool get canClean => blocker == null && repeated.isNotEmpty && (moveDone || unique.isEmpty);

  /// Por que o passo 2 ainda não está liberado (`null` = liberado ou sem repetidos).
  String? get cleanWaiting {
    if (repeated.isEmpty || canClean) return null;
    if (blocker != null) return blocker;
    return 'O passo 2 fica liberado depois que o passo 1 terminar.';
  }
}

/// Resultado de conferir os únicos antes de mover.
class MergeMoveStart {
  const MergeMoveStart(this.operationId, this.changed, {this.cancelled = false});

  /// A conferência foi cancelada antes de mover qualquer coisa.
  final bool cancelled;

  /// A reorganização criada (`null` se nada sobrou para mover).
  final String? operationId;

  /// Únicos que mudaram ou sumiram desde a prévia: ficaram de fora, com o motivo.
  final List<String> changed;
}

/// "Pastas parecidas" e juntar em dois passos (Fase 10.6, ADR 0034):
///
/// 1. mover os arquivos únicos da pasta que sai para a que fica, pela
///    **reorganização** (mesmo disco, diário, Desfazer), depois de reconferir o
///    conteúdo de cada um;
/// 2. só depois, numa tela própria, o **Limpar repetidos** restrito à pasta
///    que sai, com a cópia da pasta que fica — reconferência na hora, só
///    Lixeira, nunca a última cópia.
///
/// Nunca os dois num passo só. Só no mesmo dispositivo; nunca celular.
class FolderMergeService {
  FolderMergeService(this.db, this.sources, this.scans, this.reorg, this.dedupe);

  final CatalogDatabase db;
  final SourcesService sources;
  final ScanService scans;
  final ReorgService reorg;
  final DedupeService dedupe;

  static String _media() => MediaTypes.sqlList(MediaTypes.media);

  /// Pares de pastas de [sourceId] em que a pasta menor tem pelo menos
  /// [minShare] do conteúdo (e 2 ou mais conteúdos) também na outra. Só lê.
  Future<List<FolderPair>> pairs(String sourceId, {double minShare = 0.6}) async {
    final rows = await db
        .customSelect(
          "SELECT DISTINCT dir_rel_path AS dir, content_id FROM file_instances WHERE source_id = ? "
          "AND availability = 'present' AND hash_status = 'done' AND content_id IS NOT NULL AND ext IN ${_media()}",
          variables: [Variable.withString(sourceId)],
        )
        .get();
    final byDir = <String, Set<int>>{};
    final byContent = <int, Set<String>>{};
    for (final r in rows) {
      final d = r.read<String>('dir'), c = r.read<int>('content_id');
      (byDir[d] ??= {}).add(c);
      (byContent[c] ??= {}).add(d);
    }
    final common = <(String, String), int>{};
    for (final dirs in byContent.values) {
      final list = dirs.toList()..sort();
      for (var i = 0; i < list.length; i++) {
        for (var j = i + 1; j < list.length; j++) {
          common.update((list[i], list[j]), (n) => n + 1, ifAbsent: () => 1);
        }
      }
    }
    final out = [
      for (final MapEntry(key: (a, b), value: n) in common.entries)
        if (n >= 2) FolderPair(a: a, b: b, aCount: byDir[a]!.length, bCount: byDir[b]!.length, common: n),
    ]..removeWhere((p) => p.share < minShare);
    out.sort((x, y) => y.common.compareTo(x.common));
    return out;
  }

  /// Prévia completa de juntar [from] em [into] (arquivos diretamente em cada pasta).
  ///
  /// Os nomes das pastas são normalizados (`\` ou `/`, espaços, `/` no fim).
  /// Acompanhantes (.xmp, .aae, .thm) seguem o único que acompanham; um
  /// repetido com acompanhante e os arquivos de um item RAW+JPEG ou Live Photo
  /// com outro arquivo do mesmo item nesta pasta ficam onde estão, com o motivo
  /// (nada é separado).
  Future<MergePlan> plan(String sourceId, {required String from, required String into}) async {
    from = cleanFolder(from);
    into = cleanFolder(into);
    final source = await sources.byId(sourceId);
    String? blocker;
    if (source == null) {
      blocker = 'Dispositivo não encontrado.';
    } else if (source.kind == 'phone') {
      blocker = 'Celular: o FotoAtlas nunca move nem remove nada do celular.';
    } else if (sources.accessRoot(source) == null) {
      blocker = '"${source.name}" está desconectado. Conecte para juntar as pastas.';
    } else if (scans.runningProgress.values.any((p) => p.sourceId == sourceId)) {
      blocker = '"${source.name}" está sendo escaneado. Espere o escaneamento terminar.';
    } else if (from.toLowerCase() == into.toLowerCase()) {
      blocker = 'Escolha duas pastas diferentes.';
    }
    final fromRows = await db
        .customSelect(
          'SELECT id, content_id, rel_path, name, ext, size_bytes, mtime, hash_status FROM file_instances '
          "WHERE source_id = ? AND dir_rel_path = ? AND availability = 'present' ORDER BY rel_path",
          variables: [Variable.withString(sourceId), Variable.withString(from)],
        )
        .get();
    final intoRows = await db
        .customSelect(
          'SELECT id, content_id, rel_path, name, hash_status FROM file_instances '
          "WHERE source_id = ? AND dir_rel_path = ? AND availability = 'present' ORDER BY id",
          variables: [Variable.withString(sourceId), Variable.withString(into)],
        )
        .get();
    if (blocker == null && intoRows.isEmpty) {
      blocker = 'A pasta que fica ("$into") não tem arquivos no catálogo. Confira o nome ou escaneie de novo.';
    }
    // Passo 1 aberto (ou um Desfazer) neste dispositivo: espera terminar.
    final open = await db
        .customSelect(
          'SELECT id FROM operations WHERE dest_source_id = ? AND kind IN (?, ?) AND status IN '
          '(${OpStatus.open.map((_) => '?').join(',')}) ORDER BY created_at LIMIT 1',
          variables: [
            Variable.withString(sourceId),
            Variable.withString(OpKind.reorganize),
            Variable.withString(OpKind.undo),
            for (final s in OpStatus.open) Variable.withString(s),
          ],
        )
        .getSingleOrNull();
    final openMoveId = open?.read<String>('id');
    if (blocker == null && openMoveId != null) {
      blocker =
          'Há uma reorganização (ou um Desfazer) ainda aberta em "${source!.name}" — em andamento, pausada ou '
          'esperando você. Continue ou cancele em Tarefas; depois volte aqui.';
    }
    final done = await db
        .customSelect(
          'SELECT 1 FROM operations WHERE dest_source_id = ? AND kind = ? AND template = ? AND dest_root_rel = ? '
          "AND json_extract(params_json, '\$.folder') = ? AND status IN (?, ?) LIMIT 1",
          variables: [
            Variable.withString(sourceId),
            Variable.withString(OpKind.reorganize),
            Variable.withString(mergeTemplate),
            Variable.withString(into),
            Variable.withString(from),
            Variable.withString(OpStatus.completed),
            Variable.withString(OpStatus.completedWithErrors),
          ],
        )
        .getSingleOrNull();

    final intoByContent = <int, QueryRow>{};
    final taken = <String>{};
    for (final r in intoRows) {
      taken.add(r.read<String>('name').toLowerCase());
      final c = r.readNullable<int>('content_id');
      if (c != null && r.read<String>('hash_status') == 'done') intoByContent.putIfAbsent(c, () => r);
    }

    // Itens RAW+JPEG e Live Photo com 2 ou mais arquivos nesta pasta.
    final secondary = await reorg.planner.mediaItems?.secondaryToPrimary() ?? const <int, int>{};
    final primaries = secondary.values.toSet();
    int? itemOf(int c) => secondary[c] ?? (primaries.contains(c) ? c : null);
    final membersHere = <int, int>{};
    for (final r in fromRows) {
      final c = r.readNullable<int>('content_id');
      final item = c == null ? null : itemOf(c);
      if (item != null) membersHere.update(item, (n) => n + 1, ifAbsent: () => 1);
    }

    // Acompanhantes: mesmo nome com a extensão (IMG.JPG.xmp) ou sem (IMG.xmp).
    final mediaExts = MediaTypes.media;
    final sidecarRows = [
      for (final r in fromRows)
        if (MediaTypes.sidecar.contains(r.read<String>('ext'))) r,
    ];
    final mediaNames = {
      for (final r in fromRows)
        if (mediaExts.contains(r.read<String>('ext'))) r.read<String>('name').toLowerCase(),
    };
    final mediaStems = <String, int>{};
    for (final n in mediaNames) {
      mediaStems.update(_stem(n), (k) => k + 1, ifAbsent: () => 1);
    }
    final sidecarsOf = <String, List<(QueryRow, bool)>>{}; // nome da foto (minúsculo) → acompanhantes
    var other = 0;
    for (final s in sidecarRows) {
      final stem = _stem(s.read<String>('name')).toLowerCase();
      if (mediaNames.contains(stem)) {
        (sidecarsOf[stem] ??= []).add((s, true));
        continue;
      }
      // Sem a extensão: só se houver uma foto/vídeo só com esse nome base.
      final owner = mediaStems[stem] == 1 ? mediaNames.firstWhere((n) => _stem(n) == stem) : null;
      if (owner == null) {
        other++;
      } else {
        (sidecarsOf[owner] ??= []).add((s, false));
      }
    }

    var notReady = 0;
    final unique = <PlannedMove>[];
    final repeated = <MergeRepeated>[];
    final kept = <String>[];
    final movedContents = <int>{};
    for (final r in fromRows) {
      final ext = r.read<String>('ext');
      if (MediaTypes.sidecar.contains(ext)) continue; // contados acima
      if (!mediaExts.contains(ext)) {
        other++;
        continue;
      }
      final content = r.readNullable<int>('content_id');
      if (content == null || r.read<String>('hash_status') != 'done') {
        notReady++;
        continue;
      }
      final rel = r.read<String>('rel_path');
      final name = r.read<String>('name');
      final followers = sidecarsOf[name.toLowerCase()] ?? const <(QueryRow, bool)>[];
      final item = itemOf(content);
      if (item != null && (membersHere[item] ?? 0) > 1) {
        kept.add('"$rel" faz parte de uma foto RAW+JPEG ou Live Photo com outro arquivo nesta pasta: fica onde está.');
        other += followers.length;
        continue;
      }
      final keep = intoByContent[content];
      if (keep != null) {
        if (followers.isNotEmpty) {
          kept.add('"$rel" é repetido, mas tem arquivo acompanhante (.xmp, .aae…): fica onde está.');
          other += followers.length;
          continue;
        }
        repeated.add(
          MergeRepeated(
            instanceId: r.read<int>('id'),
            contentId: content,
            relPath: rel,
            sizeBytes: r.read<int>('size_bytes'),
            keepInstanceId: keep.read<int>('id'),
            keepRelPath: keep.read<String>('rel_path'),
          ),
        );
        continue;
      }
      // O mesmo conteúdo duas vezes na pasta que sai: move um, o outro fica
      // como repetido do que foi movido (vai para o passo 2 depois da mudança).
      if (!movedContents.add(content)) {
        other += followers.length;
        continue;
      }
      final newName = _freeName(name, taken);
      taken.add(newName.toLowerCase());
      unique.add(
        PlannedMove(
          instanceId: r.read<int>('id'),
          contentId: content,
          srcRelPath: rel,
          dstRelPath: _join(into, newName),
          size: r.read<int>('size_bytes'),
          mtime: r.readNullable<int>('mtime'),
          renamedForConflict: newName != name,
        ),
      );
      // Os acompanhantes seguem o nome final da foto.
      for (final (s, withExt) in followers) {
        final sName = s.read<String>('name');
        final sExt = sName.substring(sName.lastIndexOf('.'));
        final wanted = '${withExt ? newName : _stem(newName)}$sExt';
        final sFinal = _freeName(wanted, taken);
        taken.add(sFinal.toLowerCase());
        unique.add(
          PlannedMove(
            instanceId: s.read<int>('id'),
            contentId: s.readNullable<int>('content_id'),
            srcRelPath: s.read<String>('rel_path'),
            dstRelPath: _join(into, sFinal),
            size: s.read<int>('size_bytes'),
            mtime: s.readNullable<int>('mtime'),
            renamedForConflict: sFinal != sName,
            sidecarOf: rel,
          ),
        );
      }
    }
    if (blocker == null && notReady > 0) {
      blocker =
          '$notReady foto(s) ou vídeo(s) de "$from" ainda não foram conferidos: espere a conferência terminar '
          '(sem isso não dá para saber o que é único).';
    }
    return MergePlan(
      sourceId: sourceId,
      sourceName: source?.name ?? '?',
      from: from,
      into: into,
      unique: unique,
      repeated: repeated,
      notReady: notReady,
      otherFiles: other,
      kept: kept,
      openMoveId: openMoveId,
      moveDone: done != null,
      blocker: blocker,
    );
  }

  static String _join(String dir, String name) => dir.isEmpty ? name : '$dir/$name';

  static String _stem(String name) {
    final dot = name.lastIndexOf('.');
    return dot <= 0 ? name : name.substring(0, dot);
  }

  /// Nome livre em [taken] (minúsculas): `IMG.jpg`, `IMG_1.jpg`, `IMG_2.jpg`…
  static String _freeName(String name, Set<String> taken) {
    if (!taken.contains(name.toLowerCase())) return name;
    final dot = name.lastIndexOf('.');
    final base = dot <= 0 ? name : name.substring(0, dot);
    final ext = dot <= 0 ? '' : name.substring(dot);
    for (var n = 1; ; n++) {
      final candidate = '${base}_$n$ext';
      if (!taken.contains(candidate.toLowerCase())) return candidate;
    }
  }

  /// Passo 1: reconfere o conteúdo de cada único (o arquivo no disco é o da
  /// prévia) e cria a reorganização só com os que conferem. Os outros ficam
  /// de fora, com o motivo. Desfazível pelo Desfazer da reorganização.
  ///
  /// A conferência roda fora da tela (isolate), com [onProgress] (arquivos
  /// conferidos, total) e [stop] (cancelar antes de mover qualquer coisa).
  /// Também recusa se o plano ficou velho (outra reorganização aberta, passo 1
  /// já feito).
  Future<MergeMoveStart> startMove(
    MergePlan plan, {
    Future<void>? stop,
    void Function(int done, int total)? onProgress,
  }) async {
    if (!plan.canMove) throw StateError(plan.blocker ?? 'Nada para mover.');
    final fresh = await this.plan(plan.sourceId, from: plan.from, into: plan.into);
    if (fresh.blocker != null) throw StateError(fresh.blocker!);
    final source = (await sources.byId(plan.sourceId))!;
    final root = sources.accessRoot(source);
    if (root == null) throw StateError('"${source.name}" está desconectado.');
    final principals = [
      for (final m in plan.unique)
        if (m.sidecarOf == null) m,
    ];
    final sha = <int, Uint8List>{};
    final ids = {for (final m in principals) m.contentId!}.toList();
    for (var i = 0; i < ids.length; i += 500) {
      final chunk = ids.sublist(i, i + 500 > ids.length ? ids.length : i + 500);
      for (final r
          in await db
              .customSelect(
                'SELECT id, sha256 FROM contents WHERE id IN (${List.filled(chunk.length, '?').join(',')})',
                variables: [for (final id in chunk) Variable.withInt(id)],
              )
              .get()) {
        sha[r.read<int>('id')] = r.read<Uint8List>('sha256');
      }
    }
    var stopped = false;
    final stopFuture = (stop ?? Completer<void>().future)..then((_) => stopped = true);
    final passed = <String>{};
    final changed = <String>[];
    var done = 0;
    onProgress?.call(0, principals.length);
    for (final m in principals) {
      if (stopped) return const MergeMoveStart(null, [], cancelled: true);
      final path = joinNative(root, m.srcRelPath);
      final r = dedupe.useIsolate
          ? await hashDestFileInIsolate(path, stop: stopFuture)
          : await hashDestFile(path, shouldStop: () => stopped);
      if (r == null || stopped) return const MergeMoveStart(null, [], cancelled: true);
      if (r is PumpDone && _eq(r.sha256, sha[m.contentId])) {
        passed.add(m.srcRelPath);
      } else {
        changed.add('"${m.srcRelPath}" mudou ou sumiu desde a prévia: ficou onde estava.');
      }
      onProgress?.call(++done, principals.length);
    }
    // Acompanhantes só vão junto com a foto que passou na conferência.
    final ok = [
      for (final m in plan.unique)
        if (passed.contains(m.sidecarOf ?? m.srcRelPath)) m,
    ];
    if (ok.isEmpty) return MergeMoveStart(null, changed);
    final preview = ReorgPreview(
      request: ReorgRequest(
        sourceId: plan.sourceId,
        folder: plan.from,
        destFolder: plan.into,
        template: mergeTemplate,
        sidecars: false,
      ),
      sourceName: plan.sourceName,
      sourceDisplay: null,
      moves: ok,
      alreadyInPlace: 0,
      otherFiles: plan.otherFiles,
      notReady: plan.notReady,
      before: TreeNode('', ''),
      after: TreeNode('', ''),
    );
    return MergeMoveStart(await reorg.start(preview), changed);
  }

  /// Marca do modelo das reorganizações que vêm de "juntar pastas".
  static const mergeTemplate = '{juntar}';

  /// Passo 2 (só depois do 1, numa tela própria): a prévia do Limpar
  /// repetidos com os repetidos escolhidos de [from] (nada vem marcado), a
  /// cópia de [into] ficando. Recalculado agora: o que mudou fica de fora.
  Future<DedupePreview> cleanupPreview(
    String sourceId, {
    required String from,
    required String into,
    required Set<int> instanceIds,
  }) async {
    final fresh = await plan(sourceId, from: from, into: into);
    if (!fresh.canClean) {
      return DedupePreview(
        sourceId: sourceId,
        sourceName: fresh.sourceName,
        removals: const [],
        groups: 0,
        blocker: fresh.cleanWaiting ?? 'Nenhum repetido.',
      );
    }
    final picked = [
      for (final r in fresh.repeated)
        if (instanceIds.contains(r.instanceId)) r,
    ];
    final choices = [for (final r in picked) DedupeChoice(r.contentId, r.keepInstanceId)];
    // Só os arquivos marcados saem: um irmão não marcado (mesmo conteúdo, mesma
    // pasta) fica.
    return dedupe.preview(
      sourceId,
      {for (final c in choices) c.contentId: c}.values.toList(),
      onlyIn: fresh.from,
      onlyInstances: {for (final r in picked) r.instanceId},
    );
  }

  /// A prévia completa em CSV (`;`, UTF-8 com BOM): o que é único (origem →
  /// destino) e o que é repetido (e qual cópia fica). Quem grava é o app.
  static String csv(MergePlan p) {
    String q(Object? v) {
      final s = v?.toString() ?? '';
      return s.contains(';') || s.contains('"') ? '"${s.replaceAll('"', '""')}"' : s;
    }

    final b = StringBuffer('﻿')
      ..writeln('# FotoAtlas — juntar "${p.from}" em "${p.into}" no dispositivo "${p.sourceName}" (prévia; nada mudou)')
      ..writeln(
        '# Passo 1: ${p.unique.length} arquivo(s) único(s), ${p.uniqueBytes} bytes, vão para "${p.into}". '
        'Passo 2 (separado): ${p.repeated.length} repetido(s), ${p.repeatedBytes} bytes, podem ir para a Lixeira.',
      )
      ..writeln('passo;situação;arquivo;para onde (ou cópia que fica);tamanho (bytes)');
    for (final m in p.unique) {
      b.writeln(
        [
          '1',
          m.renamedForConflict ? 'único (nome já existia: ganha sufixo)' : 'único',
          m.srcRelPath,
          m.dstRelPath,
          m.size,
        ].map(q).join(';'),
      );
    }
    for (final r in p.repeated) {
      b.writeln(['2', 'repetido', r.relPath, r.keepRelPath, r.sizeBytes].map(q).join(';'));
    }
    return b.toString();
  }

  static bool _eq(List<int> a, List<int>? b) {
    if (b == null || a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
