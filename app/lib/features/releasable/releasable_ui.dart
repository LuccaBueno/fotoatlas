import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fotoatlas_core/fotoatlas_core.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../l10n/format.dart';
import '../integrity/integrity_ui.dart' show verifyFlow;

/// Onde salvar o CSV (trocado nos testes, que nunca abrem a janela do Windows).
final releasableSaveLocationProvider = Provider<Future<String?> Function(String suggestedName)>(
  (ref) =>
      (name) async => (await getSaveLocation(
        suggestedName: name,
        acceptedTypeGroups: const [
          XTypeGroup(label: 'Planilha (CSV)', extensions: ['csv']),
        ],
      ))?.path,
);

const _monthNames = [
  'Janeiro',
  'Fevereiro',
  'Março',
  'Abril',
  'Maio',
  'Junho',
  'Julho',
  'Agosto',
  'Setembro',
  'Outubro',
  'Novembro',
  'Dezembro',
];

String monthLabel(String? month) {
  if (month == null) return 'Sem data';
  final [y, m] = month.split('-');
  return '${_monthNames[int.parse(m) - 1]} de $y';
}

String releasableReasonText(ReleasableEntry e, ReleasableSettings s) => switch (e.reason) {
  ReleasableReason.ok => 'Cópias em ${plural(e.places, 'lugar', 'lugares')}',
  ReleasableReason.notChecked => 'Ainda não conferido nesta origem',
  ReleasableReason.corrupt => 'Possivelmente corrompido aqui',
  ReleasableReason.fewCopies =>
    e.places == 0
        ? 'Só existe aqui (nenhuma cópia)'
        : 'Cópia em só ${plural(e.places, 'lugar', 'lugares')} (pede ${s.minPlaces})',
  ReleasableReason.noHd => 'Nenhuma cópia num HD (só celular ou nuvem)',
  ReleasableReason.stale =>
    'Cópias vistas há mais de ${s.maxAgeDays} dias: ${[for (final c in e.copies)
      if (!c.recent) '"${c.sourceName}"${c.seenAt == null ? '' : ' (${formatAgo(c.seenAt!)})'}'].join(', ')}',
  ReleasableReason.group => 'Outro arquivo do mesmo item (RAW ou vídeo da Live Photo) ainda não pode',
};

/// "O que já posso apagar de…" uma origem (Fase 10.3, ADR 0032). **Só mostra e
/// exporta**: o FotoAtlas nunca apaga nada da origem.
Future<void> showReleasable(BuildContext context, SourceView source) => showDialog<void>(
  context: context,
  builder: (_) => ReleasableDialog(source: source),
);

class ReleasableDialog extends ConsumerStatefulWidget {
  const ReleasableDialog({super.key, required this.source});
  final SourceView source;

  @override
  ConsumerState<ReleasableDialog> createState() => _ReleasableDialogState();
}

