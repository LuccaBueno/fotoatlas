import 'dart:async';
import 'dart:io' show Platform;

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fotoatlas_core/fotoatlas_core.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../l10n/format.dart';
import '../../l10n/strings.dart';
import '../../widgets/connection_badge.dart';
import '../../widgets/resume_feedback.dart';
import '../library/item_tile.dart';
import '../tasks/tasks_page.dart' show exportOperationReport;
import 'backup_store.dart';

/// Abre o assistente "Fazer backup" (continua de onde parou, se houver uma
/// sessão salva).
///
/// [mirror]: abre em "Copiar um HD para outro HD (2ª cópia)" (Fase 10.2), se
/// não houver backup pela metade. [originId]: a origem já marcada (ex.: o aviso
/// de fotos novas numa pasta de entrada, Fase 10.5).
Future<void> showBackupWizard(BuildContext context, {bool mirror = false, String? originId}) => showDialog<void>(
  context: context,
  barrierDismissible: false,
  builder: (_) => BackupWizard(mirror: mirror, originId: originId),
);

/// Escolhe uma pasta do computador para ser origem (trocado nos testes).
final backupFolderPickerProvider = Provider<Future<String?> Function()>(
  (ref) =>
      () => getDirectoryPath(confirmButtonText: 'Escolher esta pasta'),
);

/// Atalhos de "Pastas do computador" (Imagens, Downloads, Área de Trabalho),
/// pelo caminho que o Windows informa (trocado nos testes). Só o caminho: a
/// pasta só é lida se a pessoa marcar e continuar.
final backupShortcutsProvider = Provider<List<(String, String)>>(
  (ref) => [
    for (final (folder, name) in const [
      (KnownFolder.pictures, 'Imagens'),
      (KnownFolder.downloads, 'Downloads'),
      (KnownFolder.desktop, 'Área de Trabalho'),
    ])
      if (knownFolderPath(folder) case final path?) (name, path),
  ],
);

/// Os passos, em palavras simples. O passo 1 da sessão salva (`step` 0) são
/// as duas primeiras telas: o HD e as origens (a numeração salva não mudou,
/// para continuar um backup começado numa versão anterior).
const backupSteps = [
  'Para qual HD vai o backup?',
  'De onde vêm as fotos?',
  'Conhecer o HD inteiro',
  'Ler as origens',
  'Comparar',
  'Onde guardar',
  'Copiar',
];

/// Opções de organização (a primeira é a recomendada).
const backupTemplates = [
  (FolderTemplate.original, 'Manter as pastas da origem (recomendado)'),
  (FolderTemplate.byMonth, 'Por ano e mês (2024/2024-07)'),
  (FolderTemplate.byDay, 'Por ano e dia (2024/2024-07-13)'),
  (FolderTemplate.flat, 'Tudo na mesma pasta'),
];

Scope _originsScope(Iterable<String> ids) =>
    Scope([for (final id in ids) ScopeEntry(id)], types: {ScopeFileType.photo, ScopeFileType.raw, ScopeFileType.video});
Scope _hdScope(String id) => Scope([ScopeEntry(id)]);

/// Pasta sugerida no HD para as fotos de [origin]. [driveName] é o nome da
/// unidade onde fica uma origem do tipo pasta (`null` = disco do computador).
String suggestedBackupFolder(SourceView origin, {String? driveName}) => switch (origin.kind) {
  'phone' => 'Backup do celular',
  'folder' => driveName == null ? 'Backup do PC – ${origin.name}' : 'Backup de $driveName – ${origin.name}',
  'usb_stick' => 'Backup do pendrive – ${origin.name}',
  'memory_card' => 'Backup do cartão – ${origin.name}',
  'internal' => 'Backup do PC – ${origin.name}',
  _ => 'Backup do HD – ${origin.name}',
};

/// A unidade do Windows (`C:\`).
String get systemDrive => '${Platform.environment['SystemDrive'] ?? 'C:'}\\';

