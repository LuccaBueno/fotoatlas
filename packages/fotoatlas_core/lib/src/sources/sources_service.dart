import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:path/path.dart' as p;

import '../catalog/catalog_database.dart';
import '../devices/devices.dart';
import '../platform/win_fs.dart';
import '../util/clock.dart';
import '../util/uuid.dart';
import '../scan/scan_engine.dart' show isUnderScanRoots, scanRoots;
import 'identity.dart';
import 'media_types.dart';
import 'volumes.dart';

/// Erro de cadastro de fonte com mensagem pronta para o usuário (PT-BR).
class SourceException implements Exception {
  SourceException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Resolve um caminho escolhido pelo usuário para (raiz do volume, GUID).
abstract interface class PathResolver {
  ({String mountRoot, String volumeGuid}) resolve(String path);
}

class Win32PathResolver implements PathResolver {
  @override
  ({String mountRoot, String volumeGuid}) resolve(String path) {
    final root = volumeRootFor(path);
    if (root.startsWith(r'\\')) {
      throw SourceException('Pastas de rede ainda não são suportadas.');
    }
    try {
      return (mountRoot: root, volumeGuid: volumeGuidForRoot(root));
    } on Win32Exception {
      throw SourceException('Não foi possível identificar a unidade de "$path".');
    }
  }
}

enum SourceState { connected, disconnected, ambiguous }

/// Onde o dispositivo fica guardado (coluna `sources.place`, v12; ADR 0030).
enum SourcePlace {
  /// Em casa (padrão).
  home('home'),

  /// Guardado fora de casa (ex.: um HD na casa de um parente ou no trabalho).
  offsite('offsite'),

  /// Nuvem: uma pasta que o usuário diz que é sincronizada com a nuvem (ex.:
  /// OneDrive). O FotoAtlas não consulta serviço nenhum (regra 12).
  cloud('cloud');

  const SourcePlace(this.sql);
  final String sql;

  static SourcePlace fromSql(String? v) => values.firstWhere((p) => p.sql == v, orElse: () => home);
}

/// Fonte pronta para exibição.
class SourceView {
  const SourceView({
    required this.id,
    required this.name,
    required this.kind,
    required this.rootRelPath,
    required this.state,
    this.mountPath,
    this.lastConnectedAt,
    this.totalBytes,
    this.freeBytes,
    this.fileCount = 0,
    this.fileBytes = 0,
    this.mediaCount = 0,
    this.missingCount = 0,
    this.lastScan,
    this.candidates = const [],
    this.devicePlatform,
    this.deviceStatus,
    this.deviceSimulated = false,
    this.wholeScannedAt,
    this.scannedFolders = const [],
    this.place = SourcePlace.home,
    this.knownDiskId,
  });

  /// Disco físico, só quando identificado com certeza (ou confirmado pelo
  /// usuário); `null` = desconhecido ou incerto. Duas fontes com o mesmo valor
  /// ficam no mesmo disco (ex.: duas partições do mesmo HD; ADR 0031).
  final int? knownDiskId;

  final String id;
  final String name;

  /// `external_hd`, `internal`, `usb_stick`, `memory_card`, `phone`, `folder`.
  final String kind;
  final String rootRelPath;
  final SourceState state;

  /// Ponto de montagem atual (conectada) ou o último visto.
  final String? mountPath;
  final DateTime? lastConnectedAt;
  final int? totalBytes;
  final int? freeBytes;
  final int fileCount;
  final int fileBytes;
  final int mediaCount;
  final int missingCount;
  final ScanRow? lastScan;

  /// Volumes candidatos quando [state] é [SourceState.ambiguous].
  final List<VolumeInfo> candidates;

  /// Celular: `android`, `iphone`, `camera` ou `other`.
  final String? devicePlatform;

  /// Celular conectado: `ok`, `locked` ou `unauthorized` (`null` se desconectado).
  final String? deviceStatus;

  /// Celular simulado (demonstração/testes).
  final bool deviceSimulated;

  /// Fim do último escaneamento concluído da fonte inteira (`null` = nunca).
  final DateTime? wholeScannedAt;

  /// Pastas escaneadas sozinhas depois de [wholeScannedAt] (ou desde sempre,
  /// se a fonte inteira nunca foi escaneada), da mais recente para a mais antiga.
  final List<ScannedFolder> scannedFolders;

  /// Onde o dispositivo fica guardado (saúde do backup, ADR 0030).
  final SourcePlace place;

  /// Só algumas pastas foram escaneadas; o resto da fonte, nunca.
  bool get partlyScanned => wholeScannedAt == null && scannedFolders.isNotEmpty;