class _ReleasableDialogState extends ConsumerState<ReleasableDialog> {
  ReleasableReport? _report;
  ReleasableSettings? _settings;
  ReleasableBucket _tab = ReleasableBucket.canDelete;
  String? _message;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({ReleasableSettings? settings}) async {
    final backend = ref.read(healthBackendProvider);
    if (backend == null) return;
    try {
      final s = settings ?? _settings ?? await backend.releasableSettings();
      final r = await backend.releasable(widget.source.id, settings: s);
      if (mounted) {
        setState(() {
          _settings = s;
          _report = r;
          _error = null;
        });
      }
    } on Object catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  Future<void> _changeSettings(ReleasableSettings s) async {
    setState(() => _settings = s);
    await ref.read(healthBackendProvider)?.saveReleasableSettings(s);
    await _load(settings: s);
  }

  Future<void> _export() async {
    final r = _report;
    if (r == null) return;
    final stamp = DateTime.now().toIso8601String().substring(0, 10);
    final path = await ref.read(releasableSaveLocationProvider)('fotoatlas-pode-apagar-${r.sourceName}-$stamp.csv');
    if (path == null) return;
    try {
      // Nunca sobrescreve (regra 5): o arquivo precisa ser novo.
      final file = File(path);
      await file.create(exclusive: true);
      await file.writeAsString(ReleasableService.csv(r), flush: true);
      if (mounted) setState(() => _message = 'Lista salva em $path');
    } on FileSystemException {
      if (mounted) {
        setState(() => _message = 'Já existe um arquivo com esse nome. Escolha outro nome: nada foi substituído.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final r = _report;
    final s = _settings ?? const ReleasableSettings();
    final size = MediaQuery.sizeOf(context);
    return Dialog(
      key: const ValueKey('releasable'),
      insetPadding: const EdgeInsets.all(24),
      child: SizedBox(
        width: size.width.clamp(0, 1000).toDouble(),
        height: size.height - 48,
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text('O que já posso apagar de "${widget.source.name}"', style: theme.textTheme.titleLarge),
                  ),
                  IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close)),
                ],
              ),
              Text(
                'O FotoAtlas não apaga nada: só mostra o que já tem cópia conferida em outros lugares e exporta a '
                'lista. Você apaga fora do app${widget.source.isPhone ? ' (no celular, a lixeira costuma guardar o que foi apagado por 30 dias)' : ''}.',
                key: const ValueKey('releasable-never'),
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 12,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const Text('Exigir cópias conferidas em'),
                  DropdownButton<int>(
                    key: const ValueKey('releasable-places'),
                    value: s.minPlaces,
                    items: [
                      for (final n in [1, 2, 3]) DropdownMenuItem(value: n, child: Text(plural(n, 'lugar', 'lugares'))),
                    ],
                    onChanged: (n) => _changeSettings(ReleasableSettings(minPlaces: n ?? 2, maxAgeDays: s.maxAgeDays)),
                  ),
                  const Text('além desta origem (um deles num HD), vistas há até'),
                  DropdownButton<int>(
                    key: const ValueKey('releasable-days'),
                    value: [7, 30, 90, 365].contains(s.maxAgeDays) ? s.maxAgeDays : 30,
                    items: [
                      for (final d in [7, 30, 90, 365]) DropdownMenuItem(value: d, child: Text('$d dias')),
                    ],
                    onChanged: (d) => _changeSettings(ReleasableSettings(minPlaces: s.minPlaces, maxAgeDays: d ?? 30)),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (_error != null)
                Text('Não foi possível montar a lista: $_error', style: TextStyle(color: theme.colorScheme.error))
              else if (r == null)
                const LinearProgressIndicator()
              else ...[
                Text(
                  '${plural(r.count(ReleasableBucket.canDelete), 'foto ou vídeo', 'fotos e vídeos')} '
                  '(${formatBytes(r.bytes(ReleasableBucket.canDelete))}) já ${r.count(ReleasableBucket.canDelete) == 1 ? 'tem' : 'têm'} '
                  'cópia conferida em ${plural(s.minPlaces, 'lugar', 'lugares')} além desta origem.',
                  key: const ValueKey('releasable-summary'),
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                SegmentedButton<ReleasableBucket>(
                  key: const ValueKey('releasable-tabs'),
                  segments: [
                    ButtonSegment(
                      value: ReleasableBucket.canDelete,
                      label: Text(
                        'Pode apagar · ${r.count(ReleasableBucket.canDelete)}',
                        key: const ValueKey('rel-tab-can'),
                      ),
                    ),
                    ButtonSegment(
                      value: ReleasableBucket.notYet,
                      label: Text(
                        'Ainda não · ${r.count(ReleasableBucket.notYet)}',
                        key: const ValueKey('rel-tab-not'),
                      ),
                    ),
                    ButtonSegment(
                      value: ReleasableBucket.confirm,
                      label: Text(
                        'Confirme as cópias · ${r.count(ReleasableBucket.confirm)}',
                        key: const ValueKey('rel-tab-confirm'),
                      ),
                    ),
                  ],
                  selected: {_tab},
                  onSelectionChanged: (v) => setState(() => _tab = v.first),
                ),
                const SizedBox(height: 8),
                if (_tab == ReleasableBucket.confirm) _ConfirmCopies(report: r),
                Expanded(
                  child: _Groups(report: r, bucket: _tab, settings: s),
                ),
              ],
              if (_message != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(_message!, key: const ValueKey('releasable-message')),
                ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  FilledButton.icon(
                    key: const ValueKey('releasable-export'),
                    onPressed: r == null || r.count(ReleasableBucket.canDelete) == 0 ? null : _export,
                    icon: const Icon(Icons.download),
                    label: const Text('Exportar a lista do que pode apagar (CSV)'),
                  ),
                  OutlinedButton.icon(
                    key: const ValueKey('releasable-whatif'),
                    onPressed: () => showWhatIf(context, widget.source),
                    icon: const Icon(Icons.help_outline),
                    label: Text('E se eu apagar "${widget.source.name}" inteiro?'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Por mês e, dentro de cada mês, por pasta (para quem apaga pela galeria, por data).
class _Groups extends StatelessWidget {
  const _Groups({required this.report, required this.bucket, required this.settings});
  final ReleasableReport report;
  final ReleasableBucket bucket;
  final ReleasableSettings settings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = StatusColors.of(context);
    final shown = report.inBucket(bucket).toList();
    if (shown.isEmpty) {
      return Center(
        child: Text(switch (bucket) {
          ReleasableBucket.canDelete => 'Nada ainda: nenhuma foto ou vídeo desta origem cumpre o critério.',
          ReleasableBucket.notYet => 'Tudo desta origem já tem as cópias pedidas.',
          ReleasableBucket.confirm => 'Nenhuma cópia antiga para confirmar.',
        }),
      );
    }
    // Todos os arquivos de cada mês (de todas as abas), para "este mês inteiro".
    final monthTotal = <String?, int>{};
    for (final e in report.entries) {
      monthTotal[e.month] = (monthTotal[e.month] ?? 0) + 1;
    }
    final byMonth = <String?, Map<String, List<ReleasableEntry>>>{};
    for (final e in shown) {
      ((byMonth[e.month] ??= {})[e.folder] ??= []).add(e);
    }
    final months = byMonth.keys.toList()..sort((a, b) => a == null ? 1 : (b == null ? -1 : b.compareTo(a)));
    return ListView(
      key: ValueKey('releasable-list-${bucket.name}'),
      children: [
        for (final m in months) ...[
          () {
            final files = byMonth[m]!.values.fold<int>(0, (n, l) => n + l.length);
            final bytes = byMonth[m]!.values.expand((l) => l).fold<int>(0, (n, e) => n + e.sizeBytes);
            final missing = (monthTotal[m] ?? 0) - files;
            return Padding(
              key: ValueKey('rel-month-${m ?? 'sem-data'}'),
              padding: const EdgeInsets.only(top: 12, bottom: 4),
              child: Row(
                children: [
                  Text(monthLabel(m), style: theme.textTheme.titleSmall),
                  const SizedBox(width: 8),
                  Text('${plural(files, 'arquivo', 'arquivos')} (${formatBytes(bytes)})'),
                  if (bucket == ReleasableBucket.canDelete) ...[
                    const SizedBox(width: 8),
                    Text(
                      missing == 0
                          ? '· este mês inteiro pode ser apagado'
                          : '· faltam $missing deste mês — veja em "Ainda não"',
                      key: ValueKey('rel-month-note-${m ?? 'sem-data'}'),
                      style: TextStyle(color: missing == 0 ? colors.verified : colors.attention),
                    ),
                  ],
                ],
              ),
            );
          }(),
          for (final MapEntry(key: folder, value: list) in byMonth[m]!.entries) ...[
            Padding(
              padding: const EdgeInsets.only(left: 12, top: 4),
              child: Text(
                folder.isEmpty ? '(pasta principal)' : folder.replaceAll('/', r'\'),
                style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
            for (final e in list.take(200))
              ListTile(
                key: ValueKey('rel-file-${e.instanceId}'),
                dense: true,
                contentPadding: const EdgeInsets.only(left: 24),
                leading: Icon(
                  e.bucket == ReleasableBucket.canDelete ? Icons.check_circle_outline : Icons.info_outline,
                  size: 18,
                  color: e.bucket == ReleasableBucket.canDelete ? colors.verified : colors.attention,
                ),
                title: Text(e.relPath.split('/').last),
                subtitle: Text(releasableReasonText(e, settings)),
                trailing: Text(formatBytes(e.sizeBytes)),
              ),
            if (list.length > 200)
              Padding(
                padding: const EdgeInsets.only(left: 24),
                child: Text('… e mais ${list.length - 200} nesta pasta (todos estão no CSV).'),
              ),
          ],
        ],
      ],
    );
  }
}

/// "Confirme as cópias": os dispositivos com cópias antigas, para conferir de
/// novo (verificação de integridade: só lê) ou conectar e escanear.
class _ConfirmCopies extends ConsumerWidget {
  const _ConfirmCopies({required this.report});
  final ReleasableReport report;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sources = {for (final s in ref.watch(sourcesProvider).value ?? const <SourceView>[]) s.id: s};
    final stale = <String, String>{
      for (final e in report.inBucket(ReleasableBucket.confirm))
        for (final c in e.copies)
          if (!c.recent) c.sourceId: c.sourceName,
    };
    if (stale.isEmpty) return const SizedBox.shrink();
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        const Text('As cópias destes dispositivos foram vistas há tempo:'),
        for (final MapEntry(key: id, value: name) in stale.entries)
          sources[id]?.isConnected ?? false
              ? OutlinedButton(
                  key: ValueKey('rel-verify-$id'),
                  onPressed: () => verifyFlow(context, ref, title: name, entries: [VerifyEntry(id)]),
                  child: Text('Conferir as cópias em "$name" agora'),
                )
              : Text('Conecte "$name" e escaneie (Dispositivos).', key: ValueKey('rel-connect-$id')),
      ],
    );
  }
}

/// "E se eu apagar…?" (só leitura): o que se perderia e o que ficaria em 1 lugar.
Future<void> showWhatIf(BuildContext context, SourceView source, {String folder = ''}) => showDialog<void>(
  context: context,
  builder: (_) => _WhatIfDialog(source: source, folder: folder),
);

class _WhatIfDialog extends ConsumerWidget {
  const _WhatIfDialog({required this.source, required this.folder});
  final SourceView source;
  final String folder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final backend = ref.watch(healthBackendProvider);
    final what = folder.isEmpty
        ? '"${source.name}" inteiro'
        : 'a pasta "${folder.replaceAll('/', r'\')}" de "${source.name}"';
    return AlertDialog(
      key: const ValueKey('whatif'),
      title: Text('E se eu apagar $what?'),
      content: SizedBox(
        width: 520,
        child: backend == null
            ? const Text('Indisponível.')
            : FutureBuilder<WhatIfResult>(
                future: backend.whatIf(source.id, folder: folder),
                builder: (context, snap) {
                  final r = snap.data;
                  if (snap.hasError) return Text('Não foi possível calcular: ${snap.error}');
                  if (r == null) return const LinearProgressIndicator();
                  final colors = StatusColors.of(context);
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        r.lost == 0
                            ? 'Nenhuma foto ou vídeo se perderia: todos têm cópia conferida em outro lugar.'
                            : '${plural(r.lost, 'foto ou vídeo se perderia', 'fotos e vídeos se perderiam')} '
                                  '(${formatBytes(r.lostBytes)}): só existem aí.',
                        key: const ValueKey('whatif-lost'),
                        style: TextStyle(
                          color: r.lost == 0 ? colors.verified : colors.single,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 8),
                      if (r.onePlace > 0)
                        Text(
                          '${plural(r.onePlace, 'foto ou vídeo ficaria', 'fotos e vídeos ficariam')} só em 1 lugar '
                          '(sem backup).',
                          key: const ValueKey('whatif-one'),
                        ),
                      if (r.unchecked > 0)
                        Text(
                          '${plural(r.unchecked, 'arquivo ainda não foi conferido', 'arquivos ainda não foram conferidos')}: '
                          'não dá para dizer se ${r.unchecked == 1 ? 'tem' : 'têm'} cópia. Conte com a perda.',
                          key: const ValueKey('whatif-unchecked'),
                        ),
                      const SizedBox(height: 8),
                      Text(
                        'Conta ${plural(r.contents, 'foto ou vídeo', 'fotos e vídeos')} conferidos. Nada foi apagado: '
                        'é só uma simulação com o que o catálogo sabe agora.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  );
                },
              ),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Fechar'))],
    );
  }
}
