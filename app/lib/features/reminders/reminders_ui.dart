import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fotoatlas_core/fotoatlas_core.dart';

import '../../app/providers.dart';
import '../../app/shell.dart' show settingsDestination;
import '../../app/theme.dart';
import '../../l10n/format.dart';
import '../backup/backup_wizard.dart';
import '../integrity/integrity_ui.dart' show verifyFlow;

/// A frase de um lembrete, em palavras simples.
String reminderText(Reminder r) => switch (r.kind) {
  ReminderKind.notRead => 'Faz ${r.days} dias que "${r.sourceName}" não é lido. Conecte e faça o backup.',
  ReminderKind.backupOverdue =>
    'O último backup de "${r.sourceName}"${r.destName == null ? '' : ' para "${r.destName}"'} foi há ${r.days} dias'
        '${r.failedLast > 0 ? ' (${plural(r.failedLast, 'arquivo ficou', 'arquivos ficaram')} de fora)' : ''}.',
  ReminderKind.offsiteRotation =>
    '"${r.sourceName}" (guardado fora de casa) não recebe cópias há ${r.days} dias'
        '${r.missing > 0 ? ': ${plural(r.missing, 'foto ou vídeo não está', 'fotos e vídeos não estão')} nele' : ''}. '
        'Traga-o, atualize e leve de volta.',
};

/// Lembretes no Início (Fase 10.4, ADR 0033): no máximo um por dispositivo,
/// nunca uma janela que interrompe.
class RemindersBanner extends ConsumerWidget {
  const RemindersBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(remindersProvider).value ?? const <Reminder>[];
    if (list.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final colors = StatusColors.of(context);
    final sources = {for (final s in ref.watch(sourcesProvider).value ?? const <SourceView>[]) s.id: s};
    final backend = ref.read(healthBackendProvider);
    return Card(
      key: const ValueKey('reminders'),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final r in list)
              Padding(
                key: ValueKey('reminder-${r.sourceId}'),
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Icon(
                      r.kind == ReminderKind.offsiteRotation ? Icons.luggage_outlined : Icons.alarm,
                      color: colors.attention,
                    ),
                    const SizedBox(width: 12),
                    Expanded(child: Text(reminderText(r), style: theme.textTheme.bodyLarge)),
                    Wrap(
                      spacing: 4,
                      children: [
                        if (r.kind == ReminderKind.offsiteRotation) ...[
                          FilledButton.tonal(
                            key: ValueKey('reminder-update-${r.sourceId}'),
                            onPressed: () => showBackupWizard(context, mirror: true),
                            child: Text('Atualizar "${r.sourceName}"'),
                          ),
                          if (sources[r.sourceId]?.isConnected ?? false)
                            TextButton(
                              key: ValueKey('reminder-verify-${r.sourceId}'),
                              onPressed: () =>
                                  verifyFlow(context, ref, title: r.sourceName, entries: [VerifyEntry(r.sourceId)]),
                              child: Text('Conferir "${r.sourceName}"'),
                            ),
                        ] else
                          FilledButton.tonal(
                            key: ValueKey('reminder-backup-${r.sourceId}'),
                            onPressed: () => showBackupWizard(context),
                            child: const Text('Fazer backup agora'),
                          ),
                        TextButton(
                          key: ValueKey('reminder-snooze-${r.sourceId}'),
                          onPressed: backend == null
                              ? null
                              : () async {
                                  await backend.snoozeReminder(r.sourceId);
                                  ref.read(remindersRevisionProvider.notifier).bump();
                                },
                          child: const Text('Lembrar em 7 dias'),
                        ),
                        IconButton(
                          tooltip: 'Ajustar os lembretes (Configurações)',
                          onPressed: () => ref.read(navigationIndexProvider.notifier).select(settingsDestination),
                          icon: const Icon(Icons.settings_outlined),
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

/// Configurações › Lembretes: ligar/desligar e o prazo de cada dispositivo.
class RemindersSettingsCard extends ConsumerStatefulWidget {
  const RemindersSettingsCard({super.key});

  @override
  ConsumerState<RemindersSettingsCard> createState() => _RemindersSettingsCardState();
}

class _RemindersSettingsCardState extends ConsumerState<RemindersSettingsCard> {
  ReminderSettings? _settings;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final s = await ref.read(healthBackendProvider)?.reminderSettings();
    if (mounted) setState(() => _settings = s);
  }

  Future<void> _change(Future<void> Function() action) async {
    await action();
    ref.read(remindersRevisionProvider.notifier).bump();
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final backend = ref.watch(healthBackendProvider);
    final s = _settings;
    if (backend == null || s == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final sources = [for (final v in ref.watch(sourcesProvider).value ?? const <SourceView>[]) v];
    return Card(
      key: const ValueKey('reminders-settings'),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Lembretes', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            const Text(
              'Um aviso no Início quando um dispositivo fica muito tempo sem backup (ou sem ser lido), e quando o HD '
              'guardado fora de casa não recebe cópias há tempo. Nunca abre janela nem notificação do Windows.',
            ),
            SwitchListTile(
              key: const ValueKey('reminders-enabled'),
              contentPadding: EdgeInsets.zero,
              title: const Text('Mostrar lembretes de backup'),
              value: s.enabled,
              onChanged: (v) => _change(() => backend.setRemindersEnabled(v)),
            ),
            if (s.enabled)
              for (final v in sources)
                ListTile(
                  key: ValueKey('reminder-device-${v.id}'),
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  leading: Switch(
                    value: !s.off.contains(v.id),
                    onChanged: (on) => _change(() => backend.setReminderDevice(v.id, on)),
                  ),
                  title: Text(v.name),
                  trailing: DropdownButton<int>(
                    value: s.daysFor(v.id, v.place),
                    items: [
                      for (final d in {7, 14, 30, 60, 90, 180, s.daysFor(v.id, v.place)}.toList()..sort())
                        DropdownMenuItem(value: d, child: Text('a cada $d dias')),
                    ],
                    onChanged: (d) => _change(() => backend.setReminderDays(v.id, d)),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}
