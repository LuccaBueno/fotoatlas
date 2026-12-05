# Fase 10 — Plano: "Minhas fotos estão seguras?"

- Status: **planejada; decisões aceitas pelo usuário em 2026-12-05** (seção 7). Nada implementado. Começa só depois da `1.3.0` estável (item 9.h do ROADMAP: teste da `1.3.0-beta.10` e revisão completa).
- Objetivo central do usuário: **saber o que tem backup, copiar só o que falta, sem repetidos, e nunca perder uma foto.**
- Decisões: ADRs [0030](adr/0030-saude-do-backup.md), [0031](adr/0031-espelhar-para-outro-hd.md), [0032](adr/0032-o-que-ja-posso-apagar.md), [0033](adr/0033-lembretes-e-pastas-de-entrada.md) e [0034](adr/0034-juntar-pastas-repetidas.md) (aceitas em 2026-12-05).

Exemplos deste documento usam nomes genéricos ("HD de backup", "uma pasta da Área de Trabalho"): o repositório é público.

---

## 1. Ponto de partida (o que já existe e será reaproveitado)

| Peça | Onde | Serve para |
| --- | --- | --- |
| Cobertura por conteúdo (🔴 só 1 cópia, 🟡 provável, 🟢 conferida no mesmo disco, 🔵 em discos diferentes, ⚪ ainda não dá para saber, ❗ possivelmente corrompido) | `coverage/coverage_service.dart` (CTE `classified`) | Base do painel de saúde (10.1) e da lista "o que já posso apagar" (10.3) |
| Identidade de disco físico (`physical_disks`, confiável/fraca, confirmada pelo usuário) | catálogo v11 | Contar "lugares" sem contar duas vezes o mesmo disco |
| Assistente "Fazer backup" com qualquer origem, inclusive um HD inteiro (ADR 0029) | `app/lib/features/backup/` | Espelhar para um 2º HD (10.2) é quase só uma predefinição dele |
| Cópia conferida (diário, `.part`, SHA-256 de origem e destino, `MoveFileExW` sem substituir, recuperação) | `ops/copy_*` (ADR 0016) | Toda gravação nova da fase |
| Reorganização no mesmo disco com Desfazer pelo diário (ADR 0017) | `ops/reorg_*` | Juntar pastas (10.6) move os arquivos únicos |
| Limpar repetidos: reconferência na hora, só Lixeira, nunca a última cópia, CSV (ADR 0027) | `dedupe/` + helper `files.recycle` | O que sobrar repetido depois de juntar pastas (10.6) |
| Filtro da Biblioteca por situação (`FilterKind.coverage`) e números clicáveis | `library/` | Cada número do painel abre a Biblioteca filtrada |
| Histórico de cópias (`operations`/`operation_items` com origem e destino) e de leituras (`scans`) | catálogo v11 | Lembretes (10.4) sem tabela nova |
| "?" por tela, Pergunte ao FotoAtlas (base offline), roteiros de teste, modo demonstração | `app/lib/app/help.dart`, `ask.dart`, `docs/roteiro-teste-*.md`, `tools/fixtures/` | Ajuda de cada recurso novo |

Lacunas que a fase precisa preencher:
- o catálogo não sabe **onde fica** cada dispositivo (em casa, guardado fora de casa, nuvem);
- a cobertura responde "tem cópia em outro disco?", mas não "**em quantos lugares** está?";
- a comparação não é guardada no catálogo, então "faz X dias que não é comparado" não tem dado; há, porém, a data da última leitura de cada dispositivo (`scans`) e a do último backup concluído de cada origem para cada destino (`operations`).

---

## 2. Análise de cada ideia

Escala de complexidade: **P** (até ~3 dias, só app ou só core pequeno), **M** (core + app + testes de fluxo), **G** (planejador novo, gravações, testes de falha).

### Ideia 1 — Painel "Saúde do backup" (regra 3-2-1)

