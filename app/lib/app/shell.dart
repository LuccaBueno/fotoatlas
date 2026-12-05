import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fotoatlas_core/fotoatlas_core.dart';

import '../features/compare/compare_page.dart';
import '../features/dedupe/dedupe_page.dart';
import '../features/devices/devices_page.dart';
import '../features/health/health_ui.dart';
import '../features/home/home_page.dart';
import '../features/library/library_page.dart';
import '../features/similar/similar_page.dart';
import '../features/tasks/tasks_page.dart';
import '../features/settings/settings_page.dart';
import '../features/update/update_notice.dart';
import 'help.dart';
import 'providers.dart';
import '../l10n/strings.dart';

class _Destination {
  const _Destination(this.label, this.icon, this.selectedIcon, this.builder);
  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final Widget Function() builder;
}

final _destinations = [
  _Destination('Início', Icons.home_outlined, Icons.home, () => const HomePage()),
  // Rótulo curto: o menu lateral não alarga (o título da página diz "Saúde do backup").
  _Destination('Saúde', Icons.health_and_safety_outlined, Icons.health_and_safety, () => const HealthPage()),
  _Destination('Biblioteca', Icons.photo_library_outlined, Icons.photo_library, () => const LibraryPage()),
  _Destination('Dispositivos', Icons.storage_outlined, Icons.storage, () => const DevicesPage()),
  _Destination('Comparar', Icons.compare_arrows_outlined, Icons.compare_arrows, () => const ComparePage()),
  _Destination('Parecidas', Icons.burst_mode_outlined, Icons.burst_mode, () => const SimilarPage()),
  _Destination('Repetidos', Icons.cleaning_services_outlined, Icons.cleaning_services, () => const DedupePage()),
  _Destination('Tarefas', Icons.task_alt_outlined, Icons.task_alt, () => const TasksPage()),
  _Destination('Configurações', Icons.settings_outlined, Icons.settings, () => const SettingsPage()),
];

/// Índice do destino "Dispositivos" (atalhos do Início).
const devicesDestination = 3;

/// Índice do destino "Comparar".
const compareDestination = 4;

/// Índice do destino "Tarefas".
const tasksDestination = 7;

/// Índice do destino "Biblioteca".
const libraryDestination = 2;

/// Índice do destino "Saúde do backup" (Fase 10).
const healthDestination = 1;

/// Índice do destino "Repetidos" (Limpar repetidos).
const dedupeDestination = 6;

/// Índices de "Parecidas" e "Configurações".
const similarDestination = 5;
const settingsDestination = 8;

/// Navegação lateral com as 6 telas da spec (§3.2), "Parecidas" e "Repetidos" (Fase 9) e
/// "Saúde do backup" (Fase 10).
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key, this.firstRunGuide = false});

  /// Mostra o guia de primeiros passos se ainda não foi visto (o app liga).
  final bool firstRunGuide;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  @override
  void initState() {
    super.initState();
    if (widget.firstRunGuide) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        final done = await ref.read(backendProvider).isFirstRunGuideDone();
        if (!done && mounted) await showFirstRunGuide(context, ref);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    // O helper caiu (fora do encerramento): avisa; o core já interrompeu o
    // scan/conferência de forma segura e reinicia o helper.
    ref.listen(helperStatusProvider, (previous, next) {
      if (next.value == HelperStatus.restarting && previous?.value != HelperStatus.restarting) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            key: ValueKey('helper-restarting'),
            content: Text(helperRestartingMessage),
            duration: Duration(seconds: 10),
          ),
        );
      }
    });
    final index = ref.watch(navigationIndexProvider);
    final wide = MediaQuery.sizeOf(context).width >= 1100;
    return Scaffold(
      body: Row(
        children: [
          NavigationRail(
            extended: wide,
            selectedIndex: index,
            onDestinationSelected: ref.read(navigationIndexProvider.notifier).select,
            labelType: wide ? NavigationRailLabelType.none : NavigationRailLabelType.all,
            leading: Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.travel_explore, size: 32, color: Theme.of(context).colorScheme.primary),
                  if (wide) ...[
                    const SizedBox(width: 8),
                    Text('FotoAtlas', style: Theme.of(context).textTheme.titleLarge),
                  ],
                ],
              ),
            ),
            destinations: [
              for (final d in _destinations)
                NavigationRailDestination(icon: Icon(d.icon), selectedIcon: Icon(d.selectedIcon), label: Text(d.label)),
            ],
            // "?" sempre no mesmo lugar: ajuda da tela aberta (e o guia de primeiros passos).
            trailing: Expanded(
              child: Align(
                alignment: Alignment.bottomCenter,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: IconButton.filledTonal(
                    key: const ValueKey('help-button'),
                    tooltip: 'Ajuda sobre esta tela: o que dá para fazer e o que significam as cores',
                    iconSize: 28,
                    onPressed: () => showDialog<void>(
                      context: context,
                      builder: (_) => HelpDialog(topic: helpTopics[index]),
                    ),
                    icon: const Icon(Icons.help_outline),
                  ),
                ),
              ),
            ),
          ),
          const VerticalDivider(width: 1),
          Expanded(
            child: Column(
              children: [
                const UpdateBanner(),
                Expanded(child: _destinations[index].builder()),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