  /// Quando [relPath] foi escaneada pela última vez (por ela mesma, por uma
  /// pasta acima ou pela fonte inteira); `null` = nunca.
  DateTime? scannedAt(String relPath) {
    for (final f in scannedFolders) {
      if (isUnderScanRoots(relPath, [f.relPath])) return f.at;
    }
    return wholeScannedAt;
  }

  bool get isPhone => kind == 'phone';

  /// Conectado e pronto para ler (celular desbloqueado e autorizado).
  bool get isReady => isConnected && (!isPhone || deviceStatus == 'ok');

  bool get isConnected => state == SourceState.connected;

  /// Caminho para exibição (`E:\Fotos`), mesmo desconectada.
  String? get displayPath {
    final mount = mountPath;
    if (mount == null) return null;
    return rootRelPath.isEmpty ? mount : joinNative(mount, rootRelPath);
  }
}

/// Pasta escaneada sozinha (scan de algumas pastas) e quando terminou.
class ScannedFolder {
  const ScannedFolder(this.relPath, this.at);
  final String relPath;
  final DateTime at;
}

/// Quantos arquivos o catálogo conhece numa pasta (estimativa para escolher o
/// que escanear; só vale o que já foi escaneado alguma vez).
class FolderStats {
  const FolderStats(this.files, this.bytes);
  final int files;
  final int bytes;
}

/// Resultado do cadastro: a fonte e avisos (ex.: sobreposição com outra fonte).
class AddSourceResult {
  const AddSourceResult(this.sourceId, this.warnings);
  final String sourceId;
  final List<String> warnings;
}

/// Cadastro de fontes, reconhecimento independente da letra e conectividade.
class SourcesService {
  SourcesService(this.db, this.volumes, {PathResolver? resolver, this.devices})
    : resolver = resolver ?? Win32PathResolver();

  final CatalogDatabase db;
  final VolumeProvider volumes;
  final PathResolver resolver;

  /// Celulares (helper WPD). `null` sem helper: celulares ficam desconectados.
  final DeviceBackend? devices;

  final Map<String, MatchResult> _matches = {};
  final Map<String, DeviceInfo> _phones = {};
  List<DeviceInfo> _lastDevices = const [];
  final _stateChanges = StreamController<void>.broadcast();
  Timer? _monitor;
  bool _refreshing = false;
  List<VolumeInfo> _lastVolumes = const [];

  /// Avisa quando o estado de conexão de alguma fonte muda.
  Stream<void> get stateChanges => _stateChanges.stream;

  /// Volumes vistos na última verificação.
  List<VolumeInfo> get lastVolumes => _lastVolumes;

  /// Celulares vistos na última verificação.
  List<DeviceInfo> get lastDevices => _lastDevices;

  /// Celular conectado agora que corresponde à fonte, se houver.
  DeviceInfo? deviceFor(String sourceId) => _phones[sourceId];

  /// Ao abrir: nada está conectado até a primeira verificação.
  Future<void> init() async {
    await db.customUpdate('UPDATE sources SET connected = 0', updates: {db.sources});
  }

  /// Cadastra uma pasta ou unidade inteira a partir de um caminho.
  Future<AddSourceResult> addPath(String path, {String? name}) async {
    final full = p.normalize(p.absolute(path));
    if (!Directory(full).existsSync()) {
      throw SourceException('A pasta "$full" não existe ou não está acessível.');
    }
    final resolved = resolver.resolve(full);
    final all = await volumes.list();
    _lastVolumes = all;
    final volume = all.firstWhere(
      (v) => _normGuid(v.guidPath) == _normGuid(resolved.volumeGuid),
      orElse: () => throw SourceException('A unidade de "$full" não apareceu na lista de unidades.'),
    );
    if (volume.driveType == 'network' || volume.driveType == 'cdrom') {
      throw SourceException('Este tipo de unidade ainda não é suportado.');
    }

    final rel = _relativeTo(resolved.mountRoot, full);
    final existing = await (db.select(db.sources)..where((s) => s.forgottenAt.isNull())).get();
    final sameVolume = existing.where(
      (s) => s.volumeGuid != null && _normGuid(s.volumeGuid!) == _normGuid(volume.guidPath),
    );
    for (final s in sameVolume) {
      if (s.rootRelPath.toLowerCase() == rel.toLowerCase()) {
        throw SourceException('Esta pasta já está cadastrada como "${s.name}".');
      }
    }
    final warnings = <String>[
      for (final s in sameVolume)
        if (_isWithin(s.rootRelPath, rel))
          'Esta pasta fica dentro de "${s.name}". Os arquivos vão aparecer nas duas fontes, '
              'mas contam como uma cópia só.'
        else if (_isWithin(rel, s.rootRelPath))
          '"${s.name}" fica dentro desta pasta. Os arquivos vão aparecer nas duas fontes, '
              'mas contam como uma cópia só.',
    ];

    final diskId = await _upsertDisk(volume.primaryDisk);
    final now = nowMs();
    final id = uuidV4();
    await db
        .into(db.sources)
        .insert(
          SourcesCompanion.insert(
            id: id,
            name: (name?.trim().isNotEmpty ?? false) ? name!.trim() : _defaultName(full, rel, volume),
            kind: rel.isEmpty ? _kindFor(volume) : 'folder',
            volumeGuid: Value(volume.guidPath),
            volumeSerial: Value(volume.serial),
            volumeLabel: Value(volume.label),
            filesystem: Value(volume.fileSystem),
            volumeSizeBytes: Value(volume.totalBytes),
            physicalDiskId: Value(diskId),
            rootRelPath: Value(rel),
            lastMountPath: Value(volume.displayMount ?? resolved.mountRoot),
            connected: const Value(true),
            lastConnectedAt: Value(now),
            totalBytesLast: Value(volume.totalBytes),
            freeBytesLast: Value(volume.freeBytes),
            createdAt: now,
            updatedAt: now,
          ),
        );
    _matches[id] = Matched(volume, 100);
    _stateChanges.add(null);
    return AddSourceResult(id, warnings);
  }