- **Valor para o seu uso: muito alto.** É a resposta direta a "o que tem backup?". Pega exatamente o caso de apagar a pasta da Área de Trabalho que já foi para o HD de backup: depois de reler o PC, essas fotos caem de "2 lugares" para "1 lugar" e o painel avisa.
- **Complexidade: M.**
- **Como conta "lugares" (ADR 0030):**
  - lugar = **disco físico** (duas pastas do C:, ou duas partições do mesmo HD, são **um** lugar); celular = um lugar (pelo serial); pasta de nuvem sincronizada no PC = o disco do PC, a não ser que você diga que ela é "nuvem";
  - conta por **conteúdo** (SHA-256), não por arquivo; só cópias presentes e conferidas; arquivo possivelmente corrompido não conta; dispositivo desconectado conta pelo último escaneamento (regra 9), com a data visível;
  - disco de identidade incerta (`weak`/`unknown`, sem confirmação) conta como "talvez o mesmo disco": o número mostrado é o **mínimo garantido**, com a nota "N podem estar em mais lugares — confirme os discos";
  - "**fora de casa**" e "**nuvem**" vêm de uma marcação nova por dispositivo ("Onde fica este dispositivo?": Em casa / Guardado fora de casa / Nuvem), padrão "Em casa".
- **Faixas do painel:** Ainda conferindo (não entra em nenhuma conta) · Só em 1 lugar 🔴 · Em 2 lugares 🟡 · Em 3 ou mais 🟢 · Com cópia fora de casa ✅. A regra 3-2-1 completa = 3+ lugares, sendo pelo menos 1 fora de casa.
- **Riscos:** dar falsa segurança. Mitigações: nunca mostrar "tudo seguro" com arquivos ainda não conferidos, pastas que não puderam ser lidas ou dispositivos nunca escaneados por inteiro (mesma regra do "Resultado incompleto" da comparação, spec §9); dispositivo fora de casa escaneado há muito tempo aparece com a data ("última leitura há 214 dias"). Desempenho: 100 mil conteúdos em menos de 1 s, como a cobertura.
- **Migração: sim, aditiva** — schema **v12** com a coluna `sources.place` (`home` | `offsite` | `cloud`, padrão `home`). Não refaz tabela; o catálogo v12 não abre na 1.3.x (como em toda migração).
- **Dependências:** nenhuma externa. Interna: cobertura e identidade de disco.
- **Tela (texto):** cartão grande no Início, "Saúde do backup", com quatro barras horizontais e o número de fotos/vídeos e GB em cada uma. Embaixo, uma frase com a próxima ação mais importante, por exemplo: "**412 fotos estão só no HD de backup.** Se ele falhar, elas se perdem. → Fazer backup para outro HD". Cada número abre a Biblioteca filtrada (filtro novo "Em quantos lugares"); cada faixa tem a sugestão certa: 1 lugar → "Fazer backup"; 2 lugares e nada fora de casa → "Espelhar para o HD guardado fora" (10.2); 3+ sem fora de casa → "Marcar um HD como guardado fora de casa". Linha pequena "O que o FotoAtlas ainda não sabe" (não conferidos, pastas não lidas, dispositivos nunca escaneados inteiros) com "Conferir agora". Cartões de Dispositivos ganham "Onde fica: Em casa ▾". Página própria "Saúde do backup" no menu lateral, com o mesmo painel por dispositivo.

### Ideia 2 — Espelhar para um 2º HD

- **Valor: alto.** É a ação que resolve o que o painel mostra (2º lugar e cópia fora de casa).
- **Complexidade: P/M** — o assistente já aceita um HD inteiro como origem (ADR 0029); falta a predefinição "espelho" e duas proteções.
- **Como fica (ADR 0031):** opção do assistente "Fazer backup para um HD" → origem = um HD inteiro (ou várias pastas dele), destino = outro HD, **"Manter as pastas da origem" a partir da raiz** (`E:\Viagens\2024\…` → `F:\Viagens\2024\…`, sem a pasta extra "Backup do HD…"), comparação pelo conteúdo com o HD de destino inteiro e cópia só do que falta.
  - **Espelho que nunca apaga:** o que está só no 2º HD fica lá; a prévia mostra "Só no HD 2: N arquivos (ficam como estão)". Não é sincronização.
  - Conteúdo repetido dentro da origem é copiado **uma vez** (sem repetidos); a prévia mostra quantos ficaram de fora por isso.
  - Mesmo nome com conteúdo diferente no destino → sufixo `_1` (nunca sobrescreve), contado na prévia.
  - **Bloqueio novo:** origem e destino no **mesmo disco físico** (duas partições) não são aceitos — hoje a regra do ADR 0029 compara só caminhos.