String _normPath(String path) {
  final p = path.replaceAll('/', r'\').toLowerCase();
  return p.endsWith(r'\') ? p : '$p\\';
}

/// Por que [originName] não pode ser origem de um backup para o HD [hdName]
/// (`null` = pode). Os caminhos são os de agora (`E:\`, `E:\Fotos`); um
/// celular não tem caminho.
String? sameLocationProblem({
  required String originName,
  required String? originPath,
  required String hdName,
  required String? hdPath,
  bool sameDevice = false,
}) {
  if (sameDevice) return '"$originName" é o próprio HD de destino. Escolha outra origem ou outro HD.';
  if (originPath == null || hdPath == null) return null;
  final o = _normPath(originPath), h = _normPath(hdPath);
  if (o == h) return '"$originName" é o próprio HD de destino. Escolha outra origem ou outro HD.';
  if (o.startsWith(h)) {
    return '"$originName" fica dentro do HD de destino "$hdName". Um backup no mesmo HD não protege as fotos se o HD '
        'falhar: escolha uma origem de outro disco ou outro HD.';
  }
  if (h.startsWith(o)) return 'O HD "$hdName" fica dentro de "$originName". Escolha outra origem ou outro HD.';
  return null;
}

/// Origem e destino da 2ª cópia no mesmo disco físico (ADR 0031).
String sameDiskProblem(String originName, String hdName) =>
    '"$originName" fica no mesmo disco físico que o HD "$hdName" (outra partição ou pasta do mesmo HD). Uma 2ª '
    'cópia precisa ficar em outro disco: se ele falhar, as duas se perdem juntas.';

/// Motivo curto de [sameLocationShort] quando a origem é o próprio HD (ela nem
/// aparece entre as origens).
const sameLocationSame = 'É o HD do backup';

/// O motivo de [sameLocationProblem], curto, para mostrar no próprio item.
String? sameLocationShort({required String? originPath, required String? hdPath}) {
  if (originPath == null || hdPath == null) return null;
  final o = _normPath(originPath), h = _normPath(hdPath);
  if (o == h) return sameLocationSame;
  if (o.startsWith(h)) return 'Fica dentro do HD do backup';
  if (h.startsWith(o)) return 'O HD do backup fica dentro dela';
  return null;
}

/// "Este computador (C:)", "Backup (E:)", "Pendrive (F:)": nunca "Unidade sem nome".
String friendlyDriveName({required String? mount, String? label, required String kind, bool system = false}) {
  // Unidade montada numa pasta (sem letra): o caminho, encurtado.
  final letter = mount == null
      ? ''
      : RegExp(r'^[a-zA-Z]:\\?$').hasMatch(mount)
      ? ' (${mount.replaceAll(r'\', '')})'
      : ' (${shortPath(mount, max: 32)})';
  if (system) return 'Este computador$letter';
  if (label != null && label.trim().isNotEmpty) return '${label.trim()}$letter';
  final what = switch (kind) {
    'usb_stick' => 'Pendrive',
    'memory_card' => 'Cartão de memória',
    'internal' => 'Disco',
    _ => 'HD externo',
  };
  return '$what$letter';
}

/// Nome de uma unidade cadastrada com a letra ("HD Fotos (E:)"); montada numa
/// pasta (sem letra), com o caminho encurtado.
String driveTitle(String name, String mount) {
  final where = RegExp(r'^[a-zA-Z]:\\?$').hasMatch(mount)
      ? mount.replaceAll(r'\', '')
      : shortPath(mount.endsWith(r'\') ? mount.substring(0, mount.length - 1) : mount, max: 32);
  return name.contains(where) ? name : '$name ($where)';
}

/// Caminho encurtado para caber na tela (`C:\…\Fotos\2024`): a unidade e o
/// fim do caminho, com no máximo [max] caracteres. O completo vai no tooltip.
String shortPath(String path, {int max = 48}) {
  if (path.length <= max) return path;
  final parts = path.split(r'\').where((s) => s.isNotEmpty).toList();
  if (parts.length >= 2) {
    final head = parts.first;
    var tail = parts.last;
    for (var i = parts.length - 2; i > 0; i--) {
      final longer = '${parts[i]}\\$tail';
      if (head.length + 3 + longer.length > max) break;
      tail = longer;
    }
    final out = '$head\\…\\$tail';
    if (out.length <= max) return out;
  }
  return '…${path.substring(path.length - max + 1)}';
}

/// Uma escolha do passo 1: fonte cadastrada (id), `dev:<id>` (celular a
/// cadastrar), `vol:<letra>` (unidade a cadastrar) ou `dir:<caminho>` (pasta a
/// cadastrar).
class _Choice {
  const _Choice(this.key, this.name, this.path, {this.isPhone = false});
  final String key;
  final String name;
  final String? path;
  final bool isPhone;
}

/// Backup para um HD em um assistente (Fase 9, item f; generalizado na
/// beta.8): escolhe uma ou mais origens de qualquer tipo (celular, HD,
/// pendrive, cartão ou pasta do PC) e o HD, garante que o HD foi escaneado
/// inteiro e conferido, lê e confere as origens, compara pelo conteúdo,
/// pergunta onde guardar e copia com a cópia segura (uma cópia por origem, na
/// fila). Pode pausar e continuar a qualquer momento; nada é apagado.
class BackupWizard extends ConsumerStatefulWidget {
  const BackupWizard({super.key, this.mirror = false, this.originId});

  /// Origem já marcada (sem sessão salva).
  final String? originId;

  /// Começa em "Copiar um HD para outro HD" (sem sessão salva).
  final bool mirror;

  @override
  ConsumerState<BackupWizard> createState() => _BackupWizardState();
}

class _BackupWizardState extends ConsumerState<BackupWizard> {
  bool _loaded = false;
  int _step = 0;
  List<String> _originIds = const [];
  String? _hdId;

  /// Escolhas do passo 1 (ver [_Choice]).
  final List<String> _originChoices = [];
  final List<String> _pickedFolders = [];
  String? _hdChoice;

  /// Passo 1: `false` = "Para qual HD vai o backup?", `true` = "De onde vêm as fotos?".
  bool _originsPage = false;

  /// O último destino usado já veio escolhido (uma vez só).
  bool _hdDefaulted = false;
  bool _showHdAdvanced = false;
  bool _showSystemDisk = false;
  List<(DeviceInfo, String?)>? _devices;
  List<(VolumeInfo, String?)>? _drives;
  bool _phoneHelp = false;
  String _template = FolderTemplate.original.pattern;

  /// "Copiar um HD para outro HD (2ª cópia)" (ADR 0031): sem celulares, pastas
  /// da origem a partir da raiz do destino e nunca no mesmo disco físico.
  late bool _mirror = widget.mirror;
  bool _markedOffsite = false;
  final Map<String, TextEditingController> _folders = {};
  List<String> _copyOpIds = const [];

  /// Origens já escaneadas nesta sessão do assistente.
  final Set<String> _scanned = {};
  CompareSummary? _summary;
  List<CompareItem> _sample = const [];
  bool _comparing = false;

  /// Prévia da cópia de cada origem com algo a copiar, na ordem das origens.
  Map<String, CopyPreview>? _previews;
  bool _previewing = false;
  int _previewGen = 0;
  Timer? _previewDebounce;
  String? _resumeMessage;
  String? _error;

  @override
  void initState() {
    super.initState();
    _restore();
    _refreshConnected();
  }

  @override
  void dispose() {
    _previewDebounce?.cancel();
    for (final c in _folders.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _restore() async {
    final s = await ref.read(backupStoreProvider).load();
    if (!mounted) return;
    setState(() {
      _loaded = true;
      if (s == null && widget.originId != null) _originChoices.add(widget.originId!);
      if (s != null) {
        _originIds = s.originIds;
        _originChoices
          ..clear()
          ..addAll(s.originIds);
        _hdId = _hdChoice = s.hdId;
        _originChoices.remove(s.hdId);
        _step = s.step.clamp(0, backupSteps.length - 1);
        for (final MapEntry(:key, :value) in s.folders.entries) {
          _folders[key] = TextEditingController(text: value);
        }
        _template = s.template;
        _copyOpIds = s.copyOperationIds;
        _mirror = s.mirror;
        // As origens são lidas de novo ao continuar (pode haver fotos novas).
        if (_step > 2 && _copyOpIds.isEmpty) _step = 2;
      }
    });
    if (_step == 3) unawaited(_compare());
    if (_step >= 4 && _copyOpIds.isEmpty) {
      _suggestFolders();
      _schedulePreview();
    }
  }

  Future<void> _save() async {
    final hd = _hdId;
    if (_originIds.isEmpty || hd == null) return;
    await ref
        .read(backupStoreProvider)
        .save(
          BackupSession(
            originIds: _originIds,
            hdId: hd,
            step: _step,
            folders: {for (final MapEntry(:key, :value) in _folders.entries) key: value.text},
            template: _template,
            copyOperationIds: _copyOpIds,
            mirror: _mirror,
          ),
        );
    ref.invalidate(backupSessionProvider);
  }

  /// O passo na lista da tela (o passo 1 salvo são duas telas).
  int get _shown => _step == 0 ? (_originsPage ? 1 : 0) : _step + 1;

  Future<void> _go(int step) async {
    setState(() {
      _step = step;
      // Voltar ao passo 1 cai nas origens (o HD continua escolhido).
      if (step == 0) _originsPage = true;
      _error = null;
    });
    if (step == 4) _suggestFolders();
    await _save();
    if (step == 3) await _compare();
    if (step == 4 || step == 5) _schedulePreview();
  }

  List<SourceView> get _sources => ref.read(sourcesProvider).value ?? const <SourceView>[];

  /// Unidade (cadastrada ou não) onde fica [path], para o nome da pasta
  /// sugerida; `null` = disco do computador.
  String? _driveNameFor(String? path) {
    if (path == null) return null;
    final root = _normPath(path).substring(0, 3);
    for (final (v, _) in _drives ?? const <(VolumeInfo, String?)>[]) {
      final mount = v.displayMount;
      if (mount == null || _normPath(mount) != root) continue;
      if (SourcesService.kindForVolume(v) == 'internal') return null;
      final registered = _sources.where(
        (s) => s.rootRelPath.isEmpty && !s.isPhone && s.mountPath != null && _normPath(s.mountPath!) == root,
      );
      return registered.firstOrNull?.name ??
          (v.label?.isNotEmpty == true ? v.label! : 'Unidade ${mount.replaceAll(r'\', '')}');
    }
    return null;
  }

  /// Dá a cada origem sem pasta a pasta sugerida pelo nome dela (sem repetir).
  void _suggestFolders() {
    final byId = {for (final s in _sources) s.id: s};
    final used = {for (final c in _folders.values) cleanFolder(c.text).toLowerCase()};
    for (final id in _originIds) {
      if (_folders.containsKey(id)) continue;
      final s = byId[id];
      if (s == null) continue;
      if (_mirror) {
        // Espelho: as mesmas pastas, a partir da raiz do HD de destino
        // (E:\Viagens\2024 → F:\Viagens\2024; o HD inteiro → a raiz).
        _folders[id] = TextEditingController(text: s.rootRelPath.replaceAll('/', r'\'));
        continue;
      }
      final base = suggestedBackupFolder(s, driveName: s.kind == 'folder' ? _driveNameFor(s.mountPath) : null);
      var name = base;
      for (var n = 2; used.contains(name.toLowerCase()); n++) {
        name = '$base ($n)';
      }
      used.add(name.toLowerCase());
      _folders[id] = TextEditingController(text: name);
    }
  }

  // --- Ações -----------------------------------------------------------------------

  Future<void> _guard(Future<void> Function() action) async {
    try {
      await action();
    } on Object catch (e) {
      if (mounted) setState(() => _error = e is SourceException ? e.message : '$e');
    }
  }

  Future<void> _scan(String sourceId) => _guard(() async {
    await ref.read(backendProvider).startScan(sourceId);
  });

  Future<void> _compare() async {
    final hd = _hdId;
    if (_originIds.isEmpty || hd == null) return;
    setState(() => _comparing = true);
    await _guard(() async {
      final backend = ref.read(backendProvider);
      final origins = _originsScope(_originIds);
      final summary = await backend.compare(origins, _hdScope(hd));
      final sample = await backend.compareItems(origins, _hdScope(hd), CompareList.missing, limit: 8);
      if (!mounted) return;
      setState(() {
        _summary = summary;
        _sample = sample;
      });
    });
    if (mounted) setState(() => _comparing = false);
  }

  void _schedulePreview() {
    _previewDebounce?.cancel();
    _previewDebounce = Timer(const Duration(milliseconds: 300), _makePreview);
  }

  /// Uma prévia por origem: o que falta no HD e ainda não está na prévia de
  /// uma origem anterior (a mesma foto em duas origens é copiada uma vez só).
  Future<void> _makePreview() async {
    final hd = _hdId;
    if (_originIds.isEmpty || hd == null || !mounted) return;
    // Só a prévia mais nova vale: uma mais lenta, de antes da última tecla,
    // não pode sobrescrever a certa.
    final gen = ++_previewGen;
    setState(() => _previewing = true);
    await _guard(() async {
      final backend = ref.read(backendProvider);
      final taken = <int>{};
      final previews = <String, CopyPreview>{};
      for (final id in _originIds) {
        final ids = [
          for (final c in await backend.compareMissingContentIds(_originsScope([id]), _hdScope(hd)))
            if (taken.add(c)) c,
        ];
        if (ids.isEmpty) continue;
        previews[id] = await backend.previewCopy(
          CopyRequest(
            contentIds: ids,
            destSourceId: hd,
            destFolder: cleanFolder(_folders[id]?.text ?? ''),
            template: _template,
            preferSourceIds: [id],
            origin: 'backup',
          ),
        );
      }
      if (mounted && gen == _previewGen) setState(() => _previews = previews);
    });
    if (!mounted || gen != _previewGen) return;
    setState(() => _previewing = false);
    await _save();
  }

  /// Caminho final no HD para [originId], como vai ficar (`E:\Trilhas`),
  /// montado do que está escrito agora (muda a cada tecla).
  String _finalPath(SourceView? hd, String originId) {
    final folder = cleanFolder(_folders[originId]?.text ?? '').replaceAll('/', r'\');
    final root = hd?.displayPath;
    if (root == null) return [hd?.name ?? '?', if (folder.isNotEmpty) folder].join(' › ');
    if (folder.isEmpty) return root;
    return root.endsWith(r'\') ? '$root$folder' : '$root\\$folder';
  }

  /// Duas origens na mesma pasta do HD misturariam os arquivos.
  String? get _folderProblem {
    final seen = <String>{};
    for (final id in _originIds) {
      final f = cleanFolder(_folders[id]?.text ?? '').toLowerCase();
      if (!seen.add(f)) return 'Use uma pasta diferente para cada origem.';
    }
    return null;
  }

  Future<void> _startCopy() async {
    final previews = _previews;
    if (previews == null || !_canStart(previews)) return;
    await _guard(() async {
      final backend = ref.read(backendProvider);
      final started = <String>[];
      try {
        for (final p in previews.values) {
          started.add(await backend.startCopy(p));
        }
      } finally {
        // O que já começou fica guardado, mesmo se uma das cópias falhar.
        if (mounted) setState(() => _copyOpIds = started);
        await _save();
      }
    });
  }

  /// Pausa o que estiver em andamento deste backup e fecha (continua depois).
  Future<void> _pauseAndClose() async {
    final backend = ref.read(backendProvider);
    final scans = ref.read(scanProgressProvider).value ?? const {};
    for (final id in [..._originIds, ?_hdId]) {
      final p = scans[id];
      if (p != null) await backend.pauseScan(p.scanId);
    }
    if (backend.hashStatus.running) await backend.pauseHash();
    for (final op in _copyOpIds) {
      await backend.pauseCopy(op);
    }
    await _save();
    if (mounted) Navigator.pop(context);
  }

  Future<void> _finish() async {
    await ref.read(backupStoreProvider).save(null);
    ref.invalidate(backupSessionProvider);
    if (mounted) Navigator.pop(context);
  }

  // --- Tela ------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final size = MediaQuery.sizeOf(context);
    final sources = ref.watch(sourcesProvider).value ?? const <SourceView>[];
    final byId = {for (final s in sources) s.id: s};
    final origins = [for (final id in _originIds) ?byId[id]];
    final hd = byId[_hdId];
    return Dialog(
      key: const ValueKey('backup'),
      insetPadding: const EdgeInsets.all(24),
      child: SizedBox(
        width: size.width.clamp(0, 1100).toDouble(),
        height: size.height - 48,
        child: !_loaded
            ? const Center(child: CircularProgressIndicator())
            : Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _StepList(current: _shown),
                  const VerticalDivider(width: 1),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'Passo ${_shown + 1} de ${backupSteps.length}: ${backupSteps[_shown]}',
                                  key: const ValueKey('backup-title'),
                                  style: theme.textTheme.titleLarge,
                                ),
                              ),
                              TextButton.icon(
                                key: const ValueKey('backup-pause'),
                                onPressed: _pauseAndClose,
                                icon: const Icon(Icons.pause),
                                label: const Text('Pausar e continuar depois'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Nada é apagado da origem nem do HD: as fotos só são lidas e copiadas, e cada cópia é '
                            'conferida.',
                            style: theme.textTheme.bodySmall,
                          ),
                          const SizedBox(height: 16),
                          if (_error != null)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
                            ),
                          Expanded(child: SingleChildScrollView(child: _body(context, sources, origins, hd))),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _body(BuildContext context, List<SourceView> sources, List<SourceView> origins, SourceView? hd) =>
      switch (_step) {
        0 => _chooseStep(context, sources),
        1 => _hdStep(context, hd),
        2 => _originsStep(context, origins),
        3 => _compareStep(context, origins, hd),
        4 => _destStep(context, origins, hd),
        _ => _copyStep(context, origins, hd),
      };

  /// Volta um passo (no passo 1: de "De onde vêm as fotos?" para "Para qual HD").
  void _back() {
    if (_step == 0) {
      setState(() => _originsPage = false);
      return;
    }
    _go(_step - 1);
  }

  /// Rodapé com Voltar e Continuar. Com o Continuar desligado, [why] diz por quê.
  Widget _nav({VoidCallback? next, String nextLabel = 'Continuar', bool back = true, String? why}) => Padding(
    padding: const EdgeInsets.only(top: 24),
    child: Row(
      children: [
        if (back && (_step > 0 || _originsPage))
          TextButton(key: const ValueKey('backup-back'), onPressed: _back, child: const Text('Voltar')),
        const Spacer(),
        if (next == null && why != null)
          Flexible(
            child: Padding(
              padding: const EdgeInsets.only(left: 12, right: 12),
              child: Text(
                why,
                key: const ValueKey('backup-next-why'),
                textAlign: TextAlign.end,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
          ),
        FilledButton(key: const ValueKey('backup-next'), onPressed: next, child: Text(nextLabel)),
      ],
    ),
  );

  /// A unidade (`C:\`) onde fica [path]; `null` = caminho sem letra (rede).
  static String? _rootOf(String? path) {
    if (path == null || !RegExp(r'^[a-zA-Z]:').hasMatch(path)) return null;
    return '${path.substring(0, 2).toUpperCase()}\\';
  }

  VolumeInfo? _volumeAt(String? root) {
    if (root == null) return null;
    for (final (v, _) in _drives ?? const <(VolumeInfo, String?)>[]) {
      if (v.displayMount != null && _normPath(v.displayMount!) == _normPath(root)) return v;
    }
    return null;
  }

  /// Disco interno conhecido (não é HD externo, pendrive nem cartão). Sem a
  /// informação do disco (sem o helper), não dá para saber: conta como HD.
  static bool _knownInternal(VolumeInfo v) => SourcesService.kindForVolume(v) == 'internal' && v.primaryDisk != null;

  /// [path] fica no disco do computador (o do Windows ou outro disco interno).
  bool _onComputer(String? path) {
    final root = _rootOf(path);
    if (root == null) return false;
    if (_isSystemMount(root)) return true;
    final v = _volumeAt(root);
    return v != null && _knownInternal(v);
  }

  /// Nome amigável de uma fonte cadastrada ("Este computador (C:)" para o disco
  /// do Windows inteiro; a letra junto do nome de uma unidade inteira).
  String _sourceTitle(SourceView s) {
    if (s.isPhone || s.rootRelPath.isNotEmpty) return s.name;
    final mount = s.mountPath;
    if (_isSystemMount(mount)) return friendlyDriveName(mount: mount, kind: s.kind, system: true);
    if (mount == null) return s.name;
    return driveTitle(s.name, mount);
  }

  /// Nome e caminho de uma escolha do passo 1.
  _Choice? _describe(String key, List<SourceView> sources) {
    if (key.startsWith('dev:')) {
      final d = (_devices ?? const []).where((x) => x.$1.deviceId == key.substring(4)).firstOrNull?.$1;
      return d == null ? null : _Choice(key, d.friendlyName, null, isPhone: true);
    }
    if (key.startsWith('vol:')) {
      final mount = key.substring(4);
      final v = (_drives ?? const []).where((x) => x.$1.displayMount == mount).firstOrNull?.$1;
      return _Choice(
        key,
        friendlyDriveName(
          mount: mount,
          label: v?.label,
          kind: v == null ? 'external_hd' : SourcesService.kindForVolume(v),
          system: _isSystemMount(mount),
        ),
        mount,
      );
    }
    if (key.startsWith('dir:')) {
      final path = key.substring(4);
      return _Choice(key, path, path);
    }
    final s = sources.where((x) => x.id == key).firstOrNull;
    return s == null ? null : _Choice(key, _sourceTitle(s), s.isPhone ? null : s.displayPath, isPhone: s.isPhone);
  }

  void _toggleOrigin(String key) => setState(() {
    if (!_originChoices.remove(key)) _originChoices.add(key);
  });

  /// Escolhe o HD do backup: o que não pode mais ser origem (ele mesmo e o que
  /// fica dentro dele) sai das origens marcadas.
  void _chooseHd(String key, List<SourceView> sources) => setState(() {
    _hdChoice = key;
    _originChoices.removeWhere((k) => k == key || _originBlock(k, sources) != null);
  });

  /// Por que [key] não pode ser origem com o HD escolhido agora, com o motivo
  /// completo (`null` = pode).
  String? _originProblem(String key, List<SourceView> sources) {
    final hdKey = _hdChoice;
    if (hdKey == null) return null;
    final hd = _describe(hdKey, sources), o = _describe(key, sources);
    if (hd == null || o == null) return null;
    final byPath = sameLocationProblem(
      originName: o.name,
      originPath: o.path,
      hdName: hd.name,
      hdPath: hd.path,
      sameDevice: key == hdKey,
    );
    if (byPath != null || !_sameDisk(key, sources)) return byPath;
    return sameDiskProblem(o.name, hd.name);
  }

  /// 2ª cópia: [key] fica no mesmo disco físico do HD escolhido (ex.: duas
  /// partições do mesmo HD). Só vale nesse modo (ADR 0031).
  bool _sameDisk(String key, List<SourceView> sources) {
    if (!_mirror) return false;
    final od = sources.where((s) => s.id == key).firstOrNull?.knownDiskId;
    final hdDisk = sources.where((s) => s.id == _hdChoice).firstOrNull?.knownDiskId;
    return od != null && od == hdDisk;
  }

  /// O mesmo motivo, curto, para mostrar no item (`null` = pode ser origem).
  String? _originBlock(String key, List<SourceView> sources) {
    final hdKey = _hdChoice;
    if (hdKey == null) return null;
    if (key == hdKey) return sameLocationSame;
    final hd = _describe(hdKey, sources), o = _describe(key, sources);
    if (hd == null || o == null) return null;
    return sameLocationShort(originPath: o.path, hdPath: hd.path) ??
        (_sameDisk(key, sources) ? 'No mesmo disco físico do HD do backup' : null);
  }

  /// `C:\` (a unidade do Windows): pelo aviso do sistema ou, sem ele, pela
  /// variável `SystemDrive`.
  bool _isSystemMount(String? mount) {
    if (mount == null) return false;
    final m = _normPath(mount);
    for (final (v, _) in _drives ?? const <(VolumeInfo, String?)>[]) {
      if (v.isSystem && v.displayMount != null && _normPath(v.displayMount!) == m) return true;
    }
    return m == _normPath(systemDrive);
  }

  Future<void> _pickFolder(List<SourceView> sources) async {
    final path = await ref.read(backupFolderPickerProvider)();
    if (path == null || !mounted) return;
    final norm = _normPath(path);
    // Uma pasta (ou unidade) já cadastrada é escolhida pelo cadastro dela; a
    // raiz de uma unidade ainda não cadastrada, pela unidade; um atalho, pelo
    // atalho (nada aparece duas vezes).
    final registered = sources
        .where((s) => !s.isPhone && s.displayPath != null && _normPath(s.displayPath!) == norm)
        .firstOrNull;
    final drive = _volumeAt(_rootOf(path));
    final isDriveRoot = drive != null && _normPath(_rootOf(path)!) == norm;
    final shortcut = ref.read(backupShortcutsProvider).where((s) => _normPath(s.$2) == norm).firstOrNull;
    final key = registered?.id ?? (isDriveRoot ? 'vol:${drive.displayMount}' : 'dir:${shortcut?.$2 ?? path}');
    setState(() {
      if (key == 'dir:$path' && shortcut == null && !_pickedFolders.contains(path)) _pickedFolders.add(path);
      if (_isSystemMount(path) || (registered != null && _isWholeSystemDisk(registered))) {
        _showSystemDisk = true;
      }
      // O HD do backup (ou algo dentro dele) aparece desligado, com o motivo.
      if (!_originChoices.contains(key) && _originBlock(key, sources) == null) _originChoices.add(key);
    });
  }

  bool _isWholeSystemDisk(SourceView s) => !s.isPhone && s.rootRelPath.isEmpty && _isSystemMount(s.mountPath);

  /// Destinos que já receberam uma cópia, do mais recente para o mais antigo
  /// (o de um backup vem antes).
  List<String> _usedDestinations() {
    final ops = [...ref.watch(operationsProvider).value ?? const <OperationView>[]]
      ..sort((a, b) {
        final backup = (b.origin == 'backup' ? 1 : 0) - (a.origin == 'backup' ? 1 : 0);
        return backup != 0 ? backup : b.createdAt.compareTo(a.createdAt);
      });
    return {
      for (final o in ops)
        if (o.kind == 'copy' && o.destSourceId != null) o.destSourceId!,
    }.toList();
  }

  // Um item do passo 1. Indisponível = cinza, com o motivo curto em texto
  // normal (vermelho parecia erro); [tooltip] mostra o caminho ou o motivo inteiro.
  Widget _option(
    BuildContext context, {
    required String key,
    required String title,
    required String subtitle,
    required bool selected,
    required bool enabled,
    required VoidCallback onTap,
    bool multi = false,
    IconData? icon,
    String? note,
    bool warn = false,
    String? tooltip,
  }) {
    final theme = Theme.of(context);
    final on = selected && enabled;
    return Card(
      color: on ? theme.colorScheme.primaryContainer : null,
      child: ListTile(
        key: ValueKey(key),
        enabled: enabled,
        leading: Icon(
          multi
              ? (on ? Icons.check_box : Icons.check_box_outline_blank)
              : (on ? Icons.radio_button_checked : Icons.radio_button_off),
        ),
        trailing: icon == null ? null : Icon(icon),
        title: tooltip == null ? Text(title) : Tooltip(message: tooltip, child: Text(title)),
        subtitle: note == null
            ? Text(subtitle)
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(subtitle),
                  Text(
                    note,
                    key: ValueKey('$key-note'),
                    style: warn && enabled ? TextStyle(color: StatusColors.of(context).attention) : null,
                  ),
                ],
              ),
        onTap: enabled ? onTap : null,
      ),
    );
  }

  String _connected(SourceView s) => s.isConnected
      ? 'Conectado${s.freeBytes == null || s.isPhone ? '' : ' · ${formatBytes(s.freeBytes)} livres'}'
      : 'Desconectado';

  Widget _refreshButton() => TextButton.icon(
    key: const ValueKey('pb-refresh'),
    onPressed: _refreshConnected,
    icon: const Icon(Icons.refresh),
    label: const Text('Procurar de novo'),
  );

  Widget _intro(String text) => Row(
    children: [
      Expanded(child: Text(text)),
      _refreshButton(),
    ],
  );

  Widget _group(BuildContext context, String title, {Key? key}) => Padding(
    key: key,
    padding: const EdgeInsets.only(top: 12, bottom: 4),
    child: Text(title, style: Theme.of(context).textTheme.titleSmall),
  );

  Widget _chooseStep(BuildContext context, List<SourceView> sources) =>
      _originsPage ? _chooseOriginsPage(context, sources) : _chooseHdPage(context, sources);

  // 1a) Para qual HD vai o backup: HDs externos, pendrives e cartões (e pastas
  // que já receberam uma cópia). O disco do Windows (C:\) nunca aparece: se ele
  // falha, leva o backup junto.
  Widget _chooseHdPage(BuildContext context, List<SourceView> sources) {
    final theme = Theme.of(context);
    final used = _usedDestinations();
    final main = <Widget>[], advanced = <Widget>[];
    final eligible = <String, bool>{}; // chave → conectado
    String? lastUsed;
    for (final id in used) {
      final s = sources.where((x) => x.id == id).firstOrNull;
      if (s != null && !s.isPhone && !_isWholeSystemDisk(s)) {
        lastUsed = id;
        break;
      }
    }
    Widget hdOption(
      String key,
      String title,
      String subtitle,
      IconData icon, {
      bool connected = true,
      String? tooltip,
    }) {
      eligible[key] = connected;
      return _option(
        context,
        key: 'pb-hd-$key',
        title: title,
        subtitle: [subtitle, if (key == lastUsed) 'usado no último backup'].join(' · '),
        selected: _hdChoice == key,
        enabled: connected,
        onTap: () => _chooseHd(key, sources),
        icon: icon,
        note: connected ? null : 'Desconectado — conecte para escolher',
        tooltip: tooltip,
      );
    }

    for (final s in sources) {
      if (s.isPhone || _isWholeSystemDisk(s)) continue;
      final whole = s.rootRelPath.isEmpty;
      final path = s.displayPath;
      final title = whole ? _sourceTitle(s) : s.name;
      final where = whole ? sourceKindLabel(s.kind) : 'Pasta · ${shortPath(path ?? s.name)}';
      final option = hdOption(
        s.id,
        title,
        [where, if (s.isConnected) _connected(s)].join(' · '),
        sourceKindIcon(s.kind),
        connected: s.isConnected,
        tooltip: whole ? null : path,
      );
      // Unidade inteira: vai na lista principal, menos um disco interno
      // conhecido; pasta: só se já recebeu uma cópia.
      final v = whole ? _volumeAt(_rootOf(s.mountPath)) : null;
      final internal = v != null ? _knownInternal(v) : s.kind == 'internal';
      final isMain = used.contains(s.id) || (whole && !internal);
      (isMain ? main : advanced).add(option);
      if (!isMain && s.id == _hdChoice) _showHdAdvanced = true;
    }
    for (final (v, sid) in _drives ?? const <(VolumeInfo, String?)>[]) {
      final mount = v.displayMount;
      if (sid != null || mount == null || v.isSystem || _isSystemMount(mount)) continue;
      final kind = SourcesService.kindForVolume(v);
      final option = hdOption(
        'vol:$mount',
        friendlyDriveName(mount: mount, label: v.label, kind: kind),
        '${sourceKindLabel(kind)} · ${formatBytes(v.freeBytes)} livres · vai ser cadastrado ao continuar',
        sourceKindIcon(kind),
      );
      (_knownInternal(v) ? advanced : main).add(option);
      if (_knownInternal(v) && _hdChoice == 'vol:$mount') _showHdAdvanced = true;
    }
    // Uma vez só: o último destino já vem escolhido, se estiver conectado.
    if (!_hdDefaulted && ref.watch(operationsProvider).hasValue && _drives != null) {
      _hdDefaulted = true;
      if (_hdChoice == null && lastUsed != null && eligible[lastUsed] == true) {
        final last = lastUsed;
        // Os itens desta tela já foram montados: marca no próximo quadro.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _hdChoice == null) setState(() => _hdChoice = last);
        });
      }
    }
    final chosen = _hdChoice != null && eligible[_hdChoice] == true;
    final system = systemDrive.replaceAll(r'\', '');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _intro(
          'Escolha onde o backup vai ficar: um HD externo, pendrive ou cartão — fora do computador. Se o computador '
          'quebrar, as fotos continuam no HD.',
        ),
        const SizedBox(height: 12),
        _modeSwitch(context, sources),
        const SizedBox(height: 12),
        if (main.isEmpty)
          const Padding(
            key: ValueKey('pb-no-hd'),
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text('Nenhum HD, pendrive ou cartão conectado. Conecte e clique em "Procurar de novo".'),
          ),
        ...main,
        if (advanced.isNotEmpty) ...[
          _expander(
            context,
            key: 'pb-hd-advanced',
            open: _showHdAdvanced,
            onToggle: () => setState(() => _showHdAdvanced = !_showHdAdvanced),
            title: 'Outros lugares (avançado)',
            subtitle:
                'Outro disco interno ou uma pasta cadastrada. No mesmo computador das fotos, um defeito nele '
                'leva as duas cópias.',
          ),
          if (_showHdAdvanced) ...advanced,
        ],
        Padding(
          key: const ValueKey('pb-no-system-dest'),
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            'O disco do Windows ($system) não aparece aqui: um backup precisa ficar em outro disco.',
            style: theme.textTheme.bodySmall,
          ),
        ),
        _nav(
          next: chosen
              ? () => setState(() {
                  _originsPage = true;
                  _originChoices.removeWhere((k) => _originBlock(k, sources) != null);
                })
              : null,
          why: main.isEmpty && advanced.isEmpty
              ? 'Conecte um HD, pendrive ou cartão'
              : 'Escolha para qual HD vai o backup',
        ),
      ],
    );
  }

  /// "Backup para um HD" × "Copiar um HD para outro HD (2ª cópia)" (Fase 10.2,
  /// ADR 0031), no alto da 1ª tela do passo 1.
  Widget _modeSwitch(BuildContext context, List<SourceView> sources) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      SegmentedButton<bool>(
        key: const ValueKey('pb-mode'),
        segments: const [
          ButtonSegment(
            value: false,
            icon: Icon(Icons.backup_outlined),
            label: Text('Backup para um HD', key: ValueKey('pb-mode-backup')),
          ),
          ButtonSegment(
            value: true,
            icon: Icon(Icons.copy_all_outlined),
            label: Text('Copiar um HD para outro HD (2ª cópia)', key: ValueKey('pb-mode-mirror')),
          ),
        ],
        selected: {_mirror},
        onSelectionChanged: (v) => setState(() {
          _mirror = v.first;
          // A pasta sugerida muda com o modo (raiz do HD × "Backup de…").
          for (final c in _folders.values) {
            c.dispose();
          }
          _folders.clear();
          // Na 2ª cópia não há celular; e o que estiver no mesmo disco do destino sai.
          if (_mirror) {
            _originChoices.removeWhere(
              (k) =>
                  k.startsWith('dev:') || (_describe(k, sources)?.isPhone ?? false) || _originBlock(k, sources) != null,
            );
          }
        }),
      ),
      if (_mirror)
        Padding(
          key: const ValueKey('pb-mirror-help'),
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            'Copia para o outro HD só o que ainda não está nele, com as mesmas pastas. Nunca apaga nem substitui '
            'nada no HD de destino: o que só está nele fica como está. É assim que se faz a 2ª cópia — e a cópia '
            'para guardar fora de casa.',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ),
    ],
  );

  /// "Avançado": fechado até a pessoa abrir (ou até algo de dentro estar escolhido).
  Widget _expander(
    BuildContext context, {
    required String key,
    required bool open,
    required VoidCallback onToggle,
    required String title,
    required String subtitle,
  }) => ListTile(
    key: ValueKey(key),
    contentPadding: EdgeInsets.zero,
    leading: Icon(open ? Icons.expand_less : Icons.expand_more),
    title: Text(title),
    subtitle: Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
    onTap: onToggle,
  );

  // 1b) De onde vêm as fotos: em grupos, sem o HD escolhido, sem repetir nada.
  // O disco do computador inteiro fica em "Avançado".
  Widget _chooseOriginsPage(BuildContext context, List<SourceView> sources) {
    final hdKey = _hdChoice;
    final hd = hdKey == null ? null : _describe(hdKey, sources);
    final devices = _devices ?? const <(DeviceInfo, String?)>[];
    final seen = <String>{}; // caminhos já mostrados (normalizados)
    bool firstTime(String? path) => path == null || seen.add(_normPath(path));
    const wholeSystemDisk =
        'Vai ler o disco do computador inteiro: pode levar horas e inclui arquivos do sistema. Prefira uma pasta, como '
        'Imagens.';

    Widget? originOption({
      required String key,
      required String title,
      required String subtitle,
      required IconData icon,
      String? path,
      bool available = true,
      String? unavailable,
      String? warning,
    }) {
      if (key == hdKey) return null;
      final block = _originBlock(key, sources);
      if (block == sameLocationSame) return null; // o próprio HD não aparece
      final enabled = available && block == null;
      return _option(
        context,
        key: 'pb-origin-$key',
        title: title,
        subtitle: subtitle,
        selected: _originChoices.contains(key),
        enabled: enabled,
        onTap: () => _toggleOrigin(key),
        multi: true,
        icon: icon,
        note: block ?? (available ? warning : unavailable),
        warn: enabled && warning != null,
        tooltip: block != null ? _originProblem(key, sources) : path,
      );
    }

    Widget? registered(SourceView s, {String? title, String? warning}) {
      if (!firstTime(s.isPhone ? null : s.displayPath)) return null;
      final whole = s.rootRelPath.isEmpty;
      return originOption(
        key: s.id,
        title: title ?? _sourceTitle(s),
        subtitle: [
          if (whole || s.isPhone) sourceKindLabel(s.kind) else shortPath(s.displayPath ?? s.name),
          if (s.isConnected) _connected(s),
        ].join(' · '),
        icon: sourceKindIcon(s.kind),
        path: s.isPhone ? null : s.displayPath,
        available: s.isConnected,
        unavailable: 'Desconectado — conecte para escolher',
        warning: warning,
      );
    }

    Widget? folder(String path, {String? title}) {
      if (!firstTime(path)) return null;
      return originOption(
        key: 'dir:$path',
        title: title ?? _lastName(path),
        subtitle: '${shortPath(path)} · vai ser cadastrada ao continuar',
        icon: Icons.folder_outlined,
        path: path,
      );
    }

    // Celular.
    final phones = <Widget>[
      for (final s in sources.where((s) => s.isPhone)) ?registered(s),
      for (final (d, sid) in devices)
        if (sid == null)
          ?originOption(
            key: 'dev:${d.deviceId}',
            title: '${d.friendlyName}${d.simulated ? ' (simulado)' : ''}',
            subtitle: 'Celular · ${d.status == 'ok' ? 'Conectado — vai ser cadastrado ao continuar' : 'Conectado'}',
            icon: Icons.smartphone,
            available: d.status == 'ok',
            unavailable: phoneStatusMessage(d) ?? d.status,
          ),
    ];

    // Pastas do computador: atalhos, pastas cadastradas e escolhidas.
    final systemDisk = <Widget>[];
    final computer = <Widget>[];
    final otherDrives = <Widget>[];
    final folders = sources.where((s) => !s.isPhone && s.rootRelPath.isNotEmpty).toList();
    for (final (name, path) in ref.watch(backupShortcutsProvider)) {
      final reg = folders.where((s) => s.displayPath != null && _normPath(s.displayPath!) == _normPath(path));
      final w = reg.isEmpty ? folder(path, title: name) : registered(reg.first, title: '$name (${reg.first.name})');
      if (w != null) computer.add(w);
    }
    for (final s in folders) {
      if (registered(s) case final w?) (_onComputer(s.displayPath) ? computer : otherDrives).add(w);
    }
    for (final path in _pickedFolders) {
      final w = folder(path);
      if (w == null) continue;
      if (_isSystemMount(path) && _normPath(path) == _normPath(_rootOf(path) ?? path)) {
        systemDisk.add(w);
      } else {
        (_onComputer(path) ? computer : otherDrives).add(w);
      }
    }
    // Outros HDs e pendrives: unidades inteiras (cadastradas ou não).
    for (final s in sources.where((s) => !s.isPhone && s.rootRelPath.isEmpty)) {
      final system = _isWholeSystemDisk(s);
      if (registered(s, warning: system ? wholeSystemDisk : null) case final w?) {
        (system ? systemDisk : otherDrives).add(w);
      }
    }
    for (final (v, sid) in _drives ?? const <(VolumeInfo, String?)>[]) {
      final mount = v.displayMount;
      if (sid != null || mount == null || !firstTime(mount)) continue;
      final kind = SourcesService.kindForVolume(v);
      final system = v.isSystem || _isSystemMount(mount);
      final w = originOption(
        key: 'vol:$mount',
        title: friendlyDriveName(mount: mount, label: v.label, kind: kind, system: system),
        subtitle: '${sourceKindLabel(kind)} · vai ser cadastrado ao continuar',
        icon: sourceKindIcon(kind),
        warning: system ? wholeSystemDisk : null,
      );
      if (w != null) (system ? systemDisk : otherDrives).add(w);
    }

    final valid = _originChoices.where((k) => _originBlock(k, sources) == null).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _intro(
          _mirror
              ? 'De qual HD (ou de quais pastas dele) vem a 2ª cópia para ${hd == null ? 'o HD escolhido' : '"${hd.name}"'}. Nada '
                    'é apagado de onde as fotos vêm.'
              : 'Escolha uma ou mais origens. As fotos vão para ${hd == null ? 'o HD escolhido' : '"${hd.name}"'}; nada é '
                    'apagado de onde elas vêm.',
        ),
        // Na 2ª cópia não há celular (ADR 0031).
        if (!_mirror) _group(context, 'Celular'),
        if (!_mirror && phones.isEmpty)
          Padding(
            key: const ValueKey('backup-no-phone'),
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                const Text('Nenhum celular conectado.'),
                TextButton(
                  key: const ValueKey('pb-phone-help'),
                  onPressed: () => setState(() => _phoneHelp = !_phoneHelp),
                  child: const Text('Como conectar um celular'),
                ),
              ],
            ),
          ),
        if (!_mirror && phones.isEmpty && _phoneHelp)
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: Text(
              'Conecte o celular pelo cabo USB e desbloqueie a tela. No Android, escolha "Transferência de '
              'arquivos"; no iPhone, toque em "Confiar". Depois clique em "Procurar de novo".',
            ),
          ),
        if (!_mirror) ...phones,
        _group(context, 'Pastas do computador'),
        ...computer,
        Card(
          child: ListTile(
            key: const ValueKey('pb-pick-folder'),
            leading: const Icon(Icons.create_new_folder_outlined),
            title: const Text('Escolher outra pasta…'),
            subtitle: const Text('Uma pasta do computador ou de um HD'),
            onTap: () => _pickFolder(sources),
          ),
        ),
        _group(context, 'Outros HDs e pendrives'),
        if (otherDrives.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 4),
            child: Text('Nenhum outro HD, pendrive ou cartão conectado.'),
          ),
        ...otherDrives,
        if (systemDisk.isNotEmpty) ...[
          _expander(
            context,
            key: 'pb-origin-advanced',
            open: _showSystemDisk,
            onToggle: () => setState(() => _showSystemDisk = !_showSystemDisk),
            title: 'Avançado',
            subtitle: 'O disco do computador inteiro (${systemDrive.replaceAll(r'\', '')})',
          ),
          if (_showSystemDisk) ...systemDisk,
        ],
        _nav(next: valid.isNotEmpty ? _confirmChoice : null, why: 'Escolha pelo menos uma origem'),
      ],
    );
  }

  static String _lastName(String path) {
    final parts = path.split(RegExp(r'[\\/]')).where((s) => s.isNotEmpty).toList();
    return parts.isEmpty ? path : parts.last;
  }

  Future<void> _refreshConnected() async {
    final backend = ref.read(backendProvider);
    List<(DeviceInfo, String?)> devices = const [];
    List<(VolumeInfo, String?)> drives = const [];
    try {
      devices = await backend.listDevices();
    } on Object {
      // Sem leitura de celulares agora: só os cadastrados aparecem.
    }
    try {
      drives = await backend.listDrives();
    } on Object {
      // Idem para as unidades.
    }
    if (!mounted) return;
    setState(() {
      _devices = devices;
      _drives = drives;
    });
  }

  /// Cadastra o que ainda não estava cadastrado e segue.
  Future<void> _confirmChoice() => _guard(() async {
    final backend = ref.read(backendProvider);
    Future<String> register(String key) async {
      if (key.startsWith('dev:')) return (await backend.addPhone(key.substring(4))).sourceId;
      if (key.startsWith('vol:') || key.startsWith('dir:')) return (await backend.addPath(key.substring(4))).sourceId;
      return key;
    }

    // Cada escolha cadastrada vira o id dela na hora: se outra falhar, tentar
    // de novo não cadastra a mesma duas vezes.
    final hd = _hdChoice = await register(_hdChoice!);
    final origins = <String>[];
    for (final key in [..._originChoices]) {
      final id = await register(key);
      if (key.startsWith('dir:')) _pickedFolders.remove(key.substring(4));
      final i = _originChoices.indexOf(key);
      if (i >= 0) _originChoices[i] = id;
      if (!origins.contains(id)) origins.add(id);
    }
    if (origins.contains(hd)) throw SourceException('A origem não pode ser o próprio HD de destino.');
    // Outras origens, outra pasta sugerida.
    for (final id in [..._folders.keys]) {
      if (!origins.contains(id)) _folders.remove(id)?.dispose();
    }
    setState(() {
      _originIds = origins;
      _originChoices
        ..clear()
        ..addAll(origins);
      _hdId = _hdChoice = hd;
      _scanned.clear();
      _previews = null;
    });
    await _go(1);
  });

  /// Progresso do escaneamento e da conferência de [s]; `true` = tudo pronto.
  /// [keySuffix] separa as chaves quando há várias origens na tela.
  (bool, Widget) _scanAndHash(
    BuildContext context,
    SourceView s, {
    required bool needScan,
    required VoidCallback onScan,
    String keySuffix = '',
  }) {
    final theme = Theme.of(context);
    final scan = (ref.watch(scanProgressProvider).value ?? const {})[s.id];
    final hash = ref.watch(hashStatusProvider).value;
    final per = hash?.perSource[s.id];
    final hashing = per != null && per.done < per.total;
    if (scan != null) {
      return (
        false,
        Column(
          key: ValueKey('pb-scanning$keySuffix'),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const LinearProgressIndicator(),
            const SizedBox(height: 8),
            Text('Escaneando "${s.name}"… ${plural(scan.filesSeen, 'arquivo encontrado', 'arquivos encontrados')}.'),
          ],
        ),
      );
    }
    if (needScan) {
      return (
        false,
        FilledButton.tonalIcon(
          key: ValueKey('pb-scan$keySuffix'),
          onPressed: onScan,
          icon: const Icon(Icons.search),
          label: Text('Escanear "${s.name}"'),
        ),
      );
    }
    if (hashing) {
      final remaining = hash?.remaining;
      return (
        false,
        Column(
          key: ValueKey('pb-hashing$keySuffix'),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LinearProgressIndicator(value: per.total == 0 ? null : per.done / per.total),
            const SizedBox(height: 8),
            Text(
              'Conferindo o conteúdo de "${s.name}": ${formatInt(per.done)} de ${plural(per.total, 'arquivo', 'arquivos')}'
              '${remaining == null ? '' : ' · faltam cerca de ${formatDuration(remaining)}'}.',
            ),
            if (hash?.paused ?? false)
              TextButton(
                key: ValueKey('pb-hash-resume$keySuffix'),
                onPressed: () => ref.read(backendProvider).startHash(),
                child: const Text('Continuar a conferência'),
              ),
          ],
        ),
      );
    }
    return (
      true,
      Row(
        key: ValueKey('pb-ready$keySuffix'),
        children: [
          Icon(Icons.check_circle, color: StatusColors.of(context).verified),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '"${s.name}" está pronto: ${plural(s.mediaCount, 'foto ou vídeo', 'fotos e vídeos')} conhecidos e conferidos.',
              style: theme.textTheme.bodyLarge,
            ),
          ),
        ],
      ),
    );
  }

  // 2) O HD inteiro.
  Widget _hdStep(BuildContext context, SourceView? hd) {
    if (hd == null) return const Text('O HD escolhido não está mais cadastrado. Volte e escolha outro.');
    final whole = hd.wholeScannedAt != null;
    final (ready, progress) = _scanAndHash(context, hd, needScan: !whole, onScan: () => _scan(hd.id));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          whole
              ? 'O HD "${hd.name}" foi escaneado por inteiro em ${formatDateTime(hd.wholeScannedAt!)}. Só falta '
                    'garantir que o conteúdo de tudo foi conferido.'
              : 'Antes de copiar, preciso conhecer o HD "${hd.name}" inteiro. Senão posso copiar fotos que você já '
                    'tem nele — em outra pasta ou com outro nome. O escaneamento só lê: nada no HD muda.',
          key: const ValueKey('pb-hd-text'),
        ),
        const SizedBox(height: 16),
        progress,
        _nav(
          next: ready && whole ? () => _go(2) : null,
          why: whole ? 'Espere terminar a conferência do HD' : 'Escaneie o HD inteiro para continuar',
        ),
      ],
    );
  }

  // 3) As origens.
  Widget _originsStep(BuildContext context, List<SourceView> origins) {
    final theme = Theme.of(context);
    if (origins.length < _originIds.length) {
      return const Text('Uma das origens escolhidas não está mais cadastrada. Volte e escolha de novo.');
    }
    final scans = ref.watch(scanProgressProvider).value ?? const {};
    var allReady = true;
    final rows = <Widget>[];
    for (final o in origins) {
      final suffix = '-${o.id}';
      rows.add(Text(o.name, style: theme.textTheme.titleSmall));
      rows.add(const SizedBox(height: 8));
      if (!o.isConnected) {
        allReady = false;
        rows.add(
          Text(
            key: ValueKey('pb-disconnected$suffix'),
            o.isPhone
                ? 'Conecte "${o.name}" pelo cabo USB e desbloqueie a tela para continuar.'
                : 'Conecte "${o.name}" para continuar.',
          ),
        );
      } else {
        final (ready, progress) = _scanAndHash(
          context,
          o,
          needScan: !_scanned.contains(o.id) && scans[o.id] == null,
          onScan: () async {
            await _scan(o.id);
            if (mounted) setState(() => _scanned.add(o.id));
          },
          keySuffix: suffix,
        );
        allReady &= ready && _scanned.contains(o.id);
        rows.add(progress);
      }
      rows.add(const SizedBox(height: 16));
    }
    final names = origins.length == 1 ? '"${origins.single.name}"' : 'as ${origins.length} origens';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Agora leio $names (só leitura) e confiro o conteúdo de cada foto e vídeo. Você pode pausar e continuar '
          'depois.${origins.any((o) => o.isPhone) ? ' Pelo cabo USB o celular é lido devagar: mantenha-o desbloqueado.' : ''}',
        ),
        const SizedBox(height: 16),
        ...rows,
        _nav(next: allReady ? () => _go(3) : null, why: 'Leia e confira todas as origens para continuar'),
      ],
    );
  }

  /// "de "Pixel 7"" ou "das 2 origens".
  String _ofOrigins(List<SourceView> origins) =>
      origins.length == 1 ? 'de "${origins.single.name}"' : 'das ${origins.length} origens';

  // 4) Comparar.
  Widget _compareStep(BuildContext context, List<SourceView> origins, SourceView? hd) {
    final theme = Theme.of(context);
    final s = _summary;
    if (_comparing || s == null || origins.isEmpty || hd == null) {
      return const Center(
        child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()),
      );
    }
    final incomplete = s.verdict == CompareVerdict.incomplete;
    final of = _ofOrigins(origins);
    final done = s.missing.contents == 0 && !incomplete;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Comparei ${origins.map((o) => '"${o.name}"').join(', ')} com o HD "${hd.name}" inteiro, pelo conteúdo '
          '(nomes e pastas não importam).',
        ),
        const SizedBox(height: 12),
        Text(
          key: const ValueKey('pb-compare-result'),
          '${plural(s.inBoth.contents, 'foto $of já está', 'fotos $of já estão')} no HD (não serão copiadas) · '
          '${plural(s.missing.contents, 'foto ainda não está', 'fotos ainda não estão')} '
          '(${formatBytes(s.missing.bytes)}).',
          style: theme.textTheme.titleMedium,
        ),
        if (incomplete) ...[
          const SizedBox(height: 8),
          Text(
            key: const ValueKey('pb-incomplete'),
            '${plural(s.unverifiedTotal, 'arquivo ainda não foi conferido', 'arquivos ainda não foram conferidos')}: '
            'o resultado ainda não é definitivo.',
            style: TextStyle(color: StatusColors.of(context).attention),
          ),
          TextButton(
            onPressed: () async {
              await ref.read(backendProvider).startHash();
              await _compare();
            },
            child: const Text('Conferir agora e comparar de novo'),
          ),
        ],
        if (_sample.isNotEmpty) ...[
          const SizedBox(height: 16),
          const Text('Alguns exemplos do que ainda não está no HD:'),
          const SizedBox(height: 8),
          SizedBox(
            height: 96,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _sample.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, i) => Tooltip(
                message: _sample[i].relPath.replaceAll('/', ' › '),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: SizedBox.square(
                    dimension: 96,
                    child: _sample[i].contentId == null
                        ? const Icon(Icons.photo)
                        : Thumbnail(contentId: _sample[i].contentId!, mediaType: 'photo', size: 96),
                  ),
                ),
              ),
            ),
          ),
          TextButton.icon(
            key: const ValueKey('pb-full-list'),
            onPressed: () => showDialog<void>(
              context: context,
              builder: (_) => _MissingListDialog(origins: _originsScope(_originIds), hd: _hdScope(hd.id)),
            ),
            icon: const Icon(Icons.list),
            label: Text('Ver a lista completa (${formatInt(s.missing.contents)})'),
          ),
        ],
        if (done)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Text(
              key: const ValueKey('pb-already-done'),
              'Sim, 100%: tudo $of já está no HD. Não há nada para copiar.',
              style: theme.textTheme.titleMedium?.copyWith(color: StatusColors.of(context).verified),
            ),
          ),
        _nav(next: done ? _finish : () => _go(4), nextLabel: done ? 'Terminar' : 'Continuar'),
      ],
    );
  }

  // 5) Onde guardar.
  Widget _destStep(BuildContext context, List<SourceView> origins, SourceView? hd) {
    final theme = Theme.of(context);
    final previews = _previews;
    final folderProblem = _folderProblem;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          origins.length == 1
              ? 'Em que pasta do HD "${hd?.name ?? '?'}" as fotos vão ficar, e como organizar.'
              : 'Em que pasta do HD "${hd?.name ?? '?'}" ficam as fotos de cada origem, e como organizar.',
        ),
        const SizedBox(height: 12),
        for (final o in origins)
          if (_folders[o.id] case final controller?)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: SizedBox(
                width: 480,
                child: TextField(
                  key: ValueKey('pb-folder-${o.id}'),
                  controller: controller,
                  decoration: InputDecoration(
                    labelText: origins.length == 1 ? 'Pasta no HD' : 'Pasta no HD para "${o.name}"',
                    border: const OutlineInputBorder(),
                  ),
                  onChanged: (_) {
                    setState(() {});
                    _schedulePreview();
                  },
                ),
              ),
            ),
        for (final o in origins)
          if (_folders.containsKey(o.id))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                '${origins.length == 1 ? '' : '"${o.name}": '}as fotos vão para ${_finalPath(hd, o.id)}',
                key: ValueKey('pb-final-path-${o.id}'),
                style: theme.textTheme.bodyMedium,
              ),
            ),
        if (folderProblem != null)
          Text(
            folderProblem,
            key: const ValueKey('pb-folder-problem'),
            style: TextStyle(color: theme.colorScheme.error),
          ),
        for (final (t, label) in backupTemplates)
          ListTile(
            key: ValueKey('pb-template-${t.pattern}'),
            dense: true,
            leading: Icon(_template == t.pattern ? Icons.radio_button_checked : Icons.radio_button_off),
            title: Text(label),
            onTap: () {
              setState(() => _template = t.pattern);
              _schedulePreview();
            },
          ),
        const SizedBox(height: 12),
        Text('Como vai ficar no HD', style: theme.textTheme.titleSmall),
        const SizedBox(height: 4),
        if (_previewing || previews == null)
          const LinearProgressIndicator()
        else
          for (final o in origins)
            if (previews[o.id] case final p?)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _FolderTree(
                  hdName: hd?.displayPath == null ? hd?.name ?? 'HD' : '${hd!.name} (${hd.displayPath})',
                  preview: p,
                  originName: origins.length > 1 ? o.name : null,
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text('"${o.name}": nada a copiar (o que falta já vem de outra origem ou já está no HD).'),
              ),
        _nav(
          next: previews != null && previews.isNotEmpty && !_previewing && folderProblem == null ? () => _go(5) : null,
          why:
              folderProblem ??
              (previews != null && previews.isEmpty && !_previewing ? 'Nada a copiar' : 'Calculando como vai ficar…'),
        ),
      ],
    );
  }

  /// Todas as cópias cabem juntas no HD e nenhuma está bloqueada.
  bool _canStart(Map<String, CopyPreview> previews) =>
      previews.isNotEmpty && previews.values.every((p) => p.canStart) && _enoughSpace(previews);

  bool _enoughSpace(Map<String, CopyPreview> previews) {
    final free = previews.values.firstOrNull?.freeBytes;
    if (free == null) return true;
    final total = previews.values.fold<int>(0, (sum, p) => sum + p.totalBytes);
    final reserve = previews.values.fold<int>(0, (m, p) => p.reserveBytes > m ? p.reserveBytes : m);
    return free >= total + reserve;
  }

  /// Onde a cópia vai cair, com a letra: o caminho que a própria prévia
  /// calculou (`E:\Trilhas`), o mesmo que a cópia usa.
  String _where(SourceView? hd, String originId, CopyPreview p) => p.destDisplay ?? _finalPath(hd, originId);

  /// "Pastas novas: E:\Trilhas, E:\Trilhas\Pedra Selada… e mais 3".
  String? _newFolders(SourceView? hd, Iterable<CopyPreview> previews) {
    final root = hd?.displayPath;
    final all = [
      for (final p in previews)
        for (final f in p.foldersToCreate)
          root == null
              ? f.replaceAll('/', ' › ')
              : '${root.endsWith(r'\') ? root : '$root\\'}${f.replaceAll('/', r'\')}',
    ];
    if (all.isEmpty) return null;
    const show = 6;
    return '${plural(all.length, 'pasta nova vai', 'pastas novas vão')} ser ${all.length == 1 ? 'criada' : 'criadas'} '
        '(nada que já existe é mexido): ${all.take(show).join(', ')}'
        '${all.length > show ? ' e mais ${all.length - show}' : ''}.';
  }

  /// Linhas da prévia da 2ª cópia: o que só está no HD de destino (fica), os
  /// repetidos da origem (copiados uma vez) e os nomes iguais com outro conteúdo.
  List<Widget> _mirrorLines(SourceView? hd, Iterable<CopyPreview> previews) {
    final s = _summary;
    final renamed = previews.fold<int>(0, (n, p) => n + p.renamedForConflict);
    final repeated = s == null ? 0 : s.missing.files - s.missing.contents;
    return [
      if (s != null)
        Text(
          'Só no HD "${hd?.name ?? '?'}": ${plural(s.onlyInB.files, 'arquivo', 'arquivos')} — '
          '${s.onlyInB.files == 1 ? 'fica' : 'ficam'} como ${s.onlyInB.files == 1 ? 'está' : 'estão'}: nada é '
          'apagado nem substituído no HD de destino.',
          key: const ValueKey('pb-mirror-only-dest'),
        ),
      if (repeated > 0)
        Text(
          '${plural(repeated, 'arquivo repetido', 'arquivos repetidos')} na origem: cada conteúdo é copiado uma vez só.',
          key: const ValueKey('pb-mirror-repeated'),
        ),
      if (renamed > 0)
        Text(
          '${plural(renamed, 'arquivo tem', 'arquivos têm')} o mesmo nome de um arquivo diferente no HD: '
          '${renamed == 1 ? 'ganha' : 'ganham'} "_1" no nome (nada é substituído).',
          key: const ValueKey('pb-mirror-renamed'),
        ),
    ];
  }

  Future<void> _resumeCopies(List<OperationView> paused) async {
    final backend = ref.read(backendProvider);
    setState(() => _resumeMessage = 'Tentando continuar a cópia…');
    final messages = <String>[];
    for (final o in paused) {
      messages.add(resumeOutcomeMessage(await backend.resumeCopyAndReport(o.id)));
    }
    if (mounted) setState(() => _resumeMessage = messages.toSet().join('\n'));
  }

  // 6) Prévia, cópia e relatório.
  Widget _copyStep(BuildContext context, List<SourceView> origins, SourceView? hd) {
    final theme = Theme.of(context);
    final byId = {for (final o in origins) o.id: o};
    if (_copyOpIds.isEmpty) {
      final previews = _previews;
      if (previews == null || _previewing) return const LinearProgressIndicator();
      final count = previews.values.fold<int>(0, (n, p) => n + p.items.length);
      final bytes = previews.values.fold<int>(0, (n, p) => n + p.totalBytes);
      final already = previews.values.fold<int>(0, (n, p) => n + p.alreadyThere);
      final free = previews.values.firstOrNull?.freeBytes;
      final single = previews.length == 1 ? previews.entries.single : null;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            key: const ValueKey('pb-preview'),
            single != null
                ? 'Vou copiar ${plural(count, 'foto ou vídeo', 'fotos e vídeos')} (${formatBytes(bytes)}) '
                      'de "${byId[single.key]?.name ?? '?'}" para ${_where(hd, single.key, single.value)} '
                      '(HD "${hd?.name ?? '?'}").'
                : 'Vou copiar ${plural(count, 'foto ou vídeo', 'fotos e vídeos')} (${formatBytes(bytes)}) para o HD '
                      '"${hd?.name ?? '?'}":',
            style: theme.textTheme.titleMedium,
          ),
          if (single == null)
            for (final MapEntry(key: id, value: p) in previews.entries)
              Text(
                '• "${byId[id]?.name ?? '?'}" → ${_where(hd, id, p)}: '
                '${plural(p.items.length, 'arquivo', 'arquivos')} (${formatBytes(p.totalBytes)})',
              ),
          if (_newFolders(hd, previews.values) case final folders?) ...[
            const SizedBox(height: 8),
            Text(folders, key: const ValueKey('pb-new-folders')),
          ],
          const SizedBox(height: 8),
          if (already > 0) Text('${plural(already, 'arquivo já está', 'arquivos já estão')} no destino.'),
          // 2ª cópia (ADR 0031): o que fica no destino, repetidos e nomes iguais.
          if (_mirror) ..._mirrorLines(hd, previews.values),
          if (free != null) Text('Espaço livre no HD: ${formatBytes(free)}.'),
          if (!_enoughSpace(previews))
            Text('Não há espaço suficiente no HD.', style: TextStyle(color: theme.colorScheme.error)),
          for (final p in previews.values)
            if (p.blocker != null) Text(p.blocker!, style: TextStyle(color: theme.colorScheme.error)),
          const SizedBox(height: 8),
          const Text(
            'Cada foto é copiada para um arquivo temporário, conferida pelo conteúdo e só então aparece no HD. Nada '
            'é sobrescrito, e nada é apagado da origem.',
          ),
          _nav(
            next: _canStart(previews) ? _startCopy : null,
            why: _enoughSpace(previews) ? 'Veja o aviso acima' : 'Não há espaço suficiente no HD',
            nextLabel: 'Copiar ${plural(count, 'arquivo', 'arquivos')}',
          ),
        ],
      );
    }
    final all = ref.watch(operationsProvider).value ?? const <OperationView>[];
    final ops = [for (final id in _copyOpIds) ?all.where((x) => x.id == id).firstOrNull];
    if (ops.length < _copyOpIds.length) return const LinearProgressIndicator();
    final backend = ref.read(backendProvider);
    final s = _summary;
    final open = ops.where((o) => o.isOpen).toList();
    final total = ops.fold<int>(0, (n, o) => n + o.totalItems);
    final published = ops.fold<int>(0, (n, o) => n + o.published);
    final failed = ops.fold<int>(0, (n, o) => n + o.failed);
    final running = open.where((o) => o.status == OpStatus.running || o.status == OpStatus.confirmed).toList();
    final paused = open.where((o) => o.status == OpStatus.paused).toList();
    final of = _ofOrigins(origins);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (open.isNotEmpty) ...[
          LinearProgressIndicator(
            value: total == 0 ? null : ops.fold<int>(0, (n, o) => n + o.published + o.skipped) / total,
          ),
          const SizedBox(height: 8),
          Text(
            key: const ValueKey('pb-copying'),
            running.isEmpty
                ? 'Cópia pausada: ${formatInt(published)} de ${plural(total, 'arquivo', 'arquivos')}.'
                : 'Copiando e conferindo: ${formatInt(published)} de ${plural(total, 'arquivo', 'arquivos')}.',
          ),
          const SizedBox(height: 8),
          if (running.isNotEmpty)
            OutlinedButton.icon(
              onPressed: () async {
                for (final o in running) {
                  await backend.pauseCopy(o.id);
                }
              },
              icon: const Icon(Icons.pause),
              label: const Text('Pausar a cópia'),
            )
          else if (paused.isNotEmpty) ...[
            // Por que parou (antes o assistente só dizia "Cópia pausada").
            for (final reason in {
              for (final o in paused)
                if (o.pauseReason != null) o.pauseReason!,
            })
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  reason,
                  key: const ValueKey('pb-pause-reason'),
                  style: TextStyle(color: StatusColors.of(context).attention),
                ),
              ),
            FilledButton.icon(
              key: const ValueKey('pb-copy-resume'),
              onPressed: () => _resumeCopies(paused),
              icon: const Icon(Icons.play_arrow),
              label: const Text('Continuar a cópia'),
            ),
          ],
          if (_resumeMessage != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_resumeMessage!, key: const ValueKey('pb-resume-result')),
            ),
        ] else ...[
          Text(
            key: const ValueKey('pb-report'),
            'Pronto: ${plural(published, 'arquivo copiado e conferido', 'arquivos copiados e conferidos')}'
            '${failed > 0 ? ' · ${plural(failed, 'não foi copiado', 'não foram copiados')} (veja em Tarefas)' : ''}.',
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final o in ops)
                OutlinedButton.icon(
                  onPressed: () => exportOperationReport(context, ref, o),
                  icon: const Icon(Icons.download),
                  label: Text(
                    ops.length == 1 ? 'Exportar relatório (CSV)' : 'Exportar relatório de "${o.destFolder}" (CSV)',
                  ),
                ),
              FilledButton.tonalIcon(
                key: const ValueKey('pb-compare-again'),
                onPressed: _compare,
                icon: const Icon(Icons.compare_arrows),
                label: const Text('Comparar de novo'),
              ),
            ],
          ),
          if (_comparing) const LinearProgressIndicator(),
          if (s != null && !_comparing && s.computedAt.isAfter(DateTime.now().subtract(const Duration(minutes: 5))))
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                key: const ValueKey('pb-final'),
                switch (s.verdict) {
                  CompareVerdict.complete => 'Sim, 100%: tudo $of está no HD.',
                  CompareVerdict.missing =>
                    'Ainda faltam ${plural(s.missing.contents, 'foto', 'fotos')} (${formatBytes(s.missing.bytes)}).',
                  CompareVerdict.incomplete => 'Ainda há arquivos sendo conferidos; compare de novo daqui a pouco.',
                  _ => 'Não há fotos nem vídeos ${origins.length == 1 ? 'na origem' : 'nas origens'} para comparar.',
                },
                style: theme.textTheme.titleMedium?.copyWith(
                  color: s.verdict == CompareVerdict.complete ? StatusColors.of(context).verified : null,
                ),
              ),
            ),
          // 2ª cópia: guardar este HD fora de casa completa a regra 3-2-1 (ADR 0030).
          if (_mirror &&
              hd != null &&
              (_markedOffsite || hd.place == SourcePlace.home) &&
              ref.watch(healthBackendProvider) != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: _markedOffsite
                  ? Text('"${hd.name}" marcado como guardado fora de casa.', key: const ValueKey('pb-offsite-done'))
                  : OutlinedButton.icon(
                      key: const ValueKey('pb-mark-offsite'),
                      onPressed: () async {
                        await ref.read(healthBackendProvider)!.setPlace(hd.id, SourcePlace.offsite);
                        if (mounted) setState(() => _markedOffsite = true);
                      },
                      icon: const Icon(Icons.luggage_outlined),
                      label: Text('Vai guardar "${hd.name}" fora de casa? Marcar como guardado fora de casa'),
                    ),
            ),
          _nav(next: _finish, nextLabel: 'Terminar', back: false),
        ],
      ],
    );
  }
}

