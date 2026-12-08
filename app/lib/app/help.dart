import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fotoatlas_core/fotoatlas_core.dart';

import '../l10n/strings.dart';
import '../widgets/backup_state.dart';
import 'ask.dart';
import 'providers.dart';
import 'shell.dart' show devicesDestination;

/// Ajuda curta de cada tela (botão "?"): o que é, o que dá para fazer e o
/// significado das cores e dos selos (spec §3.1).
class HelpTopic {
  const HelpTopic(this.title, this.what, this.canDo, {this.backupLegend = false, this.extraLegend = const []});
  final String title;
  final String what;
  final List<String> canDo;
  final bool backupLegend;

  /// (ícone, nome, explicação).
  final List<(IconData, String, String)> extraLegend;
}

/// Na ordem dos destinos da navegação lateral.
const helpTopics = [
  HelpTopic('Início', 'Um resumo do que tem e do que não tem backup em todos os seus dispositivos.', [
    'Ver quantas fotos e vídeos estão sem backup (só em 1 lugar).',
    'Ver a saúde do backup: em quantos lugares estão as fotos e se há cópia fora de casa.',
    'Clicar num número (ex.: "sem backup") para ver esses arquivos na Biblioteca, já filtrados.',
    'Acompanhar a conferência do conteúdo e o escaneamento.',
    'Fazer backup para um HD com o assistente: primeiro o HD (HD externo, pendrive ou cartão; o último usado já vem '
        'escolhido), depois de onde vêm as fotos — celular, pastas do computador (Imagens, Downloads, Área de Trabalho), '
        'outros HDs e pendrives. Passo a passo; dá para pausar e continuar. O disco do computador nunca é destino.',
    'Ir direto para os dispositivos ou para a comparação.',
    'Ver avisos de arquivos possivelmente corrompidos e de discos que não são verificados há tempo.',
  ], backupLegend: true),
  HelpTopic(
    'Saúde do backup',
    'Em quantos lugares está cada foto e vídeo e se há cópia fora de casa (a regra 3-2-1: 3 cópias, em 2 tipos de '
        'lugar, 1 fora de casa). Um lugar é um disco (um HD, o disco do PC) ou um celular; duas pastas no mesmo HD '
        'são um lugar só. Esta tela só lê o catálogo: nada é copiado, movido ou apagado.',
    [
      'Ver quantas fotos e vídeos estão só em 1 lugar, em 2, em 3 ou mais, e quantas têm cópia fora de casa.',
      'Clicar num número para ver esses arquivos na Biblioteca, já filtrados.',
      'Marcar onde cada dispositivo fica: em casa, guardado fora de casa ou nuvem ("Onde fica").',
      'Ver "O que o FotoAtlas ainda não sabe": enquanto houver algo para conferir ou escanear, ele não diz que está '
          'tudo seguro.',
      'Ver cada dispositivo, inclusive os desconectados (contam pelo que tinham na última leitura, com a data).',
    ],
    extraLegend: [
      (Icons.error_outline, 'Só em 1 lugar', 'Sem backup: se esse disco ou celular falhar, elas se perdem.'),
      (Icons.looks_two_outlined, 'Em 2 lugares', 'Têm backup, mas tudo fica em casa.'),
      (Icons.check_circle_outline, 'Em 3 ou mais lugares', 'Bem protegidas, mas tudo fica em casa.'),
      (Icons.verified_user_outlined, 'Com cópia fora de casa', 'Pelo menos uma cópia fora de casa ou na nuvem.'),
      (
        Icons.hourglass_top,
        'Ainda conferindo',
        'O conteúdo ainda não foi conferido: não entra em nenhuma conta até terminar.',
      ),
    ],
  ),
  HelpTopic(
    'Biblioteca',
    'Todas as suas fotos e vídeos juntos, na ordem em que foram tirados — de todos os dispositivos ao mesmo tempo. '
        'Conteúdo idêntico em vários lugares aparece uma vez só.',
    [
      'Trocar entre linha do tempo (por dia e momento), grade e lista.',
      'Filtrar por ano, dispositivo, câmera, tipo, situação de backup, horário do dia, momento e muito mais.',
      'Marcar vários itens (clique, Ctrl+clique, Shift+clique, Ctrl+A) e confirmar ou corrigir a hora.',
      'Dar nome a um momento, juntar ou separar momentos (clique com o botão direito no cabeçalho).',
      'Corrigir o relógio de uma câmera que estava com a hora errada (Mais ações).',
      'Clicar num item para ver onde ele está, quando foi tirado e por qual câmera.',
      'Ver a foto e o RAW (ou a Live Photo) como um item só; desagrupar nos detalhes ou agrupar itens marcados.',
    ],
    backupLegend: true,
    extraLegend: [
      (Icons.help_outline, 'hora incerta', 'Não dá para ter certeza da hora (ex.: veio só da data do arquivo).'),
      (Icons.play_arrow, 'vídeo', 'Mostra a duração do vídeo.'),
      (
        Icons.layers_outlined,
        'RAW+JPEG / Agrupado',
        'Vários arquivos da mesma foto: copiar ou reorganizar leva todos.',
      ),
      (Icons.motion_photos_on_outlined, 'Live', 'Live Photo: a foto e o vídeo curto juntos.'),
      (Icons.collections_outlined, 'momento', 'Fotos tiradas perto umas das outras, agrupadas sozinhas.'),
      (Icons.push_pin_outlined, 'momento fixo', 'Você deu nome, juntou ou separou: fica assim nos recálculos.'),
    ],
  ),
  HelpTopic(
    'Dispositivos',
    'Os celulares, HDs, pendrives e pastas que o FotoAtlas conhece. Ele só lê; só move arquivos quando você pede '
        '"Reorganizar" (com prévia, e dá para desfazer). Nada é apagado.',
    [
      'Adicionar um dispositivo (celular, unidade ou pasta).',
      'Escanear tudo ou só algumas pastas, pausar e retomar depois.',
      'Ver o que cada dispositivo tem e quanto disso tem backup.',
      'Reorganizar as pastas de um disco por data ou momento, no próprio disco (celular nunca é reorganizado).',
      'Escolher o disco principal (destino sugerido nas cópias), em "Mais opções".',
      'Verificar a integridade, em "Mais opções": ler tudo de novo e descobrir arquivos estragados (só lê).',
      'Extrair os zips do Google Takeout, em "Mais opções": os zips só são lidos; datas e locais dos .json vão para o catálogo.',
      'Ver o que já pode apagar de um dispositivo e "E se eu apagar…?", em "Mais opções" (só uma lista: nada é apagado).',
      'Marcar onde cada dispositivo fica (em casa, fora de casa ou nuvem), para a saúde do backup.',
    ],
    backupLegend: true,
    extraLegend: [
      (Icons.link, 'Conectado', 'Dá para escanear e conferir agora.'),
      (Icons.link_off, 'Desconectado', 'O FotoAtlas lembra o último escaneamento; nada foi apagado.'),
    ],
  ),
  HelpTopic(
    'Comparar',
    'Responde "o lugar B tem tudo o que está no lugar A?", comparando o conteúdo (não o nome) de cada arquivo.',
    [
      'Montar A e B com pastas, dispositivos inteiros e momentos.',
      'Ver o que falta em B, o que só está em B e o que está nos dois.',
      'Salvar um escopo com nome para usar de novo.',
    ],
  ),
  HelpTopic(
    'Fotos parecidas',
    'Sugestões de fotos diferentes que parecem a mesma: a mesma foto em outro tamanho ou qualidade (como as enviadas '
        'por mensagem), com um pequeno corte ou edição, ou tiradas em sequência. São só sugestões: o FotoAtlas nunca '
        'apaga, move ou altera uma foto, e nunca muda a qualidade de nenhuma.',
    [
      'Ver os grupos sugeridos e escolher em "Mostrar" o que procurar: "Mesma foto (cópias)", "Mesma cena" ou '
          '"Todas, até as duvidosas" (cada botão diz quantos grupos encontra; a linha de baixo explica com um exemplo).',
      'Comparar lado a lado: tamanho, resolução, data, câmera, onde está cada uma e se tem backup; o selo "Maior '
          'qualidade" mostra a de maior resolução (no empate, o maior arquivo).',
      'Dizer "Não são parecidas" (o grupo não volta) ou tirar uma foto do grupo — só no catálogo, com Desfazer.',
      'Marcar fotos e copiá-las para outro lugar pela cópia segura (com prévia).',
      'Pausar ou continuar a análise; ela também espera sozinha as outras tarefas terminarem.',
    ],
    extraLegend: [
      (Icons.filter_none, 'Mesma foto', 'A mesma imagem em outro tamanho, recortada ou reenviada (ex.: WhatsApp).'),
      (Icons.burst_mode_outlined, 'Mesma cena', 'Fotos em sequência, quase iguais: escolha a melhor.'),
      (Icons.help_outline, 'Duvidosa', 'O FotoAtlas não tem certeza; confira com calma.'),
    ],
  ),
  HelpTopic(
    'Limpar repetidos',
    'Arquivos com exatamente o mesmo conteúdo guardados mais de uma vez no mesmo dispositivo. Nada sai sem você ver e '
        'confirmar, e o que sai vai para a Lixeira do Windows (dá para restaurar por lá). Uma cópia de cada sempre fica.',
    [
      'Escolher o dispositivo e ver cada grupo com todas as cópias lado a lado: nome, caminho, pasta, data, tamanho e '
          'resolução.',
      'Abrir a foto no visualizador do Windows ou mostrar o arquivo na pasta.',
      'Escolher qual cópia fica (o FotoAtlas sugere: a da pasta mais organizada ou a mais antiga, você escolhe a '
          'regra) e marcar os grupos para limpar — um por vez ou aceitando todas as sugestões.',
      'Ver a prévia (o que vai para a Lixeira, quantos e quanto espaço libera) e confirmar.',
      'Na hora, o FotoAtlas confere o conteúdo de novo; se algo mudou, aquele grupo fica como está e você é avisado.',
      'Acompanhar em Tarefas e exportar o relatório (o que saiu e qual cópia ficou).',
    ],
    extraLegend: [
      (Icons.check_circle_outline, 'Fica', 'A cópia que continua onde está.'),
      (Icons.delete_outline, 'Vai para a Lixeira', 'Só nos grupos que você marcou, depois da sua confirmação.'),
    ],
  ),
  HelpTopic(
    'Tarefas',
    'Cópias, reorganizações, limpezas e verificações em andamento e o histórico de tudo o que o FotoAtlas gravou, '
        'moveu ou mandou para a Lixeira.',
    [
      'Acompanhar, pausar, continuar ou cancelar uma cópia (o que já foi copiado fica).',
      'Decidir o que fazer quando um nome já existe no destino.',
      'Tentar de novo os arquivos que não foram copiados e exportar o relatório.',
      'Desfazer uma reorganização (mesmo depois de fechar o app); arquivo que mudou só volta se você confirmar.',
      'Ver e remover, uma a uma, as pastas que ficaram vazias (nunca automaticamente).',
      'Acompanhar as verificações de integridade (pausar, continuar) e ver os arquivos verificados.',
      'Restaurar um arquivo possivelmente corrompido a partir de outra cópia conferida (com prévia; o danificado '
          'nunca é substituído).',
    ],
    extraLegend: [
      (Icons.verified_outlined, 'Inalterado', 'Lido de novo: o conteúdo continua igual ao conferido antes.'),
      (Icons.edit_outlined, 'Alterado', 'O conteúdo e a data mudaram: alguém editou o arquivo.'),
      (
        Icons.report_outlined,
        'Possivelmente corrompido',
        'O conteúdo mudou, mas a data não: sinal de dano no disco. Restaure de outra cópia.',
      ),
    ],
  ),
  HelpTopic('Configurações', 'Ajustes do FotoAtlas. Nada aqui mexe nos seus arquivos.', [
    'Fazer backup do catálogo (o que o FotoAtlas sabe sobre seus arquivos).',
    'Escolher o intervalo dos momentos, o fuso e de onde tirar a data.',
    'Desfazer correções de relógio.',
    'Ligar ou desligar a verificação periódica e escolher de quanto em quanto tempo (celulares nunca entram).',
    'Ligar ou desligar o aviso de versão nova (uma consulta por dia ao GitHub, sem enviar nada seu) e procurar uma versão nova na hora. "Atualizar agora" baixa a versão oficial, confere e só instala depois da sua confirmação.',
  ]),
];

