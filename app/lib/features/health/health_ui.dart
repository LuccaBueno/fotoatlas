import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fotoatlas_core/fotoatlas_core.dart';

import '../../app/providers.dart';
import '../../app/shell.dart' show devicesDestination, healthDestination, libraryDestination, tasksDestination;
import '../../app/theme.dart';
import '../../l10n/format.dart';
import '../../widgets/connection_badge.dart' show sourceKindIcon;
import '../../widgets/count_link.dart';
import '../backup/backup_wizard.dart';
import '../library/library_controller.dart';

// --- Textos (spec §3: nada de "hash"; "lugar" explicado) ---------------------

/// O que é um "lugar", para o "?" e o rodapé do painel.
const placeExplanation =
    'Um lugar é um disco (um HD, o disco do PC) ou um celular: se ele falhar, tudo o que está nele falha junto. '
    'Duas pastas no mesmo HD (ou duas partições do mesmo HD) são um lugar só.';

String healthBandLabel(HealthBand b) => switch (b) {
  HealthBand.checking => 'Ainda conferindo',
  HealthBand.one => 'Só em 1 lugar',
  HealthBand.two => 'Em 2 lugares',
  HealthBand.three => 'Em 3 ou mais lugares',
  HealthBand.offsite => 'Com cópia fora de casa',
};

String healthBandHint(HealthBand b) => switch (b) {
  HealthBand.checking => 'O conteúdo ainda está sendo conferido: não entra em nenhuma conta.',
  HealthBand.one => 'Sem backup: se esse disco ou celular falhar, elas se perdem.',
  HealthBand.two => 'Têm backup, mas tudo fica em casa.',
  HealthBand.three => 'Bem protegidas, mas tudo fica em casa (um incêndio ou um roubo levaria tudo).',
  HealthBand.offsite => 'Pelo menos uma cópia está guardada fora de casa ou na nuvem.',
};

IconData healthBandIcon(HealthBand b) => switch (b) {
  HealthBand.checking => Icons.hourglass_top,
  HealthBand.one => Icons.error_outline,
  HealthBand.two => Icons.looks_two_outlined,
  HealthBand.three => Icons.check_circle_outline,
  HealthBand.offsite => Icons.verified_user_outlined,
};

Color healthBandColor(BuildContext context, HealthBand b) {
  final c = StatusColors.of(context);
  return switch (b) {
    HealthBand.checking => c.unknown,
    HealthBand.one => c.single,
    HealthBand.two => c.probable,
    HealthBand.three => c.verified,
    HealthBand.offsite => c.independent,
  };
}

/// Ordem do painel: do mais urgente ao mais protegido; "Ainda conferindo" no fim.
const healthBandsInOrder = [HealthBand.one, HealthBand.two, HealthBand.three, HealthBand.offsite, HealthBand.checking];

String placeLabel(SourcePlace p) => switch (p) {
  SourcePlace.home => 'Em casa',
  SourcePlace.offsite => 'Guardado fora de casa',
  SourcePlace.cloud => 'Nuvem',
};

String placeHint(SourcePlace p) => switch (p) {
  SourcePlace.home => 'Fica em casa, junto com o computador.',
  SourcePlace.offsite => 'Fica guardado em outro lugar (ex.: na casa de um parente ou no trabalho).',
  SourcePlace.cloud =>
    'É uma pasta sincronizada com a nuvem (ex.: OneDrive). Conta como um lugar à parte, fora de casa. '
        'O FotoAtlas não acessa a internet para isso.',
};

/// Abre a Biblioteca filtrada pela faixa [band] (e, com [sourceId], só daquele dispositivo).
void openPlacesFiltered(WidgetRef ref, HealthBand band, {String? sourceId}) {
  ref
      .read(libraryControllerProvider.notifier)
      .setFilter(
        LibraryFilter([
          if (sourceId != null) FilterCondition(FilterKind.sources, values: [sourceId]),
          FilterCondition(FilterKind.places, values: [band.sql]),
        ]),
      );
  ref.read(navigationIndexProvider.notifier).select(libraryDestination);
}