class _StepList extends StatelessWidget {
  const _StepList({required this.current});
  final int current;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      width: 240,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Backup para um HD', style: theme.textTheme.titleMedium),
          const SizedBox(height: 12),
          for (var i = 0; i < backupSteps.length; i++)
            ListTile(
              dense: true,
              selected: i == current,
              leading: Icon(
                i < current ? Icons.check_circle : (i == current ? Icons.radio_button_checked : Icons.circle_outlined),
                color: i < current ? StatusColors.of(context).verified : null,
              ),
              title: Text(backupSteps[i]),
            ),
        ],
      ),
    );
  }
}

/// "Desenho" das pastas que vão ficar no HD.
class _FolderTree extends StatelessWidget {
  const _FolderTree({required this.hdName, required this.preview, this.originName});
  final String hdName;
  final CopyPreview preview;

  /// Com várias origens: de qual origem é este desenho.
  final String? originName;

  /// Todas as pastas do caminho, inclusive as do meio (a "Pasta no HD", como
  /// `Trilhas`, não tem arquivo direto: antes não aparecia, e as subpastas
  /// pareciam ficar na raiz do HD). Cada uma com o total do que fica dentro.
  static List<({String relPath, int depth, int files, int bytes})> nodes(CopyPreview preview) {
    final totals = <String, (int, int)>{};
    for (final f in preview.folders) {
      final parts = f.relPath.split('/').where((s) => s.isNotEmpty).toList();
      for (var i = 1; i <= parts.length; i++) {
        final key = parts.take(i).join('/');
        final (n, b) = totals[key] ?? (0, 0);
        totals[key] = (n + f.files, b + f.bytes);
      }
    }
    final keys = totals.keys.toList()
      ..sort((a, b) {
        // Pai antes dos filhos; irmãos em ordem alfabética.
        final pa = a.toLowerCase().split('/'), pb = b.toLowerCase().split('/');
        for (var i = 0; i < pa.length && i < pb.length; i++) {
          final c = pa[i].compareTo(pb[i]);
          if (c != 0) return c;
        }
        return pa.length - pb.length;
      });
    return [
      for (final k in keys) (relPath: k, depth: '/'.allMatches(k).length, files: totals[k]!.$1, bytes: totals[k]!.$2),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final folders = nodes(preview);
    final created = {for (final f in preview.foldersToCreate) f.toLowerCase()};
    final rootFiles = preview.folders.where((f) => f.relPath.isEmpty).fold<int>(0, (n, f) => n + f.files);
    const max = 12;
    return Container(
      key: const ValueKey('pb-tree'),
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border.all(color: theme.colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (originName != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text('De "$originName":', style: theme.textTheme.bodySmall),
            ),
          Row(
            children: [
              const Icon(Icons.storage, size: 18),
              const SizedBox(width: 6),
              Text(hdName, style: theme.textTheme.labelLarge),
            ],
          ),
          if (folders.isEmpty || rootFiles > 0)
            Padding(
              padding: const EdgeInsets.only(left: 24, top: 4),
              child: Text(
                '${plural(folders.isEmpty ? preview.items.length : rootFiles, 'arquivo', 'arquivos')} na raiz',
              ),
            ),
          for (final f in folders.take(max))
            Padding(
              key: ValueKey('pb-tree-${f.relPath}'),
              padding: EdgeInsets.only(left: 24.0 * (1 + f.depth), top: 4),
              child: Row(
                children: [
                  Icon(
                    created.contains(f.relPath.toLowerCase())
                        ? Icons.create_new_folder_outlined
                        : Icons.folder_outlined,
                    size: 18,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      '${f.relPath.split('/').last} — ${plural(f.files, 'arquivo', 'arquivos')} (${formatBytes(f.bytes)})'
                      '${created.contains(f.relPath.toLowerCase()) ? ' · pasta nova' : ''}',
                    ),
                  ),
                ],
              ),
            ),
          if (folders.length > max)
            Padding(
              padding: const EdgeInsets.only(left: 24, top: 4),
              child: Text('… e mais ${plural(folders.length - max, 'pasta', 'pastas')}'),
            ),
        ],
      ),
    );
  }
}