  /// Celulares conectados agora (para "Adicionar celular"), com a fonte já
  /// cadastrada de cada um, se houver.
  Future<List<(DeviceInfo, String?)>> listDevices() async {
    final backend = devices;
    if (backend == null) return const [];
    final list = _lastDevices = await backend.list();
    final phones = await (db.select(db.sources)..where((s) => s.forgottenAt.isNull() & s.kind.equals('phone'))).get();
    return [for (final d in list) (d, _phoneRowFor(d, phones)?.id)];
  }

  /// Unidades conectadas agora que dá para cadastrar inteiras (HD, SSD,
  /// pendrive, cartão), com a fonte já cadastrada de cada uma, se houver.
  /// Ficam de fora a partição do sistema, unidades sem letra, rede e CD/DVD.
  Future<List<(VolumeInfo, String?)>> listDrives() async {
    final all = _lastVolumes = await volumes.list();
    final registered = await (db.select(
      db.sources,
    )..where((s) => s.forgottenAt.isNull() & s.volumeGuid.isNotNull() & s.rootRelPath.equals(''))).get();
    return [
      for (final v in all)
        if (!v.isSystem && v.displayMount != null && v.driveType != 'network' && v.driveType != 'cdrom')
          (v, registered.where((s) => _normGuid(s.volumeGuid!) == _normGuid(v.guidPath)).firstOrNull?.id),
    ];
  }

  /// Tipo de fonte de uma unidade inteira (`external_hd`, `internal`,
  /// `usb_stick` ou `memory_card`).
  static String kindForVolume(VolumeInfo v) => _kindFor(v);

  /// Cadastra um celular conectado. Só grava no catálogo (nada no aparelho).
  Future<AddSourceResult> addPhone(String deviceId, {String? name}) async {
    final backend = devices;
    if (backend == null) throw SourceException('A leitura de celulares não está disponível.');
    final list = _lastDevices = await backend.list();
    final device = list.where((d) => d.deviceId == deviceId).firstOrNull;
    if (device == null) throw SourceException('O celular não está mais conectado. Conecte o cabo e tente de novo.');
    final phones = await (db.select(db.sources)..where((s) => s.forgottenAt.isNull() & s.kind.equals('phone'))).get();
    final existing = _phoneRowFor(device, phones);
    if (existing != null) throw SourceException('Este celular já está cadastrado como "${existing.name}".');

    final diskId = await _upsertPhoneDisk(device);
    final now = nowMs();
    final id = uuidV4();
    await db
        .into(db.sources)
        .insert(
          SourcesCompanion.insert(
            id: id,
            name: (name?.trim().isNotEmpty ?? false) ? name!.trim() : device.friendlyName,
            kind: 'phone',
            deviceId: Value(device.deviceId),
            deviceModel: Value(device.model),
            deviceSerial: Value(device.serial),
            devicePlatform: Value(device.platform),
            physicalDiskId: Value(diskId),
            connected: const Value(true),
            lastConnectedAt: Value(now),
            totalBytesLast: Value(device.totalBytes),
            freeBytesLast: Value(device.freeBytes),
            createdAt: now,
            updatedAt: now,
          ),
        );
    _phones[id] = device;
    _stateChanges.add(null);
    return AddSourceResult(id, [
      if (device.serial == null)
        'Este celular não informa número de série: se ele for ligado em outra porta USB, '
            'pode ser preciso confirmar que é o mesmo.',
    ]);
  }

  /// Fonte cadastrada para [device]: pelo serial; sem serial, pelo ID WPD.
  static SourceRow? _phoneRowFor(DeviceInfo device, List<SourceRow> phones) {
    for (final row in phones) {
      if (device.serial != null && row.deviceSerial != null) {
        if (row.deviceSerial == device.serial) return row;
        continue;
      }
      if (row.deviceId != null && row.deviceId!.toLowerCase() == device.deviceId.toLowerCase()) return row;
    }
    return null;
  }