- **Riscos:** primeira cópia de centenas de GB (já há pausar/continuar e retomada); a pessoa entender "espelho" como "apaga o que eu apagar" (texto explícito e o nome "Copiar o que falta para outro HD").
- **Migração: não.** **Dependências:** 10.1 só para o atalho do painel; funciona sozinha.
- **Tela:** no passo 1 do assistente, um terceiro cartão "Copiar um HD para outro HD (2ª cópia)" com um desenho de dois HDs. Passo 5 sem a pasta sugerida (raiz) e com "Manter as pastas da origem" já marcado e explicado. Prévia: "Vão ser copiados 1.394 arquivos (12,3 GB). Já estão no HD 2: 8.120. Repetidos na origem, copiados uma vez: 37. Só no HD 2 (ficam): 210." Ao fim: "Marcar o HD 2 como guardado fora de casa?" (atalho para a marcação da 10.1).

### Ideia 3 — "O que já posso apagar do celular"

- **Valor: muito alto** para liberar o celular sem medo. Pela regra do `CLAUDE.md` ("fluxos são genéricos por dispositivo"), proponho **"O que já posso apagar de… <origem>"**: celular, pasta do PC, pendrive, cartão de memória.
- **Complexidade: M.**
- **Critério (ADR 0032), por item** (Live Photo e RAW+JPEG só entram se **todos** os arquivos do grupo cumprirem):
  1. conteúdo conferido (SHA-256) **na própria origem** — no celular, isso exige a conferência pelo cabo, que é lenta (o app avisa e oferece "Conferir agora");
  2. cópias conferidas, presentes e não corrompidas em pelo menos **N lugares além da origem** (padrão 2, configurável 1–3), sendo pelo menos um HD (cópias no próprio celular não contam);
  3. as cópias foram **vistas recentemente**: dispositivo conectado agora, ou escaneado nos últimos 30 dias (configurável); senão o item vai para "Confirme as cópias" com o botão "Conferir as cópias agora" (relê só esses arquivos no HD, sem gravar nada).
- **O app nunca apaga** nada do celular, nem de nenhuma outra origem, nesta fase. Ele mostra, agrupa e exporta. Remover da origem é decisão sua, fora do app.
- **Riscos e mitigações:**
  - catálogo velho dizendo que a cópia existe, mas ela foi apagada do HD → critério 3 + "Conferir as cópias agora";
  - foto editada no celular depois da cópia → o conteúdo mudou, não entra;
  - apagar na galeria do celular por data e levar junto o que não estava na lista → a lista é agrupada **por mês e por pasta** com o selo "este mês inteiro pode ser apagado" ou "faltam 3 deste mês — veja quais";
  - no celular, "Excluir" costuma ir para a lixeira do aparelho por 30 dias — o texto lembra disso.
- **Migração: não** (limites em `settings`). **Dependências:** 10.1 (contagem de lugares).
- **Tela:** página aberta pelo cartão do dispositivo ("Pode liberar 8,4 GB") e pelo Pergunte. Topo: "Do celular X, **2.310 fotos e vídeos (8,4 GB) já têm cópia conferida em 2 lugares**". Três abas: "Pode apagar" (agrupada por mês e pasta, com miniaturas e "este mês inteiro"), "Ainda não" (com o motivo: "só 1 cópia", "não conferido", "cópias não vistas há 41 dias") e "Confirme as cópias". Botões: "Exportar lista (CSV)" (você escolhe onde salvar; nunca sobrescreve um arquivo existente) e "Ver na Biblioteca". Configuração no próprio topo: "Exigir cópias em [2] lugares" (de 1 a 3; nunca menos de 1).

