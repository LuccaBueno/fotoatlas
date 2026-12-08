# 0007 — Estratégia de testes, incluindo testes de falha (kill)

- Status: aceita
- Data: 2026-10-26

## Contexto
A prioridade máxima é não perder arquivos, inclusive com interrupção abrupta (spec §2, §16 Fase 5, §17).

## Decisão

### Camadas
1. **Unitários** (`dart test`): identificação de fontes, regras de ausência, máquina de estados, templates, sanitização de nomes, estratégia de datas. Quando a lógica não depende do SO, a plataforma Win32 fica atrás de interfaces.
2. **Integração com o SO** (Windows, temp real): enumerador FFI, caminho longo, junctions (`mklink /J` não exige admin), permissão negada (`icacls /deny` numa pasta temp), conflito de nome, `MoveFileExW`.
3. **Integração via CLI**: o teste inicia `dart run bin/fotoatlas_cli.dart` com `FOTOATLAS_HOME` em temp e confere o banco e o disco.
4. **Falha (kill)**: a CLI tem pontos instrumentados (`crashpoint('copy.after_flush')`). Com `FOTOATLAS_CRASHPOINT=<nome>[:<n-ésima ocorrência>]`, ela imprime `CRASHPOINT <nome>` e **fica bloqueada**. O teste vê o marcador e chama `Process.kill()`, que no Windows vira `TerminateProcess`: sem `finally` e sem flush do Dart. Depois roda a recuperação **3 vezes seguidas** e confere que nenhum arquivo foi perdido nem sobrescrito, que a 2ª e a 3ª execução não mudam nada e que a origem ficou intacta (hash antes = depois).
   - Pontos mínimos (Fase 5): antes e depois de cada transição de estado, no meio da escrita do `.part`, entre o commit de `publishing` e o `MoveFileExW`, e entre o `MoveFileExW` e o commit de `published`.
   - Fase 1: o mesmo mecanismo no scan (kill no meio de um lote → retomar → contagem exata, sem duplicatas).
5. **Helper** (`dotnet test`): parsing do protocolo, regras de recusa de escrita e `volumes.list` contendo o volume do sistema.
6. **App** (`flutter test`): widgets com fakes do core. Na Fase 1, um `integration_test` cobre "a UI não trava": scan de 50 mil arquivos num worker, medindo a latência do event loop principal.

### Simulações (spec §17)
- Falta de espaço: VHD pequeno (CI, admin) e, localmente, um *fake* de `GetDiskFreeSpaceEx` na checagem prévia.
- Origem que some: renomear a pasta de fixture durante o teste.
- FAT32 e troca de letra: VHD criado com `diskpart` em temp. Roda só na CI (os runners são admin) ou com `FOTOATLAS_VHD_TESTS=1`; desligado por padrão na máquina local.

### Regras
- Fixtures sempre sintéticos (`tools/fixtures/`), gerados em `Directory.systemTemp.createTemp`.
- Um helper de teste aborta se algum caminho de trabalho não estiver dentro do temp do sistema.

## Atualização (2026-10-26, Fase 1)
- O teste "a UI não trava" ficou no core (`test/perf/scan_50k.dart`, rodado por `test/perf/perf_test.dart`) em vez de um `integration_test` do app: ele mede o atraso do event loop do isolate principal (o mesmo da UI no app) durante um scan real de 50 mil arquivos em isolate. Assim o teste fica rápido, determinístico e roda na CI sem abrir janela. O app tem um teste de widget com o core real (`app/test/real_core_test.dart`).
- Os testes de falha usam a CLI compilada com `dart build cli` (exe + `sqlite3.dll`), porque `Process.kill()` precisa atingir o processo que segura o catálogo.
- O catálogo tem trava de processo único (`catalog.lock`); depois de um kill, o SO libera a trava sozinho, e o teste confirma isso ao retomar.