  /// Atualiza quais celulares cadastrados estão conectados. Devolve se mudou algo.
  Future<bool> _refreshPhones() async {
    final backend = devices;
    if (backend == null) return false;
    List<DeviceInfo> list;
    try {
      list = await backend.list();
    } on DeviceException {
      // Helper fora do ar: os celulares ficam "desconectados" (regra 9: o
      // catálogo continua mostrando o último scan).
      list = const [];
    }
    _lastDevices = list;
    final rows = await (db.select(db.sources)..where((s) => s.forgottenAt.isNull() & s.kind.equals('phone'))).get();
    var changed = false;
    final now = nowMs();
    for (final row in rows) {
      DeviceInfo? match;
      for (final d in list) {
        if (_phoneRowFor(d, [row]) != null) match = d;
      }
      final previous = _phones[row.id];
      if (match == null) {
        if (previous != null || row.connected) {
          _phones.remove(row.id);
          changed = true;
          await (db.update(db.sources)..where((s) => s.id.equals(row.id))).write(
            SourcesCompanion(connected: const Value(false), updatedAt: Value(now)),
          );
        }
        continue;
      }
      _phones[row.id] = match;
      if (previous == null || previous.status != match.status) changed = true;
      if (!row.connected ||
          row.deviceId != match.deviceId ||
          row.freeBytesLast != match.freeBytes ||
          row.totalBytesLast != match.totalBytes) {
        await (db.update(db.sources)..where((s) => s.id.equals(row.id))).write(
          SourcesCompanion(
            connected: const Value(true),
            // Aprende o ID WPD novo (outra porta USB) quando o serial confirma.
            deviceId: Value(match.deviceId),
            lastConnectedAt: Value(now),
            totalBytesLast: Value(match.totalBytes),
            freeBytesLast: Value(match.freeBytes),
            updatedAt: Value(now),
          ),
        );
      }
    }
    return changed;
  }

  /// O celular conta como um disco físico próprio (`docs/arquitetura.md` §4.6).
  Future<int> _upsertPhoneDisk(DeviceInfo device) async {
    final now = nowMs();
    final reliable = device.serial != null;
    final serial = reliable ? 'phone:${device.serial}' : null;
    final model = 'phone:${device.manufacturer ?? ''} ${device.model ?? device.friendlyName}'.trim();
    final query = db.select(db.physicalDisks);
    if (reliable) {
      query.where((d) => d.identityConfidence.equals('reliable') & d.serial.equals(serial!));
    } else {
      // Sem serial: dois aparelhos do mesmo modelo se fundem (conservador, R1).
      query.where((d) => d.identityConfidence.equals('weak') & d.model.equals(model) & d.sizeBytes.isNull());
    }
    final existing = await query.getSingleOrNull();
    if (existing != null) return existing.id;
    return db
        .into(db.physicalDisks)
        .insert(
          PhysicalDisksCompanion.insert(
            serial: Value(serial),
            model: Value(model),
            busType: const Value('mtp'),
            identityConfidence: reliable ? 'reliable' : 'weak',
            firstSeenAt: now,
            lastSeenAt: now,
          ),
        );
  }

  Future<void> rename(String id, String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) throw SourceException('O nome não pode ficar vazio.');
    await (db.update(
      db.sources,
    )..where((s) => s.id.equals(id))).write(SourcesCompanion(name: Value(trimmed), updatedAt: Value(nowMs())));
  }

  /// "Onde fica este dispositivo?" (em casa, guardado fora de casa ou nuvem).
  /// Só a marcação no catálogo; nada no dispositivo muda.
  Future<void> setPlace(String id, SourcePlace place) async {
    final n = await (db.update(db.sources)..where((s) => s.id.equals(id) & s.forgottenAt.isNull())).write(
      SourcesCompanion(place: Value(place.sql), updatedAt: Value(nowMs())),
    );
    if (n == 0) throw SourceException('Dispositivo não encontrado.');
    _stateChanges.add(null);
  }

  /// "Esquecer" só oculta a fonte no catálogo; nenhum arquivo é tocado (regra 8).
  Future<void> forget(String id) async {
    await (db.update(db.sources)..where((s) => s.id.equals(id))).write(
      SourcesCompanion(forgottenAt: Value(nowMs()), connected: const Value(false), updatedAt: Value(nowMs())),
    );
    _matches.remove(id);
    _phones.remove(id);
    _stateChanges.add(null);
  }