### Ideia 4 — Pasta de entrada (vigiar pastas)

- **Valor: médio.** Útil para Downloads e para a pasta onde o WhatsApp do PC salva; menos importante que 1–3 porque o celular continua sendo a principal origem nova.
- **Complexidade: M.**
- **Como funciona (ADR 0033):** você marca uma pasta já cadastrada (ou nova) como "pasta de entrada". Com o app aberto, o FotoAtlas relê só essa pasta ao abrir, a cada 30 min e quando o Windows avisa mudança (`Directory.watch`, que só lê; com espera de 1 min para juntar avisos), confere o conteúdo dos arquivos novos e mostra no Início: "**12 fotos novas em Downloads sem backup** → Fazer backup". Nada é copiado sozinho.
  - Ignora arquivos em download (`.crdownload`, `.part`, `.tmp`) e os que mudam durante a leitura (já tratados como "mudou durante a leitura").
  - "Sem backup" = sem cópia conferida fora do disco da própria pasta.
  - Não vigia celular (precisa de cabo e é lento): para celular vale o lembrete (10.4).
  - Sem serviço do Windows nem programa na inicialização: só com o app aberto (decisão a confirmar).
- **Riscos:** pastas enormes (o aviso de mudança do Windows pode estourar → cai para a releitura periódica); WhatsApp Desktop da loja guarda a mídia numa pasta interna do app, não em "WhatsApp Images" — o texto de ajuda explica como achar a pasta, sem prometer.
- **Migração: não** (lista de pastas em `settings`). **Dependências:** nenhuma; o "Fazer backup" abre o assistente com a origem preenchida.
- **Tela:** em Dispositivos, no cartão de uma pasta, chave "Avisar quando chegarem fotos novas". No Início, faixa discreta por pasta com novidades: "12 fotos novas em Downloads (desde ontem) — 9 sem backup · Ver · Fazer backup · Dispensar".

### Ideia 5 — Lembrete de backup

- **Valor: médio-alto, custo baixo.** É o que faz o hábito acontecer.
- **Complexidade: P.**
- **Ajuste proposto:** a comparação não fica guardada, e "comparar" não protege nada sozinho. O lembrete usa o que o catálogo já registra (ADR 0033):
  - "**Faz 34 dias que o celular X não é lido.** Conecte o celular e faça o backup." (última leitura completa em `scans`);
  - "**O último backup do celular X para o HD de backup foi há 34 dias.**" (último backup concluído daquela origem para aquele destino, em `operations`);
  - para o HD guardado fora de casa: "**O HD 2 não recebe cópias há 92 dias; 412 fotos novas não estão nele.**" (rodízio — ver ideia nova B).
- Prazo por dispositivo (padrão 30 dias; HD fora de casa 90), desligável por dispositivo e no geral, "Lembrar em 7 dias" no próprio aviso.
- **Riscos:** aviso demais vira ruído → no máximo um aviso por dispositivo, só no Início, nunca janela que interrompe. Sem notificação do Windows (precisaria de dependência nova; fica para depois, se você quiser).
- **Migração: não** (`settings`). **Dependências:** nenhuma; fica melhor com 10.1/10.2.
- **Tela:** faixa no Início abaixo do painel de saúde: ícone do dispositivo, a frase, "Fazer backup agora", "Lembrar em 7 dias", "⚙". Em Configurações › Lembretes: lista de dispositivos com prazo e chave.

### Ideia 6 — Juntar pastas repetidas

