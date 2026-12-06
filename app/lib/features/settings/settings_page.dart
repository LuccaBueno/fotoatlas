import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fotoatlas_core/fotoatlas_core.dart';

import '../../app/app_info.dart';
import '../../app/providers.dart';
import '../../l10n/format.dart';
import '../integrity/integrity_ui.dart';
import '../update/update_notice.dart';
import 'dates_settings.dart';
import 'map_settings.dart';
import '../reminders/reminders_ui.dart';

/// Configurações: backup do catálogo, datas e verificação periódica (o disco
/// principal fica no cartão do disco, em Dispositivos).
class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  bool _busy = false;

  Future<void> _backupNow() async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      final info = await ref.read(backendProvider).backupCatalogNow();
      messenger.showSnackBar(SnackBar(content: Text('Backup do catálogo feito (${formatBytes(info.sizeBytes)}).')));
    } on CatalogBackupException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final backups = ref.read(backendProvider).catalogBackups();
    return Scaffold(
      appBar: AppBar(title: const Text('Configurações')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Backup do catálogo', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 8),
                  const Text(
                    'O catálogo guarda o que o FotoAtlas sabe sobre seus arquivos (não guarda as fotos). '
                    'Uma cópia conferida é feita automaticamente a cada dia em que o app abre; as 10 mais novas ficam guardadas.',
                  ),
                  const SizedBox(height: 12),
                  Text(
                    backups.isEmpty
                        ? 'Nenhum backup ainda.'
                        : 'Último backup: ${formatDateTime(backups.first.createdAt)} '
                              '(${formatBytes(backups.first.sizeBytes)}) · ${plural(backups.length, 'backup guardado', 'backups guardados')}',
                  ),
                  const SizedBox(height: 12),
                  FilledButton.tonalIcon(
                    onPressed: _busy ? null : _backupNow,
                    icon: _busy
                        ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.backup_outlined),
                    label: const Text('Fazer backup agora'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          const DatesSettingsCard(),
          const SizedBox(height: 16),
          const IntegritySettingsCard(),
          const SizedBox(height: 16),
          const UpdateSettingsCard(),
          const SizedBox(height: 16),
          const MapSettingsCard(),
          const SizedBox(height: 16),
          const RemindersSettingsCard(),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Sobre o FotoAtlas', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 8),
                  Text(appVersionLabel()),
                  const SizedBox(height: 8),
                  SelectableText('Catálogo e configurações: ${ref.read(backendProvider).catalogFolder}'),
                  const SizedBox(height: 4),
                  const Text(
                    'Atualizar o FotoAtlas não mexe nessa pasta. Ao desinstalar, ela fica guardada, '
                    'a menos que você diga que quer apagá-la (e então vai para a Lixeira).',
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