  /// Confirma, num caso ambíguo, qual volume é esta fonte.
  Future<void> confirmVolume(String sourceId, String guidPath) async {
    final volume = _lastVolumes.firstWhere(
      (v) => _normGuid(v.guidPath) == _normGuid(guidPath),
      orElse: () => throw SourceException('A unidade escolhida não está mais conectada.'),
    );
    await _learn(sourceId, volume);
    await refreshConnectivity();
  }

  /// Verifica os volumes conectados e atualiza o estado de cada fonte.
  Future<void> refreshConnectivity() async {
    if (_refreshing) return;
    _refreshing = true;
    try {
      final list = await volumes.list();
      _lastVolumes = list;
      final rows = await (db.select(
        db.sources,
      )..where((s) => s.forgottenAt.isNull() & s.kind.isNotValue('phone'))).get();
      final disks = {for (final d in await db.select(db.physicalDisks).get()) d.id: d};
      var changed = false;
      for (final row in rows) {
        final disk = row.physicalDiskId == null ? null : disks[row.physicalDiskId];
        final identity = SourceIdentity(
          volumeGuid: row.volumeGuid,
          volumeSerial: row.volumeSerial,
          volumeLabel: row.volumeLabel,
          fileSystem: row.filesystem,
          volumeSizeBytes: row.volumeSizeBytes,
          reliableDiskSerial: disk != null && disk.identityConfidence == 'reliable' ? disk.serial : null,
        );
        final result = IdentityScoring.match(identity, list);
        final previous = _matches[row.id];
        _matches[row.id] = result;
        if (_stateKey(previous) != _stateKey(result)) changed = true;
        switch (result) {
          case Matched(:final volume):
            await _learn(row.id, volume, row: row);
          case Ambiguous() || NotConnected():
            if (row.connected) {
              await (db.update(db.sources)..where((s) => s.id.equals(row.id))).write(
                SourcesCompanion(connected: const Value(false), updatedAt: Value(nowMs())),
              );
            }
        }
      }
      if (await _refreshPhones()) changed = true;
      if (changed) _stateChanges.add(null);
    } finally {
      _refreshing = false;
    }
  }

  /// Verificação periódica (padrão: a cada 3 s).
  void startMonitoring({Duration interval = const Duration(seconds: 3)}) {
    _monitor?.cancel();
    _monitor = Timer.periodic(interval, (_) => refreshConnectivity().ignore());
  }

  void stopMonitoring() => _monitor?.cancel();

  /// Raiz de acesso atual da fonte (independente da letra), ou `null` se
  /// desconectada ou ambígua.
  String? accessRoot(SourceRow row) {
    final m = _matches[row.id];
    if (m is! Matched) return null;
    return joinNative(m.volume.guidPath, row.rootRelPath);
  }

  /// Raiz para exibição com a letra da unidade (`E:\Fotos`) — a atual ou a
  /// última conhecida; `null` se nenhuma letra é conhecida. Nunca devolve o
  /// caminho técnico `\\?\Volume{…}` (spec §3: nada técnico na tela).
  String? displayRoot(SourceRow row) {
    final m = _matches[row.id];
    final mount = (m is Matched ? m.volume.displayMount : null) ?? row.lastMountPath;
    if (mount == null || isTechnicalPath(mount)) return null;
    return row.rootRelPath.isEmpty ? mount : joinNative(mount, row.rootRelPath);
  }

  /// Estado atual de uma fonte.
  SourceState stateOf(String sourceId) => _phones.containsKey(sourceId)
      ? SourceState.connected
      : switch (_matches[sourceId]) {
          Matched() => SourceState.connected,
          Ambiguous() => SourceState.ambiguous,
          _ => SourceState.disconnected,
        };

  /// Subpastas diretas de [relPath] numa fonte, segundo o catálogo (funciona
  /// com a fonte desconectada). Só pastas que têm arquivos catalogados.
  Future<List<String>> childFolders(String sourceId, [String relPath = '']) async {
    final rows = await db
        .customSelect(
          "SELECT DISTINCT dir_rel_path FROM file_instances WHERE source_id = ? AND availability != 'missing' "
          "AND dir_rel_path != '' ${relPath.isEmpty ? '' : 'AND substr(dir_rel_path, 1, ?) = ?'}",
          variables: [
            Variable.withString(sourceId),
            if (relPath.isNotEmpty) ...[Variable.withInt(relPath.length + 1), Variable.withString('$relPath/')],
          ],
          readsFrom: {db.fileInstances},
        )
        .get();
    final prefix = relPath.isEmpty ? 0 : relPath.length + 1;
    final children = <String>{};
    for (final r in rows) {
      final rest = r.read<String>('dir_rel_path').substring(prefix);
      final slash = rest.indexOf('/');
      children.add((relPath.isEmpty ? '' : '$relPath/') + (slash < 0 ? rest : rest.substring(0, slash)));
    }
    return children.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  }

  Future<SourceRow?> byId(String id) => (db.select(db.sources)..where((s) => s.id.equals(id))).getSingleOrNull();

