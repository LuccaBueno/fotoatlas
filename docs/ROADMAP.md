# ROADMAP — FotoAtlas

Estado do projeto. O Claude Code lê este arquivo no início de cada sessão, executa a primeira etapa não concluída e o atualiza ao final.

Legenda: `[ ]` pendente · `[~]` em andamento · `[x]` concluída · `[!]` bloqueada (ver observação)

**Modo de aprovação:** seguir direto, sem pedir aprovação por fase (usuário disse "pode seguir direto" em 2026-10-26).
<!-- Se o usuário disser "pode seguir direto", troque a linha acima por: "seguir direto, sem pedir aprovação por fase". -->

---

## Etapa 0 — Planejamento (PARAR para aprovação ao final)
- [x] Ler a especificação inteira e listar contradições, riscos e lacunas → `docs/analise-spec.md` (2026-10-26)
- [x] Arquitetura detalhada → `docs/arquitetura.md` (2026-10-26)
- [x] Schema SQLite v1 → `docs/schema-v1.md` (2026-10-26)
- [x] Protocolo do helper nativo (mensagens JSON-lines) → `docs/protocolo-helper.md` (2026-10-26)
- [x] ADRs iniciais em `docs/adr/` (0001–0009; a 0004, do ExifTool, aguarda confirmação da licença) (2026-10-26)
- [x] Plano da Fase 1 com tarefas (sub-itens abaixo) (2026-10-26)
- [x] Commit `docs: planejamento inicial` + push (2026-10-26)
- [x] **Aguardar "aprovado" do usuário** — "pode seguir direto" (2026-10-26). Q1–Q4 sem resposta → valem as recomendações: `{ano}/{ano}-{mes}/`, sufixo automático, Inno Setup, ExifTool aceito.

## Fase 1 — Fundação (concluída em 2026-10-26)
- [x] Monorepo (core, app, helper, tools), `.gitignore`, README, LICENSE, CHANGELOG
  - [x] 1.1 Branch `main`; esqueletos de `packages/fotoatlas_core` (lints, `bin/fotoatlas_cli.dart`), `app/` (`flutter create --platforms=windows`), `native/fotoatlas_helper` (sln + console + xUnit), `tools/fixtures` e `tools/scripts`
  - [x] 1.2 Smoke test do `sqlite3`/drift com native assets no core e no app (risco R6): ok em `dart test` e `flutter build windows`
- [x] CI no GitHub Actions (windows-latest): analyze + testes do core, app e helper
  - [x] 1.3 Workflow com 3 jobs (Flutter 3.47.7 fixo, .NET 10), formatação, código gerado atualizado (`build_runner` + `dart format` + `git diff`) e build do app
- [x] Schema SQLite v1 + migrações + pragmas (WAL, synchronous=FULL, foreign_keys)
  - [x] 1.4 Tabelas de `docs/schema-v1.md` em drift (`schema.drift`), pragmas verificados por teste, `FOTOATLAS_HOME`, recusa de banco mais novo (sem modificá-lo), snapshot `drift_schemas/drift_schema_v1.json`, trava de processo único
- [x] Helper mínimo: listar volumes (GUID, serial, disco físico, sistema de arquivos, espaço)
  - [x] 1.5 Host JSON-lines (`hello`, `system.*`, cancelamento, vigia do processo pai) + `volumes.list` com discos físicos e `identityConfidence`; 34 testes xUnit. Achado real: serial de NVMe quase todo zero → classificado como fraco (R1)
  - [x] 1.6 `HelperClient` em Dart com reinício, ping e timeout; testes com helper falso (queda, mudo, protocolo errado) e com o helper real
- [x] Cadastro de fontes (pastas e unidades) com identificação independente da letra
  - [x] 1.7 Bindings FFI mínimos (ADR 0008) + testes no Windows (caminho longo, atributos, junction). Achado: `GetLastError` via FFI às vezes vem 0 → nova tentativa (ADR 0008 atualizado)
  - [x] 1.8 Cadastro de pasta/unidade, pontuação de identidade (ADR 0009, com regra de folga para clones), detector de conectividade (a cada 3 s), aviso de sobreposição, confirmação de casos ambíguos
- [x] Escaneamento de listagem (sem hash), em isolate, pausável/retomável com checkpoint
  - [x] 1.9 Enumerador `FindFirstFileExW`, exclusões padrão, placeholders de nuvem (já ignorados sem abrir — antecipa parte da Fase 2), reparse points não seguidos, erros por pasta
  - [x] 1.10 Worker em isolate, lotes transacionais com checkpoint (`scan_dirs`), pausar/retomar/cancelar, scan incremental e regra de ausência confirmada (só em scan completo; pasta com erro nunca vira ausência)
  - [x] 1.11 Teste de kill no meio do scan (CLI compilada, TerminateProcess em 2 pontos) → retomar → contagem exata
- [x] Gerador de fixtures sintéticos (árvore de 50 mil arquivos)
  - [x] 1.12 `tools/fixtures`: árvore determinística (`--seed`), nomes repetidos, cópias idênticas, Unicode, pastas por ano/mês, caminho > 260
- [x] Telas: Início (básica) e Dispositivos
  - [x] 1.13 Estrutura do app com navegação lateral (6 destinos), tema claro/escuro, PT-BR
  - [x] 1.14 Dispositivos (adicionar pasta/unidade, escanear, pausar, retomar, cancelar, renomear, esquecer, confirmar unidade; desconectada esmaecida) e Início básica; 11 testes (widget + core real)
  - [x] 1.15 CLI: `volumes`, `sources add|list`, `scan start|resume|status`
- [x] Critérios: 50 mil arquivos sem travar a UI · troca de letra reconhecida · fonte desconectada visível
  - [x] 1.16 Evidências: 50 mil arquivos em 294 pastas → scan de 1,6 s (local) / 6,1 s (CI) com atraso máximo do event loop principal de 10–16 ms; troca de letra com volumes simulados **e com VHD real NTFS e FAT32 na CI**; fonte desconectada mantém contagens e último scan (core, app e VHD)
- [x] Tag `v0.1.0`

Observações da Fase 1:
- O teste "UI não trava" mede o event loop no core (mesmo isolate da UI no app) em vez de `integration_test` (ADR 0007 atualizado).
- Pendente para fases futuras: helper ainda não é copiado junto do app no build (o app o encontra na pasta de build do `native/` em desenvolvimento) — empacotamento na Fase 8.

## Fase 2 — Conteúdo e cobertura (concluída em 2026-10-27)
- [x] Fila de hash SHA-256 em streaming, com detecção de arquivo alterado durante a leitura (2026-10-27)
  - [x] Leitura só por `safe_io/source_reader.dart` (FFI, `GENERIC_READ` + `OPEN_EXISTING` + `FILE_FLAG_OPEN_NO_RECALL`), flags conferidas pelo teste de arquitetura
  - [x] Um worker por disco físico, prioridade (comparação → tamanhos que colidem → pasta), lotes transacionais com guarda contra scan concorrente, pausar/continuar, automática após scan e ao conectar (ADR 0010)
  - [x] Mudou depois do scan / durante a leitura (tamanho e data) → `changed_during_read`; erro → `error` + motivo, nunca `missing`; fonte que sai fica `pending`
  - [x] Kill no meio da conferência (CLI, crashpoint `hash.after_batch_commit`) → retomar sem duplicar
- [x] Ignorar placeholders do OneDrive: a fila só lê `present` e checa os atributos antes de abrir (2026-10-27)
- [x] Duplicatas exatas e níveis de cobertura (1 cópia / mesmo disco / discos diferentes), com dedup de fontes sobrepostas, disco fraco nunca independente e poda por tamanho (L8) (2026-10-27)
- [x] Backup automático do catálogo (`VACUUM INTO` → conferência → publicação sem sobrescrever → rotação de 10) (2026-10-27)
- [x] Comparação com **escopo livre** (requisito ajustado em 2026-10-27, spec §3.2 e §9; ADR 0011)
  - [x] Escopo = uma ou mais pastas/subpastas e/ou fontes inteiras + filtro opcional por tipo (data etc. na Fase 4)
  - [x] "B contém todo o conteúdo de A?" → "Sim, 100%" / "Faltam N arquivos (X GB)" com a lista pronta para seleção; também "Só em B" e "Nos dois"
  - [x] Sempre por conteúdo (SHA-256), ignorando nomes e pastas; hash pendente/erro/nuvem ou pasta ilegível em qualquer lado → "Resultado incompleto" (nunca "100%") + "Conferir agora"
  - [x] Escopos salvos com nome (tabela `saved_scopes`, migração aditiva v1 → v2 com teste)
  - [x] Teste: A = pasta1 + pasta2, B = pasta3, nomes diferentes e conteúdo parcial (core, CLI e app com core real)
- [x] Tela Comparar (montar escopos A e B, escopos salvos, resultado e listas com seleção) e painel de cobertura no Início; cobertura por fonte em Dispositivos; backup em Configurações (2026-10-27)
- [x] Critérios da spec (seção 16, Fase 2) — evidências no CHANGELOG
- [x] Teste do usuário (2026-10-27): A = pasta1 + pasta2 × B = pasta3 → Faltam 2 / Só em B 1 / Nos dois 2; escopo salvo OK
- [x] Ajustes de interface pedidos no teste (antes da tag) (2026-10-27)
  - [x] Seletor da Comparar: botão "Adicionar nova pasta/dispositivo…" que cadastra e escaneia sem sair da tela + dica "Não encontrou? Ela precisa ser adicionada e escaneada primeiro"
  - [x] Plural/concordância em todos os contadores ("1 arquivo com só 1 cópia", "4 cópias conferidas")
  - [x] Caminhos nas listas com um só separador ("HD_antigo › pasta2 › notas.txt")
  - [x] Resumo da comparação com arquivos × conteúdos ("A: 5 arquivos (4 conteúdos diferentes, 1 repetido)")
- [x] Tag `v0.2.0` em 045d6f1 (2026-10-27), CI run 40562944176 verde

Observações da Fase 2:
- Antes da fase: o teste de VHD passou a conferir o estado real pelo Windows; isso mostrou que o `detach vdisk` do diskpart deixava o disco anexado. Trocado por `Dismount-DiskImage`, sem tolerância; 3/3 verdes na CI. Actions atualizadas para Node 24 (checkout@v7, setup-dotnet@v6).
- "Copiar para B…" aparece desabilitado na Comparar: a cópia segura é a Fase 5.
- Limitação registrada (ADR 0010): reescrita com mesmo tamanho **e** data restaurada durante a leitura não é detectável por tamanho+data; a Fase 7 relê o conteúdo.
- `last_verified_at` e o selo "conferida recentemente" ficam para a Fase 7.
- Duplicatas: há a API (`duplicateGroups`) e o espaço repetido por fonte; uma tela de navegação por grupos entra com a Biblioteca (Fase 4).

