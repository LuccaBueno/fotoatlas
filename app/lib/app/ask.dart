import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/backup/backup_wizard.dart';
import 'providers.dart';
import 'shell.dart';

/// Para onde a resposta leva.
enum AskAction {
  backup('Fazer backup para um HD'),
  mirror('Copiar um HD para outro HD'),
  home('Abrir o Início'),
  health('Abrir a Saúde do backup'),
  library('Abrir a Biblioteca'),
  devices('Abrir Dispositivos'),
  compare('Abrir Comparar'),
  similar('Abrir Parecidas'),
  dedupe('Abrir Limpar repetidos'),
  tasks('Abrir Tarefas'),
  settings('Abrir Configurações'),
  promises('Ver o que o FotoAtlas faz (e o que nunca faz)');

  const AskAction(this.label);
  final String label;
}

/// Uma pergunta da base embutida (offline: nada sai do computador).
class AskAnswer {
  const AskAnswer(this.id, this.question, this.answer, this.keywords, this.action);
  final String id;
  final String question;
  final String answer;

  /// Outras palavras que as pessoas usam para perguntar isso.
  final List<String> keywords;
  final AskAction action;
}

const askAnswers = [
  AskAnswer(
    'backup',
    'Como faço backup para um HD (do celular, de uma pasta do PC, de outro HD…)?',
    'No Início, clique em "Fazer backup para um HD". Primeiro escolha para qual HD vai o backup (HD externo, '
        'pendrive ou cartão; o último usado já vem escolhido). Depois escolha de onde vêm as fotos — celular, pastas '
        'do computador (Imagens, Downloads, Área de Trabalho ou outra), outros HDs e pendrives —, uma ou mais. O '
        'assistente conhece o HD inteiro, lê as origens, compara pelo conteúdo e copia só o que ainda não está no HD, '
        'conferindo cada cópia. Dá para pausar e continuar depois. Nada é apagado da origem.',
    [
      'backup',
      'celular',
      'copiar',
      'telefone',
      'iphone',
      'android',
      'salvar',
      'passar',
      'fotos do celular',
      'pasta do pc',
      'computador',
      'imagens',
      'pictures',
      'mais de uma origem',
      'guardar no hd',
      'pendrive',
      'cartao',
      'hd externo',
      'downloads',
      'area de trabalho',
      'desktop',
    ],
    AskAction.backup,
  ),
  AskAnswer(
    'backup-mesmo-hd',
    'Posso fazer backup de uma pasta que já está no HD de destino?',
    'Não: a origem nunca pode ser o mesmo lugar do destino. Uma cópia no mesmo HD não protege as fotos se o HD falhar. '
        'Em "De onde vêm as fotos?", o HD escolhido nem aparece, e uma pasta que fica dentro dele aparece em cinza, '
        'com o motivo ("Fica dentro do HD do backup"). Escolha outra origem ou volte e escolha outro HD.',
    ['mesmo hd', 'mesmo disco', 'dentro do hd', 'origem e destino', 'mesmo lugar', 'cinza'],
    AskAction.backup,
  ),
  AskAnswer(
    'backup-disco-do-pc',
    'Por que o disco do computador (C:) não aparece como destino do backup?',
    'Porque um backup precisa ficar fora do computador: se o disco dele falhar, leva as fotos e o backup juntos. Em '
        '"Para qual HD vai o backup?" aparecem os HDs externos, pendrives e cartões (e pastas que já receberam uma '
        'cópia); outro disco interno ou uma pasta cadastrada ficam em "Outros lugares (avançado)". Como origem, o '
        'disco inteiro do computador fica em "Avançado", porque vai ler o disco todo: prefira uma pasta, como Imagens.',
    ['disco c', 'disco do computador', 'este computador', 'disco do windows', 'avancado', 'c:'],
    AskAction.backup,
  ),
  AskAnswer(
    'apaga',
    'O app apaga alguma coisa?',
    'Não sozinho. Escanear, comparar e conferir só leem. Copiar nunca sobrescreve nada. A única remoção é "Limpar '
        'repetidos", que só manda cópias repetidas para a Lixeira do Windows depois de você ver a lista e confirmar — e '
        'sempre fica uma cópia. Num backup, nada é apagado da origem, e apagar o catálogo não apaga nenhuma foto.',
    ['apagar', 'excluir', 'deletar', 'remover', 'perder', 'seguro', 'lixeira', 'some', 'sumir'],
    AskAction.promises,
  ),
  AskAnswer(
    'copia-conferida',
    'O que é "cópia conferida"?',
    'É quando o FotoAtlas leu os dois arquivos inteiros e confirmou que o conteúdo é idêntico, byte a byte (pelo '
        'SHA-256). Nome igual não basta: só conta como cópia o que foi conferido. "Backup em outro disco" é melhor ainda: '
        'a cópia conferida está num disco físico diferente.',
    ['conferida', 'conferido', 'verificada', 'cópia', 'igual', 'idêntica', 'hash', 'sha'],
    AskAction.home,
  ),
  AskAnswer(
    'incompleto',
    'Por que meu resultado está incompleto?',
    'Porque ainda há arquivos cujo conteúdo não foi conferido (a conferência está rodando ou o dispositivo está '
        'desconectado) ou pastas que não puderam ser lidas. Enquanto isso o FotoAtlas nunca diz "100%". Conecte o '
        'dispositivo e espere a conferência terminar (ou use "Conferir agora" na Comparar).',
    ['incompleto', 'resultado', 'comparação', 'faltam conferir', '100%', 'conferindo', 'pendente'],
    AskAction.compare,
  ),
  AskAnswer(
    'desfazer-reorg',
    'Como desfazer uma reorganização?',
    'Em Tarefas, no cartão da reorganização, clique em "Desfazer". Os arquivos voltam para os lugares de antes, mesmo '
        'depois de fechar o app. Se um arquivo mudou desde então, ele só volta se você confirmar.',
    ['desfazer', 'reorganização', 'reorganizar', 'voltar', 'pastas', 'mover de volta'],
    AskAction.tasks,
  ),
  AskAnswer(
    'sem-backup',
    'Quais fotos estão sem backup?',
    'No Início e no cartão de cada dispositivo, clique no número "sem backup (só em 1 lugar)": a Biblioteca abre só '
        'com essas fotos e vídeos. Para guardar uma cópia, marque-as e use "Copiar para…".',
    ['sem backup', 'só em 1 lugar', 'uma cópia', 'faltam', 'proteger', 'risco'],
    AskAction.home,
  ),
  AskAnswer(
    'comparar',
    'Como sei se o HD tem tudo o que está no outro?',
    'Em Comparar, escolha o lado A (o que você quer garantir) e o lado B (onde deveria estar). O FotoAtlas compara pelo '
        'conteúdo — nomes e pastas não importam — e diz "Sim, 100%" ou quantos arquivos faltam, com a lista.',
    ['comparar', 'tem tudo', 'falta', 'diferença', 'hd', 'disco', 'dois'],
    AskAction.compare,
  ),
  AskAnswer(
    'repetidos',
    'Como liberar espaço com fotos repetidas?',
    'Em Limpar repetidos aparecem os arquivos com o mesmo conteúdo guardados mais de uma vez no mesmo dispositivo. Você '
        'escolhe qual cópia fica, vê a prévia e confirma; as outras vão para a Lixeira do Windows.',
    [
      'repetidas',
      'repetidos',
      'duplicadas',
      'duplicatas',
      'espaço',
      'liberar',
      'limpar',
      'iguais',
      'apagar',
      'excluir',
      'apagar repetidas',
      'excluir repetidas',
      'apagar duplicadas',
      'apagar iguais',
      'mesma foto duas vezes',
    ],
    AskAction.dedupe,
  ),
  AskAnswer(
    'parecidas',
    'E fotos parecidas, mas não iguais?',
    'Em Parecidas o FotoAtlas sugere fotos que parecem a mesma. Em "Mostrar", escolha "Mesma foto (cópias)" (a mesma '
        'imagem em outro tamanho, recortada ou reenviada, ex.: pelo WhatsApp), "Mesma cena" (também fotos em sequência, '
        'quase iguais, para escolher a melhor) ou "Todas, até as duvidosas" (inclui as que o app não tem certeza). '
        'Em "Comparar lado a lado", o selo "Maior qualidade" mostra a de maior resolução. São só sugestões: nada é '
        'apagado nem alterado.',
    [
      'parecidas',
      'semelhantes',
      'whatsapp',
      'redimensionada',
      'rajada',
      'quase iguais',
      'mesma cena',
      'mesma foto',
      'sequencia',
      'melhor foto',
      'duvidosas',
      'maior qualidade',
    ],
    AskAction.similar,
  ),
  AskAnswer(
    'adicionar',
    'Como adiciono um HD, pendrive, pasta ou celular?',
    'Em Dispositivos, clique em "Adicionar dispositivo": aparecem os celulares e as unidades conectados e a opção '
        '"Escolher uma pasta…". Depois clique em "Escanear". Cadastrar só grava no catálogo.',
    ['adicionar', 'cadastrar', 'novo', 'pendrive', 'pasta', 'hd', 'cartão', 'conectar'],
    AskAction.devices,
  ),
  AskAnswer(
    'celular-nao-aparece',
    'O celular não aparece. O que faço?',
    'Conecte pelo cabo USB e desbloqueie a tela. No Android, escolha "Transferência de arquivos" na notificação do USB; '
        'no iPhone, toque em "Confiar neste computador". Depois abra Dispositivos › Adicionar dispositivo.',
    ['não aparece', 'celular', 'iphone', 'android', 'usb', 'bloqueado', 'confiar', 'permitir'],
    AskAction.devices,
  ),
  AskAnswer(
    'qualidade',
    'O FotoAtlas muda a qualidade das fotos?',
    'Nunca. Ele não recomprime, não redimensiona e não altera os pixels. No máximo, quando você pede, muda o nome ou a '
        'pasta. Datas corrigidas ficam só no catálogo; o arquivo continua igual.',
    ['qualidade', 'comprimir', 'resolução', 'alterar', 'editar', 'pixels', 'estragar'],
    AskAction.promises,
  ),
  AskAnswer(
    'internet',
    'O FotoAtlas manda minhas fotos para a internet?',
    'Não. Tudo funciona sem internet e nenhuma foto, nome de arquivo ou catálogo sai do computador. Só a consulta de '
        'versão nova e, se você ligar, o mapa online usam a internet — e nenhum dos dois envia suas fotos.',
    ['internet', 'nuvem', 'enviar', 'privacidade', 'online', 'dados', 'offline'],
    AskAction.promises,
  ),
  AskAnswer(
    'datas',
    'A data de uma foto está errada. Como corrijo?',
    'Na Biblioteca, abra a foto e use "Corrigir a hora", ou corrija o relógio de uma câmera inteira em Configurações › '
        'Datas. A correção fica só no catálogo: o arquivo não muda.',
    ['data', 'hora', 'errada', 'corrigir', 'relógio', 'fuso'],
    AskAction.library,
  ),
  AskAnswer(
    'organizar',
    'Como organizo as pastas de um HD?',
    'Em Dispositivos, no cartão do HD, clique em "Reorganizar…": escolha o modelo (por ano e mês, por momento…), veja a '
        'prévia "antes e depois" e confirme. Move dentro do mesmo disco, sem copiar, e dá para desfazer.',
    ['organizar', 'reorganizar', 'pastas', 'ordem', 'ano', 'mês', 'bagunça'],
    AskAction.devices,
  ),
  AskAnswer(
    'corrompido',
    'O que é "possivelmente corrompido"?',
    'O conteúdo de um arquivo mudou, mas a data de modificação não — sinal de dano no disco. Ele deixa de contar como '
        'cópia. Em Tarefas, "Ver e restaurar" mostra as outras cópias conferidas para restaurar (o danificado nunca é '
        'substituído).',
    ['corrompido', 'danificado', 'estragado', 'integridade', 'verificação', 'restaurar'],
    AskAction.tasks,
  ),
  AskAnswer(
    'pausar',
    'Posso fechar o app no meio de uma cópia?',
    'Pode. Tudo o que o FotoAtlas grava passa por um diário: ao abrir de novo, ele confere no disco o que já foi feito e '
        'continua de onde parou, sem perder nem duplicar nada. Em Tarefas dá para pausar e continuar.',
    ['fechar', 'pausar', 'interromper', 'desligar', 'continuar', 'meio', 'queda de energia'],
    AskAction.tasks,
  ),
  AskAnswer(
    'catalogo',
    'O que é o catálogo? Ele guarda minhas fotos?',
    'O catálogo é o que o FotoAtlas sabe sobre os seus arquivos (onde estão, datas, conferências). Ele não guarda as '
        'fotos: apagar ou reconstruir o catálogo nunca apaga nenhuma foto. Faça backup dele em Configurações.',
    ['catálogo', 'banco', 'guarda', 'onde fica', 'backup do catálogo'],
    AskAction.settings,
  ),
  AskAnswer(
    'google',
    'Como trago as fotos do Google Fotos?',
    'Baixe pelo Google Takeout, cadastre a pasta extraída (ou a pasta com os .zip) em Dispositivos e escaneie. As datas '
        'e os locais dos .json entram só no catálogo; para os .zip, use "Extrair zip do Google Takeout…" no cartão.',
    ['google', 'takeout', 'google fotos', 'json', 'zip'],
    AskAction.devices,
  ),
  AskAnswer(
    'segunda-copia',
    'Como faço uma segunda cópia, de um HD para outro HD?',
    'No Início, clique em "Copiar um HD para outro HD" (ou, no assistente "Fazer backup para um HD", escolha "Copiar '
        'um HD para outro HD (2ª cópia)"). Escolha o HD de origem (inteiro ou algumas pastas dele) e o outro HD. O '
        'FotoAtlas compara pelo conteúdo e copia só o que falta, com as mesmas pastas, conferindo cada cópia. Ele nunca '
        'apaga nem substitui nada no HD de destino, e não aceita origem e destino no mesmo disco físico. No fim, dá '
        'para marcar o HD como guardado fora de casa.',
    [
      'segunda copia',
      '2a copia',
      'outro hd',
      'hd para outro hd',
      'copiar um hd',
      'espelhar',
      'espelho',
      'clonar',
      'duplicar hd',
      'mesmas pastas',
    ],
    AskAction.mirror,
  ),
  AskAnswer(
    'o-que-apagar',
    'O que já pode sair do celular (ou de uma pasta, pendrive ou cartão) porque já tem cópia?',
    'Em Dispositivos, no cartão do celular (ou de qualquer origem), abra "Mais opções" › "O que já posso apagar daqui?". '
        'A lista mostra, por mês e por pasta, o que já tem cópia conferida em 2 lugares além da origem (um deles num HD), '
        'vista nos últimos 30 dias — dá para mudar os dois números. "Ainda não" diz o motivo de cada um, e "Confirme as '
        'cópias" mostra o que tem cópia antiga. Exporte a lista em CSV. O FotoAtlas nunca remove nada: quem remove é você, '
        'por fora (no celular, a lixeira costuma guardar por 30 dias).',
    [
      'apagar',
      'liberar espaco',
      'pode apagar',
      'ja posso apagar',
      'espaco no celular',
      'celular cheio',
      'excluir',
      'deletar',
    ],
    AskAction.devices,
  ),
  AskAnswer(
    'e-se-apagar',
    'E se eu apagar esta pasta (ou este dispositivo)? O que se perde?',
    'Em Dispositivos, "Mais opções" › "E se eu apagar este dispositivo inteiro?" (ou, na lista "O que já posso apagar", o '
        'botão no fim). O FotoAtlas simula, sem mexer em nada: quantas fotos e vídeos se perderiam (só existem ali) e '
        'quantos ficariam em um lugar só.',
    ['e se eu apagar', 'se eu apagar', 'se perde', 'simular', 'o que acontece se apagar', 'formatar'],
    AskAction.devices,
  ),
  AskAnswer(
    'lembretes',
    'Como faço para o FotoAtlas me lembrar de fazer backup?',
    'Os lembretes já vêm ligados: quando o último backup de um dispositivo fica com mais de 30 dias (ou o celular não é '
        'lido há 30 dias), aparece um aviso no Início com "Fazer backup agora" e "Lembrar em 7 dias". Para o HD guardado '
        'fora de casa, o aviso vem com 90 dias e diz quantas fotos não estão nele. Em Configurações › Lembretes dá para '
        'mudar o prazo de cada dispositivo ou desligar. Nunca abre janela nem notificação do Windows.',
    ['lembrete', 'lembrar', 'me lembra', 'avisar backup', 'esqueco', 'esquecer de fazer backup', 'rodizio'],
    AskAction.settings,
  ),
  AskAnswer(
    'pasta-entrada',
    'Como ser avisado quando chegarem fotos novas em Downloads (ou outra pasta)?',
    'Em Dispositivos, no cartão da pasta (cadastre-a antes, se precisar), abra "Mais opções" › "Avisar quando chegarem '
        'fotos novas (pasta de entrada)". Com o FotoAtlas aberto, ele relê a pasta ao abrir, a cada 30 minutos e quando '
        'o Windows avisar que ela mudou, e mostra no Início quantas fotos novas chegaram e quantas estão sem backup, com '
        '"Fazer backup" e "Dispensar". Nada é copiado sozinho, e arquivos ainda baixando são ignorados. Celular não pode '
        'ser pasta de entrada: para ele valem os lembretes.',
    [
      'pasta de entrada',
      'fotos novas',
      'avisar fotos',
      'downloads',
      'vigiar pasta',
      'monitorar pasta',
      'whatsapp do pc',
    ],
    AskAction.devices,
  ),
  AskAnswer(
    'saude',
    'Minhas fotos estão seguras? Em quantos lugares elas estão?',
    'Abra "Saúde do backup" no menu lateral (ou o cartão no Início). Ele mostra quantas fotos e vídeos estão só em 1 '
        'lugar (sem backup), em 2, em 3 ou mais, e quantos têm cópia fora de casa. Um lugar é um disco (um HD, o disco '
        'do PC) ou um celular: duas pastas no mesmo HD são um lugar só. Clique num número para ver os arquivos. '
        'Enquanto houver arquivo sem conferir ou dispositivo sem escanear, o FotoAtlas não diz que está tudo seguro.',
    [
      'seguras',
      'seguro',
      'segura',
      'protegidas',
      'saude',
      'lugares',
      'quantos lugares',
      'quantas copias',
      'estao seguras',
      'perder fotos',
      'perder minhas fotos',
    ],
    AskAction.health,
  ),
  AskAnswer(
    'regra-321',
    'O que é a regra 3-2-1?',
    'É o conselho clássico de backup: 3 cópias de cada foto, em 2 tipos de lugar diferentes, e 1 delas fora de casa. '
        'Na "Saúde do backup", "Em 3 ou mais lugares" com "Com cópia fora de casa" é a regra completa. Para ter a '
        'cópia fora de casa, copie para um HD que fica guardado em outro lugar (ou uma pasta de nuvem) e marque-o em '
        '"Onde fica".',
    ['321', '3-2-1', 'regra', 'tres copias', '3 copias'],
    AskAction.health,
  ),
  AskAnswer(
    'fora-de-casa',
    'O que é "guardado fora de casa" e "nuvem" em "Onde fica"?',
    'Em Dispositivos (ou na Saúde do backup), cada dispositivo tem "Onde fica": Em casa (padrão), Guardado fora de '
        'casa (ex.: um HD na casa de um parente ou no trabalho) ou Nuvem (uma pasta sincronizada, como o OneDrive). '
        'É só uma marcação no catálogo: o FotoAtlas não acessa a internet nem muda nada no dispositivo. Uma cópia fora '
        'de casa protege as fotos de um incêndio ou de um roubo.',
    ['fora de casa', 'guardado fora', 'nuvem', 'onedrive', 'onde fica', 'outro lugar', 'casa de parente'],
    AskAction.health,
  ),
  // Só frases e palavras próprias (juntar, mesclar): "iguais" e "duas" soltas
  // continuam levando ao Limpar repetidos.
  AskAnswer(
    'pastas-parecidas',
    'Como juntar pastas parecidas (a mesma pasta copiada mais de uma vez)?',
    'Em Dispositivos, no cartão do HD, pendrive ou pasta, abra "Mais opções" › "Pastas parecidas e juntar…". O '
        'FotoAtlas mostra pares de pastas do mesmo dispositivo com muito conteúdo em comum. Ao escolher um par, a prévia '
        'diz o que só existe na pasta que sai (vai para a pasta que fica) e o que é repetido, com quantidades e tamanhos; '
        'dá para exportar em CSV. São dois passos separados: primeiro mover os únicos (conferidos pelo conteúdo e com '
        'Desfazer em Tarefas) e, só depois, numa tela própria, mandar os repetidos para a Lixeira do Windows. Nunca sai a '
        'última cópia, e celular nunca entra.',
    [
      'juntar',
      'mesclar',
      'unificar',
      'juntar pastas',
      'unir pastas',
      'pastas parecidas',
      'pastas quase iguais',
      'duas pastas quase iguais',
      'duas pastas',
      'mesclar pastas',
      'pastas iguais',
      'pasta duplicada',
      'pasta copiada',
      'mesma pasta',
    ],
    AskAction.devices,
  ),
];