class HelpDialog extends ConsumerWidget {
  const HelpDialog({super.key, required this.topic});
  final HelpTopic topic;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return AlertDialog(
      key: const ValueKey('help-dialog'),
      title: Text('Ajuda: ${topic.title}'),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const AskPanel(),
              const Divider(height: 32),
              Text(topic.what),
              const SizedBox(height: 12),
              Text('O que dá para fazer', style: theme.textTheme.titleSmall),
              for (final c in topic.canDo)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('•  '),
                      Expanded(child: Text(c)),
                    ],
                  ),
                ),
              if (topic.backupLegend || topic.extraLegend.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text('Cores e selos', style: theme.textTheme.titleSmall),
                const SizedBox(height: 4),
              ],
              if (topic.backupLegend)
                for (final s in const [
                  BackupState.single,
                  BackupState.verified,
                  BackupState.independent,
                  BackupState.probable,
                  BackupState.unknown,
                  BackupState.corrupt,
                ])
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(width: 240, child: BackupStateBadge(s)),
                        Expanded(child: Text(backupStateHint(s), style: theme.textTheme.bodySmall)),
                      ],
                    ),
                  ),
              for (final (icon, name, text) in topic.extraLegend)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 240,
                        child: Row(
                          children: [
                            Icon(icon, size: 16),
                            const SizedBox(width: 4),
                            Flexible(child: Text(name)),
                          ],
                        ),
                      ),
                      Expanded(child: Text(text, style: theme.textTheme.bodySmall)),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          key: const ValueKey('help-promises'),
          onPressed: () {
            final host = Navigator.of(context).context;
            Navigator.pop(context);
            showPromises(host);
          },
          child: const Text('O que o FotoAtlas faz (e o que nunca faz)'),
        ),
        TextButton(
          key: const ValueKey('reopen-guide'),
          onPressed: () {
            Navigator.pop(context);
            showFirstRunGuide(context, ref);
          },
          child: const Text('Ver o guia de primeiros passos'),
        ),
        FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Entendi')),
      ],
    );
  }
}

