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

/// Os passos, em palavras simples.
const backupSteps = [
  'Escolher as origens e o HD',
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

  Future<void> _go(int step) async {
    setState(() {
      _step = step;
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
                  _StepList(current: _step),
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
                                  'Passo ${_step + 1} de ${backupSteps.length}: ${backupSteps[_step]}',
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

  Widget _nav({VoidCallback? next, String nextLabel = 'Continuar', bool back = true}) => Padding(
    padding: const EdgeInsets.only(top: 24),
    child: Row(
      children: [
        if (back && _step > 0)
          TextButton(key: const ValueKey('backup-back'), onPressed: () => _go(_step - 1), child: const Text('Voltar')),
        const Spacer(),
        FilledButton(key: const ValueKey('backup-next'), onPressed: next, child: Text(nextLabel)),
      ],
    ),
  );

  /// Nome e caminho de uma escolha do passo 1.
  _Choice? _describe(String key, List<SourceView> sources) {
    if (key.startsWith('dev:')) {
      final d = (_devices ?? const []).where((x) => x.$1.deviceId == key.substring(4)).firstOrNull?.$1;
      return d == null ? null : _Choice(key, d.friendlyName, null, isPhone: true);
    }
    if (key.startsWith('vol:')) {
      final mount = key.substring(4);
      final v = (_drives ?? const []).where((x) => x.$1.displayMount == mount).firstOrNull?.$1;
      return _Choice(key, v?.label?.isNotEmpty == true ? '${v!.label} ($mount)' : 'Unidade ($mount)', mount);
    }
    if (key.startsWith('dir:')) {
      final path = key.substring(4);
      return _Choice(key, path, path);
    }
    final s = sources.where((x) => x.id == key).firstOrNull;
    return s == null ? null : _Choice(key, s.name, s.isPhone ? null : s.displayPath, isPhone: s.isPhone);
  }

  /// Problemas de origem no mesmo lugar do destino (passo 1).
  List<String> _sameLocationProblems(List<SourceView> sources) {
    final hdKey = _hdChoice;
    final hd = hdKey == null ? null : _describe(hdKey, sources);
    if (hd == null) return const [];
    return [
      for (final key in _originChoices)
        if (_describe(key, sources) case final o?)
          ?sameLocationProblem(
            originName: o.name,
            originPath: o.path,
            hdName: hd.name,
            hdPath: hd.path,
            sameDevice: key == hdKey,
          ),
    ];
  }

  void _toggleOrigin(String key) => setState(() {
    if (!_originChoices.remove(key)) _originChoices.add(key);
  });

  /// Escolhe o HD de destino: ele sai das origens, e também o que fica dentro
  /// dele (nunca ficam marcados ao mesmo tempo). Trocar de HD reavalia tudo.
  void _chooseHd(String key, List<SourceView> sources) => setState(() {
    _hdChoice = key;
    _originChoices.removeWhere((k) => k == key || _originProblem(k, sources) != null);
  });

  /// Por que [key] não pode ser origem com o HD escolhido agora (`null` =
  /// pode). O próprio HD não entra aqui: ele aparece como "é o destino".
  String? _originProblem(String key, List<SourceView> sources) {
    final hdKey = _hdChoice;
    if (hdKey == null || key == hdKey) return null;
    final hd = _describe(hdKey, sources), o = _describe(key, sources);
    if (hd == null || o == null) return null;
    final byPath = sameLocationProblem(originName: o.name, originPath: o.path, hdName: hd.name, hdPath: hd.path);
    if (byPath != null || !_mirror) return byPath;
    // 2ª cópia: nunca no mesmo disco físico (ex.: duas partições do mesmo HD).
    final od = sources.where((s) => s.id == key).firstOrNull?.knownDiskId;
    final hdDisk = sources.where((s) => s.id == hdKey).firstOrNull?.knownDiskId;
    return od != null && od == hdDisk ? sameDiskProblem(o.name, hd.name) : null;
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
    // Uma pasta (ou unidade) já cadastrada é escolhida pelo cadastro dela.
    final registered = sources
        .where((s) => !s.isPhone && s.displayPath != null && _normPath(s.displayPath!) == _normPath(path))
        .firstOrNull;
    final key = registered?.id ?? 'dir:$path';
    setState(() {
      if (registered == null && !_pickedFolders.contains(path)) _pickedFolders.add(path);
      // O destino (ou algo dentro dele) aparece na lista, desligado e com o motivo.
      if (!_originChoices.contains(key) && key != _hdChoice && _originProblem(key, sources) == null) {
        _originChoices.add(key);
      }
    });
  }

  // 1) Escolher as origens e o HD: o que está conectado agora (cadastrado ou não).
  Widget _chooseStep(BuildContext context, List<SourceView> sources) {
    final theme = Theme.of(context);
    final devices = _devices ?? const <(DeviceInfo, String?)>[];
    final drives = _drives ?? const <(VolumeInfo, String?)>[];
    final phones = sources.where((s) => s.isPhone).toList();
    final disks = sources.where((s) => !s.isPhone && s.rootRelPath.isEmpty).toList();
    final folders = sources.where((s) => !s.isPhone && s.rootRelPath.isNotEmpty).toList();
    final newDrives = [
      for (final (v, sid) in drives)
        if (sid == null && !v.isSystem && v.displayMount != null) v,
    ];
    Widget option({
      required String key,
      required String title,
      required String subtitle,
      required bool selected,
      required bool enabled,
      required VoidCallback onTap,
      bool multi = false,
      IconData? icon,
      String? note,
      Color? noteColor,
    }) => Card(
      color: selected ? theme.colorScheme.primaryContainer : null,
      child: ListTile(
        key: ValueKey(key),
        enabled: enabled,
        leading: Icon(
          multi
              ? (selected ? Icons.check_box : Icons.check_box_outline_blank)
              : (selected ? Icons.radio_button_checked : Icons.radio_button_off),
        ),
        trailing: icon == null ? null : Icon(icon),
        title: Text(title),
        subtitle: note == null
            ? Text(subtitle)
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(subtitle),
                  Text(
                    note,
                    key: ValueKey('$key-note'),
                    style: TextStyle(color: noteColor),
                  ),
                ],
              ),
        onTap: enabled ? onTap : null,
      ),
    );
    String connected(SourceView s) => s.isConnected
        ? 'Conectado${s.freeBytes == null || s.isPhone ? '' : ' · ${formatBytes(s.freeBytes)} livres'}'
        : 'Desconectado — conecte para escolher';
    const wholeSystemDisk =
        'Vai ler o disco do Windows inteiro (pode levar horas e inclui arquivos do sistema). Prefira '
        '"Escolher uma pasta…", como Imagens ou Área de Trabalho.';
    // Uma origem que é o destino, ou fica dentro dele, aparece desligada com
    // o motivo nela mesma (antes vinha marcada e o erro ficava no rodapé).
    Widget originOption({
      required String key,
      required String title,
      required String subtitle,
      required bool available,
      required IconData icon,
      String? warning,
    }) {
      final isDest = key == _hdChoice;
      final problem = _originProblem(key, sources);
      return option(
        key: 'pb-origin-$key',
        title: title,
        subtitle: isDest ? '$subtitle · é o destino' : subtitle,
        selected: !isDest && problem == null && _originChoices.contains(key),
        enabled: available && !isDest && problem == null,
        onTap: () => _toggleOrigin(key),
        multi: true,
        icon: icon,
        note: isDest ? 'É o HD de destino: não pode ser origem do mesmo backup.' : problem ?? warning,
        noteColor: isDest || problem != null ? theme.colorScheme.error : StatusColors.of(context).attention,
      );
    }

    Widget registeredOrigin(SourceView s) => originOption(
      key: s.id,
      title: s.name,
      subtitle: [
        sourceKindLabel(s.kind),
        if (s.displayPath != null && s.kind == 'folder') s.displayPath!,
        connected(s),
      ].join(' · '),
      available: s.isConnected,
      icon: sourceKindIcon(s.kind),
      warning: !s.isPhone && s.rootRelPath.isEmpty && _isSystemMount(s.mountPath) ? wholeSystemDisk : null,
    );
    Widget newDrive(VolumeInfo v, {required bool origin}) {
      final kind = SourcesService.kindForVolume(v);
      final key = 'vol:${v.displayMount}';
      final title = '${v.label?.isNotEmpty == true ? v.label : 'Unidade sem nome'} (${v.displayMount})';
      final subtitle =
          '${sourceKindLabel(kind)} · Conectado — vai ser cadastrado agora · ${formatBytes(v.freeBytes)} livres';
      if (origin) {
        return originOption(key: key, title: title, subtitle: subtitle, available: true, icon: sourceKindIcon(kind));
      }
      return option(
        key: 'pb-hd-$key',
        title: title,
        subtitle: subtitle,
        selected: _hdChoice == key,
        enabled: true,
        onTap: () => _chooseHd(key, sources),
        icon: sourceKindIcon(kind),
      );
    }

    final phoneOptions = <Widget>[
      for (final s in phones) registeredOrigin(s),
      for (final (d, sid) in devices)
        if (sid == null)
          option(
            key: 'pb-origin-dev:${d.deviceId}',
            title: '${d.friendlyName}${d.simulated ? ' (simulado)' : ''}',
            subtitle: d.status == 'ok'
                ? 'Celular · Conectado — vai ser cadastrado agora'
                : 'Celular · ${phoneStatusMessage(d) ?? d.status}',
            selected: _originChoices.contains('dev:${d.deviceId}'),
            enabled: d.status == 'ok',
            onTap: () => _toggleOrigin('dev:${d.deviceId}'),
            multi: true,
            icon: Icons.smartphone,
          ),
    ];
    final problems = _sameLocationProblems(sources);
    // O destino é um HD (ou uma pasta cadastrada nele, como na demonstração).
    // O disco do Windows inteiro (C:\) não é destino de backup: se ele falha,
    // leva as fotos junto, e ele mistura as fotos com o sistema.
    final hdOptions = <Widget>[
      for (final s in [...disks, ...folders])
        if (!(s.rootRelPath.isEmpty && _isSystemMount(s.mountPath)))
          option(
            key: 'pb-hd-${s.id}',
            title: s.name,
            subtitle: [if (s.kind == 'folder' && s.displayPath != null) s.displayPath!, connected(s)].join(' · '),
            selected: _hdChoice == s.id,
            enabled: s.isConnected,
            onTap: () => _chooseHd(s.id, sources),
            icon: sourceKindIcon(s.kind),
          ),
      for (final v in newDrives) newDrive(v, origin: false),
    ];
    final systemDisk = disks.any((s) => _isSystemMount(s.mountPath));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Escolha de onde vêm as fotos (uma ou mais origens: celular, pasta do PC, outro HD, pendrive ou '
                'cartão) e o HD onde elas vão ficar guardadas. Aparece o que está conectado agora; o que ainda não '
                'foi cadastrado é cadastrado ao continuar.',
              ),
            ),
            TextButton.icon(
              key: const ValueKey('pb-refresh'),
              onPressed: _refreshConnected,
              icon: const Icon(Icons.refresh),
              label: const Text('Procurar de novo'),
            ),
          ],
        ),
        const SizedBox(height: 12),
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
                    k.startsWith('dev:') ||
                    (_describe(k, sources)?.isPhone ?? false) ||
                    _originProblem(k, sources) != null,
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
              style: theme.textTheme.bodyMedium,
            ),
          ),
        const SizedBox(height: 16),
        Text(
          _mirror ? 'De qual HD (ou de quais pastas dele)' : 'De onde vêm as fotos',
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        if (!_mirror) Text('Celulares', style: theme.textTheme.titleSmall),
        if (!_mirror && phoneOptions.isEmpty)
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
        if (!_mirror && phoneOptions.isEmpty && _phoneHelp)
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: Text(
              'Conecte o celular pelo cabo USB e desbloqueie a tela. No Android, escolha "Transferência de '
              'arquivos"; no iPhone, toque em "Confiar". Depois clique em "Procurar de novo".',
            ),
          ),
        if (!_mirror) ...phoneOptions,
        const SizedBox(height: 8),
        Text('Unidades (HD, pendrive, cartão)', style: theme.textTheme.titleSmall),
        for (final s in disks) registeredOrigin(s),
        for (final v in newDrives) newDrive(v, origin: true),
        if (disks.isEmpty && newDrives.isEmpty)
          const Padding(padding: EdgeInsets.symmetric(vertical: 4), child: Text('Nenhuma unidade conectada.')),
        const SizedBox(height: 8),
        Text('Pastas', style: theme.textTheme.titleSmall),
        for (final s in folders) registeredOrigin(s),
        for (final path in _pickedFolders)
          originOption(
            key: 'dir:$path',
            title: path,
            subtitle: 'Pasta · vai ser cadastrada agora',
            available: true,
            icon: Icons.folder_outlined,
            warning: _isSystemMount(path) ? wholeSystemDisk : null,
          ),
        Card(
          child: ListTile(
            key: const ValueKey('pb-pick-folder'),
            leading: const Icon(Icons.create_new_folder_outlined),
            title: const Text('Escolher uma pasta…'),
            subtitle: const Text(r'Uma pasta do computador ou de outro disco (ex.: a pasta Imagens)'),
            onTap: () => _pickFolder(sources),
          ),
        ),
        const SizedBox(height: 16),
        Text('HD de destino', style: theme.textTheme.titleMedium),
        if (hdOptions.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text('Nenhum HD conectado. Conecte o HD e clique em "Procurar de novo".'),
          ),
        ...hdOptions,
        if (systemDisk)
          Padding(
            key: const ValueKey('pb-no-system-dest'),
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'O disco do Windows (${systemDrive.replaceAll(r'\', '')}) não aparece como destino: um backup precisa '
              'ficar em outro disco, como um HD externo.',
              style: theme.textTheme.bodySmall,
            ),
          ),
        for (final p in problems)
          Padding(
            key: const ValueKey('pb-same-place'),
            padding: const EdgeInsets.only(top: 8),
            child: Text(p, style: TextStyle(color: theme.colorScheme.error)),
          ),
        _nav(next: _originChoices.isNotEmpty && _hdChoice != null && problems.isEmpty ? _confirmChoice : null),
      ],
    );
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
        _nav(next: ready && whole ? () => _go(2) : null),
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
        _nav(next: allReady ? () => _go(3) : null),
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