  /// Lista reativa de fontes com contagens e último scan.
  Stream<List<SourceView>> watch() {
    final controller = StreamController<List<SourceView>>();
    StreamSubscription<List<_SourceAggregate>>? dbSub;
    StreamSubscription<void>? stateSub;
    List<_SourceAggregate>? last;
    void emit() {
      final rows = last;
      if (rows != null && !controller.isClosed) controller.add(rows.map(_toView).toList());
    }

    controller
      ..onListen = () {
        dbSub = _aggregates().listen((rows) {
          last = rows;
          emit();
        }, onError: controller.addError);
        stateSub = _stateChanges.stream.listen((_) => emit());
      }
      ..onCancel = () async {
        await dbSub?.cancel();
        await stateSub?.cancel();
      };
    return controller.stream;
  }

  Future<List<SourceView>> list() => _aggregates().first.then((rows) => rows.map(_toView).toList());

  Stream<List<_SourceAggregate>> _aggregates() {
    final media = MediaTypes.sqlList(MediaTypes.media);
    return db
        .customSelect(
          '''
          SELECT s.*,
            (SELECT COUNT(*) FROM file_instances f WHERE f.source_id = s.id AND f.availability != 'missing') AS file_count,
            (SELECT COALESCE(SUM(size_bytes), 0) FROM file_instances f WHERE f.source_id = s.id AND f.availability != 'missing') AS file_bytes,
            (SELECT COUNT(*) FROM file_instances f WHERE f.source_id = s.id AND f.availability != 'missing' AND f.ext IN $media) AS media_count,
            (SELECT COUNT(*) FROM file_instances f WHERE f.source_id = s.id AND f.availability = 'missing') AS missing_count,
            (SELECT id FROM scans sc WHERE sc.source_id = s.id ORDER BY sc.started_at DESC, sc.id DESC LIMIT 1) AS last_scan_id
          FROM sources s
          WHERE s.forgotten_at IS NULL
          ORDER BY s.created_at
          ''',
          readsFrom: {db.sources, db.fileInstances, db.scans, db.physicalDisks},
        )
        .watch()
        .asyncMap((rows) async {
          final scanIds = [for (final r in rows) r.readNullable<int>('last_scan_id')].whereType<int>().toList();
          final scans = scanIds.isEmpty
              ? <int, ScanRow>{}
              : {for (final s in await (db.select(db.scans)..where((t) => t.id.isIn(scanIds))).get()) s.id: s};
          final completed = <String, List<QueryRow>>{};
          for (final s
              in await db
                  .customSelect(
                    "SELECT id, source_id, finished_at FROM scans WHERE status = 'completed' ORDER BY id DESC",
                  )
                  .get()) {
            completed.putIfAbsent(s.read<String>('source_id'), () => []).add(s);
          }
          // Discos identificados com certeza (ou confirmados): "mesmo disco físico".
          final known = {
            for (final d
                in await db
                    .customSelect(
                      "SELECT id FROM physical_disks WHERE identity_confidence = 'reliable' OR user_confirmed",
                    )
                    .get())
              d.read<int>('id'),
          };
          return [
            for (final r in rows)
              await _withScannedParts(
                db.sources.map(r.data),
                completed: completed[r.read<String>('id')] ?? const [],
                fileCount: r.read<int>('file_count'),
                fileBytes: r.read<int>('file_bytes'),
                mediaCount: r.read<int>('media_count'),
                missingCount: r.read<int>('missing_count'),
                lastScan: scans[r.readNullable<int>('last_scan_id')],
                knownDiskId: known.contains(r.readNullable<int>('physical_disk_id'))
                    ? r.readNullable<int>('physical_disk_id')
                    : null,
              ),
          ];
        });
  }

  /// Pastas de partida de scans concluídos (não mudam mais).
  final Map<int, List<String>> _rootsByScan = {};

  /// Junta o que já foi escaneado: a fonte inteira e/ou pastas sozinhas.
  /// [completed]: scans concluídos da fonte, do mais novo para o mais antigo.
  Future<_SourceAggregate> _withScannedParts(
    SourceRow row, {
    required List<QueryRow> completed,
    required int fileCount,
    required int fileBytes,
    required int mediaCount,
    required int missingCount,
    required ScanRow? lastScan,
    int? knownDiskId,
  }) async {
    DateTime? wholeAt;
    final folders = <ScannedFolder>[];
    for (final scan in completed) {
      final id = scan.read<int>('id');
      final roots = _rootsByScan[id] ??= await scanRoots(db, id);
      final at = DateTime.fromMillisecondsSinceEpoch(scan.readNullable<int>('finished_at') ?? 0, isUtc: true);
      if (roots.first.isEmpty) {
        wholeAt = at;
        break;
      }
      for (final root in roots) {
        if (!isUnderScanRoots(root, [for (final f in folders) f.relPath])) folders.add(ScannedFolder(root, at));
      }
    }
    return _SourceAggregate(
      row,
      fileCount: fileCount,
      fileBytes: fileBytes,
      mediaCount: mediaCount,
      missingCount: missingCount,
      lastScan: lastScan,
      wholeScannedAt: wholeAt,
      scannedFolders: folders,
      knownDiskId: knownDiskId,
    );
  }