// --- Painel ------------------------------------------------------------------

/// Próxima ação mais importante, em uma frase (e o botão certo).
({String text, String? action, HealthAction? kind}) healthHeadline(HealthReport r) {
  final o = r.overall;
  final one = o.filesIn(HealthBand.one);
  final unknown = !r.unknowns.isEmpty;
  if (o.totalFiles == 0 && r.unknowns.checking == 0) {
    return (text: 'Escaneie um dispositivo para saber onde estão as suas fotos.', action: null, kind: null);
  }
  if (one > 0) {
    return (
      text:
          '${plural(one, 'foto ou vídeo está', 'fotos e vídeos estão')} só em 1 lugar '
          '(${formatBytes(o.bytesIn(HealthBand.one))}). Se esse disco falhar, ${one == 1 ? 'ela se perde' : 'elas se perdem'}.',
      action: 'Fazer backup para um HD',
      kind: HealthAction.backup,
    );
  }
  if (o.filesIn(HealthBand.checking) > 0 && o.totalFiles == o.filesIn(HealthBand.checking)) {
    return (text: 'Ainda conferindo o conteúdo dos arquivos…', action: null, kind: null);
  }
  final atHome = o.filesIn(HealthBand.two) + o.filesIn(HealthBand.three);
  if (atHome > 0) {
    return (
      text:
          '${plural(atHome, 'foto ou vídeo tem', 'fotos e vídeos têm')} backup, mas só em casa. '
          'Guarde um HD fora de casa e marque-o aqui.',
      action: 'Marcar um HD como guardado fora de casa',
      kind: HealthAction.devices,
    );
  }
  if (unknown) {
    return (
      text: 'Tudo o que já foi conferido tem cópia fora de casa, mas ainda há o que o FotoAtlas não sabe (abaixo).',
      action: null,
      kind: null,
    );
  }
  return (text: 'Todas as fotos e vídeos conhecidos têm backup, com cópia fora de casa.', action: null, kind: null);
}

enum HealthAction { backup, devices }

/// "Saúde do backup": barras por faixa (números clicáveis), a próxima ação e
/// "O que o FotoAtlas ainda não sabe". Nunca diz "tudo seguro" com pendência.
class HealthPanel extends ConsumerWidget {
  const HealthPanel({super.key, this.showDetailsButton = false});