- **Valor: médio.** Arruma a bagunça de backups antigos (ex.: uma pasta de backup de um celular antigo com "WhatsApp Images" e outra pasta organizada com quase tudo igual). Mas o "sem repetidos" já é atendido pelo **Limpar repetidos** (ADR 0027); juntar pastas é organização, não segurança.
- **Complexidade: G** na forma pedida (planejador novo, gravações em dois tipos, Desfazer misto).
- **Proposta mais segura (ADR 0034):** dividir em dois passos que já existem e já têm testes de falha:
  1. **Achar** pastas parecidas no mesmo dispositivo (≥ 60% do conteúdo em comum, configurável), com o que é igual, o que é só de uma e o que é só da outra (só leitura);
  2. **Juntar** = mover os arquivos únicos da pasta A para a pasta escolhida B pela **reorganização** (mesmo disco, diário, Desfazer pelo diário), e depois abrir o **Limpar repetidos** já limitado a essas duas pastas, com a sugestão "fica a cópia da pasta escolhida" — Lixeira, reconferência na hora, nunca a última cópia, CSV.
  - Isso evita um "Desfazer" que precise tirar arquivos da Lixeira (o app não sabe fazer isso com segurança hoje). O que foi para a Lixeira volta pela própria Lixeira do Windows, e o CSV diz o que saiu e qual cópia ficou.
  - Só no mesmo dispositivo, nunca celular; pendrive e cartão podem juntar (mover), mas os repetidos ficam (sem Lixeira no Windows) — como hoje.
- **Riscos:** mover milhares de arquivos de uma vez; nomes iguais com conteúdo diferente (sufixo, prévia); pasta que é a origem de um backup recorrente mudar de lugar (próximo backup acharia "novo"? não — a comparação é por conteúdo, nada é copiado de novo).
- **Migração: não** (usa `reorganize_move` e `dedupe_trash`, já no CHECK de `operations`).
- **Tela:** em Repetidos, aba nova "Pastas parecidas": lista de pares com barra "87% igual", "Iguais 640 · só aqui 12 · só ali 3". Ao abrir um par: duas colunas com as pastas, miniaturas dos únicos de cada lado, escolha "Juntar em: ◉ pasta B ○ pasta A ○ outra…", prévia em árvore ("12 arquivos vão para B; depois, 640 repetidos podem ir para a Lixeira — você revisa no passo seguinte").

---

## 3. O que não vale a pena (ou vale menos) e por quê

- **Juntar pastas como operação única "mover + Lixeira" (ideia 6 como pedida):** o ganho sobre "reorganizar + Limpar repetidos" é pequeno e o risco é alto (Desfazer que dependa de tirar da Lixeira, um terceiro tipo de gravação para testar com kill). Proponho a versão em dois passos (10.6) e deixá-la por **último**; se o tempo apertar, é a primeira a sair da fase.
- **Lembrete "não comparado há X dias" ao pé da letra:** guardar o histórico de comparações exigiria tabela nova e não protege nada. "Não lido há X dias" e "último backup há X dias" medem o que importa sem migração.
- **Vigiar celular como pasta de entrada:** exige cabo, desbloqueio e leitura lenta; o lembrete resolve melhor.
- **Notificações do Windows e rodar na inicialização:** fora desta fase (dependência nova e processo em segundo plano, contra "segurança antes de desempenho"); os avisos ficam no Início.
- **Apagar da origem pelo app (mesmo de pasta do PC, para a Lixeira):** contraria o ADR 0027 ("nunca entre dispositivos diferentes") e a spec §15 ("Remoção de originais" fora do MVP). **Decidido em 2026-12-05 (seção 7, resposta 4): não nesta fase.**

## 4. Ideias novas (até 3)

- **A. "E se eu apagar…?" (simulação)** — escolha uma pasta, um dispositivo ou uma seleção da Biblioteca e veja, sem mexer em nada: "Se você apagar *esta pasta*, **0 fotos se perdem**; 1.394 ficam só no HD de backup (1 lugar)". É a pergunta exata do seu exemplo, antes de apagar. Mesmo motor da 10.3 (contagem de lugares descontando a origem escolhida). Entra **junto da 10.3**, como o botão "E se eu apagar?" no menu de uma pasta/dispositivo. Complexidade P sobre a 10.3.
- **B. Rodízio do HD guardado fora de casa** — o HD que fica fora de casa não pode ser lido sempre; quando ele é conectado, o Início mostra "HD 2 conectado: **412 fotos novas desde a última vez** → Atualizar o HD 2" (espelhar só o que falta, 10.2) e "Conferir o HD 2" (verificação de integridade da Fase 7 só nele). Entra **junto da 10.4**. Complexidade P.
- **C. "O que o FotoAtlas ainda não sabe"** — uma linha do painel de saúde que junta as pendências que hoje estão espalhadas: arquivos não conferidos, pastas que não puderam ser lidas, dispositivos escaneados só em parte ("Só algumas pastas" do celular), arquivos "somente na nuvem". Evita a falsa segurança da ideia 1. Entra **junto da 10.1**.

