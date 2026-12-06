# 0033 — Lembretes de backup e pastas de entrada: só leitura, só com o app aberto, avisos no Início, nada copiado sozinho

- Status: aceita
- Data: 2026-12-05 (proposta e aceita no mesmo dia)

Aceita pelo usuário em 2026-12-05 (resposta 5 da seção 7 do plano): as pastas de entrada funcionam só com o app aberto; lembretes como propostos.

## Contexto

O usuário quer ser lembrado quando um dispositivo fica muito tempo sem backup e avisado quando chegam fotos novas em pastas como Downloads. A comparação não é guardada no catálogo; já existem a data de cada leitura (`scans`) e o histórico de cópias por origem e destino (`operations`/`operation_items`). Plano: `docs/fase-10-plano.md`, etapas 10.4 e 10.5.

## Alternativas consideradas

1. **"Não comparado há X dias".** Exigiria guardar comparações (tabela nova) e comparar não protege nada. Trocado por "não lido há X dias" e "último backup há X dias".
2. **Serviço do Windows / início com o Windows / notificações do sistema.** Processo em segundo plano e dependência nova. Fora desta fase.
3. **Copiar automaticamente o que chega nas pastas de entrada.** Contraria a regra 6 (prévia + confirmação). Descartada.

## Decisão

**Lembretes (10.4)**
- Por dispositivo: dias desde a última leitura completa e desde o último backup concluído (ou concluído com erros) daquela origem para cada HD de destino; cancelado não conta.
- Padrão 30 dias; HD marcado "fora de casa" (ADR 0030): 90 dias, com "N fotos novas não estão nele" (rodízio). Desligável por dispositivo e no geral; "Lembrar em 7 dias".
- Um aviso por dispositivo, só no Início; nunca janela que interrompe.

**Pastas de entrada (10.5)**
- Pasta cadastrada marcada como "pasta de entrada" (não celular). Com o app aberto: releitura incremental ao abrir, a cada 30 min e quando o Windows avisar mudança (`Directory.watch`, com espera de 1 min); se o aviso estourar, vale a releitura periódica.
- Ignora `.crdownload`, `.part`, `.tmp` e arquivos que mudam durante a leitura. "Sem backup" = sem cópia conferida fora do disco da pasta.
- Aviso "N fotos novas em <pasta> — M sem backup" com "Fazer backup" (assistente com a origem preenchida). Nada é copiado sozinho.
- Teste de arquitetura: o módulo não importa nada que grave.

Configurações em `settings`; sem migração.

## Consequências

- Sem dependência nova. Se o usuário quiser notificações do Windows depois, isso vira outra decisão (dependência e licença a avaliar).
- Releituras periódicas usam o scan com checkpoint em isolate (sem travar a interface) e cedem a vez a tarefas do usuário.

## Atualização (2026-12-06, implementação da 10.4)
- `ReminderService` (core; `now` injetável). Prioridade por dispositivo: HD fora de casa → rodízio (última cópia recebida ou leitura, o mais recente; "N fotos não estão nele" = conteúdos conferidos em outros dispositivos ausentes dele); origem com backup → último backup (cópia concluída, com ou sem erros, com itens dela; cancelada não conta; mostra quantos ficaram de fora); celular sem backup → última leitura completa. Dispositivo nunca lido nem copiado não ganha lembrete (a Saúde do backup já mostra "nunca escaneado").
- Dias = horas desde a data ÷ 24 (UTC): sem efeito de fuso ou horário de verão.
- Preferências em `settings` (`reminders.enabled`, `reminders.days`, `reminders.off`, `reminders.snooze`). Configurações › Lembretes e, no Início, ⚙ leva até lá.

## Atualização (2026-12-06, implementação da 10.5)
- `InboxService` (core; teste de arquitetura: só lê e nunca copia). "Novas" = arquivos com `first_seen_scan_id` depois do marco da pasta (o último escaneamento quando ela vira de entrada ou no "Dispensar"); sem migração. "Sem backup" = conferido e sem cópia conferida em outro disco físico (ou outra fonte sem disco conhecido); os ainda não conferidos aparecem como "ainda conferindo".
- Releitura: 5 s depois de abrir (dá tempo de os dispositivos serem reconhecidos), a cada 30 min e pelo `Directory.watch` no caminho de acesso da pasta (o mesmo do escaneamento, nunca a letra mostrada), com 1 min juntando avisos; sem aviso do Windows, vale a periódica. Uma releitura nunca começa com outro escaneamento da pasta em andamento.
- `FotoAtlasCore.open(watchInboxes: true)` só no app; `close` para a vigia antes de tudo.
- O "Fazer backup" do aviso abre o assistente com a origem marcada (`showBackupWizard(originId:)`).