## Fase 3 — Celular (leitura) (concluída em 2026-10-28)
- [x] Helper com WPD: listar dispositivos, navegar, ler arquivos em streaming (2026-10-27)
  - [x] Interop COM próprio só de leitura (ADR 0012): métodos de escrita/exclusão não declarados, abertura com `GENERIC_READ`, pendrives (WPD-MSC) filtrados
  - [x] `devices.list` (status ok/bloqueado/sem autorização, armazenamentos), `devices.listChildren` (lotes), `devices.hashObject` (SHA-256 no helper, mudança durante a leitura)
  - [x] Backend simulado `--fake-devices` (testes e demonstração sem celular), com "desplugar" e IDs instáveis
- [x] Escanear Android e iPhone; avisos de desbloqueio/autorização e "Manter originais" (2026-10-27)
  - [x] Schema v3 aditivo (`file_instances.device_object_id`, `sources.device_serial`, `sources.device_platform`)
  - [x] Cadastro de celular (identidade pelo serial; ID WPD como reserva), conectividade, celular como disco próprio
  - [x] Scan por pasta com checkpoint; ID de objeto re-resolvido pelo caminho; desconexão → `interrupted`, nunca ausência
  - [x] Conferência (hash) pelo helper, um leitor por celular
- [x] Comparar celular × HD (core, CLI com helper real e app) (2026-10-27)
- [x] App: "Adicionar celular", avisos, cartão do celular; CLI `devices` e `sources add-phone`; fixture de celular simulado
- [x] Critérios da spec: com celular **simulado** pelo helper real, "listar fotos que não estão no HD" e "desconexão durante o scan não corrompe o catálogo" provados; com celular **real**, scan e conferência de DCIM/Camera sem erros (evidências no CHANGELOG) (2026-10-28)
- [x] Teste do usuário com celular simulado (2026-10-28): Pixel × HD → Faltam 3 / Só em B 1 / Nos dois 3
- [x] Ajustes pedidos no teste (2026-10-28)
  - [x] Testes e `run-app.ps1` limpam as próprias pastas de `C:\Users\Lucca-PC\AppData\Local\Temp` (teste falha se sobrar); `tools/scripts/clean-temp.ps1`
  - [x] 🟢 em vez de 🔵 no Pixel × HD: confirmado que é o SSD C: (NVMe, serial zerado → identidade fraca, R1); o app agora mostra "não dá para confirmar que estão em discos diferentes"
- [x] Celular real, **somente leitura** (Samsung Galaxy M54, Android, 2026-10-28): `devices` → pronto, "Armazenamento interno"; scan só de DCIM/Camera → 6.596 arquivos (106,8 GB), 0 erros; conferência → 6.596 conferidos, 0 erros, em 47 min. Achado e corrigido: stream WPD não liberado (0x800700AA) — ADR 0012 atualizado
- [x] Tag `v0.3.0` (2026-10-28)

Observações da Fase 3:
- Não existe celular virtual no Windows: a CI cobre o interop WPD real só com objetos em memória do Windows; navegação e leitura num aparelho real dependem do teste do usuário (ADR 0012).
- `devices.enumerate` (recursivo) virou `devices.listChildren` (por pasta), para o checkpoint por pasta.
- Sem data do aparelho, o incremental do celular usa tamanho + caminho (não refaz o hash de tudo pelo USB).
- A migração da Fase 4 passa a ser v3 → v4 (a v3 foi usada aqui).
- Novo: scan de uma pasta só (`scan start FONTE --folder P`), parcial e honesto na comparação. Chegou ao app nos ajustes antes da Fase 4.
- A primeira conferência real expôs que os testes do helper não cobriam a liberação de objetos COM; o stream agora é ponteiro cru com teste próprio. Os demais objetos (`IPortableDeviceValues` etc.) seguem no wrapper gerado: não prendem o aparelho, mas só são liberados pelo coletor de lixo.

## Ajustes de interface antes da Fase 4 (concluídos em 2026-10-28)
- [x] Um botão só, **"Adicionar dispositivo"** (Dispositivos e seletor da Comparar), no lugar de "Adicionar pasta", "Adicionar celular" e "Adicionar unidade": janela que lista celulares (pronto/bloqueado/falta permitir), unidades (HD, SSD, pendrive, cartão; as já cadastradas marcadas) e "Escolher uma pasta…" (spec §3.2)
- [x] Scan por pasta no app: "Escanear" pergunta "Tudo" ou "Só algumas pastas" (árvore lida do dispositivo na hora, só leitura), com tamanho estimado pelo último escaneamento; várias pastas num scan só (core `scans.start(fonte, folders: [...])`, CLI `--folder` repetido) (spec §3.2 e §7)
- [x] Cartão mostra quais pastas já foram escaneadas (e quando) e que o resto ainda não foi; o próximo "Escanear" sugere as mesmas pastas; "Retomar" continua o scan pausado com as mesmas pastas
- [x] Testes: core (várias pastas, ausência só dentro delas, retomar com outras pastas recusado, listar pastas de unidade e de celular sem catalogar nada, unidades para cadastrar) e app (janela única, árvore com tamanho e seleção, cartão com pastas escaneadas, "Retomar")

Observações:
- Sem migração de schema: as pastas de partida de cada scan saem de `scan_dirs` (pasta cuja mãe não está no scan).
- Pasta nunca escaneada aparece com "tamanho desconhecido": no celular, estimar exigiria percorrer a pasta inteira pelo USB, que já é o próprio scan.
- O tipo da unidade na janela vem do barramento (USB → "HD externo"; SD → "Cartão de memória"; removível → "Pendrive"; senão "Disco interno").

## Correções do teste dos ajustes (concluídas em 2026-10-29)
- [x] Teste do usuário dos ajustes de interface: OK
- [x] **Bug: o app não fechava pelo X.** Causa: `core.close()` esperava o `close()` de streams com ouvinte pausado (o Riverpod pausa as telas fora de vista), o que nunca termina; somavam-se esperas sem prazo (10 s por worker, backup, catálogo, helper preso numa leitura WPD). Correção: encerramento por etapas com prazo, helper finalizado se não sair, tela "Encerrando com segurança…" com o que falta, saída garantida em até 12 s (ADR 0013)
- [x] Testes: core (ouvintes pausados, inclusive `watch()` do banco — falham com o código antigo; celular travado no scan e na conferência → fecha e retoma exato; scan + hash em isolates; helper falso travado é finalizado; fechar e reabrir o catálogo 20 vezes) e app (fechar com a conferência travada); 3/3 verdes em sequência
- [x] CI do primeiro push vermelha (run 40812080833): reabrir o catálogo logo após fechar dava "database is locked" — `shutdownAll()` do drift responde antes de fechar o SQLite, e `db.close()` esperava `watch()` pausados. Corrigido no `Catalog.close()` (ADR 0013). Também: teste de desempenho de 100 mil arquivos instável por rodar em paralelo com o de 50 mil → agora em sequência
- [x] Dispositivos vazia: "Adicionar dispositivo" só no centro (o do topo aparece quando há dispositivos)

## Correções do teste de fechamento com celular real (concluídas em 2026-10-29)
- [x] Teste do usuário: fechar durante a conferência do celular real → "Encerrando com segurança…" e o app fechou, mas o terminal mostrou `Unhandled Exception: HelperException(helper_crashed)`
- [x] Causa: `HelperClient.call()` registrava o pedido antes de escrever no stdin; com o stdin já fechado (encerrando), o pedido ficava órfão e falhava solto quando o helper era finalizado. O pedido tardio vem da conferência tentando achar o arquivo de novo depois que a leitura presa falha. Corrigido; durante o encerramento nada novo vai ao helper (ADR 0013, atualização)
- [x] Teste que reproduz com o `HelperClient` real e um helper falso que trava como o WPD (falha com a mensagem exata no código antigo); queda do helper fora do encerramento: no scan (interrompido, retoma exato) e na conferência (pendente sem erro, continua sozinha), helper reinicia e a interface avisa
- [x] Pergunta antes de fechar com tarefas em andamento ("Continuar trabalhando" padrão / "Fechar mesmo assim"); sem tarefas, fecha direto
- [x] CI vermelha em 2 runs (40820342568, 40823014535): testes de encerramento estouravam o limite de 30 s **só na CI**, por rodarem junto com a geração dos 50 mil arquivos (119,7 s nessa rodada, ~78 s aqui), que satura o disco do runner (gravações com `synchronous=FULL` esperando o disco); com o teste estourado, o corpo seguia rodando durante a limpeza e a pasta ficava presa. Não reproduziu aqui nem com CPU sufocada. Correção: testes de desempenho (tag `perf`) rodam sozinhos depois dos outros na CI; diagnóstico novo (arquivos que sobram, etapas do encerramento que estouram o prazo)
- [x] Conferência do celular grava cada arquivo na hora (antes: lotes de 32, perdidos ao fechar no meio). Retomar exato confirmado em teste (lê 3, fecha, reabre → 3 continuam, só o resto é lido) e com o helper real (celular simulado com leitura lenta: 3 ao fechar, 3 ao reabrir, os 5 restantes em 3,6 s ≈ 5 leituras)

## Ajustes do modo demonstração (concluídos em 2026-10-29)
- [x] Teste do usuário do fechamento: pergunta, "Continuar trabalhando", "Fechar mesmo assim" e "Encerrando…" OK, sem exceção. Achado: com `-Demo` a conferência não continuou ao reabrir — o catálogo temporário é apagado ao fechar — mas os textos prometiam "continua de onde parou"
- [x] Faixa fixa "Modo demonstração — tudo será descartado ao fechar" (`FOTOATLAS_DEMO`, definido pelo `run-app.ps1`); pergunta ao fechar e "Encerrando…" avisam que nada será mantido nesse modo
- [x] `run-app.ps1 -DemoPersistente`: sempre `C:\Users\Lucca-PC\AppData\Local\Temp\fotoatlas_demo_persistente`, não apagada ao fechar (só pelo `clean-temp.ps1`); com `-CelularSimulado`, celulares gerados uma vez e Pixel com leitura lenta (3 s por arquivo) para fechar no meio da conferência
- [x] Testes: modo pelo ambiente, textos da pergunta nos 3 modos, faixa, e fechar com core real com e sem demonstração