---

## 5. Ordem de implementação

Cada etapa é entregável sozinha como pré-lançamento `1.4.0-beta.N` (instalador + `.sha256` + notas curtas), com CI verde 3 rodadas seguidas, roteiro de teste `docs\roteiro-teste-fase-10.md` atualizado, "?" da tela, respostas novas no Pergunte ao FotoAtlas e cenário de demonstração. Modo de trabalho decidido (resposta 7): igual ao da Fase 9 — um item por vez, beta publicada sem esperar aprovação, e o usuário testa no fim de cada etapa.

### 10.1 Saúde do backup + "O que o FotoAtlas ainda não sabe" → `1.4.0-beta.1`
- **Core:** schema v12 (`sources.place`), migração aditiva com cópia conferida do catálogo antes (como as anteriores); `HealthService` (contagem por conteúdo em lugares, mínimo garantido com discos incertos, fora de casa/nuvem, pendências); `FilterKind.places`; CLI `health` e `sources set-place`.
- **App:** cartão no Início, página "Saúde do backup", "Onde fica este dispositivo?" nos cartões, números clicáveis para a Biblioteca, sugestão de ação por faixa.
- **Aceite:** com a demonstração, os números batem com a Biblioteca filtrada; apagar (na demonstração) a pasta já copiada e reler → as fotos passam de "2 lugares" para "1 lugar" e o painel sugere "Fazer backup"; nunca "tudo seguro" com pendência; desconectado conta com a data; 100 mil conteúdos < 1 s.
- **Testes:** core — duas pastas no mesmo disco = 1 lugar; duas partições do mesmo disco = 1; celular = 1; disco fraco = mínimo garantido + aviso; disco confirmado pelo usuário conta; desconectado conta; `missing`, `cloud_only` e corrompido não contam; não conferido só em "Ainda conferindo"; fora de casa e nuvem; grupo RAW+JPEG pela pior situação; migração v11 → v12 (dados intactos, catálogo v12 recusado pela versão antiga); desempenho. App — painel, clique → Biblioteca, marcação "Onde fica", textos sem "hash".

### 10.2 Copiar o que falta para outro HD (espelho que nunca apaga) → `1.4.0-beta.2`
- **App:** predefinição no assistente, pasta da raiz, "Só no HD 2 (ficam)", "repetidos copiados uma vez", oferta de marcar "fora de casa". **Core:** bloqueio de mesmo disco físico; contagens novas na prévia.
- **Aceite:** demonstração com "HD de backup" e "HD 2": só o que falta é copiado, estrutura igual, nada no HD 2 é apagado nem sobrescrito, segunda rodada não copia nada, partições do mesmo disco bloqueadas com motivo, pausar/continuar no meio retoma sem duplicar.
- **Testes:** planejador (conteúdo já em outra pasta do destino não é copiado; nome igual com conteúdo diferente → `_1`; repetido na origem copiado uma vez; "só no destino" intocado); bloqueio do mesmo disco físico; fluxo do assistente; os testes de kill da cópia segura continuam valendo (mesmo motor).

