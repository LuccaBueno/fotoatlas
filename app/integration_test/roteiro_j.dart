import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fotoatlas/features/backup/backup_wizard.dart';
import 'package:fotoatlas/features/library/library_map.dart';
import 'package:fotoatlas_core/fotoatlas_core.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as p;

import 'support/demo_world.dart';

/// Item j do `docs\roteiro-teste-fase-9.md`, automático: o app de verdade,
/// com a demonstração sintética e capturas de tela (artefato da CI).
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('j.7 e j.8: rodapé com 4 arquivos, aviso de cópia em outro lugar e "Pular" na prévia', (tester) async {
    final world = await tester.runAsync(
      () => DemoWorld.open(tester, [DemoWorld.agrupadas, DemoWorld.destinoAgrupadas, DemoWorld.hd]),
    );
    final w = world!;
    final raw = await tester.runAsync(() => w.contentId('IMG_1001.JPG', folder: DemoWorld.agrupadas));
    final live = await tester.runAsync(() => w.contentId('IMG_2001.JPG', folder: DemoWorld.agrupadas));
    // b.5/i.7: os dois já foram copiados para "Destino agrupadas".
    await tester.runAsync(() => w.copy([raw!, live!], DemoWorld.destinoAgrupadas));

    await pumpDemoApp(tester, w);
    await tapAndSettle(tester, find.text('Biblioteca').first);
    await filterBySource(tester, DemoWorld.agrupadas);
    final tiles = [find.byKey(ValueKey('tile-$raw')), find.byKey(ValueKey('tile-$live'))];
    // A grade (mais itens por tela) e rola até cada um, como a pessoa faria.
    await tapAndSettle(tester, find.text('Grade'), 800);
    final content = tester.getCenter(find.byKey(const ValueKey('library-gallery')));
    await scrollTo(tester, tiles[0], content);
    await tapAndSettle(tester, tiles[0]);
    await scrollTo(tester, tiles[1], content);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.tap(tiles[1]);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    final summary = find.byKey(const ValueKey('selection-summary'));
    String text(Finder f) => tester.widget<Text>(f).data!;
    await untilTrue(tester, () => summary.evaluate().isNotEmpty && text(summary).startsWith('2 itens'));
    final copies = find.byKey(const ValueKey('selection-copies'));
    await until(tester, copies);

    // j.7: "2 itens · … · 4 arquivos" (beta.9: 8) e "cada um já tem cópia…".
    expect(text(summary), startsWith('2 itens · '));
    expect(text(summary), endsWith(' · 4 arquivos'));
    expect(text(copies), 'cada um já tem cópia conferida em outro lugar');
    await shot(tester, 'j7-rodape-4-arquivos');

    // j.8: destino "HD": aviso das cópias em "Destino agrupadas", cópia permitida.
    await tapAndSettle(tester, find.byKey(const ValueKey('library-copy')));
    await until(tester, find.byKey(const ValueKey('copy-wizard')));
    Future<void> chooseDest(String name) async {
      await tapAndSettle(tester, find.byKey(const ValueKey('copy-dest')));
      await tapAndSettle(tester, find.textContaining(name).last);
    }

    await chooseDest('HD');
    final elsewhere = find.byKey(const ValueKey('copy-elsewhere'));
    await until(tester, elsewhere);
    expect(
      find.descendant(
        of: elsewhere,
        matching: find.text(
          '2 itens já têm cópia conferida em: Destino agrupadas. Copiar de novo dá mais uma cópia em outro lugar.',
        ),
      ),
      findsOneWidget,
    );
    final summaryLine = find.byKey(const ValueKey('copy-summary'));
    expect(find.descendant(of: summaryLine, matching: find.textContaining('Vai copiar 4 arquivos')), findsOneWidget);
    final confirm = find.byKey(const ValueKey('copy-confirm'));
    expect(tester.widget<FilledButton>(confirm).onPressed, isNotNull, reason: 'a cópia continua permitida');
    await shot(tester, 'j8-previa-copia-em-outro-lugar');

    // Destino "Destino agrupadas", pasta "Mais uma": "Pular…" marcado, nada a copiar.
    await chooseDest('Destino agrupadas');
    await tester.enterText(find.byKey(const ValueKey('copy-folder')), 'Mais uma');
    final skip = find.byKey(const ValueKey('copy-skip-already'));
    await until(tester, skip);
    await settle(tester, 1000);
    expect(tester.widget<CheckboxListTile>(skip).value, isTrue);
    expect(find.descendant(of: summaryLine, matching: find.text('Nada para copiar.')), findsOneWidget);
    await tester.ensureVisible(skip);
    await shot(tester, 'j8-previa-pular-marcado');

    // Desmarcar: "… vão ganhar mais uma cópia" e "Copiar 4 arquivos".
    await tapAndSettle(tester, skip, 1000);
    final already = find.byKey(const ValueKey('copy-already'));
    await untilTrue(
      tester,
      () => find
          .descendant(of: already, matching: find.textContaining('vão ganhar mais uma cópia'))
          .evaluate()
          .isNotEmpty,
    );
    expect(tester.widget<CheckboxListTile>(skip).value, isFalse);
    expect(find.descendant(of: confirm, matching: find.textContaining('Copiar 4 arquivos')), findsOneWidget);
    await tester.ensureVisible(skip);
    await shot(tester, 'j8-previa-pular-desmarcado');
    await tapAndSettle(tester, find.text('Cancelar'));
  });

  testWidgets('j.5 e j.6: Desfazer atualiza a comparação aberta; "Maior qualidade" na original', (tester) async {
    final w = (await tester.runAsync(() => DemoWorld.open(tester, [DemoWorld.parecidas], similar: true)))!;
    final ids = <String, int>{};
    for (final name in [
      'IMG_0101.jpg',
      'IMG_0101_editada.jpg',
      'IMG_0101_compartilhada.jpg',
      'IMG-20240712-WA0003.jpg',
    ]) {
      ids[name] = (await tester.runAsync(() => w.contentId(name)))!;
    }
    // A editada é maior em bytes (14,8 KB × 14,0 KB no roteiro): o selo não vai por isso.
    final sizes = await tester.runAsync(
      () async => [
        for (final n in ['IMG_0101.jpg', 'IMG_0101_editada.jpg'])
          File(p.join(w.path(DemoWorld.parecidas), 'Praia', n)).lengthSync(),
      ],
    );
    expect(sizes![1], greaterThan(sizes[0]));

    await pumpDemoApp(tester, w);
    await tapAndSettle(tester, find.text('Parecidas').first);
    final compare = [for (final id in ids.values) find.byKey(ValueKey('similar-compare-$id'))];
    await untilTrue(tester, () => compare.any((f) => f.evaluate().isNotEmpty));
    await tapAndSettle(tester, compare.firstWhere((f) => f.evaluate().isNotEmpty), 800);
    // A faixa da comparação só monta as fotos visíveis (a tela da CI é menor):
    // percorre de ponta a ponta para saber quais estão nela.
    final dialog = find.byKey(const ValueKey('similar-compare'));
    ScrollPosition strip() => tester
        .state<ScrollableState>(
          find
              .descendant(
                of: dialog,
                matching: find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.right),
              )
              .first,
        )
        .position;
    final photoKeys = find.byWidgetPredicate(
      (w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('similar-photo-'),
    );
    Future<Set<int>> inCompare() async {
      final seen = <int>{};
      for (var x = 0.0; ; x += strip().viewportDimension / 2) {
        final pos = strip();
        pos.jumpTo(x.clamp(0, pos.maxScrollExtent));
        await settle(tester, 200);
        for (final e in photoKeys.evaluate()) {
          seen.add(int.parse((e.widget.key! as ValueKey<String>).value.substring('similar-photo-'.length)));
        }
        if (x >= strip().maxScrollExtent) break;
      }
      strip().jumpTo(0);
      await settle(tester, 200);
      return seen;
    }

    Future<Set<int>> waitFor(int n) async {
      var seen = <int>{};
      final deadline = DateTime.now().add(const Duration(seconds: 30));
      while (DateTime.now().isBefore(deadline)) {
        seen = await inCompare();
        if (seen.length == n) break;
      }
      return seen;
    }

    /// Rola a faixa até a foto [id] e devolve o achador dela.
    Future<Finder> reveal(int id, String key) async {
      final f = find.byKey(ValueKey('$key-$id'));
      for (var x = 0.0; f.evaluate().isEmpty && x <= strip().maxScrollExtent; x += strip().viewportDimension / 2) {
        strip().jumpTo(x.clamp(0, strip().maxScrollExtent));
        await settle(tester, 200);
      }
      await tester.ensureVisible(f);
      await settle(tester, 300);
      return f;
    }

    final all = ids.values.toSet();
    expect(await waitFor(4), all, reason: 'o grupo da praia tem 4 fotos');

    // j.6: o selo na original, não na editada.
    Finder best(String n) => find.byKey(ValueKey('similar-best-${ids[n]}'));
    await reveal(ids['IMG_0101.jpg']!, 'similar-photo');
    await until(tester, best('IMG_0101.jpg'));
    expect(best('IMG_0101_editada.jpg'), findsNothing);
    await shot(tester, 'j6-maior-qualidade-na-original');

    // j.5: tirar uma (a editada) → 3; Desfazer → ela volta na hora, sem fechar e abrir.
    final removed = find.byKey(const ValueKey('similar-removed'));
    final undo = find.descendant(of: removed, matching: find.text('Desfazer'));
    await tapAndSettle(tester, await reveal(ids['IMG_0101_editada.jpg']!, 'similar-remove'));
    await until(tester, undo);
    await settle(tester, 500);
    await shot(tester, 'j5-tirou-uma-desfazer-visivel');
    expect(undo.hitTestable(), findsOneWidget, reason: 'Desfazer por cima da comparação');
    expect(await waitFor(3), all.difference({ids['IMG_0101_editada.jpg']}));
    await until(tester, undo);
    await tapAndSettle(tester, undo);
    expect(await waitFor(4), all, reason: 'a foto volta para a janela aberta');
    expect(dialog, findsOneWidget, reason: 'a janela continuou aberta');
    await reveal(ids['IMG_0101_editada.jpg']!, 'similar-photo');
    await shot(tester, 'j5-desfazer-voltou-4');

    // j.6: tirar a original → o selo sai dela; Desfazer → volta para ela.
    await untilTrue(tester, () => removed.evaluate().isEmpty, seconds: 10);
    await tapAndSettle(tester, await reveal(ids['IMG_0101.jpg']!, 'similar-remove'));
    await until(tester, undo);
    expect(await waitFor(3), all.difference({ids['IMG_0101.jpg']}));
    expect(best('IMG_0101.jpg'), findsNothing);
    await shot(tester, 'j6-sem-a-original');
    await until(tester, undo);
    await tapAndSettle(tester, undo);
    expect(await waitFor(4), all);
    await reveal(ids['IMG_0101.jpg']!, 'similar-photo');
    await until(tester, best('IMG_0101.jpg'));
    await shot(tester, 'j6-desfazer-selo-de-volta');
  });
  testWidgets('j.4: mapa no zoom mínimo, dá a volta sem fim, Fiji inteira e ⛶ no Pacífico', (tester) async {
    final w = (await tester.runAsync(() => DemoWorld.open(tester, [DemoWorld.viagens])))!;
    final ids = <String, int>{};
    for (final n in ['IMG_4001.JPG', 'IMG_4002.JPG', 'IMG_4003.JPG', 'IMG_4101.JPG', 'IMG_4102.JPG']) {
      ids[n] = (await tester.runAsync(() => w.contentId(n)))!;
    }
    for (final n in ['IMG_4201.JPG', 'IMG_4202.JPG', 'IMG_4301.JPG', 'IMG_4401.JPG', 'IMG_4402.JPG']) {
      ids[n] = (await tester.runAsync(() => w.contentId(n)))!;
    }
    List<Finder> shown(List<String> names) => [
      for (final n in names)
        if (find.byKey(ValueKey('map-cluster-${ids[n]}')).evaluate().isNotEmpty)
          find.byKey(ValueKey('map-cluster-${ids[n]}')),
    ];
    const fijiNames = ['IMG_4401.JPG', 'IMG_4402.JPG'];
    const far = [
      'IMG_4001.JPG',
      'IMG_4002.JPG',
      'IMG_4003.JPG',
      'IMG_4101.JPG',
      'IMG_4102.JPG',
      'IMG_4201.JPG',
      'IMG_4202.JPG',
    ];

    await pumpDemoApp(tester, w);
    await tapAndSettle(tester, find.text('Biblioteca').first);
    await filterBySource(tester, DemoWorld.viagens);
    await tapAndSettle(tester, find.text('Mapa'), 800);
    await until(tester, _bubbles);
    final state = tester.state<LibraryMapViewState>(find.byType(LibraryMapView));
    final area = tester.getRect(find.byKey(const ValueKey('map-clip')));
    Future<void> zoomOutAll() async {
      for (var i = 0; i < 12; i++) {
        await tester.tap(find.byKey(const ValueKey('map-zoom-out')));
        await tester.pump(const Duration(milliseconds: 50));
      }
      await settle(tester, 300);
    }

    // Zoom mínimo: o mundo uma vez, com a folga dos lados; o 2 de Fiji inteiro.
    await zoomOutAll();
    expect(state.world, closeTo(area.width - 2 * mapEdgeMargin, 0.5));
    _expectAllInside(tester, area, 'zoom mínimo');
    expect(_bubbles, findsNWidgets(4), reason: 'Brasil 5, Lisboa 2, Tóquio e Fiji 2');
    expect(shown(fijiNames), hasLength(1));
    expect(_bubbleText(tester, shown(fijiNames).single), '2');
    await shot(tester, 'j4-zoom-minimo-fiji-inteira');

    // Arrastar para os lados: dá a volta sem parar, cada bolha uma vez, nenhuma cortada.
    final lons = [state.centerLon];
    for (var i = 0; i < 8; i++) {
      await tester.dragFrom(area.center, const Offset(-250, 0));
      await settle(tester, 200);
      lons.add(state.centerLon);
      expect(_bubbles, findsNWidgets(4), reason: 'arrasto $i');
      _expectAllInside(tester, area, 'arrasto $i');
      if (i == 3) await shot(tester, 'j4-arrastando-o-mundo-da-volta');
    }
    expect(
      [for (var i = 1; i < lons.length; i++) (lons[i] - lons[i - 1]).abs() > 180].contains(true),
      isTrue,
      reason: 'passou pela linha de data: $lons',
    );

    // ⛶: aproxima Japão + Fiji, "Ver as fotos desta área", volta ao Mapa,
    // Europa no meio e ⛶ → centro no Pacífico, Tóquio e Fiji inteiros.
    await tester.tap(find.byKey(const ValueKey('map-fit')));
    await zoomOutAll();
    Future<void> dragUntil(bool Function(double lon) ok) async {
      for (var i = 0; i < 60 && !ok(state.centerLon); i++) {
        await tester.dragFrom(area.center, const Offset(-60, 0));
        await settle(tester, 100);
      }
      expect(ok(state.centerLon), isTrue, reason: 'centro em ${state.centerLon}');
    }

    await dragUntil((lon) => lon > 150 && lon < 175);
    final tokyo = find.byKey(ValueKey('map-cluster-${ids['IMG_4301.JPG']}'));
    final wheel = TestPointer(1, PointerDeviceKind.mouse);
    final mid = (tester.getCenter(tokyo) + tester.getCenter(shown(fijiNames).first)) / 2;
    await tester.sendEventToBinding(wheel.hover(mid));
    for (var i = 0; i < 30 && shown(far).isNotEmpty; i++) {
      await tester.sendEventToBinding(wheel.scroll(const Offset(0, -100)));
      await settle(tester, 100);
    }
    await tester.sendEventToBinding(wheel.removePointer());
    expect(shown(far), isEmpty, reason: 'só o Japão e Fiji na tela');
    expect(tokyo, findsOneWidget);
    expect(shown(fijiNames), isNotEmpty);
    await shot(tester, 'j4-japao-e-fiji');
    await tapAndSettle(tester, find.byKey(const ValueKey('map-filter-area')), 800);
    await until(tester, find.byKey(const ValueKey('chip-area')));
    if (find.byType(LibraryMapView).evaluate().isEmpty) await tapAndSettle(tester, find.text('Mapa'), 800);
    await until(tester, _bubbles);
    final state2 = tester.state<LibraryMapViewState>(find.byType(LibraryMapView));
    for (var i = 0; i < 60 && !(state2.centerLon > -20 && state2.centerLon < 30); i++) {
      await tester.dragFrom(area.center, Offset(state2.world / 12, 0));
      await settle(tester, 100);
    }
    expect(state2.centerLon, inInclusiveRange(-20, 30), reason: 'Europa no meio');
    await shot(tester, 'j4-europa-no-meio');
    await tapAndSettle(tester, find.byKey(const ValueKey('map-fit')), 600);
    expect(state2.centerLon, inInclusiveRange(150, 175), reason: '⛶ centra no Pacífico');
    _expectAllInside(tester, area, '⛶');
    expect(tokyo, findsOneWidget);
    expect(shown(fijiNames), isNotEmpty);
    await shot(tester, 'j4-ver-todos-os-locais-no-pacifico');
  });

  testWidgets('j.9: passo 1 do backup em duas telas — primeiro o HD (sem o disco do Windows), depois as origens em '
      'grupos (sem o HD escolhido, pasta dentro dele em cinza, disco do PC em "Avançado")', (tester) async {
    final w = (await tester.runAsync(
      () => DemoWorld.open(tester, [DemoWorld.hd, DemoWorld.destinoAgrupadas, DemoWorld.viagens]),
    ))!;
    final inside = w.path(p.join(DemoWorld.hd, 'Backup do celular'));
    final windowsId = await tester.runAsync(() async {
      Directory(inside).createSync();
      // O C:\ cadastrado inteiro, sem escanear (o C:\ simulado é uma pasta do temp).
      return (await w.core.sources.addPath(w.system.path)).sourceId;
    });
    final hd = w.sourceIds[DemoWorld.hd]!;
    final dest = w.sourceIds[DemoWorld.destinoAgrupadas]!;
    final viagens = w.sourceIds[DemoWorld.viagens]!;
    await pumpDemoApp(tester, w, overrides: [backupFolderPickerProvider.overrideWithValue(() async => inside)]);
    await tapAndSettle(tester, find.text('Início').first);
    await tapAndSettle(tester, find.byKey(const ValueKey('home-backup')), 800);
    await until(tester, find.byKey(const ValueKey('pb-no-system-dest')));
    ListTile tile(String key) => tester.widget<ListTile>(find.byKey(ValueKey(key)));
    bool checked(String key) =>
        tester.widget<Icon>(find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(Icon)).first).icon ==
        Icons.check_box;
    final next = find.byKey(const ValueKey('backup-next'));
    String? why() {
      final f = find.byKey(const ValueKey('backup-next-why'));
      return f.evaluate().isEmpty ? null : tester.widget<Text>(f).data;
    }

    // 1a) Para qual HD: o disco do Windows não aparece, e o Continuar cinza diz por quê.
    expect(find.text('Passo 1 de 7: Para qual HD vai o backup?'), findsOneWidget);
    expect(find.byKey(ValueKey('pb-hd-$windowsId')), findsNothing);
    expect(find.textContaining('Unidade sem nome'), findsNothing);
    expect(find.byKey(ValueKey('pb-origin-$viagens')), findsNothing, reason: 'origens só na tela seguinte');
    expect(tester.widget<FilledButton>(next).onPressed, isNull);
    expect(why(), 'Escolha para qual HD vai o backup');
    await shot(tester, 'j9-para-qual-hd');
    // As pastas da demonstração nunca receberam cópia: ficam em "Outros lugares (avançado)".
    await tapAndSettle(tester, find.byKey(const ValueKey('pb-hd-advanced')));
    await tester.ensureVisible(find.byKey(ValueKey('pb-hd-$hd')));
    await tester.ensureVisible(find.byKey(ValueKey('pb-hd-$hd')));
    await tapAndSettle(tester, find.byKey(ValueKey('pb-hd-$hd')));
    expect(find.byKey(ValueKey('pb-hd-$windowsId')), findsNothing);
    await tester.ensureVisible(next);
    await tapAndSettle(tester, next, 800);

    // 1b) De onde vêm as fotos: grupos, sem o HD escolhido, nada marcado.
    expect(find.text('Passo 2 de 7: De onde vêm as fotos?'), findsOneWidget);
    for (final g in ['Celular', 'Pastas do computador', 'Outros HDs e pendrives']) {
      expect(find.text(g), findsOneWidget, reason: g);
    }
    expect(find.byKey(ValueKey('pb-origin-$hd')), findsNothing, reason: 'o HD escolhido não aparece');
    for (final id in [dest, viagens]) {
      expect(tile('pb-origin-$id').enabled, isTrue, reason: id);
      expect(checked('pb-origin-$id'), isFalse, reason: id);
    }
    for (final (_, path) in w.shortcuts) {
      expect(find.byKey(ValueKey('pb-origin-dir:$path')), findsOneWidget, reason: path);
    }
    expect(why(), 'Escolha pelo menos uma origem');
    // O disco do computador inteiro fica escondido em "Avançado"; aberto, aparece em cinza (o HD fica dentro dele).
    expect(find.byKey(ValueKey('pb-origin-$windowsId')), findsNothing);
    await tester.ensureVisible(find.byKey(const ValueKey('pb-origin-advanced')));
    await tapAndSettle(tester, find.byKey(const ValueKey('pb-origin-advanced')));
    await tester.ensureVisible(find.byKey(ValueKey('pb-origin-$windowsId')));
    expect(
      find.descendant(of: find.byKey(ValueKey('pb-origin-$windowsId')), matching: find.text('Este computador (C:)')),
      findsOneWidget,
    );
    expect(tile('pb-origin-$windowsId').enabled, isFalse);
    expect(
      tester.widget<Text>(find.byKey(ValueKey('pb-origin-$windowsId-note'))).data,
      'O HD do backup fica dentro dela',
    );
    await shot(tester, 'j9-de-onde-vem-as-fotos');

    // "Escolher outra pasta…" › HD\Backup do celular: cinza, com o motivo curto em texto normal.
    await tester.ensureVisible(find.byKey(const ValueKey('pb-pick-folder')));
    await tapAndSettle(tester, find.byKey(const ValueKey('pb-pick-folder')), 1500);
    // Ainda não cadastrada (só ao continuar): a chave é o caminho escolhido.
    final insideId = 'dir:$inside';
    final insideTile = find.byKey(ValueKey('pb-origin-$insideId'));
    await until(tester, insideTile);
    expect(tile('pb-origin-$insideId').enabled, isFalse);
    expect(checked('pb-origin-$insideId'), isFalse);
    final note = tester.widget<Text>(find.byKey(ValueKey('pb-origin-$insideId-note')));
    expect(note.data, 'Fica dentro do HD do backup');
    expect(note.style?.color, isNull, reason: 'texto normal, não vermelho');
    await tester.ensureVisible(insideTile);
    await shot(tester, 'j9-pasta-dentro-do-destino-em-cinza');

    // Voltar e escolher outro destino: o "HD" e a pasta voltam a poder ser marcados, sem virem marcados.
    await tester.ensureVisible(find.byKey(const ValueKey('backup-back')));
    await tapAndSettle(tester, find.byKey(const ValueKey('backup-back')));
    await tester.ensureVisible(find.byKey(ValueKey('pb-hd-$dest')));
    await tester.ensureVisible(find.byKey(ValueKey('pb-hd-$dest')));
    await tapAndSettle(tester, find.byKey(ValueKey('pb-hd-$dest')));
    await tester.ensureVisible(next);
    await tapAndSettle(tester, next, 800);
    for (final id in [hd, insideId]) {
      expect(tile('pb-origin-$id').enabled, isTrue, reason: id);
      expect(checked('pb-origin-$id'), isFalse, reason: id);
    }
    expect(find.byKey(ValueKey('pb-origin-$dest')), findsNothing);
    await tester.ensureVisible(find.byKey(ValueKey('pb-origin-$hd')));
    await shot(tester, 'j9-outro-destino-origens-de-volta');
  });

  testWidgets('j.1: backup para "Trilhas\\2025\\Serra" (pasta nova em vários níveis): caminho a cada tecla, '
      'árvore, passo 6 e arquivos no lugar da prévia', (tester) async {
    final w = (await tester.runAsync(() => DemoWorld.open(tester, [DemoWorld.viagens, DemoWorld.hd])))!;
    final origin = w.sourceIds[DemoWorld.viagens]!;
    final hd = w.sourceIds[DemoWorld.hd]!;
    final hdPath = w.path(DemoWorld.hd);
    await pumpDemoApp(tester, w);
    await tapAndSettle(tester, find.text('Início').first);
    await tapAndSettle(tester, find.byKey(const ValueKey('home-backup')), 800);
    // Passo 1: o HD (a pasta "HD" da demonstração fica em "Outros lugares (avançado)").
    await until(tester, find.byKey(const ValueKey('pb-hd-advanced')));
    await tapAndSettle(tester, find.byKey(const ValueKey('pb-hd-advanced')));
    await tester.ensureVisible(find.byKey(ValueKey('pb-hd-$hd')));
    await tester.ensureVisible(find.byKey(ValueKey('pb-hd-$hd')));
    await tapAndSettle(tester, find.byKey(ValueKey('pb-hd-$hd')));
    final next = find.byKey(const ValueKey('backup-next'));
    Future<void> goOn(String step) async {
      await untilTrue(tester, () => tester.widget<FilledButton>(next).onPressed != null, seconds: 60);
      if (tester.widget<FilledButton>(next).onPressed == null) await shot(tester, 'FALHA-j.1-$step');
      expect(tester.widget<FilledButton>(next).onPressed, isNotNull, reason: step);
      // O Continuar fica no fim do passo (rolável), como a pessoa vê.
      await tester.ensureVisible(next);
      await settle(tester, 200);
      await tapAndSettle(tester, next, 800);
    }

    await goOn('passo 1: HD');
    await until(tester, find.byKey(ValueKey('pb-origin-$origin')));
    await tester.ensureVisible(find.byKey(ValueKey('pb-origin-$origin')));
    await tapAndSettle(tester, find.byKey(ValueKey('pb-origin-$origin')));
    await goOn('passo 1: origens');
    await goOn('passo 2: HD já escaneado inteiro');
    // Passo 3: a origem é lida e conferida de novo nesta sessão (botão Ler).
    final read = find.byKey(ValueKey('pb-scan-$origin'));
    await until(tester, read);
    await tester.ensureVisible(read);
    await tapAndSettle(tester, read, 800);
    await goOn('passo 3: origem lida e conferida');
    await until(tester, find.byKey(const ValueKey('pb-compare-result')), seconds: 60);
    await shot(tester, 'j1-passo4-comparacao');
    await goOn('passo 4');

    // Passo 5: digitar devagar; a linha de baixo muda a cada tecla.
    final folder = find.byKey(ValueKey('pb-folder-$origin'));
    await until(tester, folder);
    final finalPath = find.byKey(ValueKey('pb-final-path-$origin'));
    const typed = r'Trilhas\2025\Serra';
    for (var i = 1; i <= typed.length; i++) {
      await tester.enterText(folder, typed.substring(0, i));
      await tester.pump();
      expect(
        tester.widget<Text>(finalPath).data,
        // Com a barra no fim ("Trilhas\"), o caminho aparece sem ela.
        'as fotos vão para $hdPath\\${typed.substring(0, i).replaceFirst(RegExp(r'\\$'), '')}',
        reason: 'tecla $i',
      );
    }
    final tree = [
      for (final rel in ['Trilhas', 'Trilhas/2025', 'Trilhas/2025/Serra']) find.byKey(ValueKey('pb-tree-$rel')),
    ];
    for (final t in tree) {
      await until(tester, t, seconds: 30);
      expect(find.descendant(of: t, matching: find.textContaining('pasta nova')), findsOneWidget);
    }
    final rio = find.byKey(const ValueKey('pb-tree-Trilhas/2025/Serra/Rio'));
    await until(tester, rio);
    Offset icon(Finder row) => tester.getTopLeft(find.descendant(of: row, matching: find.byType(Icon)).first);
    expect(icon(tree[1]).dx, greaterThan(icon(tree[0]).dx));
    expect(icon(tree[2]).dx, greaterThan(icon(tree[1]).dx));
    expect(icon(rio).dx, greaterThan(icon(tree[2]).dx), reason: 'as pastas da origem dentro de Serra');
    expect(find.byKey(const ValueKey('pb-tree-Rio')), findsNothing, reason: 'antes iam direto para a raiz do HD');
    await tester.ensureVisible(tree[0]);
    await shot(tester, 'j1-passo5-arvore-pastas-novas');
    await goOn('passo 5');

    // Passo 6: o caminho completo e as pastas novas.
    final created = find.byKey(const ValueKey('pb-new-folders'));
    await until(tester, created);
    expect(find.textContaining('para $hdPath\\Trilhas\\2025\\Serra'), findsWidgets);
    final createdText = tester.widget<Text>(created).data!;
    for (final f in [r'Trilhas', r'Trilhas\2025', r'Trilhas\2025\Serra']) {
      expect(createdText, contains('$hdPath\\$f'), reason: f);
    }
    await shot(tester, 'j1-passo6-caminho-e-pastas-novas');
    await tester.ensureVisible(next);
    await settle(tester, 200);
    await tapAndSettle(tester, next, 800);
    final done = find.textContaining('Pronto: 12 arquivos copiados e conferidos');
    await until(tester, done, seconds: 120);
    await shot(tester, 'j1-pronto');

    // No disco: os 12 arquivos em Trilhas\2025\Serra\…, nas pastas da origem, iguais.
    await tester.runAsync(() async {
      final src = Directory(w.path(DemoWorld.viagens));
      final base = w.path(p.join(DemoWorld.hd, 'Trilhas', '2025', 'Serra'));
      final files = src.listSync(recursive: true).whereType<File>().toList();
      expect(files, hasLength(12));
      for (final f in files) {
        final copy = File(p.join(base, p.relative(f.path, from: src.path)));
        expect(copy.existsSync(), isTrue, reason: copy.path);
        expect(copy.readAsBytesSync(), f.readAsBytesSync(), reason: copy.path);
      }
    });
  });
}

final _bubbles = find.byWidgetPredicate(
  (w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('map-cluster-'),
);

String _bubbleText(WidgetTester tester, Finder bubble) =>
    tester.widget<Text>(find.descendant(of: bubble, matching: find.byType(Text))).data!;

/// Toda bolha inteira dentro da área do mapa (nenhuma cortada na borda).
void _expectAllInside(WidgetTester tester, Rect area, String when) {
  for (final e in _bubbles.evaluate()) {
    final r = tester.getRect(find.byWidget(e.widget));
    expect(
      r.left >= area.left - 0.01 && r.right <= area.right + 0.01 && r.top >= area.top - 0.01,
      isTrue,
      reason: '$when: bolha cortada na borda ($r, área $area)',
    );
  }
}
