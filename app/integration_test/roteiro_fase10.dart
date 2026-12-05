import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as p;

import 'support/demo_world.dart';

/// Item a do `docs\roteiro-teste-fase-10.md` (Saúde do backup), automático:
/// o app de verdade, a demonstração "Saúde do backup" e capturas de tela.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a: saúde do backup — mesmo disco = 1 lugar, "Nuvem" = cópia fora de casa, números levam à '
      'Biblioteca, pendências e apagar uma cópia', (tester) async {
    final w = (await tester.runAsync(() => DemoWorld.open(tester, [DemoWorld.saude])))!;
    final nuvem = w.sourceIds[DemoWorld.saudeNuvem]!;
    String text(Finder f) => tester.widget<Text>(f).data!;
    Finder count(String band) => find.byKey(ValueKey('health-count-$band'));
    String countText(String band) =>
        tester.widget<Text>(find.descendant(of: count(band), matching: find.byType(Text))).data!;

    await pumpDemoApp(tester, w);
    // a.1: no Início, o cartão "Saúde do backup": as 3 pastas estão no mesmo disco → 7 fotos em 1 lugar.
    final headline = find.byKey(const ValueKey('health-headline'));
    await until(tester, headline);
    await untilTrue(tester, () => count('one').evaluate().isNotEmpty);
    expect(countText('one'), startsWith('7 fotos e vídeos'));
    expect(text(headline), startsWith('7 fotos e vídeos estão só em 1 lugar'));
    expect(find.byKey(const ValueKey('health-action')), findsOneWidget, reason: 'Fazer backup para um HD');
    expect(count('offsite'), findsNothing);
    expect(find.byKey(const ValueKey('health-unknowns')), findsNothing, reason: 'tudo escaneado e conferido');
    await shot(tester, 'a1-inicio-saude-mesmo-disco');

    // a.2: Dispositivos › "OneDrive" › Onde fica: Nuvem.
    await tapAndSettle(tester, find.text('Dispositivos').first, 800);
    final place = find.byKey(ValueKey('place-$nuvem'));
    await until(tester, place);
    await tester.ensureVisible(place);
    await tapAndSettle(tester, place, 600);
    await shot(tester, 'a2-onde-fica-menu');
    await tapAndSettle(tester, find.byKey(ValueKey('place-$nuvem-cloud')), 800);
    await untilTrue(tester, () => text(find.byKey(ValueKey('place-label-$nuvem'))) == 'Onde fica: Nuvem');
    expect(text(find.byKey(ValueKey('place-label-$nuvem'))), 'Onde fica: Nuvem');

    // a.3: na página Saúde, 2 com cópia fora de casa e 5 em 1 lugar.
    await tapAndSettle(tester, find.text('Saúde').first, 800);
    await untilTrue(tester, () => count('offsite').evaluate().isNotEmpty);
    expect(countText('offsite'), startsWith('2 fotos e vídeos'));
    expect(countText('one'), startsWith('5 fotos e vídeos'));
    await shot(tester, 'a3-pagina-saude-nuvem');
    // Mais abaixo, cada dispositivo com "Onde fica" e as faixas dele.
    final card = find.byKey(ValueKey('health-source-$nuvem'));
    await scrollTo(tester, card, tester.getCenter(find.byKey(const ValueKey('health-panel'))));
    expect(text(find.byKey(ValueKey('place-label-$nuvem'))), 'Onde fica: Nuvem');
    await shot(tester, 'a3-pagina-saude-por-dispositivo');

    // a.4: o número (aqui, o do cartão do Início) abre a Biblioteca já filtrada (2 itens).
    await tapAndSettle(tester, find.text('Início').first, 800);
    await until(tester, count('offsite'));
    await tapAndSettle(tester, count('offsite'), 1000);
    final libraryCount = find.byKey(const ValueKey('library-count'));
    await untilTrue(tester, () => libraryCount.evaluate().isNotEmpty && text(libraryCount).startsWith('2 '));
    expect(text(libraryCount), startsWith('2 '));
    expect(
      text(find.descendant(of: find.byKey(const ValueKey('chip-places')), matching: find.byType(Text))),
      'Lugares: Com cópia fora de casa',
    );
    await shot(tester, 'a4-biblioteca-filtrada');

    // a.5: uma pasta nunca escaneada vira pendência ("O que o FotoAtlas ainda não sabe").
    await tester.runAsync(() async {
      final dir = Directory(w.path(r'Saúde do backup\Pendrive'))..createSync();
      await w.core.sources.addPath(dir.path);
    });
    await tapAndSettle(tester, find.text('Saúde').first, 800);
    await until(tester, find.byKey(const ValueKey('health-unknown-never')));
    await shot(tester, 'a5-o-que-ainda-nao-sabe');

    // a.6: apagar a cópia da nuvem de uma foto e escanear de novo: ela volta para 1 lugar.
    await tester.runAsync(() async {
      File(p.join(w.path(DemoWorld.saudeNuvem), 'IMG_5002.JPG')).deleteSync();
      await w.core.scans.wait(await w.core.scans.start(nuvem));
    });
    await untilTrue(tester, () => count('offsite').evaluate().isNotEmpty && countText('offsite').startsWith('1 '));
    expect(countText('offsite'), startsWith('1 foto ou vídeo'));
    expect(countText('one'), startsWith('6 fotos e vídeos'));
    await shot(tester, 'a6-apagou-copia-voltou-para-1-lugar');
  }, timeout: const Timeout(Duration(minutes: 4)));
}