  /// No Início: botão "Ver por dispositivo" (abre a página).
  final bool showDetailsButton;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final report = ref.watch(healthProvider).value;
    final sources = {for (final s in ref.watch(sourcesProvider).value ?? const <SourceView>[]) s.id: s};
    final headline = report == null ? null : healthHeadline(report);
    final total = report?.overall.totalFiles ?? 0;
    return Card(
      key: const ValueKey('health-panel'),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text('Saúde do backup', style: theme.textTheme.titleMedium)),
                if (showDetailsButton)
                  TextButton.icon(
                    key: const ValueKey('health-open'),
                    onPressed: () => ref.read(navigationIndexProvider.notifier).select(healthDestination),
                    icon: const Icon(Icons.open_in_new, size: 18),
                    label: const Text('Ver por dispositivo'),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              headline?.text ?? 'Calculando…',
              key: const ValueKey('health-headline'),
              style: theme.textTheme.titleLarge,
            ),
            if ((headline?.kind, headline?.action) case (final kind?, final action?)) ...[
              const SizedBox(height: 8),
              FilledButton.tonalIcon(
                key: const ValueKey('health-action'),
                onPressed: () => switch (kind) {
                  HealthAction.backup => showBackupWizard(context),
                  HealthAction.devices => ref.read(navigationIndexProvider.notifier).select(devicesDestination),
                },
                icon: Icon(kind == HealthAction.backup ? Icons.backup_outlined : Icons.storage_outlined),
                label: Text(action),
              ),
            ],
            if (report != null && total > 0) ...[
              const SizedBox(height: 16),
              for (final b in healthBandsInOrder)
                if (report.overall.filesIn(b) > 0) _BandBar(band: b, counts: report.overall, total: total),
              if (report.overall.full321 > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    '${plural(report.overall.full321, 'segue', 'seguem')} a regra 3-2-1 completa '
                    '(3 lugares ou mais, um deles fora de casa).',
                    key: const ValueKey('health-321'),
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              if (report.overall.mayBeMore > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    '${plural(report.overall.mayBeMore, 'pode estar', 'podem estar')} em mais lugares do que o '
                    'número mostrado: há discos que o FotoAtlas não identifica com certeza (o número é o mínimo '
                    'garantido). Se tiver certeza de que um deles é um disco à parte, confirme em Saúde › Por dispositivo.',
                    key: const ValueKey('health-maybe-more'),
                    style: theme.textTheme.bodySmall,
                  ),
                ),
            ],
            if (report != null) _Unknowns(unknowns: report.unknowns, sources: sources),
            // 2ª cópia (Fase 10.2, ADR 0031): o assistente já na opção "HD para outro HD".
            if (report != null && total > 0)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: OutlinedButton.icon(
                  key: const ValueKey('home-mirror'),
                  onPressed: () => showBackupWizard(context, mirror: true),
                  icon: const Icon(Icons.copy_all_outlined),
                  label: const Text('Copiar um HD para outro HD (2ª cópia)'),
                ),
              ),
            const SizedBox(height: 8),
            Text(placeExplanation, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.outline)),
          ],
        ),
      ),
    );
  }
}

