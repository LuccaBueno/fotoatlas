# 0030 — Saúde do backup: conteúdo contado em "lugares" (disco físico), marcação "Onde fica" (schema v12) e nunca "tudo seguro" com pendência

- Status: aceita
- Data: 2026-12-05 (proposta e aceita no mesmo dia)

Aceita pelo usuário em 2026-12-05 (respostas 1 e 2 da seção 7 do plano): "Onde fica" é a coluna nova `sources.place` no catálogo v12, migração só aditiva, com a cópia conferida automática `pre-migracao` antes; "lugar" = disco físico, e discos não identificados com certeza contam como "talvez o mesmo disco", com o painel mostrando o mínimo garantido.

## Contexto

O objetivo central do usuário é saber o que tem backup e nunca perder uma foto. A cobertura atual (spec §9, `coverage_service.dart`) classifica cada arquivo em 🔴/🟡/🟢/🔵/⚪/❗, mas não responde "em quantos lugares está esta foto?" nem "existe cópia fora de casa?" (regra 3-2-1). O catálogo também não sabe onde cada dispositivo fica guardado. Plano: `docs/fase-10-plano.md`, etapa 10.1.

## Alternativas consideradas

1. **Lugar = fonte cadastrada.** Simples, mas duas pastas do mesmo HD contariam como dois lugares: falsa segurança.
2. **Lugar = volume.** Duas partições do mesmo HD contariam como dois lugares: mesma falha.
3. **Lugar = disco físico** (`physical_disks`), celular pelo serial. Reflete o que falha junto. Escolhida.
4. Marcação "Onde fica" em `settings` (sem migração) × coluna em `sources` (migração aditiva). A conta é uma consulta SQL por conteúdo; com a marcação em JSON, ela teria de ser montada fora do SQL e o filtro da Biblioteca ficaria mais lento e mais complexo.

## Decisão

- **Lugar** = disco físico de identidade confiável ou confirmada pelo usuário; celular = um lugar; fonte sem disco conhecido = ela mesma. Discos de identidade fraca/desconhecida contam como "talvez o mesmo disco": o número mostrado é o **mínimo garantido**, com aviso "N podem estar em mais lugares — confirme os discos".
- Conta por **conteúdo** (SHA-256 + tamanho). Só cópias `present`, conferidas e não corrompidas; fonte esquecida não conta; fonte desconectada conta pelo último escaneamento (regra 9), com a data; `missing`, `cloud_only` e ilegíveis não contam. Itens agrupados (ADR 0024) ficam na pior situação entre os membros.
- **Faixas:** Ainda conferindo · 1 lugar · 2 lugares · 3 ou mais · com cópia fora de casa. O painel **nunca** diz "tudo seguro" enquanto houver arquivo não conferido, pasta não lida ou dispositivo escaneado só em parte (linha "O que o FotoAtlas ainda não sabe").
- **Schema v12 (aditivo):** `sources.place TEXT NOT NULL DEFAULT 'home' CHECK (place IN ('home','offsite','cloud'))`. Migração com cópia conferida do catálogo antes, como as anteriores. Sem tabela refeita.
- "Nuvem" é só uma marcação de quem o usuário diz que é nuvem (ex.: a pasta do OneDrive ou uma importação do Takeout); o FotoAtlas continua offline e não consulta serviço nenhum (regra 12).
- Core: `HealthService` + `FilterKind.places` + CLI `health` e `sources set-place`. Só consulta o catálogo (regra 2).

## Consequências

- Sem dependência nova. Catálogo v12 não abre na 1.3.x (recusa sem modificar, como sempre).
- Custo de consulta parecido com o da cobertura; meta de 100 mil conteúdos em menos de 1 s, com teste de desempenho.
- Risco principal: falsa segurança por catálogo antigo — mitigado pelas datas visíveis, pela regra das pendências e pelo "mínimo garantido".

## Atualização (2026-12-05, implementação da 10.1)
- Um disco incerto pode ser o mesmo que outro **disco** (ex.: o mesmo HD numa caixa que não informa o número de série), mas nunca um celular nem uma fonte marcada "nuvem": o mínimo garantido só desconta essa possibilidade entre discos (`sure_disks`). Sem isso, no PC do usuário (NVMe com número de série fraco), uma foto no PC e no celular apareceria em 1 lugar.
- Como o painel pede que o usuário confirme discos e o app não tinha onde fazer isso, a página **Saúde › Por dispositivo** ganhou **É um disco à parte** (com confirmação que explica o risco) para dispositivos de disco incerto; grava só `physical_disks.user_confirmed` (`HealthService.confirmDisk`). Disco incerto não é pendência (o número já é o mínimo garantido).
- No menu lateral o destino se chama **Saúde** (o título da página é "Saúde do backup"): o rótulo longo alargava o menu e espremia as outras telas.
- O filtro da Biblioteca (`FilterKind.places`) aparece como o chip "Lugares: …", com X para tirar.
- Desempenho: 670 ms com 100 mil arquivos (teste `coverage_100k`, limite largo de 5 s como os outros).
