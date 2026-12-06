import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fotoatlas_core/fotoatlas_core.dart';

import '../../app/providers.dart';
import '../../app/shell.dart' show libraryDestination;
import '../../app/theme.dart';
import '../../l10n/format.dart';
import '../backup/backup_wizard.dart';
import '../library/library_controller.dart';

/// A frase do aviso de uma pasta de entrada.
String inboxText(InboxNews n) =>
    '${plural(n.newFiles, 'foto ou vídeo novo', 'fotos e vídeos novos')} em "${n.sourceName}"'
    '${n.since == null ? '' : ' desde ${formatDateTime(n.since!)}'}'
    '${n.noBackup > 0 ? ' — ${plural(n.noBackup, 'sem backup', 'sem backup')}' : ''}'
    '${n.checking > 0 ? ' (${plural(n.checking, 'ainda conferindo', 'ainda conferindo')})' : ''}.';

/// Avisos das pastas de entrada no Início (Fase 10.5): nada é copiado sozinho.
class InboxBanner extends ConsumerWidget {
  const InboxBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final news = ref.watch(inboxNewsProvider).value ?? const <InboxNews>[];
    if (news.isEmpty) return const SizedBox.shrink();
    final colors = StatusColors.of(context);
    final backend = ref.read(healthBackendProvider);
    return Card(
      key: const ValueKey('inbox-news'),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Column(
          children: [
            for (final n in news)
              Padding(
                key: ValueKey('inbox-${n.sourceId}'),
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Icon(Icons.move_to_inbox_outlined, color: n.noBackup > 0 ? colors.attention : colors.verified),
                    const SizedBox(width: 12),
                    Expanded(child: Text(inboxText(n), key: ValueKey('inbox-text-${n.sourceId}'))),
                    Wrap(
                      spacing: 4,
                      children: [
                        TextButton(
                          key: ValueKey('inbox-see-${n.sourceId}'),
                          onPressed: () {
                            ref
                                .read(libraryControllerProvider.notifier)
                                .setFilter(
                                  LibraryFilter([
                                    FilterCondition(FilterKind.sources, values: [n.sourceId]),
                                  ]),
                                );
                            ref.read(navigationIndexProvider.notifier).select(libraryDestination);
                          },
                          child: const Text('Ver'),
                        ),
                        if (n.noBackup > 0)
                          FilledButton.tonal(
                            key: ValueKey('inbox-backup-${n.sourceId}'),
                            onPressed: () => showBackupWizard(context, originId: n.sourceId),
                            child: const Text('Fazer backup'),
                          ),
                        TextButton(
                          key: ValueKey('inbox-dismiss-${n.sourceId}'),
                          onPressed: backend == null
                              ? null
                              : () async {
                                  await backend.dismissInbox(n.sourceId);
                                  ref.read(remindersRevisionProvider.notifier).bump();
                                },
                          child: const Text('Dispensar'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