## Atualização (2026-12-05, roteiro de teste automático)
- Pedido do usuário: transformar passos do roteiro de teste manual em testes automáticos com capturas de tela. Esses testes usam `integration_test` (pacote do próprio SDK do Flutter, BSD) e rodam com `flutter test integration_test -d windows`: o app compilado abre numa janela de verdade (fontes e desenho reais, diferente do `flutter test`, que desenha com a fonte de teste), sobre o core real e a demonstração sintética gerada pelos mesmos geradores do `run-app.ps1` (`tools\fixtures`), numa pasta nova do temp do sistema.
- O volume das pastas é simulado (uma pasta do temp, mostrada com o caminho real) e o `C:\` também (outra pasta do temp marcada como disco do Windows); o seletor de pasta do Windows é trocado pela resposta (parâmetro `testOverrides` do `FotoAtlasApp`). Nada fora do temp é lido ou gravado; nenhum disco ou pasta pessoal entra.
- As capturas (`RenderRepaintBoundary.toImage` da janela inteira, com diálogos) vão para `FOTOATLAS_CAPTURAS` (na CI, artefato `capturas-roteiro-tentativa-N`) ou `app\build\capturas-roteiro`; quando um passo não aparece a tempo, o teste salva uma captura `FALHA-…` antes de falhar.
- As esperas são por condição (o texto ou a chave esperada aparecer), com prazo largo, nunca por um tempo fixo; os testes de widget com o core real (`app\test`) continuam e cobrem a lógica com mais casos.

## Atualização (2026-12-08, travamento de ~40 s na CI)
- **O que aconteceu:** na 1ª rodada da CI da `1.4.0-beta.6` (run 47930957848), um teste do `scan_test` ficou 30 s sem resposta do catálogo e estourou o prazo. Localmente, 1 de 10 rodadas teve o mesmo (2 testes). Em todos os casos, o `shutdown_test` rodava ao mesmo tempo que o `scan_test`.
- **Primeira explicação, errada:** "as compilações da CLI (`dart build cli` no `setUpAll`) travam o catálogo". Localmente, havia uma compilação no intervalo do travamento. Na CI, porém, as 7 compilações terminaram em 02:14 e o travamento foi de 05:20 a 06:02.
- **Descartado:**
  - **Trava do app ou do catálogo.** Depois do estouro, o encerramento do teste fechou o catálogo normalmente (`Catalog.close` espera o isolate do SQLite terminar e soltar o arquivo), e os testes seguintes do mesmo arquivo passaram. Um isolate travado teria travado o fechamento também.
  - **Helper.** Esses testes usam `useHelper: false`.
  - **Porta.** O app não abre porta.
  - **Trava de arquivo compartilhado.** Cada teste tem o próprio catálogo no temp. Conferido: uma compilação da CLI só regrava as travas de `.dart_tool\hooks_runner`, nunca a `sqlite3.dll` que os testes carregam.
  - **O core matando isolates no meio.** Ele não faz isso: o fechamento é cooperativo.
- **O que os dados mostram:**
  - No travamento local, a compilação da CLI (um processo separado) levou ~1 min 45 s em vez de ~12 s, no mesmo intervalo. Uma trava dentro do processo de testes não deixaria outro processo lento.
  - Amostrando a máquina a cada segundo durante 15 rodadas, o antivírus do Windows (`MsMpEng`, proteção em tempo real ligada, como nos runners) usou em média 1,4 e no pico 4,3 dos 6 núcleos. Os testes criam milhares de arquivos novos, e o antivírus confere cada um.
  - Conclusão: **lentidão da máquina inteira (disco e antivírus), não do FotoAtlas.** No app, uma lentidão assim só atrasa: cada gravação do catálogo espera o disco confirmar (`synchronous=FULL`), e nada se perde.
- **Não reproduzido de novo:** 33 rodadas depois (6 do `scan_test` com 7 compilações ao lado, 6 da suíte inteira do jeito antigo com prazo de 300 s, 15 da combinação exata que travou). Sem reprodução, não dá para separar disco de antivírus.
- **O que ficou:**
  - A CLI compilada uma vez antes da suíte (`FOTOATLAS_TEST_CLI`). Ela tira 6 compilações e 7 executáveis novos (que o antivírus confere) da máquina durante os testes, mas **não está provado que resolve**.
  - O prazo de 30 s **não** foi aumentado.
  - Se voltar a acontecer, a evidência a colher é o estado da máquina no intervalo (CPU do `MsMpEng`, fila do disco). Isso agora é automático: os passos de teste da CI rodam por `tools\scripts\test-probe.ps1`, que amostra a máquina e, só quando um teste estoura o prazo, escreve no log a tabela de 90 s antes do primeiro estouro até 10 s depois do último.
  - Desligar o antivírus para a pasta de testes na CI deixaria a CI diferente da máquina do usuário. Só com decisão explícita.

## Consequências
- **Limitação declarada (R3)**: matar o processo não simula a perda do cache do SO nem um disco que mente sobre o flush. A mitigação é `FlushFileBuffers`, `MOVEFILE_WRITE_THROUGH`, `synchronous=FULL` e uma recuperação que sempre confere os hashes no disco.
- Os testes de integração e de falha rodam só no Windows (CI `windows-latest`).