## Fase 4 — Metadados e Biblioteca (concluída em 2026-10-29)
- [x] Script para baixar ExifTool e FFmpeg (não versionados)
- [x] ExifTool `-stay_open`, FFprobe, estratégia de datas e fusos, padrões de nome (WhatsApp etc.)
- [x] **Data e hora da captura como cidadã de primeira classe** (requisito ajustado em 2026-10-27, spec §3.2, §8.1–8.3, §10)
  - [x] Hora até os segundos (+ subsegundos), instante UTC + hora local, origem e confiança (alta/média/baixa); "hora incerta" sinalizada
  - [x] Linha do tempo única intercalando todos os dispositivos pela hora real (ano → mês → dia → momento)
  - [x] Momentos automáticos por intervalo sem fotos (padrão 2 h, configurável); baixa confiança fica em "Hora a confirmar"
  - [x] Nomear, juntar e separar momentos (só catálogo), preservados em recálculos
  - [x] Correção de relógio por dispositivo de captura ("+1 h", "ano errado"), com prévia, só no catálogo, reversível
  - [x] Momento como escopo na Comparar (entrada nova no JSON do escopo, `v: 2`) e como filtro
  - [x] Schema: tabelas novas para momentos, edições de momentos e correções por dispositivo (migração aditiva v3 → v4)
- [x] Miniaturas em cache (Shell API + fallback)
- [x] Biblioteca: grade, lista, linha do tempo, painel de detalhes
- [x] Filtros em chips + avançado, seleção em massa, filtros salvos — incluindo faixa de horário, período do dia, dia da semana, momento e confiança da hora
- [x] Critérios da spec (100 mil itens, < 1 s)
- [x] Teste do usuário (2026-10-29, celular simulado com `-DemoPersistente -CelularSimulado`): retomada da conferência depois de fechar OK, Biblioteca, momentos nomeados, filtros, seleção e painel de detalhes OK; correção de relógio funcionou, mas pouco intuitiva
- [x] Ajustes de usabilidade pedidos no teste (spec §3.1, §3.3 e §8.1)
  - [x] Situações de backup com nomes que dizem se tem backup: "Sem backup (só em 1 lugar)", "Parece ter cópia (falta conferir)", "Tem cópia conferida", "Backup em outro disco", "Ainda não dá para saber" (rótulos, contadores e dicas)
  - [x] Filtros "Horário do dia" e "Hora confiável?"; "Mostrar tudo, menos os marcados"; contagens com unidade ("3 fotos e vídeos")
  - [x] Momento de 1 instante mostra só "09:00"; momento sem nome ganha nome descritivo ("Sábado de manhã", "Sábado, da manhã à tarde"); botão "Opções" visível e menu pelo clique direito (ou toque longo) no cabeçalho
  - [x] Possível bug "1º de janeiro de 2023 · 00:00": a foto do demo tem mesmo essa data no EXIF (gerada de propósito). Como é a data de relógio zerado, a regra mudou: 1º de janeiro às 00:00:00 em ponto vira hora incerta e vai para "Hora a confirmar"; catálogos existentes são recalculados ao abrir (pelas datas já guardadas, sem reler arquivos), e o painel explica o motivo
  - [x] Dicas em ícones, selos, chips e botões (selo de backup diz onde o arquivo está: "Sem backup: este arquivo só existe em 'Pixel de Teste'"); botão "?" na navegação com a ajuda da tela aberta e a legenda das cores; guia de primeiros passos (4 passos) que pode ser pulado e reaberto pelo "?"
  - [x] Correção de relógio mais intuitiva: modo padrão "Sei a hora certa de uma foto" (escolhe a foto, vê a hora que ela marca, digita a hora certa) com a frase "O relógio estava adiantado 1 h: todas as fotos… vão ficar 1 h mais cedo"
  - [x] Testes: guia (passos, pular, não volta sozinho), "?" por tela e reabrir o guia (achou e corrigiu um erro ao reabrir o guia pelo "?"), nomes de momento, dica de backup com o lugar, regra do relógio zerado e recálculo ao abrir
- [x] Tag `v0.4.0` em 90cb75b (2026-10-29), CI run 40918675886 verde

Observações da Fase 4:
- Evidências: core — datas (15 testes: padrões de nome, EXIF com subsegundos/fuso, horário de verão antigo de SP, vídeo UTC, WhatsApp, conflito), ExifTool/ffprobe reais (arquivos intactos, nenhum arquivo novo), cenário completo com câmera + Europa (+02:00) + vídeo + WhatsApp + sem data + celular simulado lido pelo começo do arquivo (ordem real, momentos, editar/juntar/separar sobrevivendo a 3 recálculos, confirmar hora, correção de relógio com prévia/aplicar/desfazer e hash dos arquivos igual antes e depois, filtros, Comparar com momento); desempenho com 100 mil itens: 13 consultas entre 100 e 370 ms, momentos em ~1,4 s. App — linha do tempo intercalando dispositivos, hora a confirmar, filtro de período, seleção Ctrl/“todos”, nomear momento pelo cabeçalho, momento na Comparar, correção de relógio com ExifTool real. Helper — miniatura real pelo Shell (inclusive por caminho `\\?\Volume{GUID}`), recusas de escrita, `readHead`.
- Itens só aparecem na Biblioteca depois de conferidos (há aviso com a contagem). Vídeo de celular com o índice no fim fica com a data do nome ou do arquivo (lemos só o começo pelo USB).
- Miniaturas de HEIC/RAW dependem dos codecs do Windows (Shell); sem codec, ícone do tipo.
- A CLI ainda não tem comandos de Biblioteca/momentos (o core é testado direto); fica para quando a Fase 5 precisar dos testes por processo.
- O `.gitignore` ignorava `thumbnails/` (dados pessoais) e, no Windows, pegou a pasta de código `Thumbnails/` do helper: a CI quebrou em 2 runs até a exceção ser adicionada.
- Um teste de widget travou localmente (consulta em tempo real esperando uma gravação feita no relógio do teste); corrigido com prazo e nova tentativa. O processo do teste travado ficou preso segurando `app\build\native_assets\windows\sqlite3.dll` — os testes do app foram rodados numa cópia de trabalho separada (`.wt/`, ignorada).

## Fase 5 — Cópia segura (concluída em 2026-10-30)
- [x] Diário de operações e máquina de estados por item (`operation_items` + `operation_events` na mesma transação, commit antes de cada efeito no disco; tabelas já existiam desde a v1, sem migração)
- [x] Protocolo de cópia (temp no destino, flush, rehash, publicação sem sobrescrever): `.part` com `CREATE_NEW` em `.fotoatlas-tmp` na raiz do destino, SHA-256 da origem durante a leitura, data de modificação preservada, `FlushFileBuffers`, releitura do `.part`, `MoveFileExW` sem substituição, registro no catálogo já conferido (ADR 0016)
- [x] Recuperação idempotente na inicialização (decide olhando o disco; também antes de "Continuar")
- [x] Assistente "Copiar o que falta" (unidades e celular), checagem de espaço e FAT32
  - [x] "Copiar para B…" (Comparar) e "Copiar para…" (Biblioteca) abrem o assistente: destino (sugerido pelo lado B), pasta, organização (ano/mês, ano/dia, tipo/ano, estrutura original, tudo junto), nomes repetidos (sufixo ou perguntar) e prévia (quantidade, tamanho, já no destino, espaço livre, conflitos, FAT32 > 4 GB, nomes ajustados, hora incerta, pastas)
  - [x] Celular: `devices.pullToFile` no helper (grava o `.part`, SHA-256 na leitura, flush) + releitura no core; desconexão no meio pausa e retoma
  - [x] CLI: `copy plan|start|resume|retry|status|export` e `recover`
- [x] Testes de falha matando o processo em cada estado (11 pontos + morte no meio da própria recuperação; estado conferido no momento da morte; recuperação 3× sem efeito colateral; cópia termina sem perda nem sobrescrita) + falta de espaço, FAT32 > 4 GB (VHD), conflito de nome, origem que some, celular desconectado no meio
- [x] Tela Tarefas (fila + histórico + exportação): progresso, pausar/continuar/cancelar, decisão de conflito, tentar de novo, temporários desconhecidos (nunca apagados), relatório CSV
- [x] CI 3× seguidas verde depois das correções: runs 40964865635, 40966178709, 40967412559 (core com kill e VHD, app e helper)
- [x] Teste do usuário com dados de demonstração (2026-10-30): prévia, cópia com conferência, conflito virou `_1` sem tocar no original, Comparar deu "Sim, 100%" depois, assistente recusou copiar o que já estava no destino. Desconexão e fechar no meio: cobertos pelos testes automáticos (não testados à mão)
- [x] Ajustes de usabilidade pedidos no teste (2026-10-30)
  - [x] Comparar: abas "Em A, não contido em B — faltam" / "Em B, não contido em A" / "Contido em A e em B", com dica citando os nomes reais dos lados; dicas em todos os comandos; "Copiar para B…" desabilitado diz o que marcar
  - [x] Assistente: caminho completo do destino (quebra linha, com dica); quando tudo já está no destino, sugere outro destino e "Adicionar dispositivo…"
  - [x] Tarefas › Detalhes: copiados (origem → destino), salvos com outro nome com o porquê, não copiados com o motivo (core: `OperationItemView.renamedForConflict`)
- [x] Tag `v0.5.0` (2026-10-30)

Observações da Fase 5:
- Evidências: core — 14 testes do fluxo (prévia, protocolo completo com eventos em ordem, data preservada, comparação 100% depois, isolate, sufixo sem tocar no existente, "perguntar" com renomear/não copiar, idêntico fora do catálogo não duplica, espaço na prévia e no meio, FAT32 na prévia e no executor, pasta renomeada × unidade inteira saindo, celular desplugado no meio com IDs novos ao voltar, pausar/cancelar, temporário desconhecido intacto, reabrir 3× sem mudança); CLI com kill em 11 pontos + na recuperação (12 testes); helper real com celular simulado desplugando no meio (`pullToFile`); helper `dotnet test` (gravação, recusa fora de `.fotoatlas-tmp`, nunca sobrescreve, parcial na desconexão). App — assistente (destino/pasta de B, prévia, sem gravar antes de confirmar, sem espaço/FAT32 bloqueiam), Tarefas (pausar, continuar, conflito, cancelar, vazio) e cópia de verdade pela interface com o core real.
- Achado na CI (run 40955686652): no VHD de 64 MB o disco cheio de verdade não deu `ERROR_DISK_FULL` e o item virou "falhou"; agora uma falha de gravação com o disco realmente sem espaço (medido no disco) pausa por falta de espaço.
- Achado na CI (run 40957864584): um teste antigo da conferência falhou com "Erro de leitura (Win32 0)": o `GetLastError` lido via FFI às vezes vem zerado (já visto no `listDirectory`). Como a cópia decide pelo código de erro, toda abertura, leitura de atributos, criação de `.part`/pasta, publicação e remoção do próprio `.part` agora refaz a operação quando a falha vem com código 0 (`retryOnZeroError`; só operações que não mudam nada quando falham). Suíte do core 3× seguidas verde localmente.
- Achado na CI (run 40962539372): o teste de desempenho do scan mediu 205 ms de atraso (histórico: 15–16 ms). O próprio teste gerava os 50 mil arquivos no isolate medido e uma coleta de lixo grande caía no meio do scan; a geração foi para outro isolate (local: 14, 11, 14 ms; antes 12, 13, 52 ms).
- Os testes com VHD só rodam como administrador (CI); nesta máquina ficam pulados.
- O demo do celular ganhou um arquivo no HD com o mesmo nome de uma foto que falta (outra foto, renomeada), para mostrar o sufixo `_1`; a comparação Pixel × HD continua "faltam 3 · nos dois 3 · só em B 1".
- `{momento}` nos modelos e a prévia em árvore "antes → depois" ficam para a Fase 6 (reorganização).