class _Step {
  const _Step(this.icon, this.title, this.text, this.destination);
  final IconData icon;
  final String title;
  final String text;

  /// Destino da navegação ligado ao passo.
  final int destination;
}

const _steps = [
  _Step(
    Icons.add_circle_outline,
    '1. Adicione um dispositivo',
    'Em "Dispositivos", toque em "Adicionar dispositivo" e escolha o celular, o HD, o pendrive ou uma pasta. '
        'O FotoAtlas só lê: nada é apagado, movido ou alterado.',
    2,
  ),
  _Step(
    Icons.search,
    '2. Escaneie',
    'Toque em "Escanear" (tudo ou só algumas pastas). Depois, o FotoAtlas confere o conteúdo de cada arquivo '
        'sozinho, em segundo plano. Dá para pausar e continuar quando quiser.',
    2,
  ),
  _Step(
    Icons.error_outline,
    '3. Veja o que não tem backup',
    'No "Início" e na "Biblioteca", o selo vermelho "Sem backup (só em 1 lugar)" mostra o que se perde se aquele '
        'dispositivo falhar. Na Biblioteca, filtre por "Situação de backup".',
    0,
  ),
  _Step(
    Icons.compare_arrows,
    '4. Compare',
    'Em "Comparar", escolha o lugar A (ex.: o celular) e o lugar B (ex.: o HD de backup) para saber se B já tem '
        'tudo o que está em A — e a lista do que falta.',
    3,
  ),
];

