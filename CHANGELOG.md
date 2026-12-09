# Changelog

Formato baseado em [Keep a Changelog](https://keepachangelog.com/pt-BR/1.1.0/) e [Versionamento Semântico](https://semver.org/lang/pt-BR/).

## [Não lançado]

## [1.4.0] — 2026-12-09

Versão estável da Fase 10 ("Minhas fotos estão seguras?"), com tudo o que foi testado nas `1.4.0-beta.1` a `beta.6` (veja cada uma abaixo). É o mesmo programa da `1.4.0-beta.6` (mais o passo 1 do backup em duas telas e a documentação, listados a seguir), só com o número de versão estável. Teste do usuário (10.7) concluído em 2026-12-09 pelo roteiro `docsoteiro-teste-fase-10.md`.

**Antes de atualizar:** o catálogo passa da versão 11 para a **12** (uma coluna nova, "Onde fica"). O FotoAtlas faz sozinho uma cópia conferida do catálogo antigo (`pre-migracao-v11-<data>.db`, em `%USERPROFILE%\AppData\Roaming\FotoAtlasackups`) antes de mudar. **Um catálogo aberto pela 1.4.0 não abre mais na 1.3.x.** Nenhuma foto é alterada.

### Novidades
- **Saúde do backup** (em quantos lugares estão suas fotos, regra 3-2-1, "Onde fica" e "O que o FotoAtlas ainda não sabe").
- **Copiar um HD para outro HD** (2ª cópia que nunca apaga nem substitui).
- **O que já posso apagar de…** e **E se eu apagar…?** (só listas; nada é apagado).
- **Lembretes de backup** e rodízio do HD guardado fora de casa.
- **Pastas de entrada** (aviso de fotos novas sem backup; nada é copiado sozinho).
- **Pastas parecidas e juntar**, em dois passos separados e confirmados.

### Mudado
- **Passo 1 do assistente "Fazer backup para um HD" em duas telas**, trazido da `1.3.0-beta.13` (veja lá): primeiro "Para qual HD vai o backup?" (sem o disco do Windows, o último HD já escolhido), depois "De onde vêm as fotos?" em grupos, sem repetidos, itens indisponíveis em cinza com o motivo curto, nomes amigáveis e "Continuar" cinza dizendo por quê. Na `main`, o modo "Copiar um HD para outro HD (2ª cópia)" fica no alto da 1ª tela; nele a 2ª tela não mostra celulares.

### Testes
- Juntar pastas na tela (`app\test\merge_widgets_test.dart`): o passo 1 que falha ao começar diz o motivo e "Nada foi movido" (e o botão volta); "Conferindo… N de M" com **Cancelar** não move nada; o passo 2 que falha ao começar diz o motivo e "Nada foi para a Lixeira". Faltavam na `1.4.0-beta.6` para dois achados da revisão (erro não aparecia na tela; conferência travando a janela).

### CI
- Os passos de teste (`dart test` e `flutter test`) rodam por `tools\scripts\test-probe.ps1`. Se algum teste estourar o prazo, o log mostra, segundo a segundo, o uso da máquina de 90 s antes do primeiro estouro até 10 s depois do último: antivírus (`MsMpEng`), CPU total, fila e ocupação do disco e memória livre. Sem estouro, o log fica igual. É a evidência que faltou para separar disco de antivírus no travamento da `1.4.0-beta.6`.

### Alterado (documentação)
- Os documentos não trazem mais o nome da pasta de usuário de quem desenvolve. No texto aparece `%USERPROFILE%\...`; nos comandos do PowerShell, `"$env:USERPROFILE\..."`, porque o PowerShell não entende `%USERPROFILE%`. As versões antigas dos arquivos continuam no histórico do Git, que não foi reescrito.
- O `tools\scripts\check-docs.ps1` (também na CI) recusa o nome real de uma pasta de usuário (`C:\Users\<nome>\`) e `%USERPROFILE%` dentro de um comando. A regra entrou no `CLAUDE.md`.
- As notas da `v1.4.0-beta.6` no GitHub foram corrigidas: diziam que cada achado importante da revisão tinha ganhado um teste. Os testes de tela de dois deles vieram depois, no commit `e69353d`.

### Corrigido (documentação)
- O travamento de ~40 s da CI na `1.4.0-beta.6` **não** foi explicado pelas compilações da CLI dos testes, como estava escrito: na rodada da CI as 7 compilações terminaram 3 min antes do travamento. A investigação (ADR 0007, atualização de 2026-12-08) descartou trava no app, no helper, em arquivo e em porta; o que se viu foi lentidão da máquina inteira. A CLI continua compilada uma vez antes da suíte (menos carga), mas isso não é a correção da causa.

## [1.3.0] — 2026-12-08 (ramo `release/1.3.x`)

Versão estável com tudo o que foi testado nas `1.3.0-beta.1` a `beta.13` (Fase 9). É o mesmo programa da `1.3.0-beta.13`, só com o número de versão estável. Quem está na `1.2.2` ou numa beta da 1.3.0 recebe o aviso de versão nova.

**Antes de atualizar:** o catálogo passa da versão 7 para a 11. O FotoAtlas guarda uma cópia do catálogo antigo antes de mudar (`pre-migracao-v7-<data>.db` e as seguintes), mas um catálogo aberto pela 1.3.0 não abre mais na 1.2.x. Nenhuma foto é alterada.

### Novidades
- **Fazer backup para um HD:** um assistente no Início que faz tudo em sequência e explica cada passo. Primeiro você escolhe para qual HD vai o backup (o último usado já vem escolhido; o disco do computador nunca aparece como destino). Depois escolhe de onde vêm as fotos — celular, pastas do computador (com atalhos para Imagens, Downloads e Área de Trabalho), outros HDs, pendrives ou cartões —, uma ou mais. O FotoAtlas conhece o HD inteiro, lê as origens, compara pelo conteúdo, mostra o que falta e copia só isso, conferindo cada cópia, até dizer "Sim, 100%". Dá para pausar e continuar depois, mesmo fechando o app. Nada é apagado da origem.
- **Pergunte ao FotoAtlas** no "?" de cada tela: escreva uma dúvida e receba a resposta em linguagem simples, com um botão que leva à tela certa. Funciona sem internet. E a página **"O que o FotoAtlas faz (e o que nunca faz)"**.
- **Fotos parecidas:** grupos de fotos diferentes que parecem a mesma (outro tamanho, mais clara, pequeno corte, em sequência), em três níveis — **Mesma foto (cópias)**, **Mesma cena** e **Todas, até as duvidosas** —, com **Comparar lado a lado** e o selo **Maior qualidade** (a original da câmera). São só sugestões: nada é apagado nem alterado.
- **Limpar repetidos:** o mesmo arquivo guardado mais de uma vez no mesmo dispositivo. O FotoAtlas sugere qual cópia fica, mostra uma prévia e manda o resto para a **Lixeira do Windows** (dá para restaurar), conferindo o conteúdo antes. Uma cópia sempre fica, e nada é feito em celular, pendrive ou cartão.
- **Mapa** na Biblioteca: as fotos com local, em grupos, funcionando **sem internet**; o mundo dá a volta para os lados e **Ver todos os locais** enquadra tudo. **Ver as fotos desta área** vira um filtro. O mapa online é opcional e vem desligado.
- **RAW+JPEG e Live Photos como um item só** na Biblioteca. Copiar ou reorganizar leva todos os arquivos do item juntos. É só no catálogo: nenhum arquivo muda.
- **Google Takeout:** os `.json` do Google Fotos dão a data e o local das fotos, só no catálogo, e o FotoAtlas extrai os zips do Takeout com a cópia segura (os zips nunca são apagados).
- **Números clicáveis** no Início e nos dispositivos: "N sem backup" e os outros abrem a Biblioteca já filtrada.
- **Prévia de cópia** avisa o que já tem cópia conferida no destino, oferece pular, e mostra o caminho completo e as pastas novas que vão ser criadas.

### Corrigido
- Cópia para um HD cadastrado inteiro que pausava como "disco desconectado" com o HD conectado (a tarefa pausada continua de onde parou, sem duplicar). "Disco desconectado" só quando ele saiu de verdade, e **Continuar** sempre diz o que aconteceu.
- O componente que lê celulares volta sozinho depois de cair (também na `1.2.2`).
- Mais segurança em falhas: a mudança do catálogo para a versão nova é feita de uma vez (se a energia acabar no meio, o catálogo antigo continua abrindo), e Limpar repetidos e a extração do Takeout pausam com o motivo quando o disco sai ou o componente não responde, sem perder nada.
- Limpar repetidos com dezenas de milhares de grupos de uma vez não dá mais erro.
- Mapa, rodapé da seleção, filtros Tipo e Dispositivo e a ordem das respostas do Pergunte ajustados nos testes de novembro e dezembro.

### Testes
- Cada correção vem com um teste que falhava antes dela. Os roteiros de teste manuais mais importantes rodam sozinhos na CI, com o app de verdade numa janela e capturas de tela de cada passo. A CI também roda nos ramos das versões estáveis.
- A verificação de atualização foi conferida para a `1.2.2` e a `1.3.0-beta.13` instaladas: as duas encontram a `1.3.0`.

## [1.3.0-beta.13] — 2026-12-08 (pré-lançamento, ramo `release/1.3.x`)

Traz tudo da `1.3.0-beta.12` e o passo 1 do assistente "Fazer backup para um HD" refeito, pedido no teste manual da beta.12 ("funciona, mas é muito confuso"). Só interface: sem mudança no catálogo (continua na versão 11) nem na cópia.

### Mudado
- **Passo 1 do backup em duas telas.** Primeiro **"Para qual HD vai o backup?"**: só HDs externos, pendrives e cartões (e pastas que já receberam uma cópia), com o último HD usado num backup já escolhido; outro disco interno ou uma pasta cadastrada ficam em **"Outros lugares (avançado)"**. Depois **"De onde vêm as fotos?"**, em grupos — **Celular**, **Pastas do computador** (com atalhos para Imagens, Downloads e Área de Trabalho) e **Outros HDs e pendrives** —, sem o HD escolhido. O disco inteiro do computador fica escondido em **"Avançado"**, com o aviso de que vai ler o disco todo. O assistente passa a mostrar 7 passos; um backup começado antes continua de onde parou.
- **Nada aparece duas vezes:** uma pasta já cadastrada no mesmo caminho de um atalho, escolhida de novo em "Escolher outra pasta…" ou a raiz de uma unidade aparecem uma vez só.
- **Itens indisponíveis em cinza, com o motivo curto em texto normal** ("Desconectado", "Fica dentro do HD do backup"), não em vermelho; o motivo completo aparece ao parar o mouse sobre o nome.
- **Nomes amigáveis:** "Este computador (C:)", "Pendrive (F:)", "HD externo (H:)" em vez de "Unidade sem nome (C:\)"; caminhos longos encurtados (`C:\…\Pasta\Subpasta`), com o caminho completo ao parar o mouse. Uma unidade montada numa pasta (sem letra) aparece com o caminho da montagem, encurtado.
- **"Continuar" cinza sempre diz por quê**, ao lado do botão: "Escolha para qual HD vai o backup", "Escolha pelo menos uma origem", e nos outros passos o que falta ("Escaneie o HD inteiro para continuar", "Use uma pasta diferente para cada origem.", …).
- Ajuda ("?") do Início e Pergunte ao FotoAtlas atualizados, com a resposta nova "Por que o disco do computador (C:) não aparece como destino do backup?".

### Corrigido
- **O disco do Windows aparecia como destino do backup** ("Unidade sem nome (C:\)" em "HD de destino") quando o Windows não o informava como disco do sistema. Agora ele é reconhecido também pela letra do Windows e nunca aparece entre os destinos.

### Testes
- Testes de tela das duas telas do passo 1 (o `C:\` sem o aviso de sistema fora dos destinos, o último HD já escolhido, grupos, nada repetido, cinza com o motivo, caminho encurtado com o tooltip, "Continuar" com o motivo) e o roteiro j.9 automático refeito com o app de verdade numa janela (capturas `j9-*`). Os atalhos apontam para pastas vazias do temp nos testes.

## [1.3.0-beta.12] — 2026-12-08 (pré-lançamento, ramo `release/1.3.x`)

Traz tudo da `1.3.0-beta.11` e uma correção no Limpar repetidos. Sem mudança no catálogo.

### Corrigido
- **Limpar repetidos com muitos grupos:** escolher dezenas de milhares de grupos de uma vez dava erro na prévia ("too many SQL variables": o SQLite aceita no máximo 32.766 valores por consulta). Agora a prévia filtra os grupos fora da consulta quando são muitos, e o início da limpeza lê o catálogo em partes de 500. É a mesma correção da `1.4.0-beta.6` (revisão da Fase 10.6), levada para a 1.3.x.

### Testes
- Limpar repetidos com 40 mil conteúdos pedidos de uma vez, nos grupos e na prévia (falhava na 1.3.x antes da correção), e uma limpeza com 620 grupos que passa pela leitura em partes: o diário recebe os 620 itens com o SHA-256 certo, e a cópia que fica não sai. Pulando o 2º lote de propósito, o teste falha. Os dois testes também entraram na main.
- Na 1ª versão desse teste, as 620 idas reais à Lixeira levavam de 15 s a mais de 30 s na CI (3ª rodada do run 48083566640). Agora ele confere o diário e cancela, em ~3 s.

## [1.4.0-beta.6] — 2026-12-07 (pré-lançamento)

Fase 10, etapa 6 (a última da fase). Traz tudo da `1.4.0-beta.5`. Sem mudança no catálogo (continua na versão 12). Roteiro de teste: item f de `docs\roteiro-teste-fase-10.md`.

### Adicionado
- **Pastas parecidas e juntar** (Dispositivos › Mais opções, em HD, pendrive ou pasta — nunca celular): mostra pares de pastas do mesmo dispositivo com muito conteúdo em comum (só lê). Ao escolher a pasta que fica, a **prévia completa** mostra o que é único (vai ser movido, origem → destino; nome igual com outro conteúdo ganha sufixo) e o que é repetido (com a cópia que fica), com quantidades e tamanhos, e pode ser **exportada em CSV**.
- **Dois passos, sempre separados e confirmados um de cada vez:** (1) **mover os únicos** — cada um é relido e conferido pelo conteúdo antes de mover; o que mudou ou sumiu fica onde está, com o motivo; Desfazer em Tarefas; nada vai para a Lixeira; (2) só depois, numa tela própria e com nada marcado, **Limpar repetidos** só da pasta que sai: reconferência na hora, só Lixeira do Windows, **nunca a última cópia**; se a cópia que fica sumiu ou mudou, ou o disco saiu, o repetido é pulado com o motivo.
- Pergunte ao FotoAtlas: "tenho duas pastas quase iguais" (sem passar na frente de "apagar as fotos iguais", que continua levando ao Limpar repetidos).

### Corrigido antes de publicar (revisão local da 10.6)
- Passo 2: marcar um repetido não leva mais junto um "irmão" não marcado (mesmo conteúdo na mesma pasta); só sai o que foi marcado.
- Queda no meio do passo 1: a tela agora lê o estado no diário. Com uma reorganização ainda aberta (pausada depois da queda, ou um Desfazer), os dois passos ficam trancados e a tela manda continuar ou cancelar em Tarefas — não dá mais para começar um segundo passo 1 com os mesmos arquivos. O passo 2 é liberado quando o passo 1 terminou, mesmo com arquivos que ficaram; se nada foi movido, a tela diz por quê.
- A conferência antes de mover roda fora da tela, com "Conferindo… N de M" e **Cancelar** (nada é movido se cancelar); antes podia travar a janela em pastas grandes.
- Acompanhantes (.xmp, .aae, .thm) vão junto com o único que acompanham, com o nome novo; um repetido com acompanhante e as fotos RAW+JPEG ou Live Photo com os dois arquivos na pasta ficam onde estão, com o motivo (nada é separado).
- Erros (disco desconectado, escaneamento começando, outra limpeza) aparecem na tela, com "nada foi movido" ou "nada foi para a Lixeira".
- Pastas com dezenas de milhares de fotos não esbarram mais no limite do SQLite (consultas em lotes, também no Limpar repetidos).
- Pastas escritas de outro jeito (`\`, `/` no fim, espaços) são normalizadas; pasta que fica inexistente é recusada (CLI).
- Em Tarefas, o cartão diz "juntar pastas (passo 1: os arquivos únicos)"; no celular, a opção aparece desligada, dizendo por quê.

### Testes
- Core: pares achados, prévia (únicos, repetidos, sufixo, não conferidos bloqueiam, celular recusado), arquivo mudado entre a prévia e o passo 1, Limpar repetidos restrito à pasta que sai.
- Queda de energia: a CLI é morta em 4 pontos de cada passo; recuperação repetida 3 vezes e retomada, sem perder nem duplicar arquivo.
- Roteiro da Fase 10, item f, automático com capturas (`app\integration_test\roteiro_fase10f.dart`).
- A CLI dos testes de falha por kill passa a ser compilada **uma vez, antes** da suíte (CI e `tools\scripts\test-all.ps1`, pela variável `FOTOATLAS_TEST_CLI`). Com o 7º arquivo compilando a CLI junto com os outros testes, testes que abriam o catálogo ficavam mais de 30 s sem resposta (CI e localmente). *Correção (2026-12-08): as compilações não explicam o travamento da CI; ver [Não lançado].*
## [1.4.0-beta.5] — 2026-12-06 (pré-lançamento)

Fase 10, etapa 5. Traz tudo da `1.4.0-beta.4`. Sem mudança no catálogo (continua na versão 12). Roteiro de teste: item e de `docs\roteiro-teste-fase-10.md`.

### Adicionado
- **Pastas de entrada** (Dispositivos › Mais opções, em qualquer pasta, pendrive ou HD — nunca celular): com o FotoAtlas aberto, a pasta é relida ao abrir, a cada 30 minutos e quando o Windows avisa que ela mudou. O Início mostra "N fotos e vídeos novos em "Downloads" — M sem backup", com **Ver**, **Fazer backup** (o assistente já com a pasta marcada como origem) e **Dispensar**. **Nada é copiado sozinho**; arquivos ainda baixando são ignorados; "sem backup" = sem cópia conferida em outro disco.
- Pergunte ao FotoAtlas: "quero ser avisado de fotos novas em Downloads".

### Testes
- Core: novas desde o marco, sem backup (outro disco conta, outra pasta do mesmo disco não), ainda conferindo, dispensar, celular recusado, o aviso do Windows relendo a pasta sozinho e teste de arquitetura (só lê, nunca copia).
- Roteiro da Fase 10, item e, automático com capturas (`app\integration_test\roteiro_fase10e.dart`).

## [1.4.0-beta.4] — 2026-12-06 (pré-lançamento)

Fase 10, etapa 4. Traz tudo da `1.4.0-beta.3`. Sem mudança no catálogo (continua na versão 12). Roteiro de teste: item d de `docs\roteiro-teste-fase-10.md`.

### Adicionado
- **Lembretes de backup** no Início (no máximo um por dispositivo; nunca janela nem notificação do Windows): "O último backup de "X" para "HD" foi há N dias" (30 dias; conta backup concluído com erros e diz quantos ficaram de fora; cancelado não conta) e, para celular sem backup, "Faz N dias que "X" não é lido". Botões **Fazer backup agora** e **Lembrar em 7 dias**.
- **Rodízio do HD guardado fora de casa** (90 dias): "não recebe cópias há N dias: M fotos e vídeos não estão nele", com **Atualizar** (2ª cópia) e **Conferir** (verificação de integridade, se conectado).
- **Configurações › Lembretes:** ligar/desligar todos, cada dispositivo e o prazo de cada um.
- Pergunte ao FotoAtlas: "como o FotoAtlas me lembra de fazer backup?".

### Testes
- Core: prazos (29/30/31 dias), dispositivo nunca lido, backup concluído com erros, cancelado, rodízio, adiar, prazo próprio e desligar.
- Roteiro da Fase 10, item d, automático com as datas simuladas (`app\integration_test\roteiro_fase10d.dart`).

## [1.4.0-beta.3] — 2026-12-05 (pré-lançamento)

Fase 10, etapa 3. Traz tudo da `1.4.0-beta.2` e as correções de segurança da `1.3.0-beta.11` (migração atômica, Lixeira, zip). Sem mudança no catálogo (continua na versão 12). Roteiro de teste: item c de `docs\roteiro-teste-fase-10.md`.

### Adicionado
- **O que já posso apagar de…** (Dispositivos › Mais opções, para qualquer origem: celular, pasta do PC, pendrive, cartão): o que já tem cópia conferida em **2 lugares além da origem** (um deles num HD), vista nos últimos **30 dias** — os dois números podem mudar (nunca menos de 1 lugar). Três abas: **Pode apagar** (por mês e por pasta, com "este mês inteiro pode ser apagado"), **Ainda não** (com o motivo de cada um) e **Confirme as cópias** (cópias vistas há tempo, com "Conferir as cópias agora"). Um item RAW+JPEG ou Live Photo só entra se todos os arquivos dele puderem. **Exportar a lista (CSV)** num arquivo novo (nunca substitui). **O FotoAtlas não apaga nada**: quem apaga é você, fora do app.
- **E se eu apagar…?** um dispositivo ou uma pasta: quantas fotos se perderiam e quantas ficariam em 1 lugar, sem mexer em nada.
- Pergunte ao FotoAtlas: "o que já posso apagar do celular?" e "e se eu apagar esta pasta?". Página das promessas: "mostra o que já pode ser apagado, mas nunca apaga nada".

### Testes
- Core: cada critério (lugares além da origem, mesmo disco não conta, HD, conferido, cópia antiga, limite de dias e de lugares), item agrupado inteiro, "E se eu apagar…?", CSV e teste de arquitetura (o módulo só lê).
- Roteiro da Fase 10, item c, automático com capturas (`app\integration_test\roteiro_fase10c.dart`).

## [1.4.0-beta.2] — 2026-12-05 (pré-lançamento)

Fase 10, etapa 2. Traz tudo da `1.4.0-beta.1`. Sem mudança no catálogo (continua na versão 12). Roteiro de teste: item b de `docs\roteiro-teste-fase-10.md`.

### Adicionado
- **Copiar um HD para outro HD (2ª cópia):** atalho no Início e opção no topo do passo 1 de "Fazer backup para um HD". Copia para o outro HD só o que ainda não está nele, comparando pelo conteúdo, **com as mesmas pastas** (o HD inteiro vai para a raiz; uma pasta, para o mesmo caminho). **Nunca apaga nem substitui nada no HD de destino:** a prévia mostra o que só está nele ("ficam como estão"), os repetidos da origem (copiados uma vez) e os nomes iguais com outro conteúdo (ganham `_1`).
- Origem e destino no **mesmo disco físico** (ex.: duas partições do mesmo HD) não são aceitos na 2ª cópia, com o motivo na própria origem.
- No fim da 2ª cópia: **Marcar como guardado fora de casa** (o mesmo "Onde fica" da Saúde do backup).
- Pergunte ao FotoAtlas: "como faço uma segunda cópia em outro HD?".

### Testes
- Core: 2ª cópia com a cópia segura de verdade (só o que falta, mesma estrutura, repetido uma vez, `_1`, destino intocado, 2ª rodada vazia) e o disco físico identificado de cada dispositivo.
- Roteiro da Fase 10, item b, automático com o app numa janela e dois discos simulados (`app\integration_test\roteiro_fase10b.dart`), com capturas de tela.

## [1.4.0-beta.1] — 2026-12-05 (pré-lançamento)

Primeira etapa da Fase 10 ("Minhas fotos estão seguras?"). Traz tudo da `1.3.0-beta.10`. **O catálogo passa para a versão 12** (uma coluna nova, "Onde fica"); antes de mudar, o FotoAtlas guarda sozinho uma cópia conferida do catálogo (`backups\pre-migracao-v11-<data>.db`). Um catálogo aberto por esta versão não abre mais na 1.3.x. Roteiro de teste: item a de `docs\roteiro-teste-fase-10.md`.

### Adicionado
- **Saúde do backup** (Início e a tela nova **Saúde** no menu lateral): quantas fotos e vídeos estão **só em 1 lugar**, **em 2 lugares**, **em 3 ou mais** e **com cópia fora de casa** (regra 3-2-1). Um lugar é um disco (um HD, o disco do PC) ou um celular: duas pastas no mesmo HD, ou duas partições do mesmo HD, são um lugar só. Cada número abre a Biblioteca já filtrada (filtro novo "Lugares"). Uma frase diz a próxima ação mais importante ("412 fotos estão só em 1 lugar… → Fazer backup para um HD"). Dispositivos desconectados contam pelo que tinham na última leitura, com a data.
- **O que o FotoAtlas ainda não sabe:** arquivos ainda não conferidos ou que não puderam ser conferidos, só na nuvem, possivelmente corrompidos, pastas que não puderam ser lidas e dispositivos nunca escaneados ou escaneados só em parte. Enquanto houver algo assim, o FotoAtlas nunca diz que está tudo seguro.
- **Onde fica** cada dispositivo (cartões de Dispositivos e tela Saúde): Em casa, Guardado fora de casa ou Nuvem. É só uma marcação no catálogo; nada vai para a internet.
- **Discos não identificados com certeza** (alguns SSDs e caixas de HD não informam o número de série) contam como "talvez o mesmo disco": o painel mostra o mínimo garantido. Na tela Saúde, **É um disco à parte** confirma, com aviso, que um deles é outro disco.
- Linha de comando: `health` e `sources set-place FONTE home|offsite|cloud`.
- Pergunte ao FotoAtlas: "minhas fotos estão seguras?", "o que é a regra 3-2-1?" e "o que é guardado fora de casa?".
- Demonstração: pasta "Saúde do backup" (as mesmas fotos no PC, num HD de backup e numa pasta de nuvem).

### Testes
- **Roteiro de teste automático:** os passos j.1 e j.4–j.9 de `docs\roteiro-teste-fase-9.md` (mapa no zoom mínimo, dar a volta, ⛶ e Fiji inteira; Desfazer e "Maior qualidade" no Comparar lado a lado; rodapé da seleção com 4 arquivos; aviso e "Pular" da prévia de cópia; passo 1 e passos 5/6 do assistente de backup, com a pasta nova em vários níveis e a cópia conferida no disco) viraram testes de interface com o app de verdade numa janela e a demonstração sintética (`app\integration_test\roteiro_j.dart`). A CI roda esses testes a cada mudança e guarda as capturas de tela de cada passo como artefato (`capturas-roteiro-tentativa-N`). O roteiro marca o que ficou automático e o que continua para o olho humano.
- A CI também roda nos ramos de correção das versões estáveis (`release/1.2.x`, `release/1.3.x`).
- Os roteiros automáticos rodam por um arquivo de entrada só (`app\integration_test\roteiros_test.dart`): o app é compilado e aberto uma vez.
- **Roteiro da Fase 10 automático:** os passos a.1–a.6 de `docs\roteiro-teste-fase-10.md` (`app\integration_test\roteiro_fase10.dart`), com capturas de tela.
- Core: saúde do backup (mesmo disco, partições, disco incerto e confirmado, celular, nuvem, fora de casa, faltando, só na nuvem, corrompido, esquecido, desconectado, pendências, filtro da Biblioteca com RAW+JPEG na pior faixa), migração v11 → v12 e 100 mil arquivos (670 ms).

## [1.3.0-beta.11] — 2026-12-05 (pré-lançamento)

Traz tudo da `1.3.0-beta.10` e as correções de uma revisão de código focada na segurança dos arquivos (cópia, Lixeira, migração do catálogo). Sem mudança no catálogo (continua na versão 11). Nenhuma delas aparece no uso normal: todas tratam de falhas (disco que sai, componente que cai, energia que acaba).

### Corrigido
- **Migração do catálogo atômica:** ao abrir um catálogo antigo, as mudanças (e a versão nova) agora vão todas juntas, numa transação: se algo falhar no meio ou o computador desligar, o catálogo continua inteiro na versão antiga e abre normalmente depois. Antes, uma migração interrompida podia deixar o catálogo sem abrir até restaurar a cópia `pre-migracao` à mão. Uma migração recusada também fecha o arquivo na hora, e duas tentativas no mesmo segundo não esbarram no nome da cópia `pre-migracao`.
- **Limpar repetidos — recuperação:** depois de uma interrupção, um arquivo "a caminho da Lixeira" só é registrado como enviado se o Windows disser que ele não existe **e** o disco estiver acessível. Disco que saiu, acesso negado ou arquivo em uso deixam a limpeza pausada, sem mudar o catálogo (regras 9 e 10).
- **Limpar repetidos — o componente não respondeu:** se o helper cair ou demorar demais no meio do envio para a Lixeira, o arquivo fica "a caminho" e o Continuar decide pelo disco. Antes, um arquivo que já estava na Lixeira podia aparecer como "ficou".
- **Limpar repetidos — sem confirmação da Lixeira:** quando o arquivo sai da pasta mas o Windows não confirma que ele foi para a Lixeira, o FotoAtlas avisa e pede para conferir a Lixeira (antes dizia "o arquivo ficou onde estava").
- **Limpar repetidos — Continuar sem o componente:** pausa com o motivo, sem mexer em nada (antes dava erro interno).
- **Extração de zip do Takeout:** disco de destino sem espaço ou fora, e origem desconectada, **pausam** como numa cópia comum (antes cada arquivo virava "falhou"); um zip que sumiu no meio vira um motivo, não um erro interno.

### Testes
- Migração que falha no meio (nada muda; abre depois), Lixeira que não responde depois de enviar, Lixeira sem confirmação, recuperação com o disco fora, Continuar sem o componente e origem do zip desconectada.
## [1.3.0-beta.10] — 2026-11-29 (pré-lançamento)

Traz tudo da `1.3.0-beta.9`, a correção de uma cópia que travava no uso real e os ajustes do teste da beta.9. Sem mudança no catálogo (continua na versão 11): uma cópia pausada pela beta.8 ou pela beta.9 continua de onde parou. Roteiro de teste: item j de `docs\roteiro-teste-fase-9.md`.

### Corrigido
- **Cópia para um HD cadastrado inteiro (ex.: `E:\`) que nunca recebeu cópia:** pausava na hora com "O disco de destino não está acessível (foi desconectado?)", com o HD conectado, e **Continuar** repetia a mesma pausa sem mostrar nada. O FotoAtlas tentava criar a própria raiz do disco ao preparar a pasta de trabalho (`.fotoatlas-tmp`), porque o Windows não reconhece a raiz sem a barra final. Agora a raiz nunca é "criada", e a cópia cria todas as pastas que faltam no destino (a "Pasta no HD" e as subpastas da origem, em vários níveis), sem sobrescrever nada. A tarefa pausada continua de onde parou, sem recomeçar e sem duplicar.
- **"Disco desconectado" só quando ele saiu de verdade:** qualquer outro problema no destino diz que o disco está conectado, o que não deu certo e por quê (ex.: acesso negado, já existe um arquivo com esse nome).
- **Continuar sempre responde:** em Tarefas e no assistente de backup, aparece se a cópia voltou a andar, está na fila ou pausou de novo, com o motivo e a hora da tentativa. O motivo da pausa aparece também no passo 6 do assistente e nos Detalhes (antes: "Nenhum problema até agora").
- **Mapa:** arrastar para os lados não tem fim (o mundo dá a volta), para centrar qualquer continente ou o Pacífico; continua o mundo uma vez só no mais afastado, sem pontos repetidos. Nenhuma bolinha fica cortada na borda (o "2" de Fiji ficava pela metade à direita). **Ver todos os locais** escolhe o melhor centro (Japão + Fiji → o Pacífico) e enquadra as bolinhas inteiras.
- **Parecidas › Comparar lado a lado:** **Desfazer** depois de **Tirar do grupo** põe a foto de volta na janela aberta, na hora, e o selo **Maior qualidade** é recalculado.
- **Maior qualidade:** com resoluções iguais, ganha a original da câmera (`IMG_0101.jpg`), não a cópia editada (`IMG_0101_editada.jpg`), mesmo que a editada seja maior; o tamanho do arquivo só desempata entre originais.
- **Rodapé da seleção:** conta os arquivos que a cópia leva ("2 itens · … · 4 arquivos"), o mesmo número da prévia; as cópias que já existem em outros dispositivos não somam mais (antes: 8) e viram a frase "cada um já tem cópia conferida em outro lugar".
- **Fazer backup para um HD, passo 1:** o HD escolhido como destino sai das origens (desligado, com "é o destino") e nunca vem marcado como origem; uma origem dentro do destino mostra o motivo nela mesma (antes o erro ficava só no rodapé, com Continuar cinza); trocar de destino ajusta as origens. O disco do Windows (`C:\`) não aparece mais como destino; como origem, avisa que vai ler o disco inteiro e sugere escolher uma pasta.
- **Fazer backup para um HD, passos 5 e 6:** "Como vai ficar no HD" mostra a "Pasta no HD" com as pastas da origem dentro dela (antes elas apareciam direto na raiz) e marca as pastas novas; embaixo da pasta, "as fotos vão para E:\Trilhas", a cada tecla. O passo 6 mostra o caminho completo (`E:\Trilhas`) e as pastas que vão ser criadas.

### Adicionado
- **Prévia de cópia:** "2 itens já têm cópia conferida em: Destino agrupadas" (só aviso; a cópia continua permitida) e a opção **Pular os que já têm cópia neste destino** quando o destino já tem parte do conteúdo (desmarcada, eles ganham mais uma cópia na pasta escolhida). A prévia mostra também o caminho completo e as pastas novas que a cópia vai criar.

## [1.3.0-beta.9] — 2026-11-28 (pré-lançamento)

Traz tudo da `1.3.0-beta.8` e as correções pedidas no teste de dezembro. Sem mudança no catálogo (continua na versão 11). Roteiro de teste: item i de `docs\roteiro-teste-fase-9.md`.

### Corrigido
- **Mapa:** o desenho fica preso na própria área (antes passava por cima do menu lateral e da barra de filtros); o mais afastado é o mundo **uma vez**, ocupando a largura (antes ele se repetia até 7 vezes); cada foto aparece **uma vez só**, mesmo quando o mapa dá a volta; bolinhas que se sobrepõem viram sempre um grupo com número, em qualquer aproximação, inclusive dos dois lados da linha de data (Fiji); a roda do mouse aproxima **no ponteiro** e não mexe em mais nada.
- **Parecidas › Comparar lado a lado:** o aviso com **Desfazer** aparece por cima da comparação (antes ficava escondido atrás dela); quando a comparação fecha, ele aparece na tela.
- **Rodapé da seleção:** com fotos agrupadas (RAW+JPEG, Live) marcadas, conta os arquivos do grupo ("2 itens · … · 4 arquivos"), como a cópia; e se atualiza sozinho depois de uma cópia (o "sem backup" sai, como nas miniaturas).
- **Filtro Tipo:** "2 fotos", "2 arquivos RAW", "2 vídeos" (antes "2 fotos e vídeos" em todos). **Filtro Dispositivo:** um dispositivo que está sendo escaneado mostra "escaneando…" em vez de "0 fotos e vídeos", e a lista se atualiza com a janela aberta.
- **Pergunte ao FotoAtlas:** a resposta mais específica vem primeiro ("como apago fotos repetidas?" → "Como liberar espaço com fotos repetidas?"): palavras que aparecem em quase todas as respostas ("fotos", "apagar") pesam menos que as raras.
- **Demonstração:** a `tela_preta.jpg` da pasta "Fotos parecidas" tem data fixa (12/07/2024); antes aparecia na Biblioteca com a hora em que a demonstração foi gerada ("hora incerta").

### Mudado
- **Parecidas:** os botões de **Mostrar** dizem o que se encontra, com o número de grupos de cada um: **Mesma foto (cópias)**, **Mesma cena** e **Todas, até as duvidosas** (os mesmos três limiares de antes). Embaixo, uma linha explica a opção escolhida com um exemplo. Os selos dos grupos viraram **Mesma foto**, **Mesma cena** e **Duvidosa**; ajuda e Pergunte ao FotoAtlas usam os nomes novos.

### Adicionado
- **Parecidas › Comparar lado a lado:** selo **Maior qualidade** na foto de maior resolução (no empate, o maior arquivo). Só informa: nenhuma foto é alterada.

## [1.3.0-beta.8] — 2026-11-28 (pré-lançamento)

Traz tudo da `1.3.0-beta.7`. Sem mudança no catálogo (continua na versão 11). Roteiro de teste: item f de `docs\roteiro-teste-fase-9.md`. ADR 0029.

### Mudado
- **Fazer backup para um HD** (antes "Fazer backup do celular"): o assistente vale para **qualquer origem** — celular, pasta do PC (ex.: Imagens), outro HD, pendrive ou cartão — e para **mais de uma** de uma vez. No passo 1 aparecem os celulares, as unidades e as pastas, e **Escolher uma pasta…**; o que ainda não foi cadastrado é cadastrado ao continuar. Os outros passos valem para todas as origens: conhecer o HD inteiro, ler e conferir cada origem, comparar todas juntas com o HD inteiro pelo conteúdo, prévia, cópia segura e **Comparar de novo**.
- **A origem nunca pode estar no mesmo lugar do destino:** se a pasta escolhida estiver dentro do HD de destino (ou for o próprio HD), o assistente avisa e não deixa continuar — um backup no mesmo HD não protege as fotos se o HD falhar.
- **Uma pasta no HD para cada origem**, sugerida pelo nome dela ("Backup do celular", "Backup do PC – Pictures", "Backup do pendrive – …") e editável, com **Manter as pastas da origem** como padrão. Uma foto que está em duas origens é copiada uma vez só. Cada origem vira uma cópia em Tarefas, com o seu relatório.
- Os avisos só de celular (desbloquear, "Transferência de arquivos", "Confiar", leitura lenta pelo cabo) só aparecem quando a origem é um celular.
- **Pergunte ao FotoAtlas:** "Como faço backup para um HD (do celular, de uma pasta do PC, de outro HD…)?" e a resposta nova "Posso fazer backup de uma pasta que já está no HD de destino?". Início, boas-vindas, ajuda e "O que o FotoAtlas faz (e o que nunca faz)" sem supor que a origem é um celular.
- Um backup começado na beta.6 ou na beta.7 e deixado pela metade continua de onde parou.

## [1.2.2] — 2026-11-28

Ramo `release/1.2.x`, a partir da `v1.2.1`: só esta correção, sem as funções da Fase 9.

### Corrigido
- O componente de dispositivos (helper) volta sozinho depois de cair. Antes, cada reinício recebia o número do processo errado e encerrava na hora, e uma queda deixava os celulares sem leitura até fechar o FotoAtlas. O helper também volta a se encerrar quando o FotoAtlas é finalizado à força, em vez de ficar aberto sozinho. Causa: o `--parent-pid` usava o getter `pid` do `HelperClient` (o PID do helper anterior) no lugar do `pid` do `dart:io`, desde a 0.4.0. Só esta correção; nenhuma função nova.

## [1.3.0-beta.7] — 2026-11-28 (pré-lançamento)

Traz tudo da `1.3.0-beta.6` e a correção abaixo, que também sai sozinha na `1.2.2` estável (ramo `release/1.2.x`). Sem mudança no catálogo (continua na versão 11). Roteiro de teste: item h de `docs\roteiro-teste-fase-9.md`.

### Corrigido
- O componente de dispositivos (helper) volta sozinho depois de cair. Antes, cada reinício recebia o número do processo errado e encerrava na hora. Por isso, uma queda deixava os celulares e as miniaturas sem leitura até fechar o app. O helper também volta a se encerrar quando o FotoAtlas é finalizado à força, em vez de ficar aberto sozinho.
- Teste de desempenho do scan: um processo de referência mede, ao mesmo tempo, as paradas da própria máquina, e só o atraso que é do app conta no limite de 100 ms, que não mudou.

## [1.3.0-beta.6] — 2026-11-27 (pré-lançamento)

### Adicionado
- **Fazer backup do celular** (destaque no Início, também na tela de boas-vindas): um assistente que faz tudo em sequência e explica cada passo. 1) escolher o celular e o HD entre os conectados (um novo é cadastrado na hora); 2) se o HD não foi escaneado por inteiro, explica por quê ("senão posso copiar fotos que você já tem") e escaneia; 3) lê e confere o celular, com o tempo estimado; 4) compara celular × HD inteiro pelo conteúdo: "X fotos do celular já estão no HD (não serão copiadas) · Y ainda não estão (Z GB)", com miniaturas de exemplo e a lista completa; 5) pasta de destino (sugere "Backup do celular") e organização ("Manter as pastas do celular" como padrão), com o desenho de como vai ficar; 6) prévia, confirmação e cópia segura, relatório e **Comparar de novo** até "Sim, 100%". **Pausar e continuar depois** a qualquer momento (o Início mostra "Continuar o backup do celular", mesmo depois de fechar o app). Nada é apagado do celular. ADR 0028.
- **Pergunte ao FotoAtlas** no "?" de cada tela: digite uma dúvida ("como faço backup do celular?", "o app apaga alguma coisa?", "o que é cópia conferida?", "por que meu resultado está incompleto?", "como desfazer uma reorganização?"…) e a resposta, em linguagem simples, vem de uma base embutida no app — **sem internet**, nada é enviado. Cada resposta tem um botão que leva direto à tela ou ação certa.
- **O que o FotoAtlas faz (e o que nunca faz)**: página com as regras do app em palavras simples, pelo "?".
- Sem mudança no catálogo (continua na versão 11).

### Corrigido
- Listar celulares logo depois de o componente de dispositivos (helper) cair espera ele voltar sozinho, em vez de dizer na hora que não há leitura de celulares. Quando ele cai, o motivo (código de saída e as últimas mensagens) fica guardado e a CLI mostra.

## [1.3.0-beta.5] — 2026-11-27 (pré-lançamento)

### Adicionado
- **Limpar repetidos** (nova tela **Repetidos**): arquivos com exatamente o mesmo conteúdo guardados mais de uma vez no **mesmo** dispositivo. Cada grupo mostra todas as cópias lado a lado — miniatura grande, nome, caminho completo, pasta, data, tamanho e resolução —, com **Abrir a foto** (visualizador do Windows) e **Mostrar na pasta** (Explorador com o arquivo selecionado). ADR 0027.
- O FotoAtlas **sugere qual cópia fica** — **a da pasta mais organizada** (pasta de data, sem "(1)" ou "cópia" no nome, caminho mais curto) ou **a mais antiga**, você escolhe a regra — e você troca qual fica ou deixa o grupo de fora. Dá para revisar **um grupo por vez** ou **aceitar as sugestões de todos**; **nenhum grupo vem marcado**.
- Antes de remover: **prévia** com a lista do que sai, quantos e o espaço liberado, e confirmação explícita ("Entendi"). Na hora, o **SHA-256** da cópia que fica e de cada uma que sai é conferido de novo; se algo mudou (ou é o mesmo arquivo com outro nome), **aquele grupo é pulado e avisado**.
- O que sai vai **sempre para a Lixeira do Windows** (dá para restaurar por lá), nunca é apagado de vez: se o Windows fosse apagar de vez (disco sem Lixeira), nada sai. Celular, pendrive e cartão de memória nunca entram; nada é feito entre dispositivos diferentes; uma cópia de cada conteúdo sempre fica.
- Cada limpeza fica no diário e em **Tarefas** (pausar, continuar, cancelar o resto, tentar de novo os que ficaram, arquivo por arquivo com o motivo) e tem **relatório CSV** com o que saiu e qual cópia ficou. Fechar o app no meio não perde nada: ao abrir de novo, o FotoAtlas confere no disco o que já foi para a Lixeira e continua de onde parou.
- Catálogo na versão 11 (cópia `pre-migracao-v10-<data>.db` antes de migrar): a tabela de operações é refeita uma vez com os mesmos dados para aceitar o tipo novo (segunda exceção às migrações só aditivas, aprovada; ADR 0027). Um catálogo aberto pela 1.3.0-beta.5 não abre mais nas betas anteriores.
- **Números clicáveis** nos cartões dos dispositivos e no Início: "N arquivos sem backup", "N com cópia conferida" e as outras situações abrem a **Biblioteca já filtrada** por aquele dispositivo e situação (filtro novo **Situação**, que conta exatamente como os cartões, inclusive arquivos ainda não conferidos); "N arquivos repetidos" abre **Limpar repetidos** naquele dispositivo; "possivelmente corrompido" abre Tarefas. Cursor de mão e a dica **Ver estes arquivos**.
- Demonstração: pasta "Repetidos" (a mesma foto sintética em vários lugares) no `run-app.ps1 -DemoPersistente`. CLI: `dedupe sources | groups | plan | start | resume | retry | export`.
- Testes: Lixeira real do Windows com arquivos sintéticos (e unidade `subst` sem Lixeira, onde nada sai), arquivo alterado entre a prévia e a remoção, link físico, e a CLI morta em cada ponto da limpeza e no meio da recuperação.

## [1.3.0-beta.4] — 2026-11-20 (pré-lançamento)

### Adicionado
- **Mapa** na Biblioteca (ao lado de Lista): as fotos e os vídeos com local do filtro atual, agrupados pela proximidade, com o número de cada grupo. Roda do mouse, **+**/**−** e arrastar para navegar; clicar num grupo aproxima; clicar numa foto abre os detalhes; **Ver todos os locais** enquadra tudo. Diz quantos itens ficaram de fora por não ter local. ADR 0026.
- **Ver as fotos desta área:** a área visível do mapa vira o filtro **Área do mapa** (também atravessando a linha de data, no Pacífico) e a Biblioteca volta para a linha do tempo. O filtro entra nos filtros salvos.
- O mapa **funciona sem internet**, com contornos de países e estados embutidos (Natural Earth, domínio público). **Nenhum local sai do computador.**
- **Configurações › Mapa:** mapa online (OpenStreetMap), **desligado por padrão**. Ligar pede confirmação com o que é enviado (só a região do mapa que você olha e o endereço de internet do computador; nunca os locais das fotos, nomes de arquivos ou o catálogo). As imagens do mapa ficam só na memória.
- Demonstração: pasta "Viagens (mapa)" (fotos sintéticas com local) no `run-app.ps1 -DemoPersistente`.
- Teste de arquitetura: só a atualização e o mapa online acessam a internet.
- CI: o teste que grava cerca de 4 GB num VHD FAT32 roda sozinho, depois dos de desempenho (em paralelo, travava a E/S dos outros testes).

## [1.3.0-beta.3] — 2026-11-18 (pré-lançamento)

### Adicionado
- **Google Takeout em pasta:** os `.json` que acompanham as fotos do Google Fotos dão a data e o local de cada foto, **só no catálogo** (nenhuma foto é alterada). Reconhece os nomes do Takeout: `.supplemental-metadata.json`, nomes cortados, duplicatas `(1)` e fotos editadas (`-editado`), além do título de dentro do `.json`. A hora aparece como **do Google Fotos** (provável), e o local entra só quando a foto não tem o próprio. Foto ou vídeo numa pasta do Takeout **sem o seu `.json`** fica com **hora a confirmar**. `.json` que chegam depois (outra parte do Takeout) atualizam as datas sem ler as fotos de novo. ADR 0025.
- **Extrair zip do Google Takeout…** (em **Mais opções** do dispositivo com os `takeout-….zip`): prévia com quantas fotos, vídeos e `.json` vão sair, e extração para uma pasta escolhida pela cópia segura (diário, CRC do zip e SHA-256 conferidos, nada sobrescrito). Os zips **só são lidos** e nunca são apagados; a mesma entrada repetida em duas partes sai uma vez só.
- Catálogo na versão 10 (cópia `pre-migracao-v9-<data>.db` antes de migrar): tabela nova dos `.json` lidos e a origem de data "Google Fotos". A tabela de metadados é refeita uma vez com os mesmos dados (única exceção às migrações só aditivas; ADR 0025).
- Demonstração: pasta "Google Takeout" (pasta extraída e dois zips) no `run-app.ps1 -DemoPersistente`.

## [1.3.0-beta.2] — 2026-11-18 (pré-lançamento)

### Adicionado
- **RAW+JPEG e Live Photos como um item só** na Biblioteca, com o selo **RAW+JPEG**, **Live** ou **Agrupado**. O FotoAtlas reconhece, na mesma pasta, a foto e o RAW com o mesmo nome, e a Live Photo pelo identificador da Apple (mesmo com nomes diferentes) ou pelo mesmo nome com um vídeo de até 5 s. É **só visual, no catálogo**: nenhum arquivo muda, e a conferência, a comparação, o backup e a verificação continuam arquivo por arquivo. ADR 0024.
- **Copiar** um item agrupado leva todos os arquivos dele para a mesma pasta, com o mesmo sufixo se o nome já existir no destino. A prévia diz quantos vão junto e quantos não estavam marcados. **Reorganizar** leva o RAW e o vídeo junto com a foto, para a mesma pasta e com o mesmo nome final. A restauração de um arquivo danificado continua levando só ele.
- Detalhes do item com a lista de arquivos e **Desagrupar** (o grupo não volta sozinho). **Agrupar** os itens marcados, pela barra da seleção.
- A situação de backup de um item agrupado é a pior entre os arquivos dele: um RAW sem backup não fica escondido atrás de um JPEG com backup. Filtros por tipo, extensão e situação de backup mostram cada arquivo sozinho.
- Catálogo na versão 9 (só acréscimos; cópia `pre-migracao-v8-<data>.db` antes de migrar). O ExifTool passa a ler também o `ContentIdentifier` (só leitura).
- Demonstração: pasta "Fotos agrupadas" no `run-app.ps1 -DemoPersistente`. CLI: `items detect | list | split | group`.

## [1.3.0-beta.1] — 2026-11-15 (pré-lançamento)

### Adicionado
- **Fotos parecidas** (nova tela **Parecidas**): o FotoAtlas sugere grupos de fotos diferentes que parecem a mesma — a mesma foto em outro tamanho ou qualidade (como as enviadas por mensagem), mais clara, com um pequeno corte, ou tiradas em sequência —, cada grupo com o nível de confiança (**Quase idênticas**, **Muito parecidas**, **Talvez parecidas**) e um filtro por nível. **Comparar lado a lado** mostra cada foto grande, com resolução, tamanho, data, câmera, onde está e se tem backup. Dá para dizer **Não são parecidas** (o grupo não volta), **Tirar do grupo** uma foto (as duas com **Desfazer**), marcar fotos e **Copiar para…** pela cópia segura, e **Mostrar de novo as descartadas**. São só sugestões: nada é apagado, movido ou alterado, e a qualidade de nenhuma foto muda. A análise usa as miniaturas, roda devagar em segundo plano, espera as outras tarefas e nunca lê do celular para isso. ADR 0023.
- Catálogo na versão 8 (só acréscimos; cópia `pre-migracao-v7-<data>.db` antes de migrar). Um catálogo aberto pela 1.3.0-beta.1 não abre mais na 1.2.1.
- Demonstração: pasta "Fotos parecidas" no `run-app.ps1 -DemoPersistente`. CLI: `similar run | groups | dismiss | restore`.
- Teste de arquitetura: codificar imagem só é permitido no cache de miniaturas — o app nunca recodifica uma foto do usuário.
- Miniatura de último recurso para JPEG/PNG sem o Shell do Windows (lida em modo leitura, gravada só no cache).
- **Pré-lançamentos** (`1.3.0-beta.N`): cada item da Fase 9 é publicado no GitHub como pré-lançamento, com instalador e `.sha256`, para teste. O Sobre mostra "Versão 1.3.0-beta.1 (pré-lançamento)". ADR 0022.

### Alterado
- O aviso de versão nova e o "Atualizar agora" oferecem **só versões estáveis**: pré-lançamentos nunca aparecem, nem marcados como tal no GitHub nem com sufixo na versão. Quem estiver numa beta recebe a estável da mesma versão (ou mais nova), nunca uma mais velha; o "Procurar atualização agora" explica isso.
- O instalador aceita versões com sufixo (`FotoAtlas-1.3.0-beta.1-instalador.exe`); a CI passa a testar um pré-lançamento atualizado pela estável.

### Corrigido
- Versões com sufixo eram lidas como se não tivessem sufixo: quem estivesse numa `1.3.0-beta.2` nunca seria avisado da `1.3.0`.

## [1.2.1] — 2026-11-14

### Corrigido
- A interface podia travar por instantes durante o escaneamento, a conferência ou a cópia num disco lento (HD externo, pendrive): enquanto o Windows demorava para responder a uma leitura do disco, o FotoAtlas inteiro esperava junto. Agora só a tarefa espera e a interface continua respondendo. Causa: as chamadas ao Windows estavam marcadas como "leaf" no FFI, o que impede a coleta de lixo do Dart de parar aquela thread; como a coleta é de todos os isolates juntos, os outros ficavam parados até a chamada voltar. Só `GetLastError` continua leaf. Evidências e decisão no ADR 0008 (atualização de 2026-11-14).
- O teste de desempenho do escaneamento de 50 mil arquivos, que em runner lento da CI chegava a 90–118 ms de atraso (limite de 100 ms, mantido), volta a ter folga. Um teste de arquitetura novo impede `isLeaf` em funções que esperam o disco.

## [1.2.0] — 2026-11-14

### Adicionado
- **Atualizar agora:** o aviso de versão nova ganhou o botão **Atualizar agora**, ao lado de **Baixar**. Ele baixa o instalador da release oficial (github.com/LuccaBueno/fotoatlas) para uma pasta temporária, com progresso e **Cancelar**; confere se o SHA-256 do arquivo (relido do disco) é igual ao do `.sha256` da mesma release, e se não for apaga o download e avisa; pergunta antes de fechar, listando as tarefas em andamento, que são pausadas com segurança; e então inicia o instalador, fecha o FotoAtlas com segurança e, no fim da instalação, o abre de novo na versão nova. Nada acontece sem o clique e a confirmação do usuário. Sem internet, download interrompido ou arquivo diferente: avisa e não mexe em nada. A atualização nunca toca no catálogo nem nas configurações. ADR 0021.
- **Configurações › Atualizações › Procurar atualização agora:** consulta na hora (mesmo com a consulta ao abrir desligada) e diz se há versão nova (mostrando o aviso), se já está na mais nova ou se não deu para consultar.
- Instalador: com `/ATUALIZARDOAPP=1`, espera o FotoAtlas fechar sozinho (até 2 min, nunca fecha à força) e o abre de novo no fim. Sem o parâmetro, continua recusando atualizar com o app aberto.
- `tools/scripts/build-installer.ps1` grava o `.sha256` ao lado do instalador.
- Testes: download conferido, SHA-256 errado, arquivo trocado, conexão que cai, servidor mudo, cancelar, sem internet, `.sha256` ausente ou de outro arquivo; fluxo completo na interface; encerramento seguro antes de sair; e, na CI, o instalador com os argumentos do app esperando o app fechar e reabrindo-o com o catálogo intacto.

## [1.1.0] — 2026-11-14

### Adicionado
- **Aviso de versão nova:** ao abrir, no máximo uma vez por dia, o FotoAtlas pergunta ao GitHub qual é a versão mais nova (sem enviar nenhuma informação do usuário). Se houver, aparece uma faixa discreta no topo com **Baixar** (abre a página da versão no navegador) e **Agora não**. Nunca baixa nem instala nada sozinho; sem internet, nada acontece. Desligável em Configurações › **Atualizações**. ADR 0020.

### Corrigido
- O aviso "Cópia iniciada. Acompanhe em Tarefas." não sumia (no Flutter atual, um aviso com botão fica fixo por padrão). Agora ele e os de verificação e reorganização somem sozinhos depois de alguns segundos e ao clicar em **Ver em Tarefas**. O aviso "Desfazer" da correção de relógio também some sozinho.

### Removido
- `docs/assets/logo-conceito.jpg`, que não era mais usada.

### Documentação
- README começa com a seção **⬇️ Baixar**: botão para a versão mais recente, três passos e o aviso de que "Source code" não é o programa. A descrição e o site do repositório no GitHub apontam para o download.
- README de portfólio: logo atual (globo com lupa, gerada por `app/tool/gen_app_icon.dart` em `docs/assets/logo.png`), capturas do modo demonstração com dados sintéticos (Início, Biblioteca, Comparar, Reorganizar, Tarefas), GIF da comparação e seções "Destaques técnicos" e "Arquitetura" (diagrama Mermaid).

## [1.0.0] — 2026-11-06 — Primeira versão estável

Mesmas funções da 0.8.0, agora como versão estável, com o instalador publicado na página de versões do GitHub.

## [0.8.0] — 2026-11-06 — Fase 8: Distribuição

### Ajustes de usabilidade (depois do teste da Fase 8)
- **Desinstalar:** as duas perguntas Yes/No seguidas, com sentidos opostos, viraram botões com o texto da ação, em português: **Desinstalar** / **Cancelar** no começo e **Manter catálogo** (padrão) / **Apagar catálogo (vai para a Lixeira)** no fim. "Manter catálogo" fica no lugar de "Desinstalar": um clique repetido não apaga nada. A CI agora clica nesses botões, inclusive em "Apagar catálogo", e confere a pasta na Lixeira.
- **Biblioteca com filtro:** o cabeçalho do momento mostra "1 de 4 itens" quando o filtro deixa só parte dele visível.

### Adicionado — Fase 8: Distribuição
- **Instalador para Windows** (`FotoAtlas-<versão>-instalador.exe`, Inno Setup), em português e sem pedir permissão de administrador. Instala em `C:\Users\<usuário>\AppData\Local\Programs\FotoAtlas`, com atalho no menu Iniciar e (opcional, vem marcado) na área de trabalho. Já inclui o ExifTool e o FFmpeg; não precisa do .NET nem do "Visual C++ Redistributable".
- **Atualizar** é instalar a versão nova por cima: o catálogo, os backups e as configurações (`C:\Users\<usuário>\AppData\Roaming\FotoAtlas`) e as miniaturas ficam intactos. Com o FotoAtlas aberto, o instalador pede para fechá-lo e nunca o fecha à força.
- **Desinstalar** remove o programa e os atalhos e, no fim, pergunta o que fazer com o catálogo, as configurações e as miniaturas. O padrão é manter (reinstalar continua de onde parou); apagando, as pastas vão para a Lixeira.
- **Ícone do FotoAtlas** (o globo com lupa do menu lateral) no lugar do ícone padrão do Flutter: janela, barra de tarefas, executável, instalador e Aplicativos instalados.
- Configurações › **Sobre o FotoAtlas**: versão instalada e a pasta do catálogo e das configurações.
- `tools\scripts\build-installer.ps1` gera o instalador; `tools\scripts\test-installer.ps1` instala, atualiza e desinstala de verdade numa máquina limpa (job "Instalador" da CI). Guia para usuários em `docs\instalacao.md`. ADR 0019.

## [0.7.0] — 2026-10-31 — Fase 7: Integridade periódica

### Ajustes de usabilidade (depois do teste das Fases 6 e 7)
- **Arquivo danificado no cartão do dispositivo:** em vez de "1 arquivo que ainda não dá para saber" (cinza), aparece em vermelho **"1 arquivo possivelmente corrompido — Ver e restaurar"**, que abre Tarefas. A cópia boa no outro dispositivo, cuja única outra cópia se danificou, passa a contar como **"sem backup"**.
- **Início:** o painel de backup explica esses arquivos com texto próprio ("o conteúdo mudou sem a data mudar — sinal de dano no disco"), e não mais como "o conteúdo ainda não foi conferido".
- **Depois de restaurar:** o arquivo sai de "Possivelmente corrompidos" e vai para **"Restaurados e resolvidos"**, com "Restaurado — a cópia boa está em IMG_0003_1.jpg" e o botão **"Marcar como resolvido"** (só no catálogo). O arquivo danificado continua onde está, sem ser apagado. Ele também sai do aviso do Início e da situação de backup. Se o mesmo arquivo for regravado e se danificar de novo, volta a pedir atenção.
- **Biblioteca logo depois do escaneamento:** as fotos e vídeos aparecem sem esperar a conferência (antes, um celular de 106 GB deixava a Biblioteca quase vazia por quase 1 hora), com a data do nome ou do arquivo e o selo **"conferindo…"**. Conforme a conferência avança, viram itens normais (sem duplicar). Enquanto conferem, não dá para marcá-los, e só aparecem sem filtro ou com filtros de dispositivo, tipo e extensão.
- **Documentos:** todos os `.md` são salvos em UTF-8 com BOM (o `Get-Content` do Windows PowerShell 5.1 trocava os acentos), e as instruções usam caminhos completos do Windows (ex.: `%USERPROFILE%\AppData\Local\Temp\fotoatlas_demo_persistente`), nunca variáveis no formato do cmd nem caminhos estilo Linux. `tools\scripts\check-docs.ps1` confere isso (também na CI).
- CLI: `verify problems` mostra se cada arquivo está pendente, restaurado ou resolvido; `verify resolve ITEM`.
- Catálogo v7 (só acrescenta uma coluna; backup automático antes da migração).

### Adicionado — Fase 7: Integridade periódica
- **Verificar integridade** (Dispositivos › Mais opções, no cartão de um disco, pasta ou celular; ou "Verificar…" com itens marcados na Biblioteca): o FotoAtlas lê cada arquivo de novo e compara com o conteúdo conferido antes. **Só lê**: nenhum arquivo é alterado, movido ou apagado. Antes de começar, diz quantos arquivos e quanto vai ler; dá para escolher "Tudo" ou "Só o que não é conferido há mais de N dias".
- Resultado de cada arquivo: **inalterado**; **alterado** (o conteúdo e a data de modificação mudaram — alguém editou); **possivelmente corrompido** (o conteúdo mudou, mas a data não — sinal de dano no disco); "não está mais no lugar" e "não deu para ler agora", que nunca fazem o arquivo ser considerado apagado. Em discos FAT, a diferença de exatamente 1 hora do horário de verão não disfarça um dano.
- **Possivelmente corrompidos** (Tarefas): cada arquivo com as **outras cópias conferidas** do conteúdo original (em que dispositivo e pasta, se está conectado, se é no mesmo disco, quando foi conferida) e **"Restaurar desta cópia…"**: abre a prévia da cópia segura (Fase 5) e só grava depois de você confirmar. A cópia boa é gravada **na mesma pasta, com outro nome** (`foto_1.jpg`); o arquivo danificado nunca é substituído nem apagado. Se a "cópia boa" também tiver se estragado, a cópia segura percebe e não grava. "A mudança é esperada…" aceita o conteúdo atual (só no catálogo).
- Arquivo possivelmente corrompido deixa de contar como cópia de segurança (na situação de backup, na Comparar e como origem de cópias) até ser restaurado ou regravado.
- **Verificação periódica** (Configurações): ligada por padrão, confere de novo o que não é conferido há mais de 90 dias (30, 90, 180 dias ou 1 ano). É **leve**: lê devagar, espera quando o FotoAtlas está escaneando, conferindo, copiando ou reorganizando, pode ser pausada e continua de onde parou. **Celulares nunca** são verificados sozinhos — só quando você pede.
- Tarefas: verificações em andamento e histórico (pausar, continuar, cancelar, "Ver arquivos"). Início: aviso de arquivos possivelmente corrompidos e de discos que não são verificados há tempo, com "Verificar agora".
- Fechar o app no meio de uma verificação é seguro: ela fica "interrompida" e continua de onde parou, sem repetir arquivos.
- CLI: `verify start|resume|status|problems|restore|accept|schedule|tick`.
- Demonstração: `run-app.ps1 -DemoPersistente` gera a pasta "Integridade" ("HD fotos" e "HD cópia"); `tools\scripts\demo-danificar.ps1` simula o dano no disco (ou, com `-Editar`, uma edição) só dentro da pasta da demonstração.
- Catálogo v6 (só acrescenta tabelas e colunas; backup automático antes da migração). ADR 0018.

## [0.6.0] — 2026-10-31 — Fase 6: Reorganização

### Ajustes de usabilidade (depois do teste das Fases 6 e 7)
- **Prévia da reorganização:** o caminho aparece com a letra da unidade (`C:\Users\…`), nunca o caminho técnico do volume (`\\?\Volume{…}`). Mensagens de erro de leitura/gravação também deixaram de mostrá-lo.
- **Árvore da prévia:** nomes cortados ("IMG_20240713_…") mostram o nome completo ao passar o mouse, nas pastas e nos arquivos.
- **Desfazer com arquivo editado:** a decisão aparece direto no cartão da tarefa — "1 arquivo mudou depois da reorganização", com **"Devolver mesmo assim"** e **"Deixar onde está"** —, sem precisar abrir Detalhes.
- **Remover pastas vazias:** as pastas vêm **desmarcadas** (é uma remoção), com o botão **"Marcar todas"**.
- **Biblioteca:** um momento que atravessa a meia-noite (ex.: 23:30–00:15) aparece **uma vez só, no dia em que começa**.

### Adicionado — Fase 6: Reorganização
- **Reorganizar…** (Dispositivos, no cartão de um disco ou pasta): organiza as fotos e vídeos dentro do **mesmo disco**, movendo sem copiar (rápido, não ocupa espaço). Modelos: por ano e mês, por ano e dia, **por ano e momento** (`2024/2024-07-13 Aniversário da Ana`; momento sem nome usa a hora em que começou, `2024-07-13 14h03`), por tipo e ano, por ano e câmera, mesma estrutura ou tudo junto. Fotos sem hora confiável vão para "Sem data confirmada" (nome configurável); nomes que o Windows não aceita são ajustados.
- **Prévia em árvore "antes → depois"**: de onde cada arquivo sai, para onde vai, pastas novas, pastas que ficam vazias, nomes repetidos (ganham `_1`, `_2`… ou esperam a sua decisão) e o que fica onde está (o que não é foto nem vídeo, ou ainda não teve a data lida). Arquivos de edição `.xmp`/`.aae` com o mesmo nome vão junto com a foto.
- **Desfazer** (Tarefas): devolve cada arquivo ao lugar exato de antes, mesmo depois de fechar e abrir o app. Antes de confirmar, avisa quais arquivos mudaram desde a reorganização — esses só voltam se você confirmar —, quais sumiram e quais lugares antigos já têm outro arquivo (nada é sobrescrito).
- **Remover pastas vazias…** (Tarefas): as pastas que ficaram vazias nunca são apagadas sozinhas. Esta ação lista cada uma, você escolhe e confirma; só sai pasta sem nada dentro (nem arquivo oculto, como `Thumbs.db`), conferida de novo na hora.
- Para organizar em **outro disco**, o assistente oferece a cópia conferida ("Copiar para outro disco…"): a origem fica como está. **Celular nunca é reorganizado.**
- **Disco principal** (Dispositivos › Mais opções): destino sugerido nas cópias.
- Os modelos novos (`{hora}`, `{minuto}`, `{segundo}`, `{momento}`) também valem na cópia.
- Diário e recuperação: cada arquivo movido fica registrado antes de mover; se o app fechar no meio, ao abrir ele confere o disco e continua de onde parou. Testes de falha matam o processo em cada etapa (reorganização, Desfazer e a própria recuperação).
- CLI: `reorg plan|start|resume|undo|resolve|folders|status`; `recover` também cobre a reorganização.
- Demonstração: `run-app.ps1 -DemoPersistente` gera a pasta "HD bagunçado" para testar.
- Catálogo v5 (só acrescenta duas colunas no diário; backup automático antes da migração). ADR 0017.

## [0.5.0] — 2026-10-30 — Fase 5: Cópia segura

### Ajustes de usabilidade (depois do teste da Fase 5)
- **Comparar**: abas com "contém/contido" — **"Em A, não contido em B — faltam"**, **"Em B, não contido em A"** e **"Contido em A e em B"** — e dica em cada aba citando os nomes reais dos lados (ex.: "Arquivos de "Pixel de Teste" que "HD" ainda não contém").
- "Copiar para B…" desabilitado explica o porquê: "Marque arquivos ou clique em "Selecionar todos os resultados"". Dicas também em "Selecionar todos os resultados", "Adicionar pasta ou dispositivo", "Adicionar momento", "Filtrar por data ou câmera", nos tipos, em "Comparar", "Trocar A e B" e "Conferir agora".
- **Assistente de cópia**: o caminho completo do destino aparece abaixo de "Para onde" (quebrando linha, com dica); na lista, nome e caminho em duas linhas. Quando tudo já está no destino, sugere o próximo passo: escolher outro destino ou **"Adicionar dispositivo…"** direto do assistente (um disco novo vira o destino).
- **Tarefas › Detalhes**: lista os arquivos copiados e conferidos (origem → onde ficou), destaca os **salvos com outro nome** com o porquê ("IMG_20240502_120000.jpg → salvo como IMG_20240502_120000_1.jpg porque o nome já existia na pasta") e os **não copiados com o motivo** (já estava lá idêntico, você escolheu não copiar, erro). A lista completa continua no relatório exportado.

### Adicionado — Fase 5: Cópia segura
- **Copiar o que falta**, com conferência: "Copiar para B…" na Comparar (todos os resultados ou os marcados) e "Copiar para…" com itens marcados na Biblioteca abrem um assistente com **prévia** antes de gravar qualquer coisa: quantos arquivos e quanto espaço, o que o destino já tem (mesmo conteúdo, outro nome), espaço livre e quanto sobra, nomes que já existem, arquivos acima de 4 GB num disco FAT32, nomes ajustados para o Windows, itens sem data ou com hora incerta e as pastas que vão ser criadas. Organização por ano e mês (padrão), por dia, por tipo e ano, mantendo a estrutura da origem ou tudo numa pasta.
- **Cada arquivo é conferido**: gravado numa pasta temporária do destino, enviado ao disco, relido e comparado pelo conteúdo com a origem; só então aparece no destino. Nada é sobrescrito (nome ocupado vira `_1`, `_2`… ou espera a sua decisão) e a origem nunca muda. A data de modificação da origem é mantida.
- **Celular como origem**: o arquivo é lido pelo cabo USB e gravado direto na pasta temporária do destino; se o celular sair no meio, a cópia pausa sem deixar nada pela metade e continua quando ele voltar.
- **Diário e recuperação**: toda etapa de cada arquivo fica registrada. Se o FotoAtlas fechar, travar ou o computador desligar no meio, ao abrir ele confere o disco, termina o que já estava copiado e conferido e deixa o resto esperando "Continuar". Rodar a recuperação de novo não muda nada.
- **Tela Tarefas**: cópias em andamento com progresso (o arquivo do momento e se está copiando ou conferindo), pausar, continuar, cancelar o que falta (o que já foi copiado fica), decidir nomes repetidos ("Copiar com outro nome" ou "Não copiar"), tentar de novo os que não foram copiados, arquivos desconhecidos na pasta temporária (listados, nunca apagados) e **exportar o relatório** (CSV).
- Falta de espaço, disco de destino ou origem desconectados pausam a cópia com o motivo na tela; uma pasta da origem que sumiu no meio aparece como "não copiado", sem marcar o arquivo como apagado.
- CLI: `copy plan`, `copy start … --yes`, `copy resume`, `copy retry`, `copy status`, `copy export` e `recover`.
- Helper: `devices.pullToFile` (grava só arquivos novos `.part` dentro de `.fotoatlas-tmp`).
- Testes de falha: o processo é morto em cada etapa da cópia (11 pontos) e no meio da própria recuperação; a recuperação roda 3 vezes sem efeito colateral e a cópia termina sem perda nem sobrescrita. Falta de espaço e FAT32 com arquivo de mais de 4 GB em discos virtuais (VHD) na CI.
- Demonstração: o HD do celular simulado tem um arquivo com o mesmo nome de uma foto que falta (para ver o `_1`); com `-DemoPersistente -CelularSimulado` o Pixel lê devagar e dá para "desplugá-lo" no meio da cópia.
- Documentos: ADR 0016 (cópia segura) e `docs/backup-e-restauracao.md` (o que é garantido e a limitação de queda de energia).

### Mudado
- Fechar o app com uma cópia em andamento pergunta antes e, ao fechar, pausa a cópia com segurança (o arquivo do momento volta para a fila).

## [0.4.0] — 2026-10-29 — Fase 4: Metadados e Biblioteca

### Ajustes de usabilidade (depois do teste da Fase 4)
- Situações de backup com nomes claros: **"Sem backup (só em 1 lugar)"**, "Parece ter cópia (falta conferir)", "Tem cópia conferida", **"Backup em outro disco"**, "Ainda não dá para saber".
- Filtros **"Horário do dia"** e **"Hora confiável?"** (antes "Horário" e "Hora"); "Mostrar tudo, menos os marcados" no lugar de "Excluir os marcados (NÃO)"; contagens com unidade.
- Momentos: nome descritivo quando não têm nome ("Sábado de manhã"); um instante só mostra "09:00"; botão "Opções" maior e menu pelo clique direito no cabeçalho.
- **Ajuda**: dica em ícones, selos, chips e botões (o selo de backup diz onde o arquivo está); botão **"?"** na navegação com a ajuda e a legenda da tela aberta; **guia de primeiros passos** na primeira abertura (pode pular e rever pelo "?").
- **Corrigir o relógio**: novo modo padrão "Sei a hora certa de uma foto", com a frase do que vai mudar antes da prévia.
- Data de **1º de janeiro às 00:00:00** em ponto (relógio zerado) passa a ser hora incerta e vai para "Hora a confirmar"; catálogos existentes são recalculados ao abrir, sem reler os arquivos.

### Adicionado — Fase 4: Metadados e Biblioteca
- **Biblioteca** com três visões: **linha do tempo única** pela hora real da captura (até os segundos), intercalando fotos e vídeos de todos os dispositivos, com cabeçalhos de mês, dia e **momento**; **grade**; e **lista**. Navegação ano → mês → dia → momento ao lado. Conteúdo idêntico em vários lugares aparece uma vez.
- **Data e hora da captura**: lidas do EXIF (com subsegundos e fuso), do vídeo (UTC), do nome do arquivo (celular, câmera, WhatsApp, Pixel, prints, Dropbox) ou da data do arquivo, nessa ordem (configurável). Cada item guarda a origem e a confiança (confiável, provável, incerta); **hora incerta** aparece sinalizada, com "A hora está certa" e "Corrigir a hora…". Fuso padrão America/Sao_Paulo, com o antigo horário de verão.
- **Momentos automáticos** por intervalo sem fotos (padrão 2 h, configurável), considerando todos os dispositivos. **Nomear, juntar, separar** e voltar ao automático pelo cabeçalho; as edições ficam fixas nos recálculos. Hora incerta fica em **"Hora a confirmar"** até ser confirmada.
- **Corrigir o relógio de um dispositivo** (ex.: câmera 1 h adiantada, ano errado), com prévia "antes → depois", o item de outro dispositivo que fica ao lado e o efeito nos momentos; também calcula o deslocamento por duas fotos tiradas no mesmo instante. Só no catálogo; **Desfazer** na hora ou em Configurações.
- **Filtros em chips**: ano, dispositivo, câmera, tipo, situação de backup, **horário** (faixa, inclusive atravessando a meia-noite; período do dia; dia da semana), **momento**, hora (confiança, a confirmar, corrigidas, conflitantes) e mais (período de datas, sem data, tamanho, resolução, duração, GPS, erro de leitura); busca por nome, pasta ou momento; **filtro avançado E/OU/NÃO**; **filtros salvos**.
- **Seleção em massa**: clique, Ctrl+clique, Shift+clique, Ctrl+A ("todos os resultados", não só os visíveis), inverter, tirar da seleção por critério; barra fixa com itens, tamanho, arquivos e situação de backup.
- **Painel de detalhes** com todas as localizações (conectado/desconectado), câmera, dimensões, exposição, GPS, duração e todas as datas encontradas.
- **Miniaturas em cache** (Shell do Windows pelo helper; FFmpeg para vídeos; miniatura embutida no EXIF, inclusive do celular lendo só o começo do arquivo).
- **Comparar**: momento como parte do escopo (em todos os dispositivos ou só num) e filtro por período/câmera; escopos salvos guardam os dois.
- **Configurações › Datas e momentos**: intervalo dos momentos, fuso, ordem das datas, histórico de correções de relógio com desfazer, situação do leitor de metadados.
- Leitura de metadados automática depois da conferência (ExifTool e ffprobe, só leitura), com progresso, pausa e "ler de novo os que deram erro"; sem o ExifTool, as datas vêm do nome e da data do arquivo e se completam quando ele existir.
- `tools/scripts/get-tools.ps1`: baixa ExifTool 13.60 e FFmpeg 8.1 LGPL com SHA-256 conferido (não versionados).
- Celular simulado com fotos com EXIF de verdade e uma pasta **"Câmera"** com o relógio 1 h adiantado (para testar a linha do tempo, os momentos e a correção).
- Helper: `thumbnails.get` e `devices.readHead` (grava só arquivos novos dentro da pasta de cache).
- Catálogo v4 (aditivo): data efetiva, momentos, edições de momentos e correções de relógio (ADR 0014 e 0015).
- Desempenho medido: 100 mil itens — filtros de 100 a 370 ms (exigido < 1 s), recálculo dos momentos em ~1,4 s.

### Mudado
- **Modo demonstração avisado na tela**: com `run-app.ps1 -Demo` ou `-CelularSimulado`, uma faixa fixa no topo diz "Modo demonstração — tudo será descartado ao fechar", e a pergunta ao fechar e a tela "Encerrando com segurança…" avisam que nada será mantido (antes prometiam "continua de onde parou", o que não vale nesse modo).
- **Fechar com tarefas em andamento pergunta antes**: "Há tarefas em andamento: …" com o progresso de cada uma (escaneamento, conferência, backup do catálogo) e "Continuar trabalhando" (padrão) ou "Fechar mesmo assim". Sem nada em andamento, fecha direto.
- **Se a leitura de dispositivos cair** (fora do fechamento), o app avisa: o que estava em andamento foi interrompido sem perder nada; a conferência continua sozinha quando o celular volta e o escaneamento continua em "Retomar".
- **Um botão só, "Adicionar dispositivo"**, em Dispositivos e no seletor da Comparar, no lugar de "Adicionar pasta", "Adicionar celular" e "Adicionar unidade". A janela lista sozinha o que está conectado: celulares com a situação ("Pronto", "Bloqueado", "Falta permitir o acesso"), unidades (HD, SSD, pendrive, cartão — as já cadastradas aparecem como "Já cadastrada") e "Escolher uma pasta…", com "Procurar de novo".
- **"Escanear" pergunta o quê**: "Tudo" ou "Só algumas pastas". As pastas aparecem em árvore, lidas do dispositivo na hora (só leitura; abrir a janela não cataloga nada), cada uma com "escaneada em …" ou "ainda não escaneada" e o tamanho pelo último escaneamento ("tamanho desconhecido" se nunca foi escaneada). No celular com um armazenamento só, ele já aparece aberto. Marcar uma pasta inclui as de dentro.
- Na Comparar, depois de adicionar um dispositivo novo, a mesma pergunta aparece antes de escanear.

### Adicionado
- **`run-app.ps1 -DemoPersistente`**: demonstração mantida entre aberturas, sempre em `%USERPROFILE%\AppData\Local\Temp\fotoatlas_demo_persistente` (apagável pelo `clean-temp.ps1`), para testar a retomada de verdade. Com `-CelularSimulado`, os celulares simulados são gerados uma vez na mesma pasta e o Pixel lê devagar (3 s por arquivo), para dar tempo de fechar no meio da conferência. O gerador ganhou `--leitura-lenta MS`.
- **Várias pastas num escaneamento só** (core `scans.start(fonte, folders: [...])`; CLI `scan start FONTE --folder A --folder B`). Continua parcial e honesto: só confirma ausências dentro das pastas lidas; a comparação de partes não escaneadas dá "Resultado incompleto".
- O cartão do dispositivo mostra **quais pastas já foram escaneadas** (e quando) e avisa que o resto ainda não foi; o próximo "Escanear" já sugere as mesmas pastas. Depois de um scan do dispositivo inteiro, pastas escaneadas sozinhas mais tarde aparecem como "atualizadas depois".
- Core: `scans.listFolders`, `sources.folderStats`, `sources.listDrives`, `SourceView.scannedFolders`/`wholeScannedAt`/`scannedAt()`.

### Corrigido
- **O app não fechava pelo X** (o botão ficava vermelho e a janela continuava aberta). O encerramento esperava, sem prazo, o fim de streams cujos ouvintes estavam pausados (telas fora de vista) — o que nunca acontece no Dart — e ainda até 10 s por worker de scan/conferência, o backup do catálogo e o helper. Agora fechar **sempre funciona**: aparece "Encerrando com segurança…" com o que falta (pausar o escaneamento, pausar a conferência, terminar o backup, encerrar a leitura de dispositivos, fechar o catálogo); cada etapa tem prazo, o helper é finalizado se não responder (ex.: preso numa leitura do celular) e o app sai em no máximo 12 s. O que ficou pela metade continua de onde parou ao abrir de novo (ADR 0013).
- Fechar o catálogo podia voltar antes de o arquivo do banco ser fechado de verdade (reabrir logo em seguida dava "database is locked") e esperava, sem fim, consultas reativas de telas fora de vista; agora só volta com o arquivo fechado e não depende dessas consultas.
- Teste de desempenho da cobertura (100 mil arquivos) falhava às vezes na suíte completa por rodar em paralelo com o de 50 mil arquivos (1,5 s sozinho; até 5,4 s competindo, limite de 5 s). Os dois agora rodam em sequência, num arquivo só (`test/perf/perf_test.dart`).
- Na tela Dispositivos vazia, "Adicionar dispositivo" aparecia no topo e no centro; agora só no centro.
- Ao fechar durante a conferência do celular, o terminal mostrava `Unhandled Exception: HelperException(helper_crashed)`: um pedido ao helper feito com o encerramento em andamento ficava pendente sem ninguém esperando e falhava quando o helper era finalizado. Agora nenhum pedido fica órfão e nada novo vai para o helper durante o encerramento (ADR 0013).
- CI: os testes de desempenho (geram 50 mil arquivos e saturam o disco) passam a rodar sozinhos, depois dos outros; rodando juntos, atrasavam testes de encerramento até o limite de 30 s.
- A conferência do celular gravava os resultados em lotes de 32: fechar no meio refazia pelo USB o que já tinha sido lido. Agora cada arquivo é gravado na hora e, ao reabrir, a conferência continua exatamente de onde parou.
- O cartão dizia "mas 0 pastas não puderam ser lidas" depois de um scan de uma pasta só; agora diz "Só algumas pastas foram escaneadas".
- "Retomar" de um scan pausado de uma pasta só falhava pelo app (pedia a fonte inteira); agora retoma o mesmo scan.

## [0.3.0] — 2026-10-28 — Fase 3: Celular (leitura)

### Adicionado
- **Celulares (Android e iPhone) pelo cabo USB, só leitura** (ADR 0012). O helper lê o aparelho pelo Windows Portable Devices com um interop próprio que **não declara nenhum método de gravação, movimentação ou exclusão**, e abre a sessão pedindo só leitura. Pendrives e cartões que o Windows também mostra como "dispositivo portátil" ficam fora da lista de celulares.
- **Adicionar celular** (Dispositivos e no seletor da Comparar): lista os aparelhos conectados com a situação — "Pronto", "Bloqueado" (desbloqueie e escolha "Transferência de arquivos") ou "Falta permitir o acesso" ("Permitir" no Android, "Confiar" no iPhone). No iPhone, aviso para usar **"Manter originais"** em Ajustes › Fotos.
- **Escanear o celular** pasta por pasta, com os armazenamentos (interno, cartão SD) como primeiras pastas, pausável e retomável. Pastas privadas de apps (`Android/data`, `Android/obb`) e caches de miniaturas ficam de fora.
- **Conferência de conteúdo do celular**: o SHA-256 é calculado no helper, lendo o arquivo pelo USB, com detecção de arquivo que mudou depois do scan ou durante a leitura.
- **Comparar celular × HD**: o celular é uma fonte como as outras (aparelho inteiro, um armazenamento ou uma pasta como DCIM). O celular conta como disco próprio: foto no celular e num HD de identidade confiável = backup em disco independente.
- **Escanear só uma pasta** (CLI `scan start FONTE --folder P`; no core, `scans.start(fonte, folder: …)`), útil no celular: o scan fica parcial, só confirma ausências dentro da pasta, e a comparação dá "Resultado incompleto" para pastas do escopo que ainda não foram escaneadas.
- **"Não dá para confirmar que estão em discos diferentes"**: quando uma cópia conferida (🟢) está num disco que o Windows não identifica com certeza (ex.: SSD NVMe com número de série zerado), o Início e o cartão do dispositivo explicam por que ela não aparece como 🔵 disco independente (R1).
- `tools/scripts/clean-temp.ps1 [-Simular]`: apaga só as pastas de `%USERPROFILE%\AppData\Local\Temp` que começam com `fotoatlas_`, deixando intactas as que estão em uso.
- O mesmo celular é reconhecido pelo número de série, mesmo em outra porta USB.
- **Celulares simulados** para testes e demonstração sem aparelho: `--fake-devices` no helper / `FOTOATLAS_FAKE_DEVICES`, gerador `tools/fixtures/bin/gen_phone_demo.dart` e `run-app.ps1 -CelularSimulado`.
- **CLI**: `devices` e `sources add-phone CELULAR [--name N]`.
- **Schema v3** (aditivo): `sources.device_serial`, `sources.device_platform`, `file_instances.device_object_id`, com teste de migração a partir da v1 e da v2.
- Protocolo do helper: `devices.list`, `devices.listChildren`, `devices.hashObject`; o cliente aceita eventos por pedido e cancelamento (`system.cancel`).

### Corrigido (teste com celular real)
- **Conferência no celular real falhava em quase todos os arquivos** com "Erro de leitura no dispositivo (0x800700AA)" (aparelho ocupado): o helper não fechava de verdade o stream de leitura de cada arquivo (o wrapper COM do .NET só o liberava quando o coletor de lixo rodava), e o celular aceita uma transferência por vez. Agora o stream é liberado na hora, depois de ler até o fim (ADR 0012, atualização).
- Testes deixavam pastas em `%USERPROFILE%\AppData\Local\Temp` (`fotoatlas_app_test_*`, `fotoatlas_test_*`, `fotoatlas_cli_phone_build_*`): a remoção falhava em silêncio quando um arquivo ainda estava preso por instantes, e nos testes do app só era registrada depois da preparação. Agora toda pasta de teste é apagada com novas tentativas (até ~10 s) e o teste **falha** se sobrar algo; o `run-app.ps1` apaga o catálogo de demonstração e os celulares simulados quando o app fecha.
- Mensagens com acento dos scripts PowerShell saíam trocadas no Windows PowerShell 5.1 (arquivos sem BOM).

### Segurança
- Teste de integração com VHD abria o helper sem celulares simulados e listaria um celular real plugado; agora usa uma pasta vazia de simulados, e o teste de arquitetura falha se algum teste abrir o core com acesso a celulares reais.
- Desconectar, bloquear o celular ou o helper cair no meio do scan ou da conferência **nunca** marca arquivo como ausente nem como erro: o scan fica "interrompido" e retoma das pastas pendentes; o que faltava conferir continua pendente (regras 9 e 10).
- Uma falha ao ler um item de uma pasta do celular marca a pasta inteira como não lida (nada abaixo dela vira ausente), em vez de pular o item.
- Teste no helper falha se o interop WPD ganhar qualquer método fora da lista de leitura.

### Evidências (critérios da Fase 3)
- Celular simulado × HD pela CLI compilada com o **helper real**: lista, cadastra, escaneia (6 arquivos), confere e compara — faltam 3, nos dois 3, só em B 1; com o celular "desplugado", continua listado e a comparação usa o último scan.
- Desconexão no meio do scan (helper real, após N listagens): `interrupted`, `PRAGMA integrity_check = ok`, nenhum arquivo ausente; reconectado com IDs de objeto novos, retoma e termina com a contagem exata. O mesmo no core com IDs que mudam entre sessões, e foto apagada no celular só vira ausente num scan completo.
- Kill do processo no meio do scan do celular → retomar termina com 6 arquivos, sem duplicar.
- Interop WPD real testado sem aparelho (objetos do próprio Windows: propriedades, chaves, gerenciador).
- Teste do usuário com celular simulado no app: Pixel × HD → faltam 3, só em B 1, nos dois 3.
- **Celular real, somente leitura** (Samsung Galaxy M54, Android por MTP, catálogo de demonstração em `%USERPROFILE%\AppData\Local\Temp`): `devices` → pronto, 1 armazenamento ("Armazenamento interno", 241,6 GB, 49,4 GB livres); scan só de `DCIM/Camera` → **6.596 arquivos** (6.255 JPG, 286 MP4, 55 HEIC; 106,8 GB = 99,5 GiB), 1 pasta, 0 erros; conferência → 6.596 conferidos, 0 erros, 0 alterados, em 47 min (~37 MB/s), nenhum conteúdo repetido. Nada foi gravado no aparelho: a sessão WPD é aberta só para leitura e o interop não tem métodos de gravação. A primeira conferência falhou em 6.575 arquivos (0x800700AA) e levou à correção acima.

## [0.2.0] — 2026-10-27 — Fase 2: Conteúdo e cobertura

### Requisitos ajustados (sem implementação ainda)
- **Data e hora da captura (até segundos) como cidadã de primeira classe** — spec §3.2, §8.1–8.3, §10, §12 e §16; ROADMAP das Fases 4 e 6: linha do tempo única intercalando todos os dispositivos pela hora real; **momentos** automáticos (intervalo sem fotos, padrão 2 h) que o usuário pode nomear, juntar e separar, usados como filtro, escopo na Comparar e no modelo de organização `{ano}/{ano}-{mes}-{dia} {momento}/`; filtros por faixa de horário, período do dia e dia da semana; correção de relógio por dispositivo de captura com prévia, só no catálogo; hora de baixa confiança sinalizada e fora dos momentos automáticos até ser confirmada.

### Adicionado
- **Conferência de conteúdo (SHA-256)** em segundo plano, um leitor por disco físico, em isolates (ADR 0010). Lê os arquivos só para leitura, sem baixar placeholders do OneDrive, e detecta arquivo que mudou depois do escaneamento ou durante a leitura (tamanho e data antes e depois). Erro de leitura fica registrado com o motivo e nunca vira "ausente". Pausar/continuar; "tentar de novo" para os que falharam; começa sozinha depois de cada escaneamento e quando um dispositivo conecta. Retomada exata depois de o processo ser morto.
- **Duplicatas exatas e cobertura de backup**: 🔴 só 1 cópia, 🟡 provável cópia (falta conferir), 🟢 cópia conferida no mesmo disco, 🔵 backup em disco independente, ⚪ desconhecido. O mesmo arquivo visto por duas fontes sobrepostas conta uma vez; disco de identidade incerta nunca conta como independente; dispositivo desconectado continua contando. Espaço ocupado por arquivos repetidos, por dispositivo.
- **Comparar com escopo livre** (ADR 0011): A e B com uma ou mais pastas e/ou dispositivos inteiros, filtro por tipo e **escopos salvos com nome**. Resposta direta a "B contém todo o conteúdo de A?" — "Sim, 100%", "Faltam N arquivos (X GB)" com a lista pronta para seleção, ou "Resultado incompleto" quando há arquivo sem conteúdo conferido, pasta não lida ou dispositivo nunca escaneado. Também "Só em B" e "Nos dois". Sempre por conteúdo; nomes e pastas não importam. "Conferir agora" prioriza os arquivos dos dois escopos.
- **Backup automático do catálogo** (`VACUUM INTO`): conferido antes de publicar, nunca sobrescreve, guarda os 10 mais novos e preserva os backups de migração. Automático uma vez por dia ao abrir o app e manual em Configurações.
- **App**: Início com o painel "O que já tem backup e o que ainda não tem" e o progresso da conferência; Dispositivos com a situação de backup e os repetidos de cada fonte; tela **Comparar** completa; **Configurações** com o backup do catálogo.
- **CLI**: `hash run|retry`, `coverage`, `compare A B [--list] [--type]`, `scopes list|save|remove`, `backup now|list`.
- **Schema v2** (aditivo): `file_instances.hash_error` e tabela `saved_scopes`, com teste de migração a partir do snapshot da v1.

### Alterado (ajustes pedidos no teste do usuário)
- **Comparar**: o seletor "Adicionar pasta ou dispositivo" ganhou o botão **"Adicionar nova pasta/dispositivo…"**, que cadastra uma pasta ou unidade, já começa a escanear e deixa a nova fonte selecionada, sem sair da tela; e a dica "Não encontrou? Ela precisa ser adicionada e escaneada primeiro".
- **Comparar**: o resumo separa arquivos de conteúdos ("A: 5 arquivos (4 conteúdos diferentes, 1 repetido)"), e explica que as abas contam conteúdos — "Faltam em B" + "Nos dois" = conteúdos de A. O core passou a devolver `aContents`/`aRepeated`/`bContents`/`bRepeated` (também na saída da CLI `compare`).
- Contadores com plural e concordância em todas as telas: "1 arquivo com só 1 cópia", "4 cópias conferidas", "2 arquivos só na nuvem", "1 mudou durante a leitura".
- Caminhos nas listas com um só separador: "HD_antigo › pasta2 › notas.txt" (antes misturava › e /).

### Corrigido
- O `ProviderScope` do app ficava dentro do `MaterialApp`, e diálogos não enxergavam os providers (o seletor de pastas da comparação quebraria). Achado pelo teste do app com o core real.

### Segurança
- Leitura de arquivos de usuário só por `safe_io/source_reader.dart` (`GENERIC_READ`, `OPEN_EXISTING`, `FILE_FLAG_OPEN_NO_RECALL`); o teste de arquitetura confere as flags e agora também pega os nomes Dart dos bindings (`createFile`, `moveFileEx`).
- Publicação sem sobrescrever (`MoveFileExW` sem `REPLACE_EXISTING`) já usada no backup do catálogo.

### Evidências (critérios da Fase 2)
- Conteúdo idêntico com nomes diferentes é agrupado; mesmo nome com conteúdo diferente não é (testes do core).
- "Só 1 cópia" correto num cenário de 3 fontes (2 no mesmo disco, 1 em outro), inclusive com disco de identidade fraca e fontes sobrepostas.
- Arquivo que cresce ou é reescrito com o mesmo tamanho durante a leitura é detectado.
- Comparação A = pasta1 + pasta2 × B = pasta3, com nomes diferentes e conteúdo parcial: faltam 2 (2.400 bytes), só em B 1, nos dois 2; "incompleto" com hash pendente em qualquer lado (core, CLI, app com core real).
- 100 mil arquivos no catálogo: cobertura ~1,5 s, comparação ~0,2 s, página da lista ~0,2 s (fora da thread da interface).
- Kill no meio da conferência → retomar termina sem duplicar conteúdo; nova execução não faz nada.

### Alterado
- **Requisito da comparação ajustado** (spec §3.2, §9 e §16): A e B passam a ser escopos livres (várias pastas e/ou dispositivos, com filtros), a pergunta principal é "B contém todo o conteúdo de A?" (sempre por conteúdo), com resultado "incompleto" quando há arquivos sem conteúdo conferido, e escopos podem ser salvos com nome.
- CI: `actions/checkout@v7` e `actions/setup-dotnet@v6` (Node 24); `subosito/flutter-action@v2` já usa `actions/cache@v5` (Node 24). Disparo manual (`workflow_dispatch`) para repetir a CI.

### Testes
- VHD: a conferência pelo Windows (`Get-DiskImage`) mostrou que, depois do `detach vdisk` do diskpart, o disco continuava anexado — a tolerância a "already detached" escondia isso. Agora o teste desanexa com `Dismount-DiskImage` e confere o estado, sem tolerância (3 execuções seguidas verdes na CI).

## [0.1.0] — 2026-10-26 — Fase 1: Fundação

### Adicionado
- **Catálogo SQLite v1** (drift): todas as tabelas de `docs/schema-v1.md`, com WAL, `synchronous=FULL` e `foreign_keys`. Recusa abrir um catálogo de versão mais nova, faz backup antes de migrar, usa um único escritor em isolate e permite só um processo por vez (`catalog.lock`).
- **Helper nativo** (C# .NET 10): protocolo JSON-lines v1 (`hello`, `system.*`, cancelamento, vigia do processo pai) e `volumes.list`, que traz GUID, serial, sistema de arquivos, espaço e disco físico, com uma classificação de identidade conservadora para seriais falsos de gavetas USB e de NVMe. Regras de escrita prontas para as próximas fases.
- **Cliente do helper** com reinício automático (espera crescente), ping de vigilância e reserva Win32 quando o helper não está disponível.
- **Cadastro de fontes** (pastas e unidades inteiras), reconhecido por pontuação (ADR 0009) e independente da letra da unidade. Casos ambíguos pedem confirmação, a conectividade é verificada a cada 3 s e há aviso de pastas sobrepostas. Fonte desconectada continua visível com os dados do último scan.
- **Escaneamento de listagem** (sem hash) com `FindFirstFileExW` e caminhos `\\?\`, em isolate próprio, com checkpoint transacional por lote: pausar, retomar e cancelar, scan incremental e retomada após o processo morrer. Uma ausência só é confirmada em scan completo; pasta com erro de leitura nunca vira exclusão. Junctions e symlinks não são seguidos. Placeholders do OneDrive são catalogados sem serem abertos. Lixeira, `System Volume Information`, `.fotoatlas-tmp` e pastas do sistema ficam de fora.
- **CLI** `fotoatlas_cli`: `volumes`, `sources add|list`, `scan start|resume|status`, e crashpoints para testes de falha.
- **Gerador de fixtures sintéticos** determinístico (`tools/fixtures`): nomes de celular/câmera/WhatsApp, Unicode, nomes repetidos, cópias idênticas e caminho com mais de 260 caracteres.
- **App Windows**: navegação lateral com as 6 telas, tema claro/escuro e textos em PT-BR. Telas **Início** (visão geral, alertas, atalhos) e **Dispositivos** (adicionar pasta/unidade, escanear, pausar, retomar, cancelar, renomear, esquecer, confirmar unidade). As demais telas explicam o que virá.
- **CI** no GitHub Actions (windows-latest): helper, core + fixtures e app (análise, formatação, código gerado, testes e build).
- Documentação: `docs/desenvolvimento.md`, atualizações dos ADRs 0007, 0008 e 0009; snapshot do schema (`drift_schemas/drift_schema_v1.json`).

### Segurança
- Teste de arquitetura impede que módulos não autorizados gravem, movam ou apaguem arquivos.
- `GetLastError` via FFI às vezes vem zerado (medido: ~1 em 2.000). A listagem só termina com `ERROR_NO_MORE_FILES` e, em qualquer outro caso, refaz a pasta ou registra erro, nunca uma "lista mais curta".

### Evidências (critérios da Fase 1)
- 50 mil arquivos em 294 pastas escaneados em ~1,6 s; atraso máximo do event loop principal de 10–15 ms durante o scan.
- Troca de letra reconhecida (volumes simulados e VHD real NTFS e FAT32 na CI).
- Fonte desconectada visível com os dados do último scan (testes do core e do app).
- Processo morto no meio do scan (TerminateProcess) → retomada com contagem exata, sem duplicatas.

## Etapa 0 — Planejamento
- Especificação técnica v4.1, roteiro, CLAUDE.md e conceito de logo.
- Análise da especificação, arquitetura, schema SQLite v1, protocolo do helper nativo, ADRs 0001–0009 e plano da Fase 1.