## Fase 6 — Reorganização (concluída em 2026-10-31)
Cuidados pedidos pelo usuário (2026-10-30), registrados na spec §12 e no ADR 0017: pastas vazias nunca são apagadas automaticamente (só "Remover pastas vazias", pasta a pasta, com confirmação, só as realmente vazias); reorganizar só move no mesmo disco (outro disco = cópia conferida; celular nunca); Desfazer funciona depois de reabrir e não devolve sem perguntar arquivo que mudou. Decisões sem resposta do usuário, seguindo o plano aprovado: acompanhantes `.xmp`/`.aae`/`.thm` vão junto (opção no assistente, ligada por padrão) e "biblioteca principal" = configuração "disco principal" (destino sugerido nas cópias).
- [x] Modelos de estrutura e prévia em árvore antes → depois (2026-10-30)
  - [x] Assistente "Reorganizar…" no cartão do disco: pasta, modelo, pasta de "hora a confirmar", nomes repetidos, acompanhantes; prévia com frases e árvore "Antes (de onde saem)" → "Depois (para onde vão)", pastas novas, "fica vazia (não é apagada)", nomes ajustados destacados; "Copiar para outro disco…" abre a cópia conferida
- [x] Modelo com momento: `{ano}/{ano}-{mes}-{dia} {momento}/` (momento sem nome → início do momento; hora a confirmar → pasta própria; sanitização de nomes), variáveis de hora usando as correções do catálogo (spec §12) (2026-10-30)
  - [x] `{hora}`, `{minuto}`, `{segundo}`, `{momento}`; data do início do momento (momento que atravessa a meia-noite fica numa pasta); os mesmos modelos na cópia
- [x] Movimentação no mesmo volume via diário + Desfazer (2026-10-30)
  - [x] `MoveFileExW` sem substituir e sem copiar; catálogo atualizado na mesma transação; recuperação pelo disco; schema v5 aditivo (`expected_mtime`, `undo_of_item_id`)
  - [x] Desfazer pelo diário (após reabrir), prévia com mudados/sumidos/ocupados, decisões em Tarefas ("Devolver mesmo assim", "Mover com outro nome", "Deixar onde está")
  - [x] "Remover pastas vazias…" em Tarefas (lista cada pasta; ocultos impedem; confere de novo antes de remover); disco principal em Dispositivos
  - [x] CLI `reorg plan|start|resume|undo|resolve|folders|status`; `recover` inclui a reorganização
  - [x] Demonstração: `-DemoPersistente` gera a pasta "HD bagunçado"
- [x] Critérios da spec (2026-10-30): interrupção recuperável (kill em 3 pontos × reorganização e Desfazer + na recuperação, 3× sem efeito colateral); Desfazer restaura exatamente a estrutura anterior (arquivos e pastas, depois de reabrir o core); modelo com momento gera a árvore esperada (momento nomeado com caracteres inválidos, sem nome, atravessando a meia-noite, hora a confirmar)
- [x] Teste do usuário (2026-10-31, roteiro único das Fases 6 e 7 em `docs/roteiro-teste-fases-6-7.md`): reorganizar, Desfazer depois de reabrir com o arquivo editado esperando decisão e remover pastas vazias OK
- [x] Ajustes de usabilidade pedidos no teste (2026-10-31)
  - [x] Prévia com o caminho com letra (`C:\Users\…`), nunca `\\?\Volume{GUID}\…` (também nas mensagens de erro: `withoutTechnicalRoot`)
  - [x] Nome completo ao passar o mouse nas pastas e arquivos da árvore
  - [x] Decisão do Desfazer direto no cartão ("1 arquivo mudou depois da reorganização" + "Devolver mesmo assim" / "Deixar onde está")
  - [x] "Remover pastas vazias": tudo desmarcado, com "Marcar todas"
  - [x] Biblioteca: momento que atravessa a meia-noite aparece uma vez, no dia em que começa
- [x] Tag `v0.6.0` (2026-10-31)

Observações da Fase 6:
- Evidências: core — `reorg_test` (9 testes: modelos, árvore do critério, mover + catálogo + reescanear + reabrir + Desfazer exato + remover pastas criadas, Desfazer com arquivo mudado/sumido/lugar ocupado e decisões, origem mudada antes de mover, "perguntar", pastas vazias com Thumbs.db oculto, celular/desconectado/sem escaneamento bloqueiam); `reorg_demo_test` (cenário da demonstração com e sem ExifTool real); `reorg_kill_test` (8 testes com a CLI morta); migração v1–v4 → v5; teste de arquitetura (sem `COPY_ALLOWED`, `RemoveDirectoryW` só depois de conferir, reorganização sem API de exclusão). App — assistente (árvore, nada antes de confirmar, bloqueio, copiar para outro disco), celular sem botão, disco principal, Desfazer com avisos, decisões, pastas vazias; reorganizar e desfazer pela interface com o core real.
- Arquivos criados depois do último escaneamento não entram na reorganização (a prévia só usa o catálogo); escaneie antes.

## Fase 7 — Integridade periódica (concluída em 2026-10-31)
Cuidados pedidos pelo usuário (2026-10-30), registrados na spec §14 e no ADR 0018: a verificação só lê, compara e relata (nenhum arquivo é modificado); restaurar só pela cópia segura da Fase 5, com prévia e confirmação; a agendada é leve (devagar, pausável, cede a vez às outras tarefas) e nunca roda em celular sem o usuário pedir.
- [x] Verificação por fonte, por pasta (CLI) ou pelos itens marcados na Biblioteca; classificação inalterado / alterado / possivelmente corrompido (+ "não está mais no lugar" e "não deu para ler", sem nunca marcar ausente) (2026-10-30)
  - [x] Leitura pelo leitor da conferência em modo `observeOnly` (GENERIC_READ); celular pelo helper, só quando escolhido; FAT ±1 h (C7)
  - [x] Rodadas com lista fixa, pausar/continuar/cancelar, "interrompida" ao reabrir, fonte desconectada espera; schema v6 aditivo
  - [x] Possivelmente corrompido deixa de contar como cópia; "tentar de novo" e o escaneamento não o aceitam; "a mudança é esperada" só no catálogo
- [x] Verificação periódica leve: ligada por padrão (90 dias), ~24 MB/s, pausa sozinha quando há outra tarefa, só discos conectados, nunca celular; Configurações › Verificação periódica (2026-10-30)
- [x] Apontar outras cópias conferidas e restaurar via cópia segura (prévia + confirmação; gravada ao lado como `_1`, o danificado nunca é substituído) (2026-10-30)
- [x] App: Tarefas (possivelmente corrompidos com as outras cópias e "Restaurar desta cópia…", verificações com progresso), Dispositivos › "Verificar integridade…", Biblioteca › "Verificar…", avisos no Início, ajuda; CLI `verify start|resume|status|problems|restore|accept|schedule|tick`; demonstração "Integridade" + `tools\scripts\demo-danificar.ps1` (2026-10-30)
- [x] Critério da spec (2026-10-30): corrupção simulada (bytes trocados com a data preservada) detectada e outras cópias conferidas apontadas — core, CLI compilada e app com o core real
- [x] Teste do usuário (2026-10-31, roteiro único): verificação, dano detectado, prova de só leitura (`True`), restauração e edição reconhecida OK
- [x] Ajustes de usabilidade pedidos no teste (2026-10-31)
  - [x] Cobertura com situação própria "possivelmente corrompido" (vermelho, "Ver e restaurar" no cartão, texto próprio no Início); a cópia boa cuja única outra cópia se danificou conta como "sem backup"
  - [x] Depois de restaurar: "Restaurado — a cópia boa está em IMG_0003_1.jpg", fora dos pendentes ("Restaurados e resolvidos"), "Marcar como resolvido" (schema v7 aditivo, só catálogo; o danificado fica)
  - [x] Pendente da Fase 4: Biblioteca mostra os itens logo depois do escaneamento ("conferindo…", data do nome/arquivo) e atualiza conforme a conferência avança
  - [x] Documentos `.md` em UTF-8 com BOM e caminhos completos do Windows (`tools\scripts\check-docs.ps1`, também na CI)
- [x] Tag `v0.7.0` (2026-10-31)

Observações da Fase 7:
- Evidências: core — `integrity_test` (18 testes: classificação e FAT, limite de vazão sem rajada, critério com o disco intacto byte a byte, não "lavar" o corrompido por retry/scan, restaurar com prévia e nome `_1`, restaurar de cópia também estragada recusada, aceitar como está, pausar logo depois de começar, fechar no meio e continuar sem repetir, fonte desconectada, periódica leve e só discos, periódica cede a vez, celular só a pedido, isolate); `verify_cli_test` (CLI compilada: critério + restauração, kill em `verify.after_file_commit` e continuação sem duplicar, agendamento); migração v1–v5 → v6; teste de arquitetura (integridade sem APIs de gravação nem de cópia). App — 9 testes de widget e o fluxo verificar → corrompido → restaurar com o core real.
- Falso positivo conhecido: programa que regrava o arquivo preservando a data aparece como "possivelmente corrompido" (limite da regra da spec); "A mudança é esperada…" resolve sem tocar no arquivo.
- A verificação leve de um disco grande leva horas e só anda com o app aberto (continua de onde parou).
- Achado durante a fase: o relógio do Windows tem resolução de ~15 ms; com prazo de 0 dias, um arquivo conferido "agora" ficava de fora (comparação estrita). O prazo passou a ser "conferido há N dias ou mais" (`<=`), e o limite de vazão passou a valer bloco a bloco (tempo parado não vira rajada).

