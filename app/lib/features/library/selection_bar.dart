import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fotoatlas_core/fotoatlas_core.dart';

import '../../app/providers.dart';
import '../../l10n/format.dart';
import '../../widgets/backup_state.dart';
import '../../widgets/task_notice.dart';
import '../integrity/integrity_ui.dart';
import '../tasks/copy_wizard.dart';
import 'date_dialogs.dart';
import 'library_controller.dart';

/// Refeito quando o catálogo muda (ex.: depois de uma cópia, o "sem backup" sai).
final _summaryProvider = FutureProvider.autoDispose.family<SelectionSummary, Set<int>>((ref, ids) {
  ref.watch(libraryChangesProvider);
  return ref.watch(libraryBackendProvider).summarize(ids);
});

/// "cada um já tem cópia conferida em outro lugar" (ou quantos têm). O número
/// de arquivos da barra é o que a cópia leva; as cópias que já existem ficam
/// só nesta frase.
String selectionCopiesNote(SelectionSummary s) => s.withVerifiedCopy >= s.items
    ? (s.items == 1 ? 'já tem cópia conferida em outro lugar' : 'cada um já tem cópia conferida em outro lugar')
    : '${plural(s.withVerifiedCopy, 'já tem', 'já têm')} cópia conferida em outro lugar';

/// Barra fixa da seleção: "523 itens · 4,2 GB · 612 arquivos" + situação de
/// backup e ações em massa (spec §3.1/§10).
class SelectionBar extends ConsumerWidget {
  const SelectionBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(libraryControllerProvider);
    final c = ref.read(libraryControllerProvider.notifier);
    final sel = state.selection;
    final theme = Theme.of(context);
    final summary = ref.watch(_summaryProvider(sel)).value;
    final backend = ref.read(libraryBackendProvider);
    return Material(
      key: const ValueKey('selection-bar'),
      elevation: 3,
      color: theme.colorScheme.secondaryContainer,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Wrap(
          spacing: 12,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              summary == null
                  ? plural(sel.length, 'item marcado', 'itens marcados')
                  : '${plural(summary.items, 'item', 'itens')} · ${formatBytes(summary.bytes)} · '
                        '${plural(summary.files, 'arquivo', 'arquivos')}',
              key: const ValueKey('selection-summary'),
              style: theme.textTheme.titleSmall,
            ),
            if (summary != null && summary.withVerifiedCopy > 0)
              Text(
                selectionCopiesNote(summary),
                key: const ValueKey('selection-copies'),
                style: theme.textTheme.bodySmall,
              ),
            if (summary != null)
              for (final s in [BackupState.single, BackupState.verified, BackupState.independent])
                if ((summary.backup[s] ?? 0) > 0) BackupStateBadge(s, count: summary.backup[s]),
            Tooltip(
              message: 'Marca tudo o que o filtro encontrou, não só o que aparece na tela (Ctrl+A).',
              child: TextButton(
                key: const ValueKey('select-all'),
                onPressed: c.selectAll,
                child: Text('Selecionar todos os resultados (${formatInt(state.index.length)})'),
              ),
            ),
            Tooltip(
              message: 'Desmarca os marcados e marca os outros resultados do filtro.',
              child: TextButton(onPressed: c.invert, child: const Text('Inverter')),
            ),
            PopupMenuButton<LibraryFilter>(
              tooltip: 'Tirar da seleção por critério',
              onSelected: (f) async {
                final n = await c.removeFromSelection(f);
                if (context.mounted) {
                  ScaffoldMessenger.of(context)
                      .showSnackBar(SnackBar(content: Text('${plural(n, 'item saiu', 'itens saíram')} da seleção.')));
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: LibraryFilter([FilterCondition(FilterKind.toConfirm)]),
                  child: Text('Tirar os com hora a confirmar'),
                ),
                PopupMenuItem(
                  value: LibraryFilter([
                    FilterCondition(FilterKind.types, values: ['video']),
                  ]),
                  child: Text('Tirar os vídeos'),
                ),
                PopupMenuItem(
                  value: LibraryFilter([
                    FilterCondition(FilterKind.types, values: ['photo', 'raw']),
                  ]),
                  child: Text('Tirar as fotos'),
                ),
                PopupMenuItem(
                  value: LibraryFilter([
                    FilterCondition(FilterKind.backup, values: ['independent']),
                  ]),
                  child: Text('Tirar os que já têm backup em outro disco'),
                ),
              ],
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Text('Tirar da seleção…'),
              ),
            ),
            Tooltip(
              message:
                  'Diz ao FotoAtlas que a hora mostrada está certa: os itens saem de "Hora a confirmar". '
                  'Só muda o catálogo.',
              child: OutlinedButton(
                key: const ValueKey('confirm-selection'),
                onPressed: () async {
                  final n = await backend.confirmDates(sel);
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Hora confirmada em ${plural(n, 'item', 'itens')} (só no catálogo).')),
                    );
                  }
                },
                child: const Text('A hora está certa'),
              ),
            ),
            Tooltip(
              message: 'Define à mão a data e a hora dos itens marcados (só no catálogo; os arquivos não mudam).',
              child: OutlinedButton(
                onPressed: () => showManualDateDialog(context, ref, sel.toList()),
                child: const Text('Corrigir a hora…'),
              ),
            ),
            if (sel.length >= 2)
              Tooltip(
                message:
                    'Mostra os itens marcados como um item só (ex.: a foto e o RAW tirados juntos). Copiar ou '
                    'reorganizar passa a levar todos juntos. Só muda o catálogo; dá para desagrupar depois.',
                child: OutlinedButton(
                  key: const ValueKey('group-selection'),
                  onPressed: () async {
                    await backend.groupItems(sel.toList());
                    c.clearSelection();
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('${plural(sel.length, 'item agrupado', 'itens agrupados')} (só no catálogo).'),
                        ),
                      );
                    }
                  },
                  child: const Text('Agrupar'),
                ),
              ),
            Tooltip(
              message:
                  'Lê de novo as cópias dos itens marcados nos discos conectados e confere se continuam iguais. Só lê; '
                  'celulares ficam de fora.',
              child: OutlinedButton(
                key: const ValueKey('library-verify'),
                onPressed: () => verifyFlow(
                  context,
                  ref,
                  title: plural(sel.length, 'item marcado', 'itens marcados'),
                  contentIds: sel.toList(),
                ),
                child: const Text('Verificar…'),
              ),
            ),
            Tooltip(
              message:
                  'Copia os itens marcados para um disco, com conferência. Abre a prévia antes: nada é gravado sem '
                  'você confirmar.',
              child: FilledButton(
                key: const ValueKey('library-copy'),
                onPressed: () async {
                  final ids = sel.toList();
                  final id = await showCopyWizard(context, contents: () async => ids, origin: 'library');
                  if (id == null || !context.mounted) return;
                  showTaskStartedNotice(
                    ScaffoldMessenger.of(context),
                    ref,
                    'Cópia iniciada. Acompanhe em Tarefas.',
                    key: const ValueKey('copy-started'),
                  );
                },
                child: const Text('Copiar para…'),
              ),
            ),
            IconButton(tooltip: 'Limpar seleção (Esc)', onPressed: c.clearSelection, icon: const Icon(Icons.close)),
          ],
        ),
      ),
    );
  }
}