/// A lista completa do que ainda não está no HD, para conferir.
class _MissingListDialog extends ConsumerStatefulWidget {
  const _MissingListDialog({required this.origins, required this.hd});
  final Scope origins;
  final Scope hd;

  @override
  ConsumerState<_MissingListDialog> createState() => _MissingListDialogState();
}

class _MissingListDialogState extends ConsumerState<_MissingListDialog> {
  final _items = <CompareItem>[];
  bool _more = true;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_loading || !_more) return;
    setState(() => _loading = true);
    final page = await ref
        .read(backendProvider)
        .compareItems(widget.origins, widget.hd, CompareList.missing, offset: _items.length, limit: 200);
    if (!mounted) return;
    setState(() {
      _items.addAll(page);
      _more = page.length == 200;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    key: const ValueKey('pb-missing-list'),
    title: const Text('O que ainda não está no HD'),
    content: SizedBox(
      width: 640,
      height: 480,
      child: ListView(
        children: [
          for (final i in _items)
            ListTile(
              dense: true,
              leading: const Icon(Icons.photo_outlined),
              title: Text(i.relPath.replaceAll('/', ' › ')),
              trailing: Text(formatBytes(i.sizeBytes)),
            ),
          if (_more) TextButton(onPressed: _load, child: Text(_loading ? 'Carregando…' : 'Mostrar mais')),
        ],
      ),
    ),
    actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Fechar'))],
  );
}
