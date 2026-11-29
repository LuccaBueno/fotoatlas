# 0029 — Backup para um HD a partir de qualquer origem

- Status: aceita
- Data: 2026-11-28
- Revê: [0028](0028-backup-do-celular-e-perguntas.md) (a parte do assistente)

## Contexto
O assistente da `1.3.0-beta.6` ("Fazer backup do celular") só aceitava um celular como origem. O caso real, relatado pelo usuário, é **qualquer origem → HD de backup**: uma pasta do PC (ex.: a pasta Imagens), outro HD, um pendrive, um cartão ou um celular — e às vezes mais de um ao mesmo tempo. Os passos (conhecer o HD inteiro, ler e conferir a origem, comparar pelo conteúdo, pasta, prévia, cópia segura, "Comparar de novo") nunca dependeram de a origem ser um celular.

## Decisão
**Regra geral (registrada no `CLAUDE.md`): os fluxos são genéricos por dispositivo; celular é só um tipo de origem.** Texto ou passo específico de celular (desbloquear, "Transferência de arquivos", "Confiar", leitura lenta pelo cabo) só aparece quando a origem é um celular.

### O assistente "Fazer backup" (só app: `features/backup/`)
- **Nome:** "Fazer backup" (botão do Início: "Fazer backup para um HD"; continuar: "Continuar o backup"). Arquivos `backup_wizard.dart` e `backup_store.dart`.
- **Passo 1:** uma ou mais origens, de qualquer tipo, em três grupos: celulares (cadastrados e conectados agora), unidades (HD, pendrive, cartão) e pastas, com **"Escolher uma pasta…"** (janela do Windows; a pasta é cadastrada ao continuar, como os demais). Uma pasta que já está cadastrada é escolhida pelo cadastro dela. O destino é um HD (unidade inteira ou uma pasta cadastrada num disco, como o "HD" da demonstração).
- **Origem nunca no mesmo lugar do destino:** comparando os caminhos de agora (sem diferenciar maiúsculas, `/` = `\`, por pasta inteira — `E:\Fotos2` não está em `E:\Fotos`), "Continuar" fica bloqueado e o motivo aparece se a origem for o próprio HD, estiver dentro dele ("um backup no mesmo HD não protege as fotos se o HD falhar") ou se o HD estiver dentro da origem. Celular não tem caminho e nunca conflita. A conferência é refeita depois do cadastro (pelo id da fonte).
- **Passo 1 sem confusão (2026-11-29, teste real da beta.8):** o HD escolhido como destino **sai das origens** (desmarcado, desligado, com "é o destino") e nunca vem marcado como origem, nem ao continuar uma sessão salva; o que fica dentro dele também, com o motivo na própria opção (antes o erro só aparecia em vermelho no rodapé, com "Continuar" cinza). Trocar de destino reavalia as origens. O **disco do Windows inteiro (C:\)** não é oferecido como destino (um backup precisa ficar em outro disco; uma linha explica); como origem, avisa que vai ler o disco inteiro e sugere "Escolher uma pasta…".
- **Passo 5 e 6 com o caminho final (2026-11-29):** embaixo da "Pasta no HD", "as fotos vão para E:\Trilhas", atualizado a cada tecla; o desenho "Como vai ficar no HD" mostra também as pastas do meio (antes a pasta escolhida, sem arquivo direto, sumia e as subpastas pareciam ficar na raiz) e marca as pastas novas; só a prévia mais nova vale (uma prévia lenta de antes da última tecla não sobrescreve a certa). O passo 6 mostra o caminho completo da prévia (`E:\Trilhas`), as pastas que vão ser criadas, o motivo de uma pausa e a resposta do "Continuar a cópia".
- **Passos 2 a 6 valem para qualquer origem.** Passo 3 lê e confere cada origem (todas precisam estar lidas para seguir); passo 4 compara as origens juntas (um `Scope` com uma entrada por origem, só foto/RAW/vídeo) com o HD inteiro.
- **Uma cópia por origem, na fila:** cada origem tem a sua pasta no HD e a sua operação de cópia (`CopyRequest` com `preferSourceIds` = a origem). Uma foto que falta e está em duas origens entra só na cópia da primeira origem da lista (o app tira da origem seguinte os conteúdos já planejados). As cópias entram na fila do `CopyService`, que já roda uma por vez. Duas origens não podem usar a mesma pasta (os arquivos se misturariam); o espaço livre é conferido com a soma das cópias. Pausar, continuar e o relatório valem para todas.
- **Pasta sugerida pelo nome da origem**, editável: celular → "Backup do celular"; pasta do computador → "Backup do PC – <pasta>"; pasta de outro disco → "Backup de <disco> – <pasta>"; pendrive → "Backup do pendrive – <nome>"; cartão → "Backup do cartão – <nome>"; HD → "Backup do HD – <nome>". Repetida, ganha " (2)". Organização padrão: **"Manter as pastas da origem"** (`{original}`).
- **Sessão:** a mesma chave de `settings` (`phoneBackup.session`), agora com `originIds`, `folders` (por origem) e `copyOperationIds`. A sessão da beta.6/beta.7 (`phoneId`, `folder`, `copyOperationId`) continua sendo lida, para continuar um backup começado antes. O histórico registra a cópia com `origin = 'backup'`.

### Revisão do resto do app
Procurados todos os textos com "celular" no app. Ficaram como estão os que são de fato só de celular (celular não é destino, não é reorganizado, não entra na verificação periódica nem em Limpar repetidos; "O celular não aparece"). Mudaram: Início, boas-vindas, ajuda do Início, "Pergunte ao FotoAtlas" (resposta "Como faço backup para um HD…?" e "Posso fazer backup de uma pasta que já está no HD de destino?") e a página das promessas ("nunca apaga nada de onde as fotos vêm").

## Consequências
- Sem mudança de schema (continua v11) e sem código novo no core: o core já comparava escopos com várias fontes e enfileirava cópias.
- Um backup de duas origens gera duas operações em Tarefas (uma por pasta), cada uma com o seu relatório.
- A conferência de "mesmo lugar" usa os caminhos atuais; um disco montado em pasta (sem letra) é comparado pelo caminho da montagem.
