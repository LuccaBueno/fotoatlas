# 0032 — "O que já posso apagar de…" e "E se eu apagar…?": só mostram e exportam; o app nunca apaga da origem

- Status: aceita
- Data: 2026-12-05 (proposta e aceita no mesmo dia)

Aceita pelo usuário em 2026-12-05 (respostas 3 e 4 da seção 7 do plano): padrão de 2 lugares além da origem, um deles um HD, e cópias vistas nos últimos 30 dias, configurável (mínimo 1 lugar); o app **não remove nada da origem** nesta fase — só lista, explica e exporta (ADR 0027 e spec §15 continuam valendo).

## Contexto

O usuário quer saber o que já pode apagar do celular sem medo. Pela regra "fluxos são genéricos por dispositivo" (ADR 0029, `CLAUDE.md`), a mesma pergunta vale para uma pasta do PC, um pendrive ou um cartão. Também surgiu a pergunta "se eu apagar esta pasta do PC, o que fica com uma cópia só?". Plano: `docs/fase-10-plano.md`, etapa 10.3.

## Alternativas consideradas

1. **O app apaga (ou manda para a Lixeira) o que já tem cópia.** No celular é proibido (só leitura, ADR 0012). Em pasta do PC contraria o ADR 0027 ("nunca entre dispositivos diferentes") e a spec §15 ("Remoção de originais" fora do MVP). Descartada nesta fase (decisão do usuário em 2026-12-05).
2. **Lista por arquivo, sem agrupamento.** Não ajuda quem apaga pela galeria do celular, por data. Descartada.
3. **Lista com critérios conservadores, agrupada por mês e pasta, exportável.** Escolhida.

## Decisão

Um item da origem entra em "Pode apagar" só se **todos** os seus arquivos (itens agrupados, ADR 0024) cumprirem:

1. conteúdo conferido na própria origem;
2. cópias conferidas, presentes e não corrompidas em pelo menos **N lugares além da origem** (ADR 0030; padrão 2, configurável de 1 a 3 — nunca menos de 1), com pelo menos um HD; cópias no mesmo dispositivo da origem não contam;
3. as cópias foram vistas há no máximo **30 dias** (configurável) ou o dispositivo está conectado agora; senão o item vai para "Confirme as cópias", com "Conferir as cópias agora" (verificação de integridade, ADR 0018, restrita a essas instâncias; só leitura).

- Abas: "Pode apagar" (por mês e por pasta, com "este mês inteiro"), "Ainda não" (com o motivo) e "Confirme as cópias".
- "E se eu apagar…?": para uma pasta, um dispositivo ou uma seleção, mostra quantos conteúdos ficariam com 0 cópias e com 1 lugar, descontando o escolhido. Nada é alterado.
- **Exportar lista (CSV):** o usuário escolhe onde salvar; criação exclusiva (nunca sobrescreve um arquivo existente). Colunas: origem, caminho na origem, mês, tamanho, lugares das cópias e data em que foram vistas. Sem SHA-256 na tela; no CSV, opcional.
- Teste de arquitetura: o módulo não chama nenhuma operação de escrita, remoção ou Lixeira.
- Limites em `settings`; sem migração.

## Consequências

- O usuário apaga fora do app; o texto lembra que a lixeira do celular costuma guardar por 30 dias.
- Risco de catálogo velho (cópia apagada do HD depois do último escaneamento) mitigado pelo critério 3 e pela reconferência.
- Conferir o celular pelo cabo é lento; a tela diz quantos faltam conferir e quanto tempo deve levar.

## Atualização (2026-12-05, implementação da 10.3)
- `ReleasableService` (core, só leitura; teste de arquitetura): lugares contados como na saúde do backup (ADR 0030), sem contar o lugar da própria origem (outra pasta do mesmo disco não protege); "um HD" = cópia fora de celular e de pasta marcada nuvem; "vista há pouco" = dispositivo conectado agora ou com escaneamento completo dentro do limite.
- "Conferir as cópias agora" abre a verificação de integridade do dispositivo das cópias antigas (só lê; o dispositivo inteiro, não só as instâncias — mais simples e igualmente seguro). Desconectado: o texto pede para conectar e escanear.
- "E se eu apagar…?" para um dispositivo inteiro ou uma pasta dele; a seleção da Biblioteca fica para depois (não está claro de qual dispositivo a pessoa apagaria).
- O CSV é montado no core e gravado pelo app num arquivo novo (`create(exclusive: true)`): nunca sobrescreve.
- Entradas: "Mais opções" do cartão do dispositivo e o Pergunte ao FotoAtlas. A página de promessas ganhou "mostra o que já pode ser apagado, mas nunca apaga nada".
