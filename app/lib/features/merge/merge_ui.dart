import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fotoatlas_core/fotoatlas_core.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../l10n/format.dart';
import '../releasable/releasable_ui.dart' show releasableSaveLocationProvider;

String _folder(String f) => f.isEmpty ? '(pasta principal)' : f.replaceAll('/', r'\');

/// "Pastas parecidas" de um dispositivo (Fase 10.6, ADR 0034): achar é só
/// leitura; juntar é em **dois passos separados**, cada um com a sua prévia e
/// a sua confirmação.
Future<void> showFolderMerge(BuildContext context, SourceView source) => showDialog<void>(
  context: context,
  builder: (_) => _PairsDialog(source: source),
);

class _PairsDialog extends ConsumerWidget {
  const _PairsDialog({required this.source});
  final SourceView source;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final backend = ref.watch(mergeBackendProvider);
    return AlertDialog(
      key: const ValueKey('merge-pairs'),
      title: Text('Pastas parecidas em "${source.name}"'),
      content: SizedBox(
        width: 720,
        child: backend == null
            ? const Text('Indisponível.')
            : FutureBuilder<List<FolderPair>>(
                future: backend.pairs(source.id),
                builder: (context, snap) {
                  final pairs = snap.data;
                  if (snap.hasError) return Text('Não foi possível procurar: ${snap.error}');
                  if (pairs == null) return const LinearProgressIndicator();
                  if (pairs.isEmpty) {
                    return const Text(
                      'Nenhum par de pastas com a maior parte das fotos iguais. (Só entram fotos e vídeos já '
                      'conferidos, comparados pelo conteúdo.)',
                    );
                  }
                  return SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text(
                          'Pares de pastas com a maior parte das fotos iguais (pelo conteúdo). Escolha qual pasta fica: '
                          'você verá tudo antes de qualquer mudança.',
                        ),
                        const SizedBox(height: 8),
                        for (final (i, p) in pairs.indexed)
                          Card(
                            key: ValueKey('merge-pair-$i'),
                            child: ListTile(
                              title: Text('"${_folder(p.a)}"  ×  "${_folder(p.b)}"'),
                              subtitle: Text(
                                '${(p.share * 100).round()}% parecido · iguais ${p.common} · só em "${_folder(p.a)}" '
                                '${p.onlyA} · só em "${_folder(p.b)}" ${p.onlyB}',
                              ),
                              trailing: Wrap(
                                spacing: 4,
                                children: [
                                  TextButton(
                                    key: ValueKey('merge-into-b-$i'),
                                    onPressed: () => _openPlan(context, p.a, p.b),
                                    child: Text('Juntar em "${_folder(p.b)}"'),
                                  ),
                                  TextButton(
                                    key: ValueKey('merge-into-a-$i'),
                                    onPressed: () => _openPlan(context, p.b, p.a),
                                    child: Text('Juntar em "${_folder(p.a)}"'),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Fechar'))],
    );
  }

  void _openPlan(BuildContext context, String from, String into) => showDialog<void>(
    context: context,
    builder: (_) => MergePlanDialog(source: source, from: from, into: into),
  );
}

/// Passo 1: a prévia completa e "Mover os únicos". O passo 2 fica numa tela
/// própria, liberada só depois que o passo 1 termina.
class MergePlanDialog extends ConsumerStatefulWidget {
  const MergePlanDialog({super.key, required this.source, required this.from, required this.into});
  final SourceView source;
  final String from;
  final String into;

  @override
  ConsumerState<MergePlanDialog> createState() => _MergePlanDialogState();
}

class _MergePlanDialogState extends ConsumerState<MergePlanDialog> {
  MergePlan? _plan;
  String? _moveOp;
  final List<String> _changed = [];
  bool _starting = false;
  String? _message;
  Completer<void>? _stop;
  (int, int)? _checked;

  @override
  void dispose() {
    // Fechar a tela durante a conferência cancela (nada foi movido ainda).
    if (_stop?.isCompleted == false) _stop!.complete();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final p = await ref.read(mergeBackendProvider)!.plan(widget.source.id, from: widget.from, into: widget.into);
      if (mounted) setState(() => _plan = p);
    } catch (e) {
      if (mounted) setState(() => _message = 'Não foi possível montar a prévia: ${_reason(e)}');
    }
  }

  Future<void> _export() async {
    final p = _plan;
    if (p == null) return;
    final path = await ref.read(releasableSaveLocationProvider)('fotoatlas-juntar-pastas.csv');
    if (path == null) return;
    try {
      final file = File(path);
      await file.create(exclusive: true); // nunca sobrescreve
      await file.writeAsString(FolderMergeService.csv(p), flush: true);
      if (mounted) setState(() => _message = 'Prévia salva em $path');
    } on FileSystemException {
      if (mounted) {
        setState(() => _message = 'Já existe um arquivo com esse nome. Escolha outro: nada foi substituído.');
      }
    }
  }

  Future<void> _move() async {
    final p = _plan!;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Passo 1: mover ${plural(p.uniqueCount, 'arquivo único', 'arquivos únicos')}?'),
        content: Text(
          '${plural(p.unique.length, 'arquivo', 'arquivos')} (${formatBytes(p.uniqueBytes)}) de "${_folder(p.from)}" '
          'vão para "${_folder(p.into)}", no mesmo disco. Cada um é conferido pelo conteúdo antes de mudar de pasta; '
          'nome igual com outro conteúdo ganha sufixo, e nada é substituído. Dá para desfazer em Tarefas. '
          'Nada vai para a Lixeira agora.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancelar')),
          FilledButton(
            key: const ValueKey('merge-move-confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Mover os únicos'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final stop = Completer<void>();
    setState(() {
      _starting = true;
      _stop = stop;
      _checked = null;
      _message = null;
    });
    try {
      final start = await ref
          .read(mergeBackendProvider)!
          .startMove(
            p,
            stop: stop.future,
            onProgress: (done, total) {
              if (mounted) setState(() => _checked = (done, total));
            },
          );
      if (mounted) {
        setState(() {
          _moveOp = start.operationId;
          _changed
            ..clear()
            ..addAll(start.changed);
          if (start.cancelled) {
            _message = 'Conferência cancelada: nada foi movido.';
          } else if (start.operationId == null) {
            _message =
                'Nada foi movido: os arquivos únicos mudaram desde a prévia. Escaneie "${widget.source.name}" de '
                'novo e volte.';
          }
        });
      }
    } catch (e) {
      if (mounted) setState(() => _message = 'O passo 1 não começou: ${_reason(e)} Nada foi movido.');
    } finally {
      if (mounted) {
        setState(() {
          _starting = false;
          _stop = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = StatusColors.of(context);
    final p = _plan;
    final ops = ref.watch(operationsProvider).value ?? const <OperationView>[];
    final op = _moveOp == null ? null : ops.where((o) => o.id == _moveOp).firstOrNull;
    final moved = op != null && !op.isOpen;
    // O passo 2 só depois do 1 (ou se não havia nada único para mover); o
    // estado vem do diário (MergePlan.moveDone), não só desta tela.
    final step2 = p != null && p.blocker == null && p.repeated.isNotEmpty && (p.canClean || moved);
    final size = MediaQuery.sizeOf(context);
    return Dialog(
      key: const ValueKey('merge-plan'),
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
                    child: Text(
                      'Juntar "${_folder(widget.from)}" em "${_folder(widget.into)}"',
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                  IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close)),
                ],
              ),
              const Text(
                'Em dois passos, cada um confirmado: 1) os arquivos únicos vão para a pasta que fica; 2) depois, numa '
                'tela própria, os repetidos podem ir para a Lixeira (nunca a última cópia).',
              ),
              const SizedBox(height: 8),
              if (p == null)
                const LinearProgressIndicator()
              else ...[
                Text(
                  'Passo 1: ${plural(p.uniqueCount, 'arquivo único', 'arquivos únicos')} '
                  '(${formatBytes(p.uniqueBytes)}) vão para "${_folder(p.into)}"'
                  '${p.unique.length > p.uniqueCount ? ', com ${plural(p.unique.length - p.uniqueCount, 'acompanhante', 'acompanhantes')} (.xmp, .aae…)' : ''}'
                  '${p.renamedForConflict > 0 ? ' (${p.renamedForConflict} com sufixo, por nome igual)' : ''}.',
                  key: const ValueKey('merge-unique-summary'),
                  style: theme.textTheme.titleMedium,
                ),
                Text(
                  'Passo 2 (depois, separado): ${plural(p.repeated.length, 'repetido', 'repetidos')} '
                  '(${formatBytes(p.repeatedBytes)}) podem ir para a Lixeira; fica a cópia de "${_folder(p.into)}".',
                  key: const ValueKey('merge-repeated-summary'),
                ),
                if (p.otherFiles > 0)
                  Text('${plural(p.otherFiles, 'arquivo', 'arquivos')} que não é foto nem vídeo fica onde está.'),
                for (final k in p.kept) Text(k, style: TextStyle(color: colors.attention)),
                if (p.blocker != null)
                  Text(
                    p.blocker!,
                    key: const ValueKey('merge-blocker'),
                    style: TextStyle(color: colors.single),
                  ),
                const SizedBox(height: 8),
                Expanded(
                  child: ListView(
                    children: [
                      for (final m in p.unique)
                        ListTile(
                          dense: true,
                          leading: Icon(Icons.drive_file_move_outline, color: colors.verified),
                          title: Text(
                            '${m.srcRelPath.replaceAll('/', r'\')}  →  ${m.dstRelPath.replaceAll('/', r'\')}',
                          ),
                          subtitle: Text(
                            '${m.sidecarOf == null ? 'único' : 'acompanha a foto acima'} · ${formatBytes(m.size)}'
                            '${m.renamedForConflict ? ' · ganha sufixo' : ''}',
                          ),
                        ),
                      for (final r in p.repeated)
                        ListTile(
                          dense: true,
                          leading: Icon(Icons.copy_all_outlined, color: colors.attention),
                          title: Text(r.relPath.replaceAll('/', r'\')),
                          subtitle: Text(
                            'repetido · ${formatBytes(r.sizeBytes)} · fica a cópia ${r.keepRelPath.replaceAll('/', r'\')}',
                          ),
                        ),
                    ],
                  ),
                ),
              ],
              if (_starting && _checked != null)
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Conferindo pelo conteúdo antes de mover: ${_checked!.$1} de ${_checked!.$2}…',
                        key: const ValueKey('merge-checking'),
                      ),
                    ),
                    TextButton(
                      key: const ValueKey('merge-move-cancel'),
                      onPressed: () {
                        if (_stop?.isCompleted == false) _stop!.complete();
                      },
                      child: const Text('Cancelar'),
                    ),
                  ],
                ),
              for (final c in _changed) Text(c, style: TextStyle(color: colors.attention)),
              if (p != null && !step2 && p.blocker == null && op == null && p.cleanWaiting != null)
                Text(p.cleanWaiting!, key: const ValueKey('merge-clean-waiting')),
              if (op != null)
                Text(
                  op.isOpen
                      ? 'Passo 1 em andamento: ${op.published} de ${op.totalItems}… (acompanhe em Tarefas)'
                      : 'Passo 1 terminado: ${plural(op.published, 'arquivo movido', 'arquivos movidos')}'
                            '${op.failed > 0 ? ' · ${op.failed} ficaram onde estavam (veja em Tarefas)' : ''}.',
                  key: const ValueKey('merge-move-status'),
                ),
              if (_message != null) Text(_message!, key: const ValueKey('merge-message')),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    key: const ValueKey('merge-export'),
                    onPressed: p == null ? null : _export,
                    icon: const Icon(Icons.download),
                    label: const Text('Exportar a prévia (CSV)'),
                  ),
                  FilledButton.icon(
                    key: const ValueKey('merge-move'),
                    onPressed: p == null || !p.canMove || _moveOp != null || _starting ? null : _move,
                    icon: const Icon(Icons.drive_file_move_outline),
                    label: Text(
                      '1. Mover ${p == null ? '' : plural(p.uniqueCount, 'arquivo único', 'arquivos únicos')}…',
                    ),
                  ),
                  FilledButton.tonalIcon(
                    key: const ValueKey('merge-clean'),
                    onPressed: step2
                        ? () => showDialog<void>(
                            context: context,
                            builder: (_) =>
                                MergeCleanupDialog(source: widget.source, from: widget.from, into: widget.into),
                          )
                        : null,
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('2. Limpar repetidos…'),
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

/// Passo 2, numa tela própria: os repetidos da pasta que sai, **nada marcado**;
/// prévia do Limpar repetidos (reconfere tudo na hora, só Lixeira, nunca a
/// última cópia) e confirmação.
class MergeCleanupDialog extends ConsumerStatefulWidget {
  const MergeCleanupDialog({super.key, required this.source, required this.from, required this.into});
  final SourceView source;
  final String from;
  final String into;

  @override
  ConsumerState<MergeCleanupDialog> createState() => _MergeCleanupDialogState();
}

class _MergeCleanupDialogState extends ConsumerState<MergeCleanupDialog> {
  MergePlan? _plan;
  final Set<int> _picked = {};
  DedupePreview? _preview;
  String? _started;
  String? _error;

  @override
  void initState() {
    super.initState();
    ref
        .read(mergeBackendProvider)!
        .plan(widget.source.id, from: widget.from, into: widget.into)
        .then(
          (p) {
            if (mounted) setState(() => _plan = p);
          },
          onError: (Object e) {
            if (mounted) setState(() => _error = 'Não foi possível montar a lista: ${_reason(e)}');
          },
        );
  }

  Future<void> _makePreview() async {
    try {
      final pv = await ref
          .read(mergeBackendProvider)!
          .cleanupPreview(widget.source.id, from: widget.from, into: widget.into, instanceIds: {..._picked});
      if (mounted) {
        setState(() {
          _preview = pv;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = 'Não foi possível montar a prévia: ${_reason(e)}');
    }
  }

  Future<void> _start() async {
    final pv = _preview!;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Mandar ${plural(pv.removals.length, 'arquivo', 'arquivos')} para a Lixeira?'),
        content: Text(
          'Cada um é conferido de novo pelo conteúdo, junto com a cópia que fica em "${_folder(widget.into)}"; se algo '
          'mudou ou sumiu, aquele arquivo fica e o motivo aparece em Tarefas. Vai para a Lixeira do Windows (dá para '
          'restaurar por lá), nunca é apagado de vez.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancelar')),
          FilledButton(
            key: const ValueKey('merge-clean-confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Mandar para a Lixeira'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      final id = await ref.read(mergeBackendProvider)!.startCleanup(pv);
      if (mounted) setState(() => _started = id);
    } catch (e) {
      // Ex.: um escaneamento ou outra limpeza começou depois da prévia.
      if (mounted) {
        setState(() {
          _preview = null;
          _error = 'Nada foi para a Lixeira: ${_reason(e)} Veja a prévia de novo.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = _plan;
    final pv = _preview;
    final colors = StatusColors.of(context);
    return AlertDialog(
      key: const ValueKey('merge-cleanup'),
      title: Text('Passo 2: limpar os repetidos de "${_folder(widget.from)}"'),
      content: SizedBox(
        width: 760,
        height: 460,
        child: p == null
            ? (_error == null
                  ? const LinearProgressIndicator()
                  : Text(_error!, key: const ValueKey('merge-clean-error')))
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Marque os que podem ir para a Lixeira (nada vem marcado). Fica sempre a cópia de '
                    '"${_folder(widget.into)}".',
                  ),
                  if (p.repeated.isEmpty) const Text('Nenhum repetido.'),
                  Row(
                    children: [
                      TextButton(
                        key: const ValueKey('merge-pick-all'),
                        onPressed: () => setState(() {
                          _picked.addAll(p.repeated.map((r) => r.instanceId));
                          _preview = null;
                        }),
                        child: const Text('Marcar todos'),
                      ),
                      TextButton(
                        onPressed: () => setState(() {
                          _picked.clear();
                          _preview = null;
                        }),
                        child: const Text('Desmarcar todos'),
                      ),
                    ],
                  ),
                  Expanded(
                    child: ListView(
                      children: [
                        for (final r in p.repeated)
                          CheckboxListTile(
                            key: ValueKey('merge-pick-${r.instanceId}'),
                            dense: true,
                            value: _picked.contains(r.instanceId),
                            onChanged: (v) => setState(() {
                              v == true ? _picked.add(r.instanceId) : _picked.remove(r.instanceId);
                              _preview = null;
                            }),
                            title: Text(r.relPath.replaceAll('/', r'\')),
                            subtitle: Text('fica ${r.keepRelPath.replaceAll('/', r'\')} · ${formatBytes(r.sizeBytes)}'),
                          ),
                      ],
                    ),
                  ),
                  if (pv != null)
                    Text(
                      pv.blocker ??
                          'Prévia: ${plural(pv.removals.length, 'arquivo vai', 'arquivos vão')} para a Lixeira'
                              '${pv.skipped.isEmpty ? '' : '; ${pv.skipped.length} ficaram de fora (${pv.skipped.first})'}.',
                      key: const ValueKey('merge-clean-preview'),
                      style: TextStyle(color: pv.blocker == null ? null : colors.single),
                    ),
                  if (_error != null)
                    Text(
                      _error!,
                      key: const ValueKey('merge-clean-error'),
                      style: TextStyle(color: colors.single),
                    ),
                  if (_started != null)
                    const Text(
                      'Limpeza começou: acompanhe em Tarefas (lá está o relatório do que saiu e de qual cópia ficou).',
                      key: ValueKey('merge-clean-started'),
                    ),
                ],
              ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Fechar')),
        OutlinedButton(
          key: const ValueKey('merge-clean-preview-btn'),
          onPressed: _picked.isEmpty || _started != null ? null : _makePreview,
          child: const Text('Ver a prévia'),
        ),
        FilledButton(
          key: const ValueKey('merge-clean-start'),
          onPressed: pv != null && pv.canStart && _started == null ? _start : null,
          child: Text('Mandar ${pv == null ? '' : plural(pv.removals.length, 'arquivo', 'arquivos')} para a Lixeira…'),
        ),
      ],
    );
  }
}

/// O motivo de uma falha, sem o nome da classe ("Bad state: …").
String _reason(Object e) => e is StateError ? e.message : '$e';