/// Tira acentos e deixa minúsculo ("Cópia" → "copia").
String normalizeAsk(String s) {
  const from = 'áàâãäéèêëíìîïóòôõöúùûüçñ';
  const to = 'aaaaaeeeeiiiiooooouuuucn';
  final lower = s.toLowerCase();
  final out = StringBuffer();
  for (final ch in lower.split('')) {
    final i = from.indexOf(ch);
    out.write(i < 0 ? ch : to[i]);
  }
  return out.toString();
}

const _stopwords = {
  'a',
  'o',
  'as',
  'os',
  'de',
  'do',
  'da',
  'dos',
  'das',
  'e',
  'em',
  'no',
  'na',
  'nos',
  'nas',
  'um',
  'uma',
  'que',
  'como',
  'faco',
  'fazer',
  'eu',
  'meu',
  'minha',
  'meus',
  'minhas',
  'por',
  'para',
  'pra',
  'com',
  'se',
  'ao',
  'qual',
  'quais',
  'onde',
  'isso',
  'esta',
  'estao',
  'tem',
  'app',
  'fotoatlas',
  'alguma',
  'coisa',
  'posso',
  'ser',
};

List<String> _words(String s) =>
    normalizeAsk(s).split(RegExp('[^a-z0-9%]+')).where((w) => w.length > 1 && !_stopwords.contains(w)).toList();

