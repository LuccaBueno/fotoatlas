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
