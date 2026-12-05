# 0031 — Copiar o que falta para outro HD: espelho que nunca apaga, pelo assistente de backup e pela cópia conferida

- Status: aceita
- Data: 2026-12-05 (proposta e aceita no mesmo dia)

Aceita pelo usuário em 2026-12-05 (todas as recomendações do plano aceitas; etapa 10.2).

## Contexto

Para ter a 2ª cópia (e a cópia fora de casa da regra 3-2-1, ADR 0030), o usuário quer copiar do HD de backup para outro HD só o que falta, mantendo a estrutura. O assistente "Fazer backup" já aceita um HD inteiro como origem (ADR 0029) e usa a cópia conferida (ADR 0016). Plano: `docs/fase-10-plano.md`, etapa 10.2.

## Alternativas consideradas

1. **Sincronização de verdade (apagar no destino o que sumiu da origem).** Contraria as regras 4 e 5. Descartada.
2. **Ferramenta nova "Espelhar".** Duplicaria o assistente e o planejador. Descartada.
3. **Predefinição do assistente.** Mesmo motor, mesmos testes de falha. Escolhida.

## Decisão

- Passo 1 do assistente ganha o cartão "Copiar um HD para outro HD (2ª cópia)": origem = um HD inteiro ou pastas dele; destino = outro HD.
- "Manter as pastas da origem" já marcado e **a partir da raiz** do destino (sem a pasta sugerida "Backup de…"), podendo escolher uma pasta.
- Comparação pelo conteúdo com o HD de destino inteiro; copia só os conteúdos ausentes; conteúdo repetido na origem é copiado **uma vez**.
- **Nunca apaga e nunca sobrescreve** no destino: nome igual com conteúdo diferente → sufixo (`_1`); o que está só no destino fica, e a prévia mostra "Só no HD 2: N (ficam como estão)".
- **Bloqueio novo:** origem e destino no mesmo disco físico (partições do mesmo HD) não são aceitos, com o motivo na tela; a regra do ADR 0029 por caminho continua.
- No fim, oferta "Marcar o HD 2 como guardado fora de casa?" (ADR 0030).

## Consequências

- Sem migração e sem dependência nova.
- Primeira cópia pode ter centenas de GB: pausar, continuar e retomar já existem; tempo estimado na prévia.
- Risco de entendimento ("espelho" = apaga o que eu apagar) mitigado pelo nome "Copiar o que falta" e pelo texto da prévia.