/// Guia de primeiros passos (spec §3.3): pode ser pulado e reaberto pelo "?".
Future<void> showFirstRunGuide(BuildContext context, WidgetRef ref) async {
  // Lidos antes de esperar: quem chama pode ser um diálogo que já está fechando.
  final backend = ref.read(backendProvider);
  final navigation = ref.read(navigationIndexProvider.notifier);
  final navigator = Navigator.of(context);
  final destination = await showDialog<int>(
    context: navigator.context,
    barrierDismissible: false,
    builder: (_) => const _FirstRunGuide(),
  );
  await backend.setFirstRunGuideDone();
  if (destination != null) navigation.select(destination);
}

class _FirstRunGuide extends StatefulWidget {
  const _FirstRunGuide();

  @override
  State<_FirstRunGuide> createState() => _FirstRunGuideState();
}

class _FirstRunGuideState extends State<_FirstRunGuide> {
  int _page = 0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final step = _steps[_page];
    final last = _page == _steps.length - 1;
    return AlertDialog(
      key: const ValueKey('first-run-guide'),
      title: const Text('Bem-vindo ao FotoAtlas'),
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Ele mostra onde estão suas fotos e vídeos e o que ainda não tem backup — sem mexer em nada.',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Icon(step.icon, size: 40, color: theme.colorScheme.primary),
                const SizedBox(width: 12),
                Expanded(child: Text(step.title, style: theme.textTheme.titleMedium)),
              ],
            ),
            const SizedBox(height: 8),
            Text(step.text, key: ValueKey('guide-step-$_page')),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < _steps.length; i++)
                  Container(
                    width: 8,
                    height: 8,
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: i == _page ? theme.colorScheme.primary : theme.colorScheme.outlineVariant,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Dá para rever este guia a qualquer momento pelo botão "?" no canto da tela.',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const ValueKey('guide-skip'),
          onPressed: () => Navigator.pop(context),
          child: const Text('Pular'),
        ),
        if (_page > 0) TextButton(onPressed: () => setState(() => _page--), child: const Text('Voltar')),
        FilledButton(
          key: const ValueKey('guide-next'),
          onPressed: () => last ? Navigator.pop(context, devicesDestination) : setState(() => _page++),
          child: Text(last ? 'Começar: adicionar dispositivo' : 'Avançar'),
        ),
      ],
    );
  }
}