## Fase 8 — Distribuição (concluída em 2026-11-06)
Pedidos do usuário (2026-10-31), registrados no ADR 0019: ExifTool e FFmpeg no instalador; atalhos no menu Iniciar e na área de trabalho; ícone da logo do menu lateral (globo com lupa) na janela, barra de tarefas, executável e instalador; atualizar nunca apaga o catálogo nem as configurações; desinstalar não apaga o catálogo sem perguntar.
- [x] Instalador com ExifTool e FFmpeg, preservando o catálogo em atualizações (2026-10-31)
  - [x] Inno Setup por usuário (`installer\fotoatlas.iss`, sem administrador), `AppId` fixo, PT-BR, atalhos no menu Iniciar e na área de trabalho, `[InstallDelete]` só em `{app}`
  - [x] Não atualiza nem desinstala com o app aberto (mutex `FotoAtlas.App.Aberto` no executável; nunca fecha à força)
  - [x] Desinstalar pergunta sobre o catálogo com o texto da ação nos botões (padrão e silencioso = "Manter catálogo"); "Apagar catálogo" manda para a Lixeira
  - [x] `tools\scripts\build-installer.ps1`: helper autocontido (executável único, sem .NET instalado), app release com a versão, ExifTool/FFmpeg, licenças e avisos de terceiros; confere o pacote
  - [x] Runtime do Visual C++ estático (`/MT`) no executável e nos plugins: abre sem o "Visual C++ Redistributable" e sem empacotar DLLs da Microsoft
  - [x] Ícone gerado da logo do menu (`app\tool\gen_app_icon.dart`, 16–256 px) na janela, barra de tarefas, executável, instalador e Aplicativos instalados
  - [x] Configurações › Sobre o FotoAtlas: versão e pasta do catálogo
- [x] Teste em máquina limpa, documentação de usuário (2026-11-06)
  - [x] CI (runner limpo): `tools\scripts\test-installer.ps1` instala, abre o app, recusa atualizar com o app aberto, atualiza 0.8.0 → 0.8.1 com o catálogo idêntico byte a byte e desinstala mantendo o catálogo (2026-10-31)
  - [x] `docs\instalacao.md` (instalar, atualizar, desinstalar, onde ficam os dados) e roteiro `docs\roteiro-teste-fase-8.md` (2026-10-31)
  - [x] Teste do usuário (roteiro da Fase 8): tudo funcionou; ajustes de usabilidade no desinstalador e na contagem do momento com filtro (2026-11-06)
- [x] Release `v1.0.0` no GitHub, com o instalador, o SHA-256 e as notas de versão (2026-11-06)

Observações da Fase 8:
- Evidências locais: `dumpbin /dependents` do executável e do plugin sem `MSVCP140`/`VCRUNTIME140`; o app empacotado abre com um catálogo temporário e usa o helper da própria pasta; testes do core com o helper real (`phone_cli_test`, `helper_client_test`, `demo_copy_test`) passam com o helper publicado (trimming); `app\test\distribution_test.dart` (ícone, versão, regras do instalador). O teste que instala de verdade só roda na CI (nunca no computador do usuário).
- Native AOT do helper descartado (precisa do linker do Visual Studio no PATH no build); executável único autocontido de ~14 MB.
- Instalador com ~100 MB (a maior parte é o FFmpeg). Sem assinatura de código: o SmartScreen avisa na primeira execução.

## Versão 1.1.0 (2026-11-14)
Pedidos do usuário (2026-11-14), numa versão só:
- [x] Avisos "… Acompanhe em Tarefas." (cópia, verificação, reorganização) somem sozinhos em 6 s e ao clicar em "Ver em Tarefas" (`app\lib\widgets\task_notice.dart`; causa: `SnackBar` com ação tem `persist = true` por padrão); "Desfazer" da correção de relógio também some; testes em `app\test\notices_test.dart` e nos fluxos de verificação e reorganização
- [x] `docs\assets\logo-conceito.jpg` removida
- [x] Aviso de versão nova: consulta diária ao GitHub (desligável em Configurações › Atualizações), faixa com "Baixar"/"Agora não", nunca baixa nem instala, sem dados do usuário, falha em silêncio (ADR 0020)
- [x] Release `v1.1.0` no GitHub, com o instalador, o SHA-256 e as notas de versão (2026-11-14)

## Versão 1.2.0 (2026-11-14)
Pedido do usuário (2026-11-14):
- [x] "Atualizar agora" no aviso de versão nova: baixa o instalador da release oficial para a pasta temporária (progresso e Cancelar), confere o SHA-256 relido do disco com o `.sha256` da release (diferente → apaga e avisa), pergunta antes de fechar listando as tarefas (pausadas com segurança), inicia o instalador e só então fecha com segurança; o instalador (`/ATUALIZARDOAPP=1`) espera o app fechar e o reabre no fim. Nada sem o clique; falhas avisam e não mexem em nada; catálogo e configurações intocados (ADR 0021)
- [x] Configurações › Atualizações › "Procurar atualização agora"
- [x] Testes: core (servidor local: SHA-256 errado, arquivo trocado, download interrompido, servidor mudo, cancelar, sem internet, `.sha256` ausente/ilegível/de outro arquivo), app (fluxo, cada falha, cancelar, instalador que não inicia, encerramento seguro com o core real) e CI (`test-installer.ps1`, passo 5b: instalador com os argumentos do app espera, termina e reabre o app)
- [x] Release `v1.2.0` no GitHub, com o instalador, o `.sha256` e as notas de versão (2026-11-14)

## Versão 1.2.1 (2026-11-14)
Pedido do usuário (2026-11-14): resolver a pendência do teste de desempenho do scan, achando a causa em vez de subir o limite.
- [x] Investigada a folga pequena do teste de desempenho do scan (`packages\fotoatlas_core\test\perf\perf_test.dart`, limite de 100 ms de atraso máximo; na CI o normal é 16–23 ms, mas deu 90 ms no run 43633788956 e 118 ms com scan de 26,6 s no run 43638933920). **Causa:** as funções do kernel32 eram `isLeaf: true`; durante uma chamada leaf a VM não consegue parar o isolate para a coleta de lixo, que é do grupo de isolates inteiro — com disco lento, um `FindNextFileW` preso no isolate do scan parava também o isolate principal. A suspeita do SQLite não se confirmou (`sqlite3_step` não é leaf). **Correção:** só `GetLastError` continua leaf; teste de arquitetura impede a volta; limite inalterado (ADR 0008, atualização de 2026-11-14)
- [x] Evidências: experimento isolado (`Sleep(150)` leaf × normal, com outro isolate gerando lixo): 160 ms e até 6,4 s × 15–19 ms. No próprio teste do scan com disco lento simulado (espera de 150 ms injetada em cada pasta, só para a medição, fora do commit): 155 ms e falha com leaf × 13 ms sem. Taxa de `GetLastError` zerado igual nos dois casos (~1 em 1.000, já tratada)
- [x] Teste de desempenho 5× seguidas localmente (atraso máximo 15, 16, 9, 16 e 10 ms) e CI 3× seguidas no commit 4b1ebb1 (run 43644785668, tentativas 1–3: 16, 16 e 13 ms), todos verdes
- [x] Release `v1.2.1` no GitHub, com o instalador, o `.sha256` e as notas de versão (2026-11-15)

## Fase 9 — Avançados (plano aprovado em 2026-11-15)
Modo de trabalho pedido pelo usuário (2026-11-15): um item por vez; ao terminar cada item com a CI verde 3 rodadas seguidas, publicar **pré-lançamento** no GitHub (`1.3.0-beta.N`, instalador + `.sha256` + notas curtas) **sem esperar aprovação**; manter `docs\roteiro-teste-fase-9.md` atualizado; o usuário testa tudo em dezembro e só então promovemos a 1.3.0 estável. IA local fica fora deste ciclo.

Condições do usuário (2026-11-15):
- (b) Agrupar é só visual no catálogo; copiar, comparar, reorganizar e verificar continuam por arquivo físico; copiar/reorganizar um item agrupado leva todos os arquivos do grupo juntos e mostra isso na prévia; dá para desagrupar.
- (c) Só leitura da pasta **ou zip** do Takeout; datas e locais dos `.json` só no catálogo, nunca gravados nos arquivos; arquivo sem `.json` correspondente aparece como "hora a confirmar".
- Regra geral reforçada (2026-11-15): o app **jamais altera a qualidade de uma foto** (pixels, recompressão, tamanho); no máximo, quando pedido, o nome ou a pasta. Datas e locais corrigidos ficam só no catálogo. Codificar imagem só é permitido no cache de miniaturas (teste de arquitetura).
- (d) Nada de localização sai do computador sem consentimento explícito; padrão offline com contornos de países/estados embutidos; mapa online (OpenStreetMap) só se o usuário ligar em Configurações, com aviso claro do que é enviado.

- [x] 9.0 Pré-lançamentos: `AppVersion` com pré-lançamento (SemVer), aviso e "Atualizar agora" só com versões estáveis (testes), build do instalador com sufixo, Sobre com "(pré-lançamento)", roteiro de teste criado (2026-11-18)
- [x] 9.a Fotos parecidas (schema v8): impressão visual das miniaturas, fila leve, grupos com nível de confiança, tela com comparação lado a lado, "Não são parecidas", nada automático → pré-lançamento `1.3.0-beta.1` (2026-11-18)
  - CI 3× verde no commit 344a656 (run 43725376283, tentativas 1–3). Pré-lançamento `v1.3.0-beta.1` publicado com instalador e `.sha256`; SHA-256 das notas, do GitHub, do `.sha256` e do instalador baixado de novo iguais (e3f5c611…7a74); `releases/latest` continua `v1.2.1`.
- [x] 9.b Item lógico (schema v9): RAW+JPEG e Live Photos agrupados só na visualização, desagrupar/agrupar, cópia e reorganização levam o grupo todo com a prévia mostrando → `1.3.0-beta.2` (ADR 0024)
  - 2026-11-18: implementado — detecção (mesmo nome; Live Photo pelo `ContentIdentifier` ou mesmo nome + vídeo ≤ 5 s; grupo automático cresce, desagrupado não volta), Biblioteca (um item, selo, pior situação de backup, filtros por arquivo mostram cada um, detalhes com Desagrupar, Agrupar na seleção), cópia (grupo na pasta da principal, mesmo sufixo, prévia com `grouped`/`addedForGroup`; restauração sem grupo), reorganização (RAW/vídeo seguem a foto), CLI `items`, demonstração `Fotos agrupadas`, roteiro b.1–b.9. CI do commit a0ecf9d: rodada 1 verde (run 44368110276), rodada 2 em andamento. Instalador `dist\FotoAtlas-1.3.0-beta.2-instalador.exe` gerado desse commit (SHA-256 253a9e6867908ebf3770fad756356a8b50119eb89f235f873623f17ab0693ad1). Rodada 3 cancelada pela concorrência da CI e refeita (tentativa 4): 3× verde. Pré-lançamento `v1.3.0-beta.2` publicado (2026-11-18); SHA-256 das notas, do `.sha256` e do download novo iguais; `releases/latest` continua `v1.2.1`.