  /// Arquivos e bytes que o catálogo conhece em cada pasta (e subpastas).
  Future<Map<String, FolderStats>> folderStats(String sourceId, List<String> relPaths) async {
    final result = <String, FolderStats>{};
    for (final rel in relPaths) {
      // `dir >= 'x/' AND dir < 'x0'` ('0' vem logo depois de '/') usa o índice.
      final row = await db
          .customSelect(
            'SELECT COUNT(*) AS n, COALESCE(SUM(size_bytes), 0) AS b FROM file_instances '
            "WHERE source_id = ?1 AND availability != 'missing' "
            "${rel.isEmpty ? '' : 'AND (dir_rel_path = ?2 OR (dir_rel_path >= ?3 AND dir_rel_path < ?4))'}",
            variables: [
              Variable.withString(sourceId),
              if (rel.isNotEmpty) ...[
                Variable.withString(rel),
                Variable.withString('$rel/'),
                Variable.withString('${rel}0'),
              ],
            ],
          )
          .getSingle();
      result[rel] = FolderStats(row.read<int>('n'), row.read<int>('b'));
    }
    return result;
  }

  SourceView _toView(_SourceAggregate a) {
    final row = a.row;
    final match = _matches[row.id];
    final state = switch (match) {
      Matched() => SourceState.connected,
      Ambiguous() => SourceState.ambiguous,
      _ => SourceState.disconnected,
    };
    final volume = match is Matched ? match.volume : null;
    final phone = _phones[row.id];
    if (row.kind == 'phone') {
      return SourceView(
        id: row.id,
        name: row.name,
        kind: row.kind,
        rootRelPath: row.rootRelPath,
        state: phone == null ? SourceState.disconnected : SourceState.connected,
        lastConnectedAt: row.lastConnectedAt == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(row.lastConnectedAt!, isUtc: true),
        totalBytes: phone?.totalBytes ?? row.totalBytesLast,
        freeBytes: phone?.freeBytes ?? row.freeBytesLast,
        fileCount: a.fileCount,
        fileBytes: a.fileBytes,
        mediaCount: a.mediaCount,
        missingCount: a.missingCount,
        lastScan: a.lastScan,
        wholeScannedAt: a.wholeScannedAt,
        scannedFolders: a.scannedFolders,
        devicePlatform: row.devicePlatform,
        deviceStatus: phone?.status,
        deviceSimulated: phone?.simulated ?? false,
        place: SourcePlace.fromSql(row.place),
        knownDiskId: a.knownDiskId,
      );
    }
    return SourceView(
      id: row.id,
      name: row.name,
      kind: row.kind,
      rootRelPath: row.rootRelPath,
      state: state,
      mountPath: volume?.displayMount ?? row.lastMountPath,
      lastConnectedAt: row.lastConnectedAt == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(row.lastConnectedAt!, isUtc: true),
      totalBytes: volume?.totalBytes ?? row.totalBytesLast,
      freeBytes: volume?.freeBytes ?? row.freeBytesLast,
      fileCount: a.fileCount,
      fileBytes: a.fileBytes,
      mediaCount: a.mediaCount,
      missingCount: a.missingCount,
      lastScan: a.lastScan,
      wholeScannedAt: a.wholeScannedAt,
      scannedFolders: a.scannedFolders,
      candidates: match is Ambiguous ? [for (final c in match.candidates) c.$1] : const [],
      place: SourcePlace.fromSql(row.place),
      knownDiskId: a.knownDiskId,
    );
  }