### 10.3 "O que já posso apagar de…" + "E se eu apagar…?" → `1.4.0-beta.3`
- **Core:** `ReleasableService` (critérios 1–3 por item, agrupamento por mês e pasta, simulação "e se"), exportação CSV com criação exclusiva (nunca sobrescreve), "Conferir as cópias agora" pela verificação de integridade restrita a instâncias. **App:** página com as três abas, botão no cartão do dispositivo e no menu de pastas.
- **Aceite:** celular simulado — só entram itens com cópias em N lugares vistas há ≤ 30 dias; Live Photo com o vídeo sem cópia fica em "Ainda não"; CSV salvo onde o usuário escolher; nenhuma chamada de escrita ou remoção ao celular (teste de arquitetura); "E se eu apagar esta pasta?" bate com o painel depois de apagar de fato na demonstração.
- **Testes:** cada critério isolado; cópia no próprio celular não conta; arquivo editado; cópia em disco desconectado antigo → "Confirme as cópias"; cópia apagada do HD + reconferência → sai da lista; CSV em arquivo já existente → recusa; simulação com dispositivo, pasta e seleção.

### 10.4 Lembretes + rodízio do HD fora de casa → `1.4.0-beta.4`
- **Core:** `ReminderService` com relógio injetável (última leitura completa, último backup origem → destino, novidades desde a última cópia para o HD fora de casa). **App:** faixa no Início, Configurações › Lembretes, "Lembrar em 7 dias", ação "Atualizar o HD 2" (10.2) e "Conferir o HD 2" (Fase 7).
- **Aceite:** com a data simulada, aparece no dia certo, some depois do backup, "Lembrar em 7 dias" adia, desligar remove; nunca mais de um aviso por dispositivo.
- **Testes:** prazos (29/30/31 dias), dispositivo nunca lido, backup concluído com erros (conta como backup, e o aviso diz quantos ficaram de fora), cancelado (não conta), fuso/horário de verão, adiamento, desligado.

### 10.5 Pastas de entrada → `1.4.0-beta.5`
- **Core:** releitura incremental de pastas marcadas (gatilho do Windows + a cada 30 min + ao abrir), arquivos temporários ignorados, contagem "novas sem backup". **App:** chave no cartão da pasta, faixa no Início, "Fazer backup" com a origem preenchida.
- **Aceite:** gerar fotos novas numa pasta temporária da demonstração → aviso em até ~1 min com o app aberto; nada é copiado; download em andamento não conta; desligar a chave para de vigiar.
- **Testes:** `Directory.watch` em pasta temporária de teste; estouro do aviso → releitura periódica; arquivo que muda durante a leitura; teste de arquitetura (o módulo não importa nada que grave).

### 10.6 Pastas parecidas e juntar (dois passos) → `1.4.0-beta.6`
- **Core:** detecção de pares de pastas no mesmo dispositivo por conteúdo em comum (só leitura); planejador "mover únicos" sobre a reorganização; escopo do Limpar repetidos limitado a pastas e regra "fica a cópia da pasta escolhida". **App:** aba "Pastas parecidas", tela do par, prévia em árvore, passagem para o Limpar repetidos.
- **Aceite:** demonstração com duas pastas 90% iguais → depois de juntar, a pasta escolhida tem tudo, nada foi perdido (contagem de conteúdos antes = depois), repetidos só na Lixeira e só com a sua confirmação, Desfazer devolve os movidos.
- **Testes:** detecção (limiar, pasta vazia, subpastas); nunca a última cópia; nome igual com conteúdo diferente; kill no meio do mover (pontos da reorganização) e da Lixeira (pontos do dedupe) com recuperação 3×; celular bloqueado; pendrive move mas não oferece Lixeira.

### Depois das seis
- `1.4.0` estável depois do seu teste com o roteiro da Fase 10 (mesmo processo da 1.3.0).

---

## 6. Facilidade de uso (vale para todas as etapas)

- **"?" de ajuda** em cada tela nova (Saúde do backup, Copiar para outro HD, O que já posso apagar, Lembretes, Pastas de entrada, Pastas parecidas), com uma frase do que a tela faz e outra do que ela **nunca** faz.
- **Pergunte ao FotoAtlas** — respostas novas, com botão para a tela certa (testadas na bateria de perguntas comuns):
  - "Minhas fotos estão seguras?" / "o que é 3-2-1?" / "o que é fora de casa?" → Saúde do backup;
  - "Como faço uma segunda cópia?" / "copiar um HD para outro" → assistente na predefinição de HD;
  - "O que posso apagar do celular?" / "liberar espaço" / "e se eu apagar esta pasta?" → O que já posso apagar;
  - "O FotoAtlas apaga do celular?" → não, nunca (página das promessas);
  - "Me lembrar de fazer backup" → Configurações › Lembretes;
  - "Avisar fotos novas em Downloads" → Pastas de entrada;
  - "Tenho duas pastas quase iguais" → Pastas parecidas.
