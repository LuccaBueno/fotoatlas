# 0034 — Pastas parecidas: achar é só leitura; juntar = mover os únicos pela reorganização + Limpar repetidos

- Status: aceita
- Data: 2026-12-05 (proposta e aceita no mesmo dia)

Aceita pelo usuário em 2026-12-05 (resposta 6 da seção 7 do plano): juntar pastas em dois passos (reorganização + Limpar repetidos), no fim da fase, e a primeira etapa a sair se faltar tempo.

## Contexto

Backups antigos deixam pastas com grande parte do conteúdo igual (ex.: a pasta "WhatsApp Images" de um celular antigo e uma pasta já organizada, no mesmo HD). O usuário quer ver o que é igual e o que é único e juntar numa pasta escolhida, com prévia, só Lixeira, nunca a última cópia e desfazível. Plano: `docs/fase-10-plano.md`, etapa 10.6.

## Alternativas consideradas

1. **Operação única "juntar" (mover + Lixeira).** Um terceiro tipo de gravação, novos pontos de kill, e um Desfazer que teria de tirar arquivos da Lixeira — o app não faz isso com segurança hoje. Descartada.
2. **Dois passos com o que já existe:** mover os únicos pela reorganização (ADR 0017: mesmo disco, diário, Desfazer pelo diário) e tirar os repetidos pelo Limpar repetidos (ADR 0027: reconferência na hora, só Lixeira, nunca a última cópia, CSV). Escolhida.

## Decisão

- **Achar:** pares de pastas do mesmo dispositivo com ≥ 60% do conteúdo em comum (configurável), por conteúdo; mostra iguais, só em A, só em B. Só leitura.
- **Juntar:** o usuário escolhe a pasta que fica; prévia em árvore dos únicos que vão para ela (sufixo em nome igual com conteúdo diferente); move pela reorganização. Depois, abre o Limpar repetidos limitado às duas pastas, com a regra "fica a cópia da pasta escolhida" e nada marcado por padrão.
- **Desfazer:** os movidos voltam pelo Desfazer da reorganização; o que foi para a Lixeira volta pela Lixeira do Windows, e o CSV diz o que saiu e qual cópia ficou.
- Só no mesmo dispositivo; nunca celular; pendrive e cartão podem mover, mas não oferecem Lixeira (como hoje).
- Sem migração (`reorganize_move` e `dedupe_trash` já existem no CHECK de `operations`).

## Consequências

- Reaproveita os testes de falha da reorganização e do Limpar repetidos; o código novo é a detecção (só leitura) e o planejador dos únicos.
- É a última etapa da Fase 10 e a primeira a sair se o tempo apertar: organiza, mas não aumenta a segurança.

## Implementação (2026-12-06/07, `1.4.0-beta.6`)

Com as proteções extras pedidas pelo usuário para a etapa mais arriscada:

- **Prévia completa antes de tudo:** únicos (origem → destino, com o sufixo quando o nome já existe com outro conteúdo) e repetidos (com a cópia que fica), quantidades e tamanhos; **Exportar a prévia (CSV)** num arquivo novo. A prévia é em lista (não em árvore), por ser mais fácil de conferir item por item.
- **Só arquivos diretamente nas duas pastas** (subpastas não entram). Se houver foto ou vídeo da pasta que sai ainda não conferido, nada pode ser juntado (não dá para saber o que é único). Pasta igual à outra, dispositivo desconectado, em escaneamento ou celular: bloqueado, com o motivo.
- **Passo 1 (mover os únicos)** tem confirmação própria e nunca manda nada para a Lixeira. Antes de criar a reorganização, cada único é **relido inteiro e conferido pelo SHA-256**; o que mudou ou sumiu desde a prévia fica onde está, com o motivo. A partir daí vale a reorganização (diário, recuperação idempotente, Desfazer em Tarefas).
- **Passo 2 (Limpar repetidos)** só fica disponível depois do passo 1 terminar e abre numa tela própria, **com nada marcado**. É recalculado na hora e restrito à **pasta que sai** (`DedupeService.preview(onlyIn:)`): só cópias diretamente nela saem, e a cópia que fica precisa estar fora dela. Vale tudo do ADR 0027: reconferência do SHA-256 da cópia que sai e da que fica na hora, só Lixeira, nunca a última cópia, pula e explica se algo sumiu, mudou ou o disco saiu.
- **Queda de energia:** testes da CLI matam o processo em 4 pontos de cada passo; a recuperação (rodada 3 vezes, sem efeito a partir da 2ª) e a retomada terminam sem perder nem duplicar arquivo.
- O ADR falava em "Limpar repetidos limitado às duas pastas"; ficou mais estrito: só a pasta que sai perde arquivos.

### Ajustes da revisão local (2026-12-07)

- **Estado no diário, não na tela:** `plan()` acha reorganização ou Desfazer aberto no dispositivo (`openMoveId`: tranca os dois passos) e passo 1 já terminado do par (`moveDone`: template `{juntar}`, `dest_root_rel` = pasta que fica, `params_json.folder` = pasta que sai, status concluído ou concluído com erros). `startMove` refaz o plano e recusa se ele ficou velho.
- **Só o marcado sai:** `DedupeService.preview(onlyInstances:)`; o grupo só conta se algo sai dele.
- **Acompanhantes e itens:** .xmp/.aae/.thm seguem o único (nome novo); repetido com acompanhante e arquivos de RAW+JPEG/Live Photo com outro membro na pasta ficam, com o motivo (em `MergePlan.kept`). Mover o item inteiro junto fica para depois, se o usuário pedir.
- **Conferência fora da tela** (`hashDestFileInIsolate`), com progresso e cancelar; consultas com muitos ids em lotes de 500.