- [x] 9.c Google Takeout (schema v10): pasta ou zip só leitura, `.json` associados (nomes cortados, `(1)`, editados), datas e locais só no catálogo, sem `.json` = "hora a confirmar" → `1.3.0-beta.3` (ADR 0025)
  - 2026-11-18: implementado — `takeout_json` + origem de data `takeout` (CHECK de `date_source`: `media_metadata` refeita na migração, única exceção às migrações aditivas), casamento por pasta, marca `takeoutMissing` (hora a confirmar), `.json` tardio refaz as candidatas sem reler as fotos; zip: `Extrair zip do Google Takeout…` com prévia e extração pela cópia segura (`zip:entrada` no diário, CRC + SHA-256, `.part`, sem substituir), demonstração `Google Takeout`, roteiro c.1–c.8. CI 3× verde no commit 1488f05 (run 44374986450). Pré-lançamento `v1.3.0-beta.3` publicado (2026-11-18); SHA-256 das notas, do `.sha256` e do download novo iguais (b2980eeb…f094); `releases/latest` continua `v1.2.1`.
- [x] 9.d (antes de começar) contornos do Natural Earth (domínio público) autorizados pelo usuário em 2026-11-18; "domínio público/CC0" incluído na lista de licenças do CLAUDE.md; a exceção da migração v9 → v10 (ADR 0025) aprovada como está
- [x] 9.d Mapa: offline com contornos embutidos, pontos agrupados, filtro por área, OpenStreetMap só com consentimento em Configurações → `1.3.0-beta.4` (ADR 0026)
  - 2026-11-20: implementado — `mapPoints` e filtro `area` (atravessa a linha de data), projeção e agrupamento em grade (`map/map_geo.dart`), contornos `app\assets\map\contornos.json` (Natural Earth 5.1.2, 474 KB), visão **Mapa** da Biblioteca (desenho próprio, sem pacote de mapa; aproximar, mover, dar a volta no mundo, grupo aproxima, ponto abre os detalhes, "Ver as fotos desta área", chip "Área do mapa"), Configurações › Mapa com confirmação, `OnlineMapTiles` sem pedido nenhum desligado, teste de arquitetura da rede, demonstração `Viagens (mapa)`, roteiro d.1–d.9. Sem mudança de schema (continua v10).
  - CI do commit 61eb0ce: tentativa 1 (run 44774253106) falhou só no teste de desempenho do scan, com o runner degradado (scan de 32,9 s contra 2–6,5 s nas rodadas anteriores; atraso máximo 188 ms); tentativa 2 verde (scan 3,0 s, 16 ms). Nada mudou no caminho do scan desde a 1.2.1 e as funções `isLeaf` do `sqlite3` 3.8.0 são só leituras de memória (contagens, último id), sem espera de disco; limite mantido em 100 ms. O relatório `FASE1-EVIDENCIA` passou a dizer quando foi o maior atraso e quantos passaram de 50 ms, para uma repetição ser diagnosticável.
  - CI do commit a2b9f60 (run 44778741144): dois testes de cópia (`copy_test.dart`: pausar/cancelar e pasta temporária) esperaram 30 s cada; entre 04:32 e 05:55 nenhum teste do processo avançou. **Causa:** o teste do FAT32 real (`vhd_copy_test.dart`) grava de verdade cerca de 4 GB no VHD (a cópia forçada até o FAT32 recusar), em paralelo com os outros testes; a gravação e o esvaziamento do cache travavam a E/S do runner — e, quando terminava perto do fim, deixavam o scan do teste de desempenho 11x mais lento (run 44774253106). **Correção:** esse teste ganhou a etiqueta `disco_pesado` e roda sozinho, num passo próprio, depois do de desempenho (como já era feito com o `perf`); nenhum limite foi alterado.
  - CI 3× verde no commit 7c33918 (run 44781718350, tentativas 1–3; atraso máximo do scan 16, 22 e 16 ms; teste de 4 GB sozinho no passo próprio). Pré-lançamento `v1.3.0-beta.4` publicado (2026-11-20); SHA-256 das notas, do `.sha256` e do download novo iguais (42bdece1…9d33); `releases/latest` continua `v1.2.1`. Roteiro d.1–d.9 em `docs\roteiro-teste-fase-9.md`.
- [x] 9.e (pedido do usuário em 2026-11-27) Limpar repetidos (schema v11): mesmo conteúdo no mesmo dispositivo, cópias lado a lado com "Abrir a foto" e "Mostrar na pasta", sugestão configurável de qual fica, nada marcado por padrão, prévia com confirmação, reconferência do SHA-256 na hora, só para a Lixeira do Windows, diário, Tarefas e relatório CSV → `1.3.0-beta.5` (ADR 0027)
  - Complemento pedido no mesmo dia (mesma beta): números dos cartões de dispositivo e do Início clicáveis — situações abrem a Biblioteca filtrada por dispositivo e situação (filtro novo `FilterKind.coverage`, mesma classificação da cobertura, inclusive provisórios); "N arquivos repetidos" abre Limpar repetidos daquele dispositivo; cursor de mão e dica "Ver estes arquivos". Roteiro e.2–e.3.
  - Condições do usuário: nunca a última cópia; nunca celular; nunca entre dispositivos diferentes; testes só com dados de demonstração (incluindo arquivo alterado entre a prévia e a remoção e interrupção no meio).
  - Antes de começar: a migração v10 → v11 refaz a tabela `operations` (CHECK do tipo novo `dedupe_trash`) — segunda exceção às migrações só aditivas, **aprovada pelo usuário em 2026-11-27** (opção "Refazer operations").
  - 2026-11-27: implementado — core `dedupe/` (grupos por fonte, regras "pasta mais organizada" e "a mais antiga" salvas em `settings`, prévia, bloqueios: celular, pendrive, cartão, desconectado, escaneando, outra limpeza aberta, sem Lixeira; execução grupo a grupo com SHA-256 e identidade física reconferidos, grupo pulado e avisado se algo mudou; intenção no diário antes de cada envio; recuperação pelo disco); `safe_io/recycle_bin.dart` (única remoção do core); helper `files.recycle` (IFileOperation com `FOF_ALLOWUNDO`, ouvinte que recusa remoção definitiva — provado com unidade `subst` sem Lixeira); tela **Repetidos** (todos os grupos ou um por vez, rodapé fixo, prévia com "Entendi"); cartão em Tarefas com relatório CSV; CLI `dedupe sources|groups|plan|start|resume|retry|export` e `--test-recycle-dir`; testes de falha matando a CLI em 5 pontos e no meio da recuperação (3× sem efeito colateral, nada perdido); demonstração `Repetidos`; roteiro e.1–e.12.
  - CI 3× verde no commit 65e3cae (run 46054177873, tentativas 1–3). Pré-lançamento `v1.3.0-beta.5` publicado (2026-11-27); SHA-256 das notas, do GitHub, do `.sha256` e do download novo iguais (c66ecc29…30cb); `releases/latest` continua `v1.2.1`.
- [x] 9.f (pedido do usuário em 2026-11-27) Backup do celular em 1 assistente: destaque "Fazer backup do celular" no Início; 6 passos explicados (escolher entre os conectados, HD escaneado inteiro e conferido, celular lido e conferido com tempo estimado, comparação pelo conteúdo com miniaturas e lista completa, pasta "Backup do celular" e "Manter as pastas do celular" com desenho, prévia, cópia segura, relatório e "Comparar de novo"); pausar e continuar a qualquer momento (sessão no catálogo); nada é apagado do celular → `1.3.0-beta.6` (ADR 0028)
  - 2026-11-27: implementado — só app (`features/backup/`), reaproveitando cadastro, escaneamento, conferência, comparação e cópia segura; sessão `phoneBackup.session` em `settings`; botão também na tela de boas-vindas; testes de widget do fluxo inteiro (com pausar e continuar) e do cadastro na hora; roteiro f.1–f.10 com o celular simulado.