- **Página "O que o FotoAtlas faz (e o que nunca faz)":** acrescentar "nunca apaga nada da origem, mesmo quando mostra o que já pode ser apagado" e "o espelho nunca apaga nada do HD de destino".
- **Roteiro de teste** `docs\roteiro-teste-fase-10.md`, um item por etapa (10.1 → item a, 10.2 → b…), sempre com o modo demonstração (`run-app.ps1 -DemoPersistente`) e caminhos completos.
- **Demonstração:** cenários novos "Saúde do backup" (PC + HD de backup + HD 2 fora de casa + celular simulado, com fotos em 1, 2 e 3 lugares), "Pastas de entrada" e "Pastas parecidas".
- **Textos:** sem "hash", "SHA-256", "MTP" nem "WAL" na tela principal; "conferida" no lugar de "hash igual"; "lugar" explicado no "?" ("um HD, o PC ou o celular; duas pastas no mesmo HD são um lugar só").

---

## 7. Perguntas e decisões do usuário

1. **Marcação "Onde fica" no schema v12** (coluna `sources.place`, migração aditiva) ou guardada em `settings` (sem migração, mas o painel fica mais lento e o filtro da Biblioteca mais complicado)? Recomendação: **coluna (v12)**.
2. **"Lugar" = disco físico**, e disco de identidade incerta conta como "talvez o mesmo" (número mínimo garantido)? Recomendação: **sim**.
3. **"O que já posso apagar"**: padrão de **2 lugares além da origem**, com pelo menos um HD, e cópias vistas nos últimos **30 dias**? Recomendação: **sim**, configurável.
4. **Remover da origem pelo app** (por exemplo, mandar para a Lixeira os arquivos de uma pasta do PC que já têm 2 cópias)? Contraria o ADR 0027 e a spec §15. Recomendação: **não nesta fase** — só lista e CSV.
5. **Pastas de entrada só com o app aberto** (sem serviço nem início junto com o Windows)? Recomendação: **sim**.
6. **Juntar pastas em dois passos** (reorganizar + Limpar repetidos) em vez de uma operação única, e por último na fase? Recomendação: **sim**.
7. **Modo de trabalho igual ao da Fase 9** (um item por vez, pré-lançamento `1.4.0-beta.N` sem esperar aprovação, teste do usuário no fim)? Recomendação: **sim**.

### Decisões (2026-12-05)

O usuário aceitou todas as recomendações:

1. **"Onde fica"** (em casa / fora de casa / nuvem): coluna nova `sources.place` no catálogo **v12**, migração só aditiva, com a cópia conferida automática `pre-migracao` antes (ADR 0030).
2. **"Lugar" = disco físico**; discos não identificados com certeza contam como "talvez o mesmo disco", e o painel mostra o **mínimo garantido** (ADR 0030).
3. **"O que já posso apagar"**: padrão de **2 lugares além da origem** (um deles um HD) e cópias vistas nos últimos **30 dias**, configurável (mínimo 1 lugar) (ADR 0032).
4. **O app não remove nada da origem nesta fase**: só lista, explica e exporta; o ADR 0027 e a spec §15 continuam valendo (ADR 0032).
5. **Pastas de entrada só com o app aberto** (ADR 0033).
6. **Juntar pastas em dois passos**, no fim da fase, e a primeira etapa a sair se faltar tempo (ADR 0034).
7. **Modo de trabalho igual ao da Fase 9**: um item por vez, pré-lançamento `1.4.0-beta.N` publicado sem esperar aprovação, e o usuário testa no fim de cada etapa.

A Fase 10 só começa depois da `1.3.0` estável (item 9.h do ROADMAP).