/// As respostas que combinam com [query], da mais para a menos provável
/// (no máximo [limit]). Busca simples por palavras, sem internet.
List<AskAnswer> searchAnswers(String query, {int limit = 3}) {
  final words = _words(query);
  if (words.isEmpty) return const [];
  final q = normalizeAsk(query);
  // Pontos de cada palavra em cada resposta: pergunta e palavras-chave valem
  // mais que o texto da resposta.
  final points = <List<int>>[];
  for (final a in _indexed) {
    points.add([
      for (final w in words)
        (a.question.any((x) => x.startsWith(_stem(w))) ? 3 : 0) +
            (a.keys.any((x) => x.startsWith(_stem(w))) ? 3 : 0) +
            (a.keyParts.any((x) => x.startsWith(_stem(w))) ? 1 : 0) +
            (a.body.any((x) => x.startsWith(_stem(w))) ? 1 : 0),
    ]);
  }
  // Palavra que aparece em quase todas as respostas ("fotos", "apaga") pesa
  // pouco; a mais rara diz do que a pessoa fala ("repetidas" → Limpar repetidos).
  final weight = [
    for (var i = 0; i < words.length; i++)
      math.log(1 + askAnswers.length / math.max(1, points.where((p) => p[i] > 0).length)),
  ];
  final scored = <(int, double)>[];
  for (var j = 0; j < askAnswers.length; j++) {
    var score = 0.0;
    for (var i = 0; i < words.length; i++) {
      score += points[j][i] * weight[i];
    }
    // Frase inteira de uma palavra-chave ("sem backup", "google fotos").
    for (final k in _indexed[j].phrases) {
      if (q.contains(k)) score += 4;
    }
    if (score > 0) scored.add((j, score));
  }
  // Empate: a ordem da base (as mais comuns primeiro).
  scored.sort((x, y) => x.$2 != y.$2 ? y.$2.compareTo(x.$2) : x.$1.compareTo(y.$1));
  return [for (final (j, _) in scored.take(limit)) askAnswers[j]];
}