- [x] 9.g (pedido do usuário em 2026-11-27) "Pergunte ao FotoAtlas" no "?" de cada tela: base embutida de perguntas e respostas (offline), busca por palavras, botão para a tela ou ação certa, página "O que o FotoAtlas faz (e o que nunca faz)" → `1.3.0-beta.6` (ADR 0028)
  - 2026-11-27: implementado — `app/ask.dart` (19 respostas, busca sem acentos com pesos), painel no topo da ajuda, página das promessas; teste com as perguntas de exemplo do pedido e com os botões; roteiro g.1–g.4.
  - CI do commit 8cfc845 (run 46059361792): tentativa 1 verde; tentativa 2 falhou só no teste de desempenho do scan com o runner degradado (scan de 30,9 s contra 2,4 s na tentativa 1, geração 1,7× mais lenta; atraso máximo 187 ms, um só acima de 50 ms) — a mesma assinatura do run 44774253106; limite mantido em 100 ms. Tentativa 3 falhou no `phone_cli_test`: o helper caiu logo depois de a CLI abrir e o `devices` falhou na hora com "O helper não está em execução", embora o core reinicie o helper sozinho. **Correção:** listar celulares espera o reinício automático do helper (até 20 s) em vez de falhar, e o `HelperClient` guarda o motivo da queda (código de saída e o fim do stderr do helper), que a CLI mostra — antes o stderr era descartado e a causa não aparecia. Teste novo em `helper_failures_test.dart` (helper morto logo antes de listar).
  - CI do commit fe398f2 (run 46078725188): tentativas 1 e 2 verdes (scan 4,4 s e 3,2 s; atraso máximo 16 ms); tentativa 3 falhou num teste do item e: na regra "a mais antiga", duas cópias escritas no mesmo instante têm a mesma data de criação, e o teste esperava uma delas arbitrariamente. O app estava certo (no empate vale o desempate da pasta organizada); o teste passou a conferir a menor data de criação e ganhou casos puros do desempate.
  - CI 3× verde no commit e881bf4 (run 46082736060, tentativas 1–3; atraso máximo do scan 16 ms nas três). Pré-lançamento `v1.3.0-beta.6` publicado (2026-11-27); SHA-256 das notas, do GitHub, do `.sha256` e do download novo iguais (1d5ce3d1…c80d); `releases/latest` continua `v1.2.1`.
  - CI do commit af4c7aa (run 46086029651) falhou de novo no `phone_cli_test`, já com a espera da correção acima. Investigação pedida pelo usuário em 2026-11-28 (o teste de desempenho do scan "falhou pela terceira vez"), com os logs de **todas** as tentativas desde o run 44368110276 (29 tentativas do job do core):
    - **Desempenho do scan:** falhou em 2 de 29 (44774253106/1: 188 ms; 46059361792/2: 187 ms). As outras falhas das rodadas da beta.6 não eram ele: `phone_cli_test` (46059361792/3 e 46086029651/1, em que o passo de desempenho nem rodou) e `dedupe` (46078725188/3, já corrigido). As duas falhas têm a mesma assinatura: scan 10–13× mais lento (31,0 s e 32,9 s; mediana 3,4 s; nas aprovadas, 2,4–13,4 s), **um só** atraso acima de 50 ms, no começo (1,19 s após o início), e nenhum outro nos 30 s seguintes (ticks a cada 12,8 ms). Nas 27 aprovadas o máximo foi 15–22 ms, inclusive com scan de 11,3 e 13,4 s. Nos mesmos jobs, minutos depois, os testes de CPU e SQLite estavam **normais** (cobertura de 100 mil: 1317 ms e 1295 ms; faixa das aprovadas: 983–1758 ms). Ou seja, não foi a CPU do runner: o disco ficou 10× mais lento naquele momento. Nada mudou no caminho do scan desde a 1.2.1 e o isolate principal não faz E/S síncrona nesse trecho. A explicação anterior para o run 44774253106 (o FAT32 de 4 GB em paralelo) não basta: a mesma assinatura voltou com ele já isolado. Os logs não bastam para separar "o nosso processo parou" de "a máquina parou" num pico de 187 ms.
    - **Medição mais robusta (limite de 100 ms mantido):** o teste do scan sobe um **processo de referência** (`test\perf\lag_probe.dart`: outro `dart`, sem heap, catálogo nem disco em comum) com o mesmo relógio de 10 ms, que relata as próprias paradas com a hora do sistema. Do atraso do app só se desconta o trecho em que a referência também estava parada **no mesmo instante** (`maxExcessMs` em `test\perf\lag_reference.dart`, com testes da conta); o que sobra precisa ficar abaixo de 100 ms. Se a referência morrer ou não relatar nada, nada é descontado. O relatório `FASE1-EVIDENCIA` ganhou `referenciaTicks`, `referenciaAtrasoMaximo` e `atrasoDoApp`, então a próxima repetição na CI mostra de quem foi a parada. Local 3×: atraso 14, 10 e 10 ms; referência 0 ms. Se um pico voltar com `referenciaAtrasoMaximo` baixo, o atraso é nosso e o teste falha como deve.
    - **Causa do `phone_cli_test` (bug real, não ambiente):** desde o commit 087c628, o `HelperClient` passava `--parent-pid '$pid'` e, dentro da classe, `pid` é o getter novo (PID do **último helper**), não o `pid` do `dart:io`. Na primeira partida o helper recebia `--parent-pid null`, e o vigia que encerra o helper quando o app morre ficava desligado sem ninguém ver. Em todo reinício, o helper recebia o PID do helper que acabou de morrer e saía com o código 3 ("Processo pai 6480 não existe", run 46086029651). Assim, qualquer queda do helper (aqui, a primeira partida estourando os 15 s numa CI carregada: 22 s entre o início do teste e o erro) virava falha permanente. Os testes não pegavam porque o helper falso (script Dart) ignora `--parent-pid`. **Correção:** `io.pid`; o helper confere o processo pai **antes** do `hello` (não aparece mais "pronto" para um helper que vai sair); teste novo com o helper .NET real (`helper_client_test.dart`) que confere na linha de comando o PID deste processo, mata o helper e exige que ele volte e responda. Ele falhou antes da correção (`--parent-pid null`; o helper reiniciado sumia logo depois do `hello`) e passou depois, 3× localmente, com `phone_cli_test` e `helper_failures_test`.
    - CI 3× verde no commit 79d79cf (run 46101196660, tentativas 1–3): atraso máximo do scan 16, 16 e 22 ms; referência 22, 0 e 0 ms; `atrasoDoApp` 0, 0 e 22 ms.
- [x] (pedido do usuário em 2026-11-28) O bug do `--parent-pid` está na estável: `git tag --contains 087c628` lista da `v0.4.0` à `v1.3.0-beta.6`, inclusive a **`v1.2.1`** (o código da tag passa `'$pid'`, com o getter `int? get pid` na linha 63). O teste novo, rodado no código da 1.2.1, falha com `--parent-pid null`.
  - `1.3.0-beta.7` (pré-lançamento): a beta.6 com a correção do helper e a referência do teste de desempenho. O roteiro `docs\roteiro-teste-fase-9.md` passa a indicar a beta.7 para o teste de dezembro, com o item h novo (derrubar o componente e finalizar o app à força, só com os processos da demonstração).
  - Pré-lançamento `v1.3.0-beta.7` publicado (2026-11-28, tag no commit 2dd7974; CI verde no run 46105101040, e o código da correção 3× verde no run 46101196660). SHA-256 das notas, do GitHub, do `.sha256` e do download novo iguais (b727f261…628a); `releases/latest` continua `v1.2.1`.
  - `1.2.2` (estável): ramo `release/1.2.x` a partir da `v1.2.1`, só com a correção (commit 8d945e2: `io.pid`, conferência do processo pai antes do `hello`, teste com o helper real); local verde (helper 56, core 262, app 102); CI verde no ramo (run 46104584476); instalador `FotoAtlas-1.2.2-instalador.exe` gerado (ed9c09b2…87c1). CI 3× verde no ramo (run 46104584476, tentativas 1–3). Release `v1.2.2` publicada como estável após o usuário aprovar as notas (2026-11-28, tag no commit 8d945e2); SHA-256 das notas, do GitHub, do `.sha256` e do download novo iguais (ed9c09b2…87c1); `releases/latest` = `v1.2.2`; os endereços do instalador e do `.sha256` em `releases/latest/download` respondem 200.
- [x] 9.i (pedido do usuário em 2026-11-28, problema de concepção) "Fazer backup do celular" só aceitava celular; o caso real é qualquer origem → HD de backup. Virou **"Fazer backup"** (Início: "Fazer backup para um HD"): passo 1 com uma ou mais origens de qualquer tipo (celulares, unidades, pastas e "Escolher uma pasta…"), destino um HD, origem nunca no mesmo lugar do destino (aviso e bloqueio); passos 2–6 genéricos; pasta sugerida pelo nome de cada origem com "Manter as pastas da origem"; avisos de celular só para celular; revisão do resto do app; regra "fluxos são genéricos por dispositivo; celular é só um tipo de origem" no `CLAUDE.md`; "Pergunte ao FotoAtlas" e roteiro f.1–f.11 atualizados → `1.3.0-beta.8` (ADR 0029)
  - 2026-11-28: implementado — só app (`features/backup/backup_wizard.dart` e `backup_store.dart`, renomeados de `phone_backup_*`); sem mudança no core nem no schema (o core já comparava escopos com várias fontes e enfileirava cópias). Uma cópia por origem (`preferSourceIds` = a origem), conteúdos já planejados para uma origem anterior ficam fora da seguinte; pastas iguais para duas origens bloqueadas; espaço conferido pela soma. Sessão na mesma chave `phoneBackup.session`, lendo também o formato da beta.6/7. Revisão dos textos com "celular" no app: mudaram Início, boas-vindas, ajuda, perguntas e promessas; os de fato só de celular (não é destino, não é reorganizado, fora da verificação periódica e de Limpar repetidos) ficaram. Testes: funções puras (pasta sugerida, mesmo lugar, sessão antiga), fluxo do celular inteiro, duas origens (celular + pasta do PC), cadastro na hora de celular, pasta escolhida e HD, e pasta dentro do HD bloqueada.
  - CI 3× verde no commit 5d4fbe5 (run 46194229336, tentativas 1–3). Pré-lançamento `v1.3.0-beta.8` publicado (2026-11-28, tag no commit 5d4fbe5); SHA-256 das notas, do GitHub, do `.sha256` e do download novo iguais (994b5a9b…2e64); `releases/latest` continua `v1.2.2`.
- [ ] 9.h Teste do usuário (dezembro) com a `1.3.0-beta.8` e `docs\roteiro-teste-fase-9.md` e release `1.3.0` estável

---

