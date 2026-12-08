import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fotoatlas/app/ask.dart';
import 'package:fotoatlas/app/providers.dart';
import 'package:fotoatlas/app/shell.dart';
import 'package:fotoatlas/app/theme.dart';

import 'support/fake_backend.dart';

Widget _app(FakeBackend backend) => ProviderScope(
  overrides: [backendProvider.overrideWithValue(backend)],
  child: MaterialApp(theme: AppTheme.light(), home: const AppShell()),
);

void main() {
  test('as perguntas de exemplo têm a resposta certa em primeiro lugar', () {
    for (final (q, id) in [
      ('como faço backup do celular?', 'backup'),
      ('minhas fotos estão seguras?', 'saude'),
      ('quero ser avisado de fotos novas em Downloads', 'pasta-entrada'),
      ('como o FotoAtlas me lembra de fazer backup?', 'lembretes'),
      ('o que já posso apagar do celular?', 'o-que-apagar'),
      ('e se eu apagar esta pasta?', 'e-se-apagar'),
      ('como faço uma segunda cópia em outro HD?', 'segunda-copia'),
      ('copiar um HD para outro HD', 'segunda-copia'),
      ('em quantos lugares estão minhas fotos?', 'saude'),
      ('o que é a regra 3-2-1?', 'regra-321'),
      ('o que é guardado fora de casa?', 'fora-de-casa'),
      ('como marco uma pasta como nuvem?', 'fora-de-casa'),
      ('como faço backup de uma pasta do PC?', 'backup'),
      ('backup do pendrive para o HD', 'backup'),
      ('posso usar uma pasta que está no mesmo HD?', 'backup-mesmo-hd'),
      ('por que o disco C não aparece como destino do backup?', 'backup-disco-do-pc'),
      ('backup da pasta Downloads', 'backup'),
      ('o app apaga alguma coisa?', 'apaga'),
      ('o que é cópia conferida?', 'copia-conferida'),
      ('por que meu resultado está incompleto?', 'incompleto'),
      ('como desfazer uma reorganização?', 'desfazer-reorg'),
      ('quero liberar espaço com fotos duplicadas', 'repetidos'),
      ('manda minhas fotos pra internet?', 'internet'),
      ('Google Fotos', 'google'),
    ]) {
      expect(searchAnswers(q).first.id, id, reason: q);
    }
    // Perguntas comuns: a resposta mais específica vem em 1º lugar (a palavra
    // rara pesa mais que "fotos" ou "apagar", que aparecem em quase todas).
    for (final (q, id) in [
      ('como apago fotos repetidas?', 'repetidos'),
      ('como excluir fotos duplicadas?', 'repetidos'),
      ('apagar as fotos iguais', 'repetidos'),
      ('tenho a mesma foto duas vezes no HD', 'repetidos'),
      ('vai apagar minhas fotos?', 'apaga'),
      ('o FotoAtlas exclui alguma coisa sozinho?', 'apaga'),
      ('o celular não aparece', 'celular-nao-aparece'),
      ('como passar as fotos do celular para o HD?', 'backup'),
      ('quais fotos estão sem backup?', 'sem-backup'),
      ('como acho fotos parecidas?', 'parecidas'),
      ('o que é mesma cena?', 'parecidas'),
      ('a data da foto está errada', 'datas'),
      ('como organizar as pastas do HD por ano?', 'organizar'),
      ('posso fechar o programa durante a cópia?', 'pausar'),
      ('diminui a qualidade das fotos?', 'qualidade'),
      ('o HD tem tudo o que está no outro?', 'comparar'),
      ('o que é o catálogo?', 'catalogo'),
      ('como adicionar um pendrive?', 'adicionar'),
      ('trazer as fotos do Google', 'google'),
      ('arquivo possivelmente corrompido', 'corrompido'),
      // Fase 10.6: pastas quase iguais não passam na frente do Limpar repetidos.
      ('tenho duas pastas quase iguais', 'pastas-parecidas'),
      ('como juntar duas pastas?', 'pastas-parecidas'),
      ('a mesma pasta copiada duas vezes no HD', 'pastas-parecidas'),
      ('mesclar pastas do pendrive', 'pastas-parecidas'),
    ]) {
      expect(searchAnswers(q).first.id, id, reason: q);
    }
    expect(searchAnswers('   '), isEmpty);
    expect(searchAnswers('xyzw qwerty'), isEmpty);
    expect(normalizeAsk('Cópia CONFERIDA, ação'), 'copia conferida, acao');
    // Cada resposta tem uma ação e ids únicos.
    expect(askAnswers.map((a) => a.id).toSet(), hasLength(askAnswers.length));
  });

  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized().platformDispatcher.views.first
      ..physicalSize = const Size(1400, 1000)
      ..devicePixelRatio = 1;
  });

  testWidgets('"?" de cada tela: Pergunte ao FotoAtlas responde e leva à tela certa; página do que nunca faz', (
    tester,
  ) async {
    await tester.pumpWidget(_app(FakeBackend()));
    await tester.pumpAndSettle();
    Future<void> ask(String q) async {
      await tester.tap(find.byKey(const ValueKey('help-button')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('ask-field')), q);
      await tester.pumpAndSettle();
    }

    // "Como desfazer uma reorganização?" → Tarefas.
    await ask('como desfazer uma reorganização?');
    expect(find.text('Como desfazer uma reorganização?'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('ask-go-desfazer-reorg')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('help-dialog')), findsNothing);
    final container = ProviderScope.containerOf(tester.element(find.byType(AppShell)));
    expect(container.read(navigationIndexProvider), tasksDestination);

    // Sem resposta: diz e sugere palavras.
    await ask('xyzw');
    expect(find.byKey(const ValueKey('ask-none')), findsOneWidget);
    await tester.tap(find.text('Entendi'));
    await tester.pumpAndSettle();

    // "O app apaga alguma coisa?" → a página do que o FotoAtlas nunca faz.
    await ask('o app apaga alguma coisa?');
    await tester.tap(find.byKey(const ValueKey('ask-go-apaga')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('promises')), findsOneWidget);
    expect(
      find.text(
        'Nunca apaga nada sozinho, e nunca apaga nada de onde as fotos vêm (celular, pasta, HD, pendrive ou cartão).',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Fechar'));
    await tester.pumpAndSettle();

    // A mesma página pelo botão do "?".
    await tester.tap(find.byKey(const ValueKey('help-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('help-promises')));
    await tester.pumpAndSettle();
    expect(find.text('O que o FotoAtlas faz (e o que nunca faz)'), findsOneWidget);
    await tester.tap(find.text('Fechar'));
    await tester.pumpAndSettle();

    // "Como faço backup do celular?" → o assistente.
    await ask('como faço backup do celular?');
    await tester.tap(find.byKey(const ValueKey('ask-go-backup')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('backup')), findsOneWidget);
    expect(find.text('Passo 1 de 7: Para qual HD vai o backup?'), findsOneWidget);
  });
}