String _stem(String w) => w.length > 4 ? w.substring(0, w.length - 1) : w;

/// Palavras de cada resposta, separadas uma vez só.
final _indexed = [
  for (final a in askAnswers)
    (
      question: _words(a.question).toSet(),
      // Palavra-chave sozinha vale como a pergunta; a palavra solta de uma
      // frase ("quase iguais") vale pouco: a frase inteira conta à parte.
      keys: {
        for (final k in a.keywords.map(normalizeAsk))
          if (!k.contains(' ')) k,
      },
      keyParts: {
        for (final k in a.keywords.map(normalizeAsk))
          if (k.contains(' ')) ...k.split(' '),
      },
      body: _words(a.answer).toSet(),
      phrases: [
        for (final k in a.keywords.map(normalizeAsk))
          if (k.contains(' ')) k,
      ],
    ),
];

/// Leva à tela ou ação de [action] (fechando a ajuda antes).
void runAskAction(BuildContext context, WidgetRef ref, AskAction action) {
  // Tudo lido antes de fechar a ajuda (depois, este widget já saiu da tela).
  final navigator = Navigator.of(context);
  final host = navigator.context;
  final nav = ref.read(navigationIndexProvider.notifier);
  navigator.pop();
  switch (action) {
    case AskAction.backup:
      nav.select(0);
      showBackupWizard(host);
    case AskAction.mirror:
      nav.select(0);
      showBackupWizard(host, mirror: true);
    case AskAction.promises:
      showPromises(host);
    case AskAction.home:
      nav.select(0);
    case AskAction.health:
      nav.select(healthDestination);
    case AskAction.library:
      nav.select(libraryDestination);
    case AskAction.devices:
      nav.select(devicesDestination);
    case AskAction.compare:
      nav.select(compareDestination);
    case AskAction.similar:
      nav.select(similarDestination);
    case AskAction.dedupe:
      nav.select(dedupeDestination);
    case AskAction.tasks:
      nav.select(tasksDestination);
    case AskAction.settings:
      nav.select(settingsDestination);
  }
}