  /// Reconhecida com segurança: atualiza conexão e "aprende" a identidade
  /// atual (ex.: GUID novo do mesmo HD em outro PC, rótulo renomeado).
  Future<void> _learn(String sourceId, VolumeInfo volume, {SourceRow? row}) async {
    final current = row ?? await byId(sourceId);
    if (current == null) return;
    final diskId = await _upsertDisk(volume.primaryDisk);
    final now = nowMs();
    final mount = volume.displayMount ?? current.lastMountPath;
    final identityChanged =
        current.volumeGuid != volume.guidPath ||
        current.volumeSerial != volume.serial ||
        current.volumeLabel != volume.label ||
        current.filesystem != volume.fileSystem ||
        current.volumeSizeBytes != volume.totalBytes ||
        (diskId != null && current.physicalDiskId != diskId);
    final stateChanged = !current.connected || current.lastMountPath != mount;
    final spaceChanged = current.freeBytesLast != volume.freeBytes || current.totalBytesLast != volume.totalBytes;
    if (!identityChanged && !stateChanged && !spaceChanged) return;
    await (db.update(db.sources)..where((s) => s.id.equals(sourceId))).write(
      SourcesCompanion(
        volumeGuid: Value(volume.guidPath),
        volumeSerial: Value(volume.serial),
        volumeLabel: Value(volume.label),
        filesystem: Value(volume.fileSystem),
        volumeSizeBytes: Value(volume.totalBytes),
        physicalDiskId: diskId == null ? const Value.absent() : Value(diskId),
        connected: const Value(true),
        lastMountPath: Value(mount),
        lastConnectedAt: Value(now),
        totalBytesLast: Value(volume.totalBytes),
        freeBytesLast: Value(volume.freeBytes),
        updatedAt: Value(now),
      ),
    );
  }

  Future<int?> _upsertDisk(PhysicalDiskInfo? disk) async {
    if (disk == null || disk.identityConfidence == 'unknown') return null;
    final now = nowMs();
    final query = db.select(db.physicalDisks);
    if (disk.isReliable) {
      query.where((d) => d.identityConfidence.equals('reliable') & d.serial.equals(disk.serial!));
    } else {
      // Fraca: modelo + tamanho. Discos iguais se fundem — conservador (R1).
      query.where(
        (d) =>
            d.identityConfidence.equals('weak') &
            d.model.equalsNullable(disk.model) &
            d.sizeBytes.equalsNullable(disk.sizeBytes),
      );
    }
    final existing = await query.getSingleOrNull();
    if (existing != null) {
      await (db.update(db.physicalDisks)..where((d) => d.id.equals(existing.id))).write(
        PhysicalDisksCompanion(lastSeenAt: Value(now), busType: Value(disk.busType)),
      );
      return existing.id;
    }
    return db
        .into(db.physicalDisks)
        .insert(
          PhysicalDisksCompanion.insert(
            serial: Value(disk.isReliable ? disk.serial : null),
            model: Value(disk.model),
            sizeBytes: Value(disk.sizeBytes),
            busType: Value(disk.busType),
            identityConfidence: disk.identityConfidence,
            firstSeenAt: now,
            lastSeenAt: now,
          ),
        );
  }

  Future<void> dispose() async {
    _monitor?.cancel();
    // Sem `await`: um ouvinte pausado faria o close() nunca terminar.
    unawaited(_stateChanges.close());
  }

  static String _stateKey(MatchResult? m) => switch (m) {
    Matched(:final volume) => 'm:${volume.guidPath}:${volume.displayMount}',
    Ambiguous(:final candidates) => 'a:${candidates.length}',
    _ => 'n',
  };

  static String _normGuid(String g) {
    var s = g.toLowerCase();
    if (s.endsWith(r'\')) s = s.substring(0, s.length - 1);
    return s;
  }

  static String _relativeTo(String mountRoot, String full) {
    final rel = p.relative(full, from: mountRoot);
    if (rel == '.') return '';
    return rel.replaceAll(r'\', '/');
  }

  /// [inner] fica dentro de [outer] (ou é igual)? Caminhos relativos com '/'.
  static bool _isWithin(String outer, String inner) {
    final o = outer.toLowerCase();
    final i = inner.toLowerCase();
    if (o.isEmpty) return true;
    return i == o || i.startsWith('$o/');
  }

  static String _kindFor(VolumeInfo v) {
    final disk = v.primaryDisk;
    if (disk != null && (disk.busType == 'sd' || disk.busType == 'mmc')) return 'memory_card';
    if (v.driveType == 'removable') return 'usb_stick';
    if (disk != null && disk.busType == 'usb') return 'external_hd';
    return 'internal';
  }

  static String _defaultName(String full, String rel, VolumeInfo v) {
    if (rel.isNotEmpty) return p.basename(full);
    if (v.label != null && v.label!.trim().isNotEmpty) return v.label!.trim();
    final mount = v.displayMount;
    return mount == null ? 'Unidade' : 'Unidade ${mount.replaceAll(r'\', '')}';
  }
}

class _SourceAggregate {
  _SourceAggregate(
    this.row, {
    required this.fileCount,
    required this.fileBytes,
    required this.mediaCount,
    required this.missingCount,
    required this.lastScan,
    required this.wholeScannedAt,
    required this.scannedFolders,
    this.knownDiskId,
  });
  final SourceRow row;
  final int? knownDiskId;
  final int fileCount;
  final int fileBytes;
  final int mediaCount;
  final int missingCount;
  final ScanRow? lastScan;
  final DateTime? wholeScannedAt;
  final List<ScannedFolder> scannedFolders;
}