/// Uma faixa: ícone, número clicável, barra proporcional e a explicação.
class _BandBar extends ConsumerWidget {
  const _BandBar({required this.band, required this.counts, required this.total, this.sourceId});
  final HealthBand band;
  final HealthCounts counts;
  final int total;
  final String? sourceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final color = healthBandColor(context, band);
    final n = counts.filesIn(band);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(healthBandIcon(band), color: color),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text('${healthBandLabel(band)}: ', style: theme.textTheme.bodyLarge),
                    CountLink(
                      key: ValueKey('health-count-${band.sql}${sourceId == null ? '' : '-$sourceId'}'),
                      onTap: () => openPlacesFiltered(ref, band, sourceId: sourceId),
                      child: Text(
                        '${plural(n, 'foto ou vídeo', 'fotos e vídeos')} (${formatBytes(counts.bytesIn(band))})',
                        style: theme.textTheme.bodyLarge?.copyWith(decoration: TextDecoration.underline),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: total == 0 ? 0 : n / total,
                    minHeight: 8,
                    color: color,
                    backgroundColor: color.withValues(alpha: 0.15),
                  ),
                ),
                const SizedBox(height: 2),
                Text(healthBandHint(band), style: theme.textTheme.bodySmall),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// "O que o FotoAtlas ainda não sabe" (ADR 0030, ideia C do plano).
class _Unknowns extends ConsumerWidget {
  const _Unknowns({required this.unknowns, required this.sources});
  final HealthUnknowns unknowns;
  final Map<String, SourceView> sources;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (unknowns.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final colors = StatusColors.of(context);
    final nav = ref.read(navigationIndexProvider.notifier);
    String names(List<String> ids) => ids.map((id) => '"${sources[id]?.name ?? id}"').join(', ');
    final u = unknowns;
    final lines = <(String, String, Widget?)>[
      if (u.checking > 0)
        (
          'checking',
          '${plural(u.checking, 'arquivo ainda não teve', 'arquivos ainda não tiveram')} o conteúdo conferido.',
          TextButton(onPressed: () => ref.read(backendProvider).startHash(), child: const Text('Conferir agora')),
        ),
      if (u.unreadable > 0)
        (
          'unreadable',
          '${plural(u.unreadable, 'arquivo não pôde', 'arquivos não puderam')} ser conferido${u.unreadable == 1 ? '' : 's'} '
              '(erro de leitura ou mudou durante a leitura).',
          TextButton(
            onPressed: () => ref.read(backendProvider).retryFailedHashes(),
            child: const Text('Tentar de novo'),
          ),
        ),
      if (u.cloudOnly > 0)
        (
          'cloud',
          '${plural(u.cloudOnly, 'arquivo está', 'arquivos estão')} só na nuvem (não estão no disco, então não contam '
              'como cópia).',
          null,
        ),
      if (u.corrupt > 0)
        (
          'corrupt',
          '${plural(u.corrupt, 'arquivo possivelmente corrompido não conta', 'arquivos possivelmente corrompidos não contam')} '
              'como cópia.',
          TextButton(onPressed: () => nav.select(tasksDestination), child: const Text('Ver e restaurar')),
        ),
      if (u.unreadFolders > 0)
        (
          'folders',
          '${plural(u.unreadFolders, 'pasta não pôde', 'pastas não puderam')} ser lida${u.unreadFolders == 1 ? '' : 's'} '
              'no último escaneamento.',
          null,
        ),
      if (u.neverScanned.isNotEmpty)
        (
          'never',
          '${names(u.neverScanned)} ${u.neverScanned.length == 1 ? 'ainda não foi escaneado' : 'ainda não foram escaneados'}.',
          TextButton(onPressed: () => nav.select(devicesDestination), child: const Text('Escanear')),
        ),
      if (u.partlyScanned.isNotEmpty)
        (
          'partly',
          '${names(u.partlyScanned)} ${u.partlyScanned.length == 1 ? 'foi escaneado' : 'foram escaneados'} só em parte '
              '(algumas pastas).',
          TextButton(onPressed: () => nav.select(devicesDestination), child: const Text('Escanear tudo')),
        ),
    ];
    return Padding(
      key: const ValueKey('health-unknowns'),
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.help_outline, color: colors.attention, size: 20),
              const SizedBox(width: 8),
              Text('O que o FotoAtlas ainda não sabe', style: theme.textTheme.titleSmall),
            ],
          ),
          const SizedBox(height: 4),
          for (final (key, text, action) in lines)
            Padding(
              key: ValueKey('health-unknown-$key'),
              padding: const EdgeInsets.only(left: 28),
              child: Row(
                children: [
                  Expanded(child: Text(text)),
                  ?action,
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(left: 28, top: 2),
            child: Text('Enquanto isso, o FotoAtlas não diz que está tudo seguro.', style: theme.textTheme.bodySmall),
          ),
        ],
      ),
    );
  }
}

// --- Página -----------------------------------------------------------------