/// "Pergunte ao FotoAtlas": campo de busca no "?" de cada tela.
class AskPanel extends ConsumerStatefulWidget {
  const AskPanel({super.key});

  @override
  ConsumerState<AskPanel> createState() => _AskPanelState();
}

class _AskPanelState extends ConsumerState<AskPanel> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final results = searchAnswers(_query);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Pergunte ao FotoAtlas', style: theme.textTheme.titleSmall),
        const SizedBox(height: 4),
        TextField(
          key: const ValueKey('ask-field'),
          autofocus: true,
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.search),
            hintText: 'Ex.: como faço backup para um HD?',
            helperText: 'As respostas vêm do próprio app, sem internet.',
            border: OutlineInputBorder(),
          ),
          onChanged: (v) => setState(() => _query = v),
        ),
        if (_query.trim().isNotEmpty && results.isEmpty)
          const Padding(
            key: ValueKey('ask-none'),
            padding: EdgeInsets.only(top: 8),
            child: Text(
              'Não encontrei uma resposta para isso. Tente outras palavras (por exemplo: backup, apagar, repetidas, '
              'comparar, desfazer).',
            ),
          ),
        for (final a in results)
          Card(
            key: ValueKey('ask-${a.id}'),
            margin: const EdgeInsets.only(top: 8),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(a.question, style: theme.textTheme.titleSmall),
                  const SizedBox(height: 4),
                  Text(a.answer),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerRight,
                    child: FilledButton.tonal(
                      key: ValueKey('ask-go-${a.id}'),
                      onPressed: () => runAskAction(context, ref, a.action),
                      child: Text(a.action.label),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// O que o FotoAtlas faz (e o que nunca faz) — as regras da spec §2, em
/// palavras simples.
const promisesDoes = [
  'Mostra o que você tem em cada celular, HD, pendrive e pasta, e o que já tem backup.',
  'Compara dispositivos pelo conteúdo: a mesma foto com outro nome ou em outra pasta conta como cópia.',
  'Copia o que falta, conferindo cada cópia byte a byte antes de ela aparecer no destino.',
  'Organiza as pastas de um disco quando você pede, com prévia e Desfazer.',
  'Sugere fotos repetidas e parecidas; as repetidas só saem para a Lixeira se você confirmar.',
  'Verifica de tempos em tempos se algum arquivo se danificou, só lendo.',
  'Funciona sem internet.',
];

const promisesNever = [
  'Nunca apaga nada sozinho, e nunca apaga nada de onde as fotos vêm (celular, pasta, HD, pendrive ou cartão).',
  'Nunca sobrescreve um arquivo que já existe.',
  'Nunca move arquivos de um dispositivo para outro: copiar é copiar, o original fica.',
  'Nunca muda a qualidade de uma foto (não recomprime nem redimensiona).',
  'Nunca grava nada sem mostrar uma prévia e pedir sua confirmação.',
  'Nunca trata um dispositivo desconectado, ou um arquivo que não pôde ser lido, como "apagado".',
  'Nunca diz "cópia conferida" sem ter lido os dois arquivos inteiros.',
  'Nunca envia suas fotos, nomes de arquivos ou o catálogo para a internet.',
];

Future<void> showPromises(BuildContext context) => showDialog<void>(
  context: context,
  builder: (context) {
    final theme = Theme.of(context);
    Widget item(IconData icon, Color color, String text) => Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 8),
          Expanded(child: Text(text)),
        ],
      ),
    );
    return AlertDialog(
      key: const ValueKey('promises'),
      title: const Text('O que o FotoAtlas faz (e o que nunca faz)'),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('O que ele faz', style: theme.textTheme.titleSmall),
              for (final t in promisesDoes) item(Icons.check_circle_outline, theme.colorScheme.primary, t),
              const SizedBox(height: 16),
              Text('O que ele nunca faz', style: theme.textTheme.titleSmall),
              for (final t in promisesNever) item(Icons.block, theme.colorScheme.error, t),
            ],
          ),
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Fechar'))],
    );
  },
);