## Registro de sessões
<!-- O Claude Code adiciona uma linha por sessão: data — etapa — resumo -->
- 2026-10-26 — Etapa 0 — Spec analisada (8 contradições, 12 riscos, 15 lacunas); arquitetura, schema v1, protocolo do helper, ADRs 0001–0009 e plano da Fase 1. Aguardando "aprovado" e as respostas de Q1–Q4.
- 2026-10-26 — Fase 1 — Fundação concluída: catálogo v1, helper com volumes.list, fontes independentes da letra, scan com checkpoint em isolate, CLI, fixtures, telas Início/Dispositivos, CI verde (incl. kill e VHD NTFS/FAT32). Tag v0.1.0.
- 2026-10-27 — Antes da Fase 2 + Fase 2 — CI: causa dos runs 40275882141 (bin/ não versionado) e 40276396430 (VHD); desanexo trocado por Dismount-DiskImage após o reforço mostrar disco ainda anexado; 3/3 verdes; actions em Node 24. Requisito de comparação com escopo livre na spec. Fase 2 implementada (hash, cobertura, duplicatas, comparação, escopos salvos, backup do catálogo, telas); tag v0.2.0 aguarda o teste do usuário.
- 2026-10-27 — Ajuste de requisito (sem implementação) — data e hora da captura até segundos, linha do tempo única, momentos (nomear/juntar/separar, escopo e filtro), filtros de horário/período/dia da semana, correção de relógio por dispositivo com prévia, hora de baixa confiança fora dos momentos automáticos, modelo {ano}/{ano}-{mes}-{dia} {momento}/: spec §3.2, §8, §9, §10, §12, §16 e ROADMAP das Fases 4 e 6.
- 2026-10-27 — Teste do usuário da Fase 2 aprovado (Faltam 2 / Só em B 1 / Nos dois 2). Ajustes de interface: adicionar e escanear pelo seletor da Comparar, plural nos contadores, caminhos com um só separador, resumo arquivos × conteúdos. Tag v0.2.0. Fase 3 **não iniciada**: aguarda o usuário.
- 2026-10-27 — Fase 3 — Celular só leitura: helper WPD (interop próprio sem métodos de escrita, GENERIC_READ, pendrives filtrados), celulares simulados, schema v3, cadastro pelo serial, scan por pasta com checkpoint e re-resolução de IDs, conferência pelo helper, celular × HD, app (Adicionar celular, avisos, "Manter originais"), CLI devices/add-phone. Evidências com o helper real e celular simulado; falta o teste do usuário (simulado e depois real, só leitura) e a tag v0.3.0.
- 2026-10-28 — Ajustes de interface antes da Fase 4 — "Adicionar dispositivo" único (celulares, unidades e "Escolher uma pasta…") em Dispositivos e na Comparar; "Escanear" com "Tudo" ou "Só algumas pastas" (árvore ao vivo, tamanho estimado, várias pastas num scan); cartão com as pastas já escaneadas. Spec §3.2/§7 atualizada. Fase 4 **não iniciada**: aguarda o usuário.
- 2026-10-29 — Correções do teste dos ajustes — app não fechava pelo X (close() de stream com ouvinte pausado + esperas sem prazo): encerramento com prazo e "Encerrando com segurança…" (ADR 0013); botão duplicado na Dispositivos vazia. Fase 4 **não iniciada**: aguarda o usuário.
- 2026-10-29 — Correções do fechamento com celular real — exceção solta `helper_crashed` (pedido órfão no HelperClient), pergunta antes de fechar com tarefas em andamento, aviso de queda do helper, conferência do celular gravada arquivo a arquivo (retoma exato). Fase 4 **não iniciada**: aguarda o usuário.
- 2026-10-29 — Ajustes do modo demonstração + Fase 4 — faixa "Modo demonstração" e textos ao fechar; run-app.ps1 -DemoPersistente. Fase 4: get-tools.ps1 (ExifTool/FFmpeg), datas da captura com fusos/origem/confiança, fila de metadados (celular pelo começo do arquivo), schema v4, momentos editáveis, correção de relógio com prévia, Biblioteca (linha do tempo, grade, lista, filtros E/OU/NÃO, filtros salvos, seleção, detalhes), miniaturas, Comparar com momento, 100 mil itens < 1 s. Tag v0.4.0 aguarda o teste do usuário.
- 2026-10-29 — Ajustes de usabilidade da Fase 4 (teste do usuário) — nomes das situações de backup, "Horário do dia"/"Hora confiável?", momentos com nome descritivo e menu pelo clique direito, dicas, botão "?" por tela, guia de primeiros passos, correção de relógio pela hora certa de uma foto, relógio zerado (1º/jan 00:00:00) como hora incerta. Tag v0.4.0. Fase 5 **não iniciada**: aguarda o usuário.
- 2026-10-29 — Fase 5 — Cópia segura: diário por item, protocolo completo (.part CREATE_NEW, flush, releitura, MoveFileExW sem substituir), recuperação idempotente pelo disco, assistente "Copiar para…" com prévia (Comparar e Biblioteca), tela Tarefas, celular como origem (`devices.pullToFile`), CLI copy/recover; kill em 11 pontos + na recuperação (3× sem efeito colateral), VHD FAT32 > 4 GB e disco cheio na CI. Achados da CI corrigidos (disco cheio sem ERROR_DISK_FULL; GetLastError zerado). Tag v0.5.0 aguarda o teste do usuário.
- 2026-10-30 — Ajustes de usabilidade da Fase 5 (teste do usuário) — abas da Comparar com "contém/contido" e dicas com os nomes dos lados, dicas nos comandos, caminho completo e próximo passo no assistente, Detalhes da tarefa com copiados/renomeados/não copiados. Tag v0.5.0. Fase 6 **não iniciada**: aguarda o usuário.
- 2026-10-30 — Retomada após o terminal fechar + Fase 6 — Conferido: tag v0.5.0 criada após CI verde; core da reorganização já pronto (commit). Fase 6 implementada: modelos com hora e momento, prévia em árvore, mover no mesmo disco com diário/recuperação, Desfazer pelo diário com aviso de arquivo mudado, remover pastas vazias só a pedido, disco principal, CLI reorg, demo "HD bagunçado", schema v5, ADR 0017. Tag v0.6.0 aguarda o teste do usuário.
- 2026-10-30 — Fase 7 — Integridade periódica: verificação só leitura (leitor da conferência em modo observar), classificação inalterado/alterado/possivelmente corrompido (FAT ±1 h), rodadas pausáveis e retomáveis, periódica leve que cede a vez e nunca lê celular, outras cópias apontadas e restauração pela cópia segura (prévia, gravada ao lado com `_1`), schema v6, CLI verify, ADR 0018. Tag v0.6.0 **não criada** a pedido do usuário: Fases 6 e 7 aguardam o teste do usuário (roteiro único). Fase 8 **não iniciada**.
- 2026-10-31 — Ajustes do teste das Fases 6 e 7 — caminho com letra e nome completo na prévia, decisão do Desfazer no cartão, pastas vazias desmarcadas, momento da meia-noite num dia só; corrompido em vermelho com "Ver e restaurar" e cópia boa como "sem backup", restaurados/resolvidos (schema v7); Biblioteca com itens "conferindo…" logo após o escaneamento; .md com BOM e caminhos do Windows (check-docs.ps1). Tags v0.6.0 e v0.7.0. Fase 8 **não iniciada**: aguarda o usuário.
- 2026-10-31 — Fase 8 (início) — Conferido: git limpo, tags v0.6.0 e v0.7.0 no GitHub, CI verde, nada pela metade. Instalador Inno Setup por usuário com ExifTool/FFmpeg, helper autocontido, runtime do C++ estático, atalhos, ícone da logo do menu, mutex contra atualizar com o app aberto, desinstalação que pergunta (padrão Não, Sim → Lixeira), Sobre com versão, teste de instalar/atualizar/desinstalar na CI, ADR 0019, docs\instalacao.md e roteiro. Aguarda o teste do usuário; release v1.0.0 depois.
- 2026-11-06 — Teste da Fase 8 e ajustes — Roteiro aprovado pelo usuário. Desinstalador com botões "Desinstalar/Cancelar" e "Manter catálogo/Apagar catálogo (vai para a Lixeira)" (`UninstallString` com `/SILENT`, ADR 0019), testados na CI pela automação de interface; cabeçalho do momento com "1 de 4 itens" sob filtro. Tag v0.8.0.
- 2026-11-06 — Release v1.0.0 — Publicada a pedido do usuário depois de conferir que o SHA-256 das notas, o do GitHub, o do `.sha256` e o do instalador baixado de novo são iguais (tag no commit ec435a2). README com o link de download e o resumo da instalação. Fase 9+ **não iniciada**: aguarda o usuário.
- 2026-11-14 — Versão 1.1.0 — Avisos de tarefa que não sumiam (persist padrão do SnackBar com ação) corrigidos com helper único e testes; logo-conceito.jpg removida; aviso de versão nova com consulta diária ao GitHub, desligável, sem dados do usuário (ADR 0020). Release v1.1.0 aguarda o usuário aprovar as notas.
- 2026-11-14 — Release v1.1.0 — Publicada após o usuário aprovar as notas e a CI ficar verde (tag no commit c0efa45); SHA-256 das notas, do GitHub, do `.sha256` e do instalador baixado de novo são iguais.
- 2026-11-14 — Versão 1.2.0 — "Atualizar agora" (download da release oficial com progresso e cancelar, SHA-256 conferido no disco, pergunta com as tarefas em andamento, instalador que espera o app fechar e o reabre) e "Procurar atualização agora" em Configurações (ADR 0021). Release v1.2.0 aguarda o usuário aprovar as notas.
- 2026-11-14 — Release v1.2.0 — Publicada após o usuário aprovar as notas e a CI ficar verde (tag no commit ed13c00); SHA-256 das notas, do GitHub, do `.sha256` e do instalador baixado de novo são iguais; endereços montados pelo app respondem 200. Pendência registrada: folga pequena do teste de desempenho do scan.
- 2026-11-15 — Versão e release v1.2.1 — Causa da folga pequena do teste de desempenho do scan: funções do kernel32 com `isLeaf: true` seguravam a coleta de lixo do grupo de isolates enquanto esperavam o disco (reproduzido: 155 ms com leaf × 13 ms sem, disco lento simulado). Só `GetLastError` continua leaf; teste de arquitetura; limite de 100 ms mantido (ADR 0008). Perf 5× local e CI 3× verdes. Release publicada após o usuário aprovar as notas (tag no commit 4b1ebb1); SHA-256 das notas, do GitHub, do `.sha256` e do instalador baixado de novo são iguais; endereços do instalador e do `.sha256` respondem; `releases/latest` = v1.2.1.
- 2026-11-18 — Fase 9 (9.0/9.a) — CI 3× verde no commit 344a656; pré-lançamento v1.3.0-beta.1 publicado (instalador + `.sha256`, SHA-256 conferido nas quatro fontes), `releases/latest` continua v1.2.1. Item 9.b em andamento.
- 2026-11-18 — Fase 9 (9.b/9.c) — Item lógico (schema v9) e pré-lançamento v1.3.0-beta.2 (a0ecf9d). Google Takeout (schema v10, pasta e zip) e pré-lançamento v1.3.0-beta.3 (1488f05). 9.d aguarda o usuário (Natural Earth).
- 2026-11-20 — Fase 9 (9.d) — Mapa offline (Natural Earth embutido), pontos agrupados, filtro por área (linha de data), OpenStreetMap só com consentimento em Configurações (ADR 0026); demonstração "Viagens (mapa)"; roteiro d.1–d.9. CI: teste que grava 4 GB no VHD FAT32 passou a rodar sozinho (travava a E/S dos outros testes). Pré-lançamento v1.3.0-beta.4 (7c33918). Fase 9 implementada; aguarda o teste do usuário em dezembro (9.e).
- 2026-11-27 — Fase 9 (9.e) — Limpar repetidos (pedido do usuário): schema v11 (operations refeita, aprovado), core dedupe + Lixeira pelo helper (recusa remoção definitiva), tela Repetidos, cartão em Tarefas, CSV, CLI, testes de falha, demonstração "Repetidos", roteiro e.1–e.12. Teste do usuário passa a ser o 9.f.
- 2026-11-27 — Fase 9 (9.f/9.g) — Pré-lançamento v1.3.0-beta.5 publicado (CI 3× verde em 65e3cae). Backup do celular em um assistente (sessão retomável) e "Pergunte ao FotoAtlas" (base offline, página das promessas); ADR 0028; roteiro f.1–f.10 e g.1–g.4. Teste do usuário passa a ser o 9.h.
- 2026-11-28 — Versão 1.2.2 e pré-lançamento v1.3.0-beta.7 — Bug do `--parent-pid` (getter `pid` do `HelperClient` no lugar do `pid` do `dart:io`, desde 087c628/v0.4.0): o helper nunca voltava depois de cair, e o vigia do processo pai ficava desligado. Corrigido no `main` (79d79cf; CI 3× verde) e no ramo `release/1.2.x` (8d945e2; CI 3× verde). `v1.3.0-beta.7` (pré-lançamento, roteiro item h) e `v1.2.2` (estável, só a correção) publicadas com SHA-256 conferido. Teste de desempenho do scan com processo de referência (limite de 100 ms mantido).
- 2026-11-28 — Fase 9 (9.i) — Pré-lançamento v1.3.0-beta.8: o assistente de backup aceita qualquer origem (uma ou mais: celular, pasta do PC, HD, pendrive, cartão), com a origem nunca no mesmo lugar do destino e uma cópia por origem; regra "fluxos são genéricos por dispositivo" no CLAUDE.md; ADR 0029; roteiro f.1–f.11.