/// Página "Saúde do backup": o painel e cada dispositivo, com "Onde fica".
class HealthPage extends ConsumerWidget {
  const HealthPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final report = ref.watch(healthProvider).value;
    final sources = ref.watch(sourcesProvider).value ?? const <SourceView>[];
    return Scaffold(
      appBar: AppBar(title: const Text('Saúde do backup')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const HealthPanel(),
          const SizedBox(height: 16),
          Text('Por dispositivo', style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(
            'Cada número conta as fotos e vídeos deste dispositivo pela quantidade de lugares onde elas estão no total.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          for (final s in sources)
            Card(
              key: ValueKey('health-source-${s.id}'),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(sourceKindIcon(s.kind)),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(s.name, style: theme.textTheme.titleSmall),
                              Text(
                                _lastRead(s, report?.perSource[s.id]),
                                key: ValueKey('health-last-read-${s.id}'),
                                style: theme.textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        PlaceSelector(source: s),
                      ],
                    ),
                    if (report?.unknowns.uncertainDisks.contains(s.id) ?? false) _UncertainDisk(source: s),
                    if (report?.perSource[s.id] case final h? when h.counts.totalFiles > 0)
                      for (final b in healthBandsInOrder)
                        if (h.counts.filesIn(b) > 0)
                          _BandBar(band: b, counts: h.counts, total: h.counts.totalFiles, sourceId: s.id),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  static String _lastRead(SourceView s, SourceHealth? h) {
    final at = h?.lastReadAt;
    if (at == null) return s.isConnected ? 'Conectado · ainda não escaneado' : 'Desconectado · nunca escaneado';
    return s.isConnected
        ? 'Conectado · lido pela última vez ${formatAgo(at)}'
        : 'Desconectado · contando pelo que tinha na última leitura, ${formatAgo(at)} (${formatDateTime(at)})';
  }
}

/// "Onde fica: Em casa ▾" (só a marcação no catálogo). Some sem o backend da saúde.
class PlaceSelector extends ConsumerWidget {
  const PlaceSelector({super.key, required this.source});
  final SourceView source;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final backend = ref.watch(healthBackendProvider);
    if (backend == null) return const SizedBox.shrink();
    return Tooltip(
      message: 'Onde este dispositivo fica guardado. Conta para a regra 3-2-1 (uma cópia fora de casa).',
      child: PopupMenuButton<SourcePlace>(
        key: ValueKey('place-${source.id}'),
        initialValue: source.place,
        onSelected: (p) async {
          await backend.setPlace(source.id, p);
        },
        itemBuilder: (_) => [
          for (final p in SourcePlace.values)
            PopupMenuItem(
              key: ValueKey('place-${source.id}-${p.sql}'),
              value: p,
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(p == source.place ? Icons.radio_button_checked : Icons.radio_button_off),
                title: Text(placeLabel(p)),
                subtitle: Text(placeHint(p)),
              ),
            ),
        ],
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(switch (source.place) {
                SourcePlace.home => Icons.home_outlined,
                SourcePlace.offsite => Icons.luggage_outlined,
                SourcePlace.cloud => Icons.cloud_outlined,
              }, size: 18),
              const SizedBox(width: 4),
              Text('Onde fica: ${placeLabel(source.place)}', key: ValueKey('place-label-${source.id}')),
              const Icon(Icons.arrow_drop_down),
            ],
          ),
        ),
      ),
    );
  }
}

/// Disco que o FotoAtlas não identifica com certeza (ex.: SSD com número de série
/// zerado): as cópias nele contam como "talvez o mesmo disco" de outro. O
/// usuário pode confirmar que é um disco à parte (só o catálogo muda).
class _UncertainDisk extends ConsumerWidget {
  const _UncertainDisk({required this.source});
  final SourceView source;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final backend = ref.watch(healthBackendProvider);
    final colors = StatusColors.of(context);
    return Padding(
      key: ValueKey('health-uncertain-${source.id}'),
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        children: [
          Icon(Icons.help_outline, color: colors.attention, size: 20),
          const SizedBox(width: 8),
          const Expanded(
            child: Text(
              'O FotoAtlas não consegue identificar este disco com certeza (alguns SSDs e caixas de HD não informam '
              'o número de série). As cópias nele contam como "talvez o mesmo disco" de outro.',
            ),
          ),
          if (backend != null)
            TextButton(
              key: ValueKey('health-confirm-disk-${source.id}'),
              onPressed: () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (context) => AlertDialog(
                    title: const Text('É um disco à parte?'),
                    content: Text(
                      'Confirme só se tiver certeza de que "${source.name}" fica num disco físico diferente de todos os '
                      'outros (outro HD, outro SSD, outro pendrive). Se dois "lugares" forem o mesmo disco, a saúde '
                      'do backup vai parecer melhor do que é. Nada no disco muda: é só uma marcação no catálogo.',
                    ),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancelar')),
                      FilledButton(
                        key: const ValueKey('health-confirm-disk-yes'),
                        onPressed: () => Navigator.pop(context, true),
                        child: const Text('Sim, é um disco à parte'),
                      ),
                    ],
                  ),
                );
                if (ok ?? false) await backend.confirmDisk(source.id);
              },
              child: const Text('É um disco à parte'),
            ),
        ],
      ),
    );
  }
}
