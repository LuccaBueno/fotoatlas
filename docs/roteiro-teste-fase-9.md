# Roteiro de teste — Fase 9 (Avançados)

Roteiro único para testar, em dezembro, tudo o que entrou nos pré-lançamentos `1.3.0-beta.N`. Ele cresce a cada item publicado. Depois do seu teste (e dos ajustes que você pedir), publicamos a **1.3.0 estável**.

Comandos para o Windows PowerShell, com caminhos completos. Tudo usa **dados de demonstração** (fotos sintéticas); nenhuma foto sua é lida.

| Item | Pré-lançamento | Estado |
| --- | --- | --- |
| 0. Pré-lançamentos (aviso e "Atualizar agora" só com versões estáveis) | `1.3.0-beta.1` | pronto para testar |
| a. Fotos parecidas | `1.3.0-beta.1` | pronto para testar |
| b. RAW+JPEG e Live Photos agrupados | `1.3.0-beta.2` | pronto para testar |
| c. Importação do Google Fotos (Takeout) | `1.3.0-beta.3` | pronto para testar |
| d. Mapa | `1.3.0-beta.4` | pronto para testar |
| e. Limpar repetidos e números clicáveis | `1.3.0-beta.5` | pronto para testar |
| f. Fazer backup para um HD, de qualquer origem (celular, pasta do PC, HD, pendrive, cartão) | `1.3.0-beta.6`; qualquer origem na `1.3.0-beta.8` | pronto para testar |
| g. Pergunte ao FotoAtlas | `1.3.0-beta.6` | pronto para testar |
| h. O componente dos celulares volta sozinho depois de cair | `1.3.0-beta.7` | pronto para testar |
| i. Correções do teste de dezembro (mapa, Parecidas, seleção, filtros, Pergunte) | `1.3.0-beta.9` | pronto para testar |
| j. Cópia para um HD inteiro que travava, e ajustes do teste da beta.9 | `1.3.0-beta.10` | pronto para testar (j.1 e j.4–j.9 automáticos) |
| k. Correções de segurança de uma revisão de código (migração, Lixeira, zip) | `1.3.0-beta.11` | automático (sem passo manual) |
| l. Passo 1 do backup em duas telas: o HD primeiro, depois as origens em grupos (refaz o j.9) | `1.3.0-beta.13` | pronto para testar (j.9 automático) |

**Para o teste de dezembro, use a `1.3.0-beta.13`** (a beta.10 mais as correções do item k, que só agem em falhas e não mudam nada que você vê, a correção do Limpar repetidos da beta.12 e o passo 1 do backup refeito do item l): ela traz tudo da tabela, com as correções pedidas no teste de dezembro (item i) e no teste da beta.9 (item j). A beta.7 corrigiu uma falha das betas anteriores (e da 1.2.1): se o componente que lê os celulares caísse, ele não voltava mais até fechar o FotoAtlas. A beta.8 faz o backup do item f valer para qualquer origem, não só celular. Nos comandos abaixo, onde estiver `v1.3.0-beta.N`, `v1.3.0-beta.7`, `v1.3.0-beta.8`, `v1.3.0-beta.9`, `v1.3.0-beta.10`, `v1.3.0-beta.11` ou `v1.3.0-beta.12`, use `v1.3.0-beta.13`.

## Antes de começar

**Sobre o catálogo de verdade.** O FotoAtlas instalado (1.2.1 ou 1.2.2) usa o catálogo em `C:\Users\Lucca-PC\AppData\Roaming\FotoAtlas`. As versões 1.3.0-beta acrescentam tabelas ao catálogo; um catálogo aberto por uma beta **não abre mais na 1.2.x** (ela recusa catálogo mais novo, sem modificá-lo). Antes de mudar, o FotoAtlas guarda uma cópia conferida em `C:\Users\Lucca-PC\AppData\Roaming\FotoAtlas\backups\pre-migracao-v7-<data>.db` (ou `v8`, conforme a versão de onde vem). Por isso, este roteiro testa tudo com o catálogo da demonstração e **nunca** abre uma beta com o catálogo de verdade.

**Pasta da demonstração:** `C:\Users\Lucca-PC\AppData\Local\Temp\fotoatlas_demo_persistente`. Para começar do zero, com o FotoAtlas fechado:
```powershell
powershell -ExecutionPolicy Bypass -File C:\dev\fotoatlas\tools\scripts\clean-temp.ps1
```

**Abrir a demonstração a partir do código** (na `v1.3.0-beta.10`, a mais nova, que traz todos os itens):
```powershell
cd C:\dev\fotoatlas
git fetch --tags
git checkout v1.3.0-beta.10
powershell -ExecutionPolicy Bypass -File C:\dev\fotoatlas\tools\scripts\run-app.ps1 -DemoPersistente
```
No fim de todo o teste, volte para a versão em desenvolvimento:
```powershell
cd C:\dev\fotoatlas
git checkout main
```

## 0. Pré-lançamentos

**0.1. O FotoAtlas instalado não oferece pré-lançamento.** Abra o FotoAtlas instalado (1.2.1 ou 1.2.2) pelo menu Iniciar, vá em **Configurações › Atualizações** e clique em **Procurar atualização agora**. Mesmo com as betas publicadas, a resposta deve ser "Você já tem a versão mais nova (1.2.1)." e nenhuma faixa de versão nova aparece no topo. Feche o FotoAtlas.

**0.2. As betas estão marcadas como pré-lançamento no GitHub:**
```powershell
Start-Process 'https://github.com/LuccaBueno/fotoatlas/releases'
```
Cada `v1.3.0-beta.N` aparece com a etiqueta **Pre-release**, com o instalador `FotoAtlas-1.3.0-beta.N-instalador.exe` e o `.sha256`. A "Latest" continua sendo a estável mais nova (`v1.2.1`, ou `v1.2.2` depois de publicada).

**0.3. O instalador da beta, sem tocar no catálogo de verdade** (opcional; troca o FotoAtlas instalado pela beta — no fim deste passo você reinstala a 1.2.1). Baixe o instalador e o `.sha256` da beta mais nova para `C:\Users\Lucca-PC\Downloads` e confira:
```powershell
$beta = 'C:\Users\Lucca-PC\Downloads\FotoAtlas-1.3.0-beta.1-instalador.exe'
(Get-FileHash -LiteralPath $beta -Algorithm SHA256).Hash.ToLower()
Get-Content -LiteralPath "$beta.sha256"
```
Os dois códigos devem ser iguais. Instale **sem abrir o app no fim** (desmarque "Abrir o FotoAtlas" na última tela) e abra a beta com o catálogo da demonstração:
```powershell
& 'C:\Users\Lucca-PC\Downloads\FotoAtlas-1.3.0-beta.1-instalador.exe'
$env:FOTOATLAS_HOME = 'C:\Users\Lucca-PC\AppData\Local\Temp\fotoatlas_demo_persistente\catalogo'
$env:FOTOATLAS_DEMO = 'persistente'
& 'C:\Users\Lucca-PC\AppData\Local\Programs\FotoAtlas\fotoatlas.exe'
```
Em **Configurações › Sobre o FotoAtlas** deve aparecer "Versão 1.3.0-beta.1 (pré-lançamento)". Em **Atualizações › Procurar atualização agora**, a resposta explica que você está num pré-lançamento e que só versões estáveis são oferecidas (a mais nova publicada é a 1.2.1). Feche o FotoAtlas e **feche esta janela do PowerShell** (as variáveis valem só nela).

Para voltar à 1.2.1, baixe `FotoAtlas-1.2.1-instalador.exe` da página da release `v1.2.1` para `C:\Users\Lucca-PC\Downloads` e instale por cima:
```powershell
& 'C:\Users\Lucca-PC\Downloads\FotoAtlas-1.2.1-instalador.exe'
```

## a. Fotos parecidas (1.3.0-beta.1)

A pasta de demonstração `C:\Users\Lucca-PC\AppData\Local\Temp\fotoatlas_demo_persistente\Fotos parecidas` é gerada sozinha na primeira abertura com `-DemoPersistente`. Ela tem 11 fotos sintéticas (desenhos de céu e formas coloridas, nada de fotos reais):

| Pasta | Fotos | O que são |
| --- | --- | --- |
| `Praia` e `WhatsApp` | `IMG_0101.jpg`, `IMG_0101_compartilhada.jpg`, `IMG_0101_editada.jpg`, `IMG-20240712-WA0003.jpg` | a mesma foto: original, recomprimida, mais clara e com metade do tamanho |
| `Festa` | `IMG_0201.jpg`, `IMG_0202.jpg` | rajada (as formas andaram um pouco) |
| `Viagem` | `IMG_0301.jpg`, `IMG_0301_recorte.jpg` | original e cortada nas bordas |
| `Viagem` | `IMG_0302.jpg`, `IMG_0303.jpg`, `tela_preta.jpg` | fotos sozinhas e uma tela preta (nunca devem aparecer) |

**a.1. Abrir e cadastrar.** Abra a demonstração (comando em "Antes de começar"). Em **Dispositivos › Adicionar dispositivo › Escolher uma pasta…**, escolha `C:\Users\Lucca-PC\AppData\Local\Temp\fotoatlas_demo_persistente\Fotos parecidas` e clique em **Escanear › Tudo**. Espere a conferência terminar (Início).

**a.2. A tela nova.** Clique em **Parecidas** no menu lateral. O cartão do topo mostra "Analisando as fotos…" e depois "11 de 11 fotos analisadas". Se aparecer "Esperando outras tarefas terminarem", é normal: a análise espera a conferência e a leitura das datas.

**a.3. Grupos e o que mostrar.** Em **Mostrar** há três botões, cada um com o número de grupos que encontra: **Mesma foto (cópias) · 1**, **Mesma cena · 3** e **Todas, até as duvidosas · 3**. Com **Mesma cena** (padrão), devem aparecer **3 grupos sugeridos**:
- **Mesma foto**, 4 fotos (a praia);
- **Mesma cena**, 2 fotos (a festa);
- **Mesma cena**, 2 fotos (a viagem com o recorte: o corte da demonstração é grande o bastante para cair em "Mesma cena").

Embaixo dos botões, uma linha explica a opção escolhida, com um exemplo. As fotos sozinhas e a tela preta não aparecem. Passe o mouse sobre o selo de cada grupo: aparece a explicação. Troque para **Mesma foto (cópias)**: fica só a praia, e a linha fala da mesma imagem "em outro tamanho, recortada ou reenviada" (ex.: WhatsApp). Troque para **Todas, até as duvidosas**: continuam os 3, e a linha diz que entram as que o FotoAtlas não tem certeza. Volte para **Mesma cena**.

> Na demonstração, as miniaturas vêm do Windows; o nível de algum grupo pode subir ou descer um degrau em relação à lista acima. Anote se isso acontecer.

**a.4. Comparar lado a lado.** No grupo da praia, clique em **Comparar lado a lado**. Confira, para cada foto: miniatura grande, nome, resolução (a do WhatsApp tem metade da largura e da altura), tamanho, data, câmera ("Google Pixel 7"), cópias, **Onde está** e a situação de backup. A primeira tem a etiqueta **Referência**; as outras, o nível em relação a ela. Só a original (`IMG_0101.jpg`, maior resolução e maior arquivo) tem o selo **Maior qualidade** — é só um aviso, nenhuma foto muda.

**a.5. Copiar (cópia segura de sempre).** Marque duas fotos: o botão vira "Copiar 2 fotos marcadas para…". Clique e veja que abre o mesmo assistente "Copiar para…" de sempre, com prévia. Pode cancelar.

**a.6. Tirar do grupo e Desfazer.** Clique em **Tirar do grupo** na foto `IMG_0101_editada.jpg`. Ela some da comparação e aparece, **dentro da comparação e por cima dela**, o aviso "A foto saiu do grupo. Nenhuma foto foi alterada." com **Desfazer**. Feche a comparação: o grupo da praia agora tem 3 fotos. Clique em **Desfazer** (se o aviso já tiver sumido, use **Mostrar de novo as descartadas**, no topo): o grupo volta a ter 4.

**a.7. Não são parecidas.** No grupo da festa, clique em **Não são parecidas**: o grupo some e aparece o aviso com **Desfazer**. Feche e abra o FotoAtlas: o grupo continua fora (está guardado no catálogo). Clique em **Mostrar de novo as descartadas**: o grupo volta.

**a.8. Nada foi alterado.** Com o FotoAtlas aberto ou fechado, confira que a pasta continua com as mesmas 11 fotos, com as datas de modificação de julho de 2024:
```powershell
Get-ChildItem -LiteralPath 'C:\Users\Lucca-PC\AppData\Local\Temp\fotoatlas_demo_persistente\Fotos parecidas' -Recurse -File | Select-Object Name, Length, LastWriteTime | Format-Table -AutoSize
```
(Numa pasta gerada antes da `1.3.0-beta.9`, `tela_preta.jpg` tem a data do dia em que a pasta foi gerada; veja o fim do item i.)

**a.9. Pausar e continuar.** Ainda em **Parecidas**, se a análise estiver rodando, clique em **Pausar** e depois em **Continuar**. Se já terminou, o botão diz **Analisar agora** e não faz nada de novo (tudo já foi analisado).

**a.10. Ajuda.** Clique no **?** (canto inferior esquerdo) com a tela Parecidas aberta: aparecem "Fotos parecidas", o que dá para fazer (com os nomes **Mesma foto (cópias)**, **Mesma cena** e **Todas, até as duvidosas**) e o significado dos três selos: **Mesma foto**, **Mesma cena** e **Duvidosa**.

**Limitações conhecidas:** recortes grandes, fotos giradas ou espelhadas não são reconhecidas como parecidas. Fotos que estão só no celular entram na análise depois que a miniatura delas aparece na Biblioteca (a análise nunca lê do celular sozinha).

## b. RAW+JPEG e Live Photos agrupados (1.3.0-beta.2)

Agrupar é **só visual, no catálogo**: nenhum arquivo muda. Copiar e reorganizar um item agrupado levam todos os arquivos dele juntos (a prévia mostra); a conferência, a comparação, o backup e a verificação continuam arquivo por arquivo.

A pasta de demonstração `C:\Users\Lucca-PC\AppData\Local\Temp\fotoatlas_demo_persistente\Fotos agrupadas` é gerada sozinha na primeira abertura com `-DemoPersistente` (se você já abriu a demonstração antes desta versão, ela é criada na próxima abertura). As fotos são sintéticas, e o "RAW" é simulado (um arquivo `.DNG` com o conteúdo de um JPEG):

| Pasta | Arquivos | O que deve acontecer |
| --- | --- | --- |
| `Câmera` | `IMG_1001.JPG` + `IMG_1001.DNG` | um item **RAW+JPEG** |
| `Câmera` | `IMG_1002.JPG` + `IMG_1002.DNG` | um item **RAW+JPEG** |
| `iPhone` | `IMG_2001.JPG` + `IMG_2001.MOV` (vídeo de 2,5 s) | um item **Live** |
| `iPhone` | `IMG_2002.JPG` + `IMG_2002.MOV` (vídeo de 1 min) | dois itens separados (vídeo longo não é Live Photo) |
| `iPhone` | `IMG_3001.JPG` | sozinha |

**b.1. Cadastrar.** Abra a demonstração (comando em "Antes de começar", com `v1.3.0-beta.2`). Em **Dispositivos › Adicionar dispositivo › Escolher uma pasta…**, escolha `C:\Users\Lucca-PC\AppData\Local\Temp\fotoatlas_demo_persistente\Fotos agrupadas` e clique em **Escanear › Tudo**. Espere a conferência e a leitura das datas terminarem (Início).

**b.2. Um item só.** Abra a **Biblioteca** e filtre pelo dispositivo "Fotos agrupadas". Devem aparecer **6 itens** (não 9): os dois JPEG da câmera com o selo **RAW+JPEG**, o `IMG_2001.JPG` com o selo **Live**, e sozinhos o `IMG_2002.JPG`, o vídeo `IMG_2002.MOV` e o `IMG_3001.JPG`. Passe o mouse sobre um selo: aparece "Foto e RAW tirados juntos (2 arquivos). Copiar ou reorganizar leva todos juntos."

**b.3. Detalhes.** Clique no `IMG_1001.JPG`. No painel à direita, o cartão **RAW+JPEG: 2 arquivos** lista `IMG_1001.JPG (foto)` e `IMG_1001.DNG (RAW)`.

**b.4. Filtro por tipo mostra cada arquivo.** Em **Tipo**, escolha **RAW**: aparecem os dois `.DNG` sozinhos. Tire o filtro.

**b.5. Copiar leva o grupo.** Crie uma pasta vazia para ser o destino:
```powershell
New-Item -ItemType Directory -Path 'C:\Users\Lucca-PC\AppData\Local\Temp\fotoatlas_demo_persistente\Destino agrupadas'
```
Cadastre-a como pasta (**Dispositivos › Adicionar dispositivo › Escolher uma pasta…**) e escaneie. Na Biblioteca, marque **só** o `IMG_1001.JPG` e o `IMG_2001.JPG` e clique em **Copiar para…**, com destino "Destino agrupadas". A prévia diz "Vai copiar 4 arquivos" e "2 arquivos vão junto com a foto de que fazem parte (RAW ou vídeo da Live Photo), para a mesma pasta. Nenhum deles estava marcado." Confirme e espere terminar em **Tarefas**. Confira que os 4 arquivos estão lado a lado:
```powershell
Get-ChildItem -LiteralPath 'C:\Users\Lucca-PC\AppData\Local\Temp\fotoatlas_demo_persistente\Destino agrupadas' -Recurse -File | Select-Object FullName, Length | Format-Table -AutoSize
```

**b.6. Reorganizar leva o grupo.** Em **Dispositivos**, no cartão "Fotos agrupadas", abra **Reorganizar…** com qualquer modelo por data. A prévia mostra "3 arquivos RAW ou vídeos de Live Photo vão junto com a foto de que fazem parte, para a mesma pasta e com o mesmo nome", e na árvore "depois" cada `.DNG`/`.MOV` está na mesma pasta do seu `.JPG`. Pode **Cancelar** (ou reorganizar e depois usar **Desfazer** em **Tarefas**).

**b.7. Desagrupar.** Nos detalhes do `IMG_1002.JPG`, clique em **Desagrupar**. Aparece "Desagrupado: 2 arquivos aparecem sozinhos (só no catálogo)", e a Biblioteca passa a mostrar o `IMG_1002.DNG` separado. Feche e abra o FotoAtlas: continua separado (o grupo não volta sozinho).

**b.8. Agrupar à mão.** Clique no `IMG_1002.JPG` (isso já o marca) e marque também a caixinha do `IMG_1002.DNG`. Na barra da seleção, clique em **Agrupar**: os dois voltam a ser um item, com o selo **Agrupado**.

**b.9. Nada foi alterado.** A pasta "Fotos agrupadas" continua com os mesmos 9 arquivos, com as datas de junho de 2024 (se você não reorganizou no b.6):
```powershell
Get-ChildItem -LiteralPath 'C:\Users\Lucca-PC\AppData\Local\Temp\fotoatlas_demo_persistente\Fotos agrupadas' -Recurse -File | Select-Object Name, Length, LastWriteTime | Format-Table -AutoSize
```

**Limitações conhecidas:** só agrupa arquivos da mesma pasta. A Live Photo é reconhecida pelo identificador da Apple (fotos e vídeos de iPhone de verdade) ou pelo mesmo nome com um vídeo de até 5 s. Verificar um item agrupado pela Biblioteca verifica só a foto principal; a verificação do disco inteiro lê todos os arquivos.

## c. Importação do Google Fotos (Takeout) (1.3.0-beta.3)

Os `.json` do Takeout dão a data e o local de cada foto. O FotoAtlas lê esses `.json` **só para o catálogo**: nenhuma foto é alterada e nada é gravado dentro dos arquivos. Foto ou vídeo numa pasta do Takeout **sem o seu `.json`** aparece como **hora a confirmar**. Os zips do Takeout **só são lidos**: o FotoAtlas extrai o conteúdo para uma pasta pela cópia segura (prévia, conferência, nada sobrescrito) e nunca apaga os zips.

A pasta de demonstração `C:\Users\Lucca-PC\AppData\Local\Temp\fotoatlas_demo_persistente\Google Takeout` é gerada sozinha com `-DemoPersistente`. As fotos são sintéticas e **não têm data no EXIF**: a data vem só do `.json`.

| Onde | Arquivos | O que deve acontecer |
| --- | --- | --- |
| `Pasta\Takeout\Google Fotos\Viagem 2023` | `IMG_0001.jpg` + `IMG_0001.jpg.supplemental-metadata.json` | 22/07/2023 10:05 (horário de Brasília), com local |
| | `IMG_0002(1).jpg` + `IMG_0002.jpg(1).json` | 22/07/2023 11:30 |
| | `IMG_0003.jpg`, `IMG_0003-editado.jpg` + `IMG_0003.jpg.json` | as duas em 23/07/2023 06:00 |
| | `sem_json.jpg` | **hora a confirmar** |
| | `metadados.json` | do álbum: ignorado |
| `Zips` | `takeout-20240101T000000Z-001.zip` e `-002.zip` | álbum "Aniversário": 2 fotos, com os `.json` divididos entre os dois zips |

**c.1. Takeout em pasta.** Abra a demonstração (comando em "Antes de começar", com `v1.3.0-beta.3`). Cadastre a pasta `C:\Users\Lucca-PC\AppData\Local\Temp\fotoatlas_demo_persistente\Google Takeout\Pasta` (**Dispositivos › Adicionar dispositivo › Escolher uma pasta…**) e escaneie. Espere a conferência e a leitura das datas terminarem.

**c.2. Datas e locais.** Na **Biblioteca**, filtre pelo dispositivo "Pasta". Confira as datas da tabela. Clique no `IMG_0001.jpg`: nos detalhes, "Hora provável · do Google Fotos (.json do Takeout)" e a **Localização** preenchida. Em **Detalhes** aparece a data do Google Fotos entre as candidatas.

**c.3. Sem `.json`.** O `sem_json.jpg` aparece com **hora incerta** (e no filtro **Hora a confirmar**). Nos detalhes, em **Detalhes**, a linha "Google Fotos: Está numa pasta do Takeout sem o .json dela: a hora fica a confirmar."

**c.4. Zips: prévia.** Crie uma pasta vazia para o destino e cadastre as duas (a dos zips e a do destino), escaneando cada uma:
```powershell
New-Item -ItemType Directory -Path 'C:\Users\Lucca-PC\AppData\Local\Temp\fotoatlas_demo_persistente\Destino Takeout'
```
`C:\Users\Lucca-PC\AppData\Local\Temp\fotoatlas_demo_persistente\Google Takeout\Zips` e `C:\Users\Lucca-PC\AppData\Local\Temp\fotoatlas_demo_persistente\Destino Takeout`. No cartão "Zips", em **Mais opções › Extrair zip do Google Takeout…**, aparecem os dois zips marcados. Escolha **Para onde: Destino Takeout** e clique em **Ver prévia**: "Vai extrair 4 arquivos (…): 2 fotos e vídeos, 2 .json com datas e locais." e "Os zips só são lidos…". Clique em **Voltar** e em **Cancelar** uma vez para ver que nada acontece; depois repita e clique em **Extrair**.

**c.5. Zips: extração.** Em **Tarefas**, a extração termina com 4 arquivos. Confira a pasta criada:
```powershell
Get-ChildItem -LiteralPath 'C:\Users\Lucca-PC\AppData\Local\Temp\fotoatlas_demo_persistente\Destino Takeout' -Recurse -File | Select-Object FullName, Length | Format-Table -AutoSize
```
Ela tem `Google Fotos (Takeout)\Google Fotos\Aniversário\` com `IMG_0101.jpg`, `IMG_0102.jpg` e os dois `.json`. Na **Biblioteca**, as duas fotos aparecem em 09/03/2024, às 18:15 e 18:40 (o `.json` da segunda estava no outro zip).

**c.6. Os zips não mudaram.** Rode antes do c.5 e de novo depois; os dois resultados devem ser iguais:
```powershell
Get-ChildItem -LiteralPath 'C:\Users\Lucca-PC\AppData\Local\Temp\fotoatlas_demo_persistente\Google Takeout\Zips' -File | ForEach-Object { '{0} {1} {2}' -f $_.Name, $_.LastWriteTime, (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash }
```

**c.7. Extrair de novo não sobrescreve.** Repita **Extrair zip do Google Takeout…** para o mesmo destino: a prévia avisa que os 4 nomes já existem e que eles ganham `_1`. Pode cancelar.

**c.8. Nenhuma foto mudou.** As fotos de "Pasta" continuam sem data no EXIF (o FotoAtlas não grava nada nelas). Com o ExifTool baixado pelo projeto:
```powershell
& 'C:\dev\fotoatlas\third_party\bin\exiftool\exiftool.exe' -DateTimeOriginal -GPSPosition 'C:\Users\Lucca-PC\AppData\Local\Temp\fotoatlas_demo_persistente\Google Takeout\Pasta\Takeout\Google Fotos\Viagem 2023\IMG_0001.jpg'
```
Não aparece nenhuma das duas informações.

**Limitações conhecidas:** só os `takeout-….zip` aparecem para extrair. Pausar no meio de um vídeo grande do zip só pausa no fim daquele arquivo. A data do Google Fotos é "provável", não "confiável": às vezes o Google usa a data do envio.

## d. Mapa (1.3.0-beta.4)

Na **Biblioteca › Mapa**, as fotos e os vídeos com local aparecem no mapa, agrupados pela proximidade. O mapa **funciona sem internet**, com os contornos de países e estados que vêm com o FotoAtlas (Natural Earth). **Nenhum local sai do computador** a menos que você ligue o mapa online (OpenStreetMap) em **Configurações › Mapa**, e ligar pede confirmação mostrando exatamente o que é enviado.

A pasta de demonstração `C:\Users\Lucca-PC\AppData\Local\Temp\fotoatlas_demo_persistente\Viagens (mapa)` é gerada sozinha com `-DemoPersistente`. As fotos são sintéticas, com local gravado no EXIF:

| Pasta | Fotos | Onde |
| --- | --- | --- |
| `Rio` | 3 | Cristo Redentor (2) e Copacabana |
| `São Paulo` | 2 | Avenida Paulista |
| `Lisboa` | 2 | Belém e centro |
| `Tóquio` | 1 | Torre de Tóquio |
| `Fiji` | 2 | uma de cada lado da linha de data (179° L e 179° O) |
| `Sem local` | 2 | sem GPS: não aparecem no mapa |

**d.1. Cadastrar.** Abra a demonstração (comando em "Antes de começar", com `v1.3.0-beta.4`). Cadastre a pasta `C:\Users\Lucca-PC\AppData\Local\Temp\fotoatlas_demo_persistente\Viagens (mapa)` (**Dispositivos › Adicionar dispositivo › Escolher uma pasta…**) e escaneie. Espere a conferência e a leitura das datas terminarem.

**d.2. O mapa sem internet.** Na **Biblioteca**, filtre pelo dispositivo "Viagens (mapa)" e clique em **Mapa** (ao lado de Lista). Em cima: "10 fotos e vídeos com local · 2 sem local (não aparecem)". Embaixo, à direita: "Mapa sem internet: contornos de países e estados (Natural Earth)…". Aparecem os contornos dos países, com bolinhas: uma com **5** no Brasil (ou, conforme o tamanho da janela, **3** no Rio e **2** em São Paulo), uma com **2** em Lisboa, uma em Tóquio e uma com **2** em Fiji, na ponta direita do mapa (as duas fotos ficam uma de cada lado da linha de data e viram um grupo só). O mundo aparece **uma vez só**, ocupando a largura do mapa, sem passar por cima do menu nem dos filtros.

**d.3. Aproximar e mover.** Use a roda do mouse (aproxima onde está o ponteiro), os botões **+** e **−** à direita, e arraste para mover. Ao aproximar o Brasil, os contornos dos estados aparecem e a bolinha de 5 se separa em Rio (3) e São Paulo (2). Clique numa bolinha com número: o mapa aproxima até ela. Aproximando o Rio, o Cristo (2) e Copacabana (1) se separam. **Ver todos os locais** (o terceiro botão) volta a mostrar tudo. Arrastar para os lados dá a volta no mundo, mas cada foto aparece uma vez só; afastar para no mundo inteiro.

**d.4. Detalhes.** Clique numa bolinha sem número (uma foto só): abre o painel de detalhes daquela foto, com a **Localização**.

**d.5. Filtrar pela área.** Enquadre só o Brasil e clique em **Ver as fotos desta área**: a Biblioteca volta para a **Linha do tempo** com "5 itens" e o chip **Área do mapa**. Clicar no chip volta ao mapa; o **x** do chip tira o filtro. Com a área, dá para salvar o filtro (**Filtros salvos › Salvar este filtro…**) e ele volta igual.

**d.6. Linha de data.** Enquadre Fiji de modo que as duas fotos fiquem na tela (uma de cada lado da linha de data, no meio do Pacífico) e clique em **Ver as fotos desta área**: "2 itens".

**d.7. Mapa online só com confirmação.** Em **Configurações › Mapa**, ligue **Usar o mapa online (OpenStreetMap)**. Aparece "Ligar o mapa online?" explicando o que vai e o que não vai (os locais das fotos, os nomes dos arquivos e o catálogo nunca são enviados). Clique em **Cancelar**: continua desligado. Ligue de novo e confirme com **Ligar o mapa online**. Volte ao **Mapa**: com internet, aparecem as ruas e cidades do OpenStreetMap e, embaixo, "© colaboradores do OpenStreetMap". Sem internet (por exemplo, com o Wi-Fi desligado), continuam aparecendo os contornos.

**d.8. Desligar.** Volte em **Configurações › Mapa** e desligue: o **Mapa** volta a ser só os contornos, sem nenhum pedido à internet.

**d.9. Nenhuma foto mudou.** O FotoAtlas só lê o local das fotos. Com o ExifTool baixado pelo projeto, a posição continua igual à que foi gerada:
```powershell
& 'C:\dev\fotoatlas\third_party\bin\exiftool\exiftool.exe' -GPSPosition -n 'C:\Users\Lucca-PC\AppData\Local\Temp\fotoatlas_demo_persistente\Viagens (mapa)\Rio\IMG_4001.JPG'
```
Deve mostrar `-22.9519 -43.2105`.

**Limitações conhecidas:** os contornos são simplificados (para achar onde as fotos foram tiradas, não para navegar); ruas e nomes de cidades só com o mapa online. As imagens do mapa online ficam só na memória e são baixadas de novo a cada abertura. Fotos sem local (muitas das recebidas por mensagem) não aparecem no mapa.

## e. Limpar repetidos e números clicáveis (1.3.0-beta.5)

A pasta de demonstração `C:\Users\Lucca-PC\AppData\Local\Temp\fotoatlas_demo_persistente\Repetidos` é gerada sozinha na primeira abertura com `-DemoPersistente`. Ela tem 8 fotos sintéticas (desenhos coloridos, nada de fotos reais), com 4 conteúdos diferentes:

| Conteúdo | Cópias | Onde |
| --- | --- | --- |
| Praia | 3 | `Fotos\2024\2024-07 Praia\IMG_0101.JPG`, `Downloads\IMG_0101.JPG`, `WhatsApp Images\IMG_0101 (1).JPG` |
| Festa | 2 | `Backup antigo\Festa\IMG_0201.JPG` (criada primeiro) e `Fotos\2024\2024-08 Festa\IMG_0201.JPG` |
| Viagem | 2 | `Fotos\2024\2024-09 Viagem\IMG_0301.JPG` e `Cópia de segurança\IMG_0301 - Cópia.JPG` |
| Viagem (outra) | 1 | `Fotos\2024\2024-09 Viagem\IMG_0302.JPG` (única: nunca aparece) |

**Atenção:** este item **manda arquivos da demonstração para a Lixeira do Windows** de verdade (só da pasta acima). No fim, o passo e.12 mostra como restaurá-los ou esvaziá-los.

**e.1. Abrir e cadastrar.** Abra a demonstração (comando em "Antes de começar", com `v1.3.0-beta.5`). Antes de mudar, o FotoAtlas guarda `C:\Users\Lucca-PC\AppData\Local\Temp\fotoatlas_demo_persistente\catalogo\backups\pre-migracao-v10-<data>.db` (o catálogo passa para a versão 11). Cadastre a pasta `C:\Users\Lucca-PC\AppData\Local\Temp\fotoatlas_demo_persistente\Repetidos` (**Dispositivos › Adicionar dispositivo › Escolher uma pasta…**) e escaneie. Espere a conferência terminar.

**e.2. Números clicáveis no cartão.** No cartão "Repetidos" em **Dispositivos**, passe o mouse sobre "7 arquivos com cópia conferida": o cursor vira a mãozinha e aparece a dica **Ver estes arquivos**. Clique: abre a **Biblioteca** com o dispositivo "Repetidos" e o filtro **Situação: Tem cópia conferida** — aparecem 3 itens (Praia, Festa, Viagem; cada conteúdo uma vez). O **x** do filtro tira a situação. Volte a **Dispositivos** e clique em "1 arquivo sem backup (só em 1 lugar)": aparece só `IMG_0302.JPG`. Faça o mesmo no **Início** (os números do quadro "O que já tem backup…" e o "sem backup" de cada dispositivo): abrem a Biblioteca filtrada pela mesma situação (no quadro geral, de todos os dispositivos).

**e.3. A tela nova.** Volte a **Dispositivos** e clique em "4 arquivos repetidos": abre **Repetidos** (menu lateral, logo abaixo de Parecidas) já no dispositivo "Repetidos". No rodapé: "3 grupos de repetidos. Nenhum marcado: nada vai sair." e o botão **Revisar e enviar para a Lixeira…** desligado. Nenhum grupo vem marcado.

**e.4. As cópias lado a lado.** Cada grupo mostra todas as cópias, com a miniatura, **Nome**, **Caminho completo**, **Pasta**, **Modificado em**, **Tamanho** e **Resolução**. Em cada grupo uma cópia está com **Fica esta** (a sugerida) e o porquê ("Sugerida: está numa pasta organizada por data."). Clique em **Abrir a foto** numa cópia: abre no visualizador de fotos do Windows. Clique em **Mostrar na pasta**: abre o Explorador com o arquivo selecionado. Feche os dois.

**e.5. A regra da sugestão.** Em **Sugerir que fique**, escolha **A mais antiga**: no grupo da Festa, **Fica esta** passa para `Backup antigo › Festa › IMG_0201.JPG` (criada primeiro). Volte para **A da pasta mais organizada**. Feche e abra o FotoAtlas: a regra escolhida continua.

**e.6. Trocar qual fica e marcar um grupo.** No grupo da Praia, clique em **Ficar com esta** na cópia de `Downloads` e marque **Limpar este grupo** (a caixa do grupo). As outras duas cópias mostram **Vai para a Lixeira**; o rodapé diz "1 de 3 grupos marcados — 2 arquivos iriam para a Lixeira (…)". Clique em **Desmarcar todos**: volta "Nenhum marcado".

**e.7. Um grupo por vez.** Clique em **Um grupo por vez**: "Grupo 1 de 3". Use **Não mexer e ir para o próximo** no primeiro e **Limpar este grupo e ir para o próximo** no segundo; as setas voltam e avançam. Clique em **Todos os grupos** e depois em **Aceitar as sugestões de todos**: "3 de 3 grupos marcados — 4 arquivos iriam para a Lixeira".

**e.8. A prévia não remove nada.** Clique em **Revisar e enviar para a Lixeira…**. A janela lista os 4 arquivos (cada um com "Fica: …"), diz quantos e quanto espaço libera. O botão **Enviar 4 arquivos para a Lixeira** só liga depois de marcar **Entendi…**. Clique em **Voltar** e confira que os 8 arquivos continuam:
```powershell
(Get-ChildItem -LiteralPath 'C:\Users\Lucca-PC\AppData\Local\Temp\fotoatlas_demo_persistente\Repetidos' -Recurse -File).Count
```
Deve mostrar `8`.

**e.9. Arquivo alterado entre a prévia e a remoção.** Abra a prévia de novo (**Revisar e enviar para a Lixeira…**) e, **com ela aberta**, mude uma das cópias que sairiam, numa janela do PowerShell:
```powershell
Add-Content -LiteralPath 'C:\Users\Lucca-PC\AppData\Local\Temp\fotoatlas_demo_persistente\Repetidos\Downloads\IMG_0101.JPG' -Value 'alterado'
```
Volte ao FotoAtlas, marque **Entendi…** e clique em **Enviar 4 arquivos para a Lixeira**. Aparece "Limpeza iniciada…". Em **Tarefas**, o cartão "Limpeza de repetidos em "Repetidos"" termina com "Concluída, com grupos que ficaram como estavam": "2 arquivos foram para a Lixeira · 2 arquivos ficaram no lugar". Em **Ver os arquivos**, os dois da Praia dizem "Grupo pulado: "Downloads › IMG_0101.JPG" mudou desde a prévia. Nada deste grupo foi para a Lixeira agora."

**e.10. O que foi para a Lixeira.** Confira na pasta (devem sobrar 6 arquivos: os 3 da Praia, as 2 organizadas da Festa e da Viagem e a única):
```powershell
Get-ChildItem -LiteralPath 'C:\Users\Lucca-PC\AppData\Local\Temp\fotoatlas_demo_persistente\Repetidos' -Recurse -File | Select-Object FullName
```
E abra a Lixeira do Windows: estão lá `IMG_0201.JPG` (de `Backup antigo\Festa`) e `IMG_0301 - Cópia.JPG`.
```powershell
Start-Process 'shell:RecycleBinFolder'
```

**e.11. Relatório.** Em **Tarefas**, no cartão da limpeza, clique em **Exportar relatório (CSV)** e salve em `C:\Users\Lucca-PC\Downloads\fotoatlas-limpeza-repetidos.csv`. Abra no Excel: uma linha por arquivo, com grupo, situação ("foi para a Lixeira" ou "ficou (não removido)"), o arquivo, a **cópia que ficou**, tamanho, SHA-256 e motivo.

**e.12. Depois de escanear de novo; restaurar.** Em **Dispositivos**, escaneie "Repetidos" de novo e espere a conferência. Em **Repetidos** sobra 1 grupo (a Praia, agora com 2 cópias: a organizada e a do WhatsApp; a de `Downloads` mudou e é única). Se quiser, limpe-o como antes. Para desfazer, na Lixeira do Windows selecione os arquivos e clique em **Restaurar** (voltam para as pastas de antes); um novo escaneamento os encontra de novo. Ou esvazie só estes arquivos da Lixeira.

**Limitações conhecidas:** pendrive e cartão de memória ficam de fora (no Windows eles não têm Lixeira); se a Lixeira de um disco estiver desligada, nada sai dele e o motivo aparece em Tarefas. Celular nunca entra. O FotoAtlas não restaura sozinho: é pela Lixeira do Windows. Fechar o app no meio de uma limpeza não perde nada (é testado automaticamente matando o processo em cada passo); com 4 arquivos ela termina rápido demais para testar à mão.

## f. Fazer backup para um HD, de qualquer origem (1.3.0-beta.6; generalizado na 1.3.0-beta.8)

Na beta.6 o assistente só aceitava celular. Na **beta.8** ele vale para qualquer origem — celular, pasta do PC, outro HD, pendrive ou cartão — e para mais de uma de uma vez. O destino é sempre um HD, e a origem nunca pode estar no mesmo lugar do destino.

Usa o **celular simulado** "Pixel", a pasta "Câmera" (no papel de uma pasta do PC) e a pasta "HD" da demonstração (fotos sintéticas). O Pixel simulado lê devagar (3 s por arquivo), o que dá tempo de pausar no meio. Abra a demonstração com o celular simulado (na `v1.3.0-beta.8`):
```powershell
cd C:\dev\fotoatlas
git fetch --tags
git checkout v1.3.0-beta.8
powershell -ExecutionPolicy Bypass -File C:\dev\fotoatlas\tools\scripts\run-app.ps1 -DemoPersistente -CelularSimulado
```

Se você já fez este item na beta.6 ou na beta.7, as fotos do Pixel já estão no "HD" e o passo 4 vai dizer isso; a "Câmera" ainda não. Para refazer tudo do zero, feche o FotoAtlas e rode `powershell -ExecutionPolicy Bypass -File C:\dev\fotoatlas\tools\scripts\clean-temp.ps1` (apaga só as pastas da demonstração) antes do comando acima.

**f.1. Preparar o "HD".** Em **Dispositivos › Adicionar dispositivo › Escolher uma pasta…**, cadastre `C:\Users\Lucca-PC\AppData\Local\Temp\fotoatlas_demo_persistente\celular\HD` (não escaneie ainda). Se o Pixel ou a Câmera já estiverem cadastrados de testes anteriores, tudo bem.

**f.2. O botão do Início.** No **Início**, logo abaixo do resumo, há o destaque **Fazer backup para um HD** ("…do celular, de uma pasta do PC, de outro HD, pendrive ou cartão…"). Clique. O assistente mostra à esquerda "Backup para um HD" e os 6 passos e, no alto, "Nada é apagado da origem nem do HD…".

**f.3. Passo 1 — o HD e as origens, em duas telas** (desde a `1.3.0-beta.13`). Na 1ª tela, **"Para qual HD vai o backup?"**, aparecem só HDs externos, pendrives e cartões (e pastas que já receberam uma cópia); o último HD usado num backup já vem escolhido; outro disco interno ou uma pasta cadastrada ficam em **Outros lugares (avançado)**. O disco do Windows (`C:`) nunca aparece aqui. Na 2ª tela, **"De onde vêm as fotos?"**, as origens vêm em grupos — **Celular**, **Pastas do computador** (com os atalhos Imagens, Downloads e Área de Trabalho e **Escolher outra pasta…**) e **Outros HDs e pendrives** —, com caixas de marcar (dá para marcar mais de uma). O HD escolhido não aparece entre elas.
- Na 1ª tela, escolha o "HD" (se ele ainda não recebeu nenhuma cópia, fica em **Outros lugares (avançado)**) e clique em **Continuar**.
- Marque o "Pixel de Teste (simulado)" (se ainda não estiver cadastrado: "Celular · Conectado — vai ser cadastrado ao continuar").
- Clique em **Escolher outra pasta…** e escolha `%USERPROFILE%\AppData\Local\Temp\fotoatlas_demo_persistente\celular\Câmera`. Ela aparece marcada em "Pastas do computador" ("vai ser cadastrada ao continuar"; ou pelo nome, se já estava cadastrada).
- Nenhum aviso de celular ("desbloquear", "Transferência de arquivos") aparece nesta tela enquanto há celular conectado. Sem nenhum celular conectado, aparece só "Nenhum celular conectado." com o link **Como conectar um celular**.

**f.4. A origem nunca no mesmo lugar do destino.** Ainda em "De onde vêm as fotos?", clique em **Escolher outra pasta…** e escolha `%USERPROFILE%\AppData\Local\Temp\fotoatlas_demo_persistente\celular\HD\Backup do celular` (uma pasta **dentro** do HD do backup). Ela aparece em cinza, desmarcada, com o motivo curto em texto normal: "Fica dentro do HD do backup" (parando o mouse sobre o nome: "… fica dentro do HD de destino "HD". Um backup no mesmo HD não protege as fotos se o HD falhar…"). O próprio "HD" nem aparece entre as origens. Deixe marcados só o Pixel e a Câmera e clique em **Continuar**.

**f.5. Passo 2 — conhecer o HD inteiro.** Se o HD não foi escaneado por inteiro, aparece a explicação "Antes de copiar, preciso conhecer o HD "HD" inteiro. Senão posso copiar fotos que você já tem nele…" e o botão **Escanear "HD"**. Clique: o escaneamento e a conferência aparecem com o progresso; no fim, "está pronto". **Continuar**.

**f.6. Passo 3 — ler as origens, e pausar no meio.** Aparece "Agora leio as 2 origens…" e, porque uma delas é celular, "Pelo cabo USB o celular é lido devagar: mantenha-o desbloqueado." Há um botão para cada origem: clique em **Escanear "Câmera"** e em **Escanear "Pixel de Teste"**. **Continuar** só liga quando as duas estiverem prontas. Durante a conferência do Pixel aparece "Conferindo o conteúdo de "Pixel de Teste": N de M arquivos · faltam cerca de …". Clique em **Pausar e continuar depois**: o assistente fecha e o Início passa a mostrar **Continuar o backup**. Feche o FotoAtlas, abra de novo (mesmo comando) e clique em **Continuar o backup**: ele volta no passo 3. Escaneie as duas de novo, espere terminar e clique em **Continuar**.

**f.7. Passo 4 — comparar.** "Comparei "Pixel de Teste", "Câmera" com o HD "HD" inteiro…" e "3 fotos das 2 origens já estão no HD (não serão copiadas) · 6 fotos ainda não estão (…)" — as 3 do Pixel que faltavam e as 3 da Câmera (se o Pixel já estava 100% de um teste anterior: "6 fotos das 2 origens já estão… · 3 fotos ainda não estão"). **Ver a lista completa** mostra os que faltam: `IMG_20240502_120000.jpg`, `IMG-20240504-WA0001.jpg`, `Screenshot_20240505-180000.png`, `IMG_0001.JPG`, `IMG_0002.JPG` e `IMG_0003.JPG`. Feche e clique em **Continuar**.

**f.8. Passo 5 — onde guardar.** Uma pasta para cada origem, sugerida pelo nome dela: **Backup do celular** para o Pixel e **Backup do PC – Câmera** para a Câmera. A organização marcada é **Manter as pastas da origem (recomendado)**. Em "Como vai ficar no HD" há um desenho por origem ("De "Pixel de Teste":", "De "Câmera":"). Troque a pasta da Câmera para `Backup do celular`: aparece "Use uma pasta diferente para cada origem." e **Continuar** desliga. Volte para `Backup do PC – Câmera`. Troque para **Por ano e mês** e veja os desenhos mudarem; volte para **Manter as pastas da origem** e clique em **Continuar**.

**f.9. Passo 6 — prévia e cópia.** "Vou copiar 6 fotos e vídeos (…) para o HD "HD":", com uma linha por origem ("Pixel de Teste" → "HD › Backup do celular": 3 arquivos; "Câmera" → "HD › Backup do PC – Câmera": 3 arquivos) e o espaço livre. Clique em **Copiar 6 arquivos**: o progresso aparece (dá para **Pausar a cópia** e **Continuar a cópia**). No fim: "Pronto: 6 arquivos copiados e conferidos." Há um **Exportar relatório de "…" (CSV)** para cada pasta (salve em `C:\Users\Lucca-PC\Downloads`, se quiser).

**f.10. Comparar de novo.** Clique em **Comparar de novo**: "Sim, 100%: tudo das 2 origens está no HD." Clique em **Terminar**: o Início volta a mostrar **Fazer backup para um HD**. Em **Tarefas**, aparecem duas cópias no histórico (uma por pasta). Confira os arquivos copiados e que nada saiu das origens:
```powershell
Get-ChildItem -LiteralPath 'C:\Users\Lucca-PC\AppData\Local\Temp\fotoatlas_demo_persistente\celular\HD\Backup do celular', 'C:\Users\Lucca-PC\AppData\Local\Temp\fotoatlas_demo_persistente\celular\HD\Backup do PC – Câmera' -Recurse -File | Select-Object FullName
Get-ChildItem -LiteralPath 'C:\Users\Lucca-PC\AppData\Local\Temp\fotoatlas_demo_persistente\celular\Câmera' -File | Select-Object Name
```
O primeiro lista os arquivos copiados, nas mesmas pastas de cada origem; o segundo mostra que `IMG_0001.JPG`, `IMG_0002.JPG` e `IMG_0003.JPG` continuam na Câmera.

**f.11. Fazer de novo, só com uma pasta.** Abra **Fazer backup para um HD** outra vez, marque só a Câmera e o mesmo "HD": no passo 4 aparece "Sim, 100%: tudo de "Câmera" já está no HD. Não há nada para copiar." e o botão vira **Terminar**. Nenhum aviso de celular aparece em nenhum passo.

## g. Pergunte ao FotoAtlas (1.3.0-beta.6)

**g.1. A busca no "?".** Em qualquer tela, clique no **?** (embaixo, no menu lateral). No alto da ajuda há **Pergunte ao FotoAtlas**, com "As respostas vêm do próprio app, sem internet." Digite cada pergunta e confira a resposta e o botão:

| Pergunta | Resposta (título) | Botão leva para |
| --- | --- | --- |
| como faço backup do celular? | Como faço backup para um HD (do celular, de uma pasta do PC, de outro HD…)? | o assistente (**Fazer backup para um HD**) |
| como faço backup de uma pasta do PC? | Como faço backup para um HD (do celular, de uma pasta do PC, de outro HD…)? | o assistente (**Fazer backup para um HD**) |
| posso usar uma pasta que está no mesmo HD? | Posso fazer backup de uma pasta que já está no HD de destino? | o assistente (**Fazer backup para um HD**) |
| o app apaga alguma coisa? | O app apaga alguma coisa? | a página "O que o FotoAtlas faz (e o que nunca faz)" |
| o que é cópia conferida? | O que é "cópia conferida"? | Início |
| por que meu resultado está incompleto? | Por que meu resultado está incompleto? | Comparar |
| como desfazer uma reorganização? | Como desfazer uma reorganização? | Tarefas |
| como apago fotos repetidas? | Como liberar espaço com fotos repetidas? | Limpar repetidos |
| o que é mesma cena? | E fotos parecidas, mas não iguais? | Parecidas |

Clique no botão de cada resposta: a ajuda fecha e abre a tela certa.

**g.2. Outras palavras.** Experimente "fotos duplicadas", "manda minhas fotos pra internet?", "Google Fotos", "data errada", "celular não aparece": cada uma traz uma resposta com botão. Algo sem sentido (por exemplo, "xyzw") mostra "Não encontrei uma resposta para isso…" com sugestões de palavras.

**g.3. Sem internet.** Desligue o Wi-Fi (ou tire o cabo de rede) e repita uma pergunta: a resposta aparece igual.

**g.4. O que o FotoAtlas faz (e o que nunca faz).** No **?**, clique em **O que o FotoAtlas faz (e o que nunca faz)**: duas listas, "O que ele faz" e "O que ele nunca faz" (nunca apaga nada sozinho nem de onde as fotos vêm, nunca sobrescreve, nunca muda a qualidade de uma foto, nunca envia suas fotos para a internet…).

## h. O componente dos celulares volta sozinho depois de cair (1.3.0-beta.7)

Usa só os processos da demonstração (os que rodam a partir de `C:\dev\fotoatlas`); o FotoAtlas instalado não é tocado. Abra a demonstração com o celular simulado (na `v1.3.0-beta.7`):
```powershell
cd C:\dev\fotoatlas
git fetch --tags
git checkout v1.3.0-beta.7
powershell -ExecutionPolicy Bypass -File C:\dev\fotoatlas\tools\scripts\run-app.ps1 -DemoPersistente -CelularSimulado
```

**h.1. Derrubar o componente.** Em **Dispositivos**, o "Pixel de Teste (simulado)" aparece. Num **outro** PowerShell, finalize o componente da demonstração:
```powershell
Get-Process fotoatlas_helper -ErrorAction SilentlyContinue | Where-Object { $_.Path -like 'C:\dev\fotoatlas\*' } | Stop-Process
```
No FotoAtlas aparece o aviso "A leitura de dispositivos parou inesperadamente e está sendo reiniciada…", e o Pixel pode aparecer como desconectado por um instante. Em poucos segundos, sem você mexer em nada, o "Pixel de Teste" volta a aparecer em **Dispositivos** e dá para escaneá-lo. Nas betas anteriores ele não voltava mais até fechar o FotoAtlas. Confira que há de novo um componente rodando:
```powershell
Get-Process fotoatlas_helper -ErrorAction SilentlyContinue | Where-Object { $_.Path -like 'C:\dev\fotoatlas\*' } | Select-Object Id, StartTime
```
Deve aparecer uma linha, com o horário de agora.

**h.2. Finalizar o FotoAtlas à força.** Ainda no outro PowerShell, finalize o FotoAtlas da demonstração (como se ele travasse):
```powershell
Get-Process fotoatlas -ErrorAction SilentlyContinue | Where-Object { $_.Path -like 'C:\dev\fotoatlas\*' } | Stop-Process
```
Espere 5 segundos e rode de novo o segundo comando do h.1: não deve aparecer nada (o componente também se encerrou, em vez de ficar aberto sozinho). Abra a demonstração de novo com o mesmo comando: tudo continua como estava.

## i. Correções do teste de dezembro (1.3.0-beta.9)

O que foi pedido no teste de dezembro da `1.3.0-beta.8`. Abra a demonstração com `v1.3.0-beta.9` (comando em "Antes de começar"); as pastas já cadastradas continuam valendo.

**i.1. O mapa fica na própria área.** Na **Biblioteca › Mapa**, filtre pelo dispositivo "Viagens (mapa)". Arraste o mapa para todos os lados, aproxime e afaste: nenhum pedaço de país passa por cima do menu lateral, da barra de filtros ou do cabeçalho.

**i.2. Zoom mínimo.** Clique várias vezes em **−** (ou gire a roda do mouse para trás): o mapa para quando o mundo inteiro aparece **uma vez**, ocupando a largura; ele nunca se repete lado a lado.

**i.3. Cada foto uma vez.** Aproxime um pouco e arraste para os lados até passar do Pacífico: os contornos dão a volta, mas cada bolinha aparece **uma vez só** (Tóquio, Fiji). Clique em **Ver todos os locais** para voltar.

**i.4. Fiji agrupada.** Afastado, Fiji aparece como **uma** bolinha com **2** na ponta direita (antes eram duas bolinhas, uma em cima da outra). Ponha o mouse sobre ela e gire a roda para a frente: em nenhum momento duas bolinhas ficam sobrepostas; mais perto, elas se separam em duas bolinhas sem número, uma de cada lado da linha de data.

**i.5. Roda do mouse no cursor.** Clique em **Ver todos os locais** e afaste até o mundo inteiro. Ponha o mouse sobre o **5** do Brasil e gire a roda para a frente: o Brasil fica embaixo do ponteiro o tempo todo (não "foge" para outro lugar) e o **5** se divide em **3** (Rio) e **2** (São Paulo).

**i.6. Desfazer visível na comparação (Parecidas).** Siga o a.6: o aviso com **Desfazer** aparece por cima da comparação, e clicar nele traz a foto de volta para o grupo. Num grupo de 2 fotos, **Tirar do grupo** fecha a comparação e o aviso aparece na tela, também clicável. **Não são parecidas** dentro da comparação também fecha a comparação antes de mostrar o aviso.

**i.7. Rodapé da seleção com fotos agrupadas.** Na Biblioteca, filtre pelo dispositivo "Fotos agrupadas" e marque **só** o `IMG_1001.JPG` (RAW+JPEG) e o `IMG_2001.JPG` (Live), como no b.5. O rodapé diz **"2 itens · … · 4 arquivos"** (antes: 2 arquivos) e mostra quantos desses 4 arquivos estão sem backup. Sem desmarcar, copie para uma pasta vazia (como no b.5, com outra pasta nova, por exemplo `C:\Users\Lucca-PC\AppData\Local\Temp\fotoatlas_demo_persistente\Destino agrupadas 2`, cadastrada e escaneada) e espere terminar em **Tarefas**. Volte à Biblioteca: em alguns segundos o rodapé troca sozinho o "sem backup" por "com cópia conferida", igual às miniaturas.

**i.8. Parecidas com nomes novos.** Siga o a.3: os botões **Mesma foto (cópias) · 1**, **Mesma cena · 3** e **Todas, até as duvidosas · 3**, e a linha de explicação com exemplo, que muda conforme a opção. No **?**, a ajuda usa os mesmos nomes (a.10). No **Pergunte ao FotoAtlas**, "o que é mesma cena?" traz "E fotos parecidas, mas não iguais?", que explica as três opções.

**Também corrigido (sem passo próprio):** no filtro **Tipo**, os números dizem "2 fotos", "2 arquivos RAW" e "2 vídeos"; no filtro **Dispositivo**, um dispositivo que ainda está sendo escaneado mostra "escaneando…" em vez de "0 fotos e vídeos"; no **Pergunte ao FotoAtlas**, "como apago fotos repetidas?" traz primeiro "Como liberar espaço com fotos repetidas?". A miniatura preta "de hoje, hora incerta" era a `tela_preta.jpg` da demonstração "Fotos parecidas" (a foto lisa que nunca deve ser sugerida), gravada sem data: ela ficava com a hora em que a pasta foi gerada. Agora ela tem data fixa (12/07/2024 18:05). Numa demonstração gerada antes, ela continua com a data antiga; para ver a correção, comece do zero (comando em "Antes de começar") e cadastre as pastas de novo.

## j. Cópia que travava e ajustes do teste da beta.9 (1.3.0-beta.10)

O que foi pedido depois do teste da `1.3.0-beta.9` e do uso real da beta.8. Abra a demonstração com `v1.3.0-beta.10` (comando em "Antes de começar"); as pastas já cadastradas continuam valendo. Os passos usam as pastas "Viagens (mapa)", "Fotos agrupadas", "Fotos parecidas", "Destino agrupadas" (do b.5) e o "HD" do item f.

**Passos automáticos (desde 2026-12-05).** Os passos marcados com **[automático]** rodam sozinhos a cada mudança no código, na CI: o FotoAtlas de verdade abre numa janela, com as mesmas pastas sintéticas da demonstração (geradas pelos mesmos geradores do `run-app.ps1`, numa pasta nova do temp), e o teste clica, digita, rola e confere cada frase e cada número do passo, como você faria. A cada passo ele salva uma captura de tela; na CI elas ficam no artefato **capturas-roteiro** de cada execução (GitHub › Actions › a execução › Artifacts). Nesses passos, no teste manual, basta olhar as capturas ou repetir só o que está em **"Para você olhar"**. Para rodar no seu computador (abre e fecha o FotoAtlas algumas vezes; não mexa no mouse enquanto roda, leva uns 2 minutos):
```powershell
cd C:\dev\fotoatlas\app
flutter test integration_test -d windows
Get-ChildItem C:\dev\fotoatlas\app\build\capturas-roteiro
```
Ficam para o teste manual: j.2, j.3 e j.10 inteiros, e os itens "Para você olhar" de j.1, j.4 e j.9.

**j.1. Backup para uma "Pasta no HD" que não existe, em vários níveis.** No **Início**, clique em **Fazer backup para um HD**. No passo 1, escolha o "HD" como destino (se ele ainda não recebeu nenhuma cópia, fica em **Outros lugares (avançado)**) e, na tela seguinte, marque a pasta "Viagens (mapa)" como origem. Siga até o passo 5 (escaneie o que for pedido). Em **Pasta no HD**, apague o texto e digite devagar `Trilhas\2025\Serra`: a linha de baixo muda **a cada tecla** ("as fotos vão para C:\Users\Lucca-PC\AppData\Local\Temp\fotoatlas_demo_persistente\celular\HD\Trilhas\2025\Serra"). Com **Manter as pastas da origem**, o quadro "Como vai ficar no HD" mostra `Trilhas` › `2025` › `Serra`, cada uma com o ícone de pasta nova e "· pasta nova", e as pastas da origem **dentro** delas (antes apareciam direto na raiz do HD). **Continuar**: o passo 6 diz "… para C:\…\HD\Trilhas\2025\Serra" e lista "N pastas novas vão ser criadas (nada que já existe é mexido): …". Copie e espere "Pronto". Confira no disco:
```powershell
Get-ChildItem -LiteralPath 'C:\Users\Lucca-PC\AppData\Local\Temp\fotoatlas_demo_persistente\celular\HD\Trilhas' -Recurse | Select-Object FullName
```
Os arquivos estão em `Trilhas\2025\Serra\…`, nas mesmas pastas da prévia.

> **[automático]** Todo o j.1: a linha de baixo conferida a cada tecla, as três pastas novas com as pastas da origem dentro, o passo 6, a cópia até "Pronto: 12 arquivos copiados e conferidos" e os 12 arquivos no disco, iguais aos da origem (capturas `j1-*`). **Para você olhar:** se o quadro "Como vai ficar no HD" está fácil de entender (captura `j1-passo5-arvore-pastas-novas`).

**j.2. "Copiar para…" e Comparar para uma pasta que não existe.** Na **Biblioteca**, filtre pelo dispositivo "Viagens (mapa)", marque duas fotos e clique em **Copiar para…**. Escolha o destino "Destino agrupadas" e, em **Pasta dentro do destino**, digite `Novas\2026\Viagem`. A prévia mostra "Para: C:\…\Destino agrupadas\Novas\2026\Viagem" e "3 pastas novas vão ser criadas: Novas, Novas\2026, Novas\2026\Viagem…" (mais as de mês, conforme "Como organizar"). Copie e espere "Concluída — tudo conferido" em **Tarefas**. Repita pelo **Comparar** ("Viagens (mapa)" no lado A, "Destino agrupadas" no B, **Copiar para B** com a pasta `Outra\Nova`). Confira:
```powershell
Get-ChildItem -LiteralPath 'C:\Users\Lucca-PC\AppData\Local\Temp\fotoatlas_demo_persistente\Destino agrupadas\Novas', 'C:\Users\Lucca-PC\AppData\Local\Temp\fotoatlas_demo_persistente\Destino agrupadas\Outra' -Recurse -File | Select-Object FullName
```

**j.3. "Desconectado" só quando é verdade, e Continuar responde.** Crie um destino novo com um **arquivo** no lugar da pasta de trabalho do FotoAtlas (simula um erro que não é desconexão):
```powershell
New-Item -ItemType Directory -Path 'C:\Users\Lucca-PC\AppData\Local\Temp\fotoatlas_demo_persistente\Destino bloqueado'
New-Item -ItemType File -Path 'C:\Users\Lucca-PC\AppData\Local\Temp\fotoatlas_demo_persistente\Destino bloqueado\.fotoatlas-tmp'
```
Cadastre `C:\Users\Lucca-PC\AppData\Local\Temp\fotoatlas_demo_persistente\Destino bloqueado` em **Dispositivos** e escaneie. Na Biblioteca, marque uma foto e copie para "Destino bloqueado". Em **Tarefas**, a cópia fica **Pausada** com "O disco de destino está conectado, mas não foi possível criar a pasta de trabalho ".fotoatlas-tmp": já existe um arquivo com esse nome… (última tentativa: hh:mm:ss)" — **não** "desconectado". Clique em **Continuar**: aparece embaixo "Tentando continuar a cópia…" e depois "Tentei de novo às hh:mm:ss e não deu para continuar: …" (a hora muda a cada clique). Em **Detalhes**: "Nenhum arquivo deu erro, mas a cópia está parada: …". Agora apague o arquivo que bloqueia:
```powershell
Remove-Item -LiteralPath 'C:\Users\Lucca-PC\AppData\Local\Temp\fotoatlas_demo_persistente\Destino bloqueado\.fotoatlas-tmp'
```
Clique em **Continuar**: "A cópia continuou (hh:mm:ss)." e a tarefa termina "Concluída — tudo conferido", com a foto copiada uma vez só.

**j.4. Mapa: arrastar sem fim, nada cortado, ⛶ no melhor centro.** Na **Biblioteca › Mapa** ("Viagens (mapa)"), afaste até o mais afastado: o mundo aparece uma vez, com uma pequena faixa lisa de cada lado, e o **2** de Fiji aparece **inteiro** (antes ficava cortado à direita). Arraste para a esquerda e para a direita várias vezes: o mundo dá a volta sem parar (dá para pôr o Pacífico ou a Ásia no meio), cada bolinha aparece uma vez só e nenhuma fica cortada na borda. Para o ⛶: aproxime o Japão e Fiji (Pacífico) até só os dois aparecerem, clique em **Ver as fotos desta área** e volte para **Mapa**; arraste até a Europa ficar no meio e clique em **Ver todos os locais** (⛶): o mapa centra no **Pacífico**, com Tóquio e Fiji inteiros na tela. Tire o filtro "Área do mapa" no fim.

> **[automático]** Zoom mínimo (o mundo uma vez, com a folga dos lados), o **2** de Fiji inteiro, 8 arrastos para o lado passando pela linha de data sem repetir nem cortar bolinha, e o ⛶ inteiro como descrito (Japão + Fiji, "Ver as fotos desta área", Europa no meio, ⛶ no Pacífico) (capturas `j4-*`). **Para você olhar:** arraste com o mouse de verdade algumas vezes e veja se o movimento é suave e os contornos não "pulam" ao dar a volta.

**j.5. Desfazer atualiza a comparação.** Em **Parecidas**, no grupo da praia, **Comparar lado a lado** (4 fotos). Clique em **Tirar do grupo** numa delas: ficam 3. Clique em **Desfazer** no aviso: a foto **volta na hora** para a janela aberta (4 fotos, no mesmo lugar de antes), sem fechar e abrir.

> **[automático]** Inteiro, com o aviso e o **Desfazer** clicável por cima da comparação (capturas `j5-*`).

**j.6. Maior qualidade: a original.** Na mesma comparação, o selo **Maior qualidade** está em `IMG_0101.jpg` (a "Referência"), não em `IMG_0101_editada.jpg`, mesmo com a editada maior (14,8 KB × 14,0 KB). Tire a `IMG_0101.jpg` do grupo: o selo passa para outra (ou some, se não houver como decidir); **Desfazer**: volta para a `IMG_0101.jpg`.

> **[automático]** Inteiro, inclusive a conferência de que a editada é maior em bytes (capturas `j6-*`).

**j.7. Rodapé da seleção.** Na Biblioteca, filtre por "Fotos agrupadas" e marque **só** o `IMG_1001.JPG` (RAW+JPEG) e o `IMG_2001.JPG` (Live), que já foram copiados no b.5/i.7. O rodapé diz **"2 itens · … · 4 arquivos"** (antes: 8) e, ao lado, "cada um já tem cópia conferida em outro lugar". Clique em **Copiar para…** com outro destino: a prévia diz "Vai copiar 4 arquivos", o mesmo número.

> **[automático]** Inteiro (a cópia do b.5/i.7 é feita antes, pela cópia segura) (captura `j7-rodape-4-arquivos`).

**j.8. Prévia avisa o que já tem cópia.** Com os mesmos dois marcados, **Copiar para…** com destino "HD": a prévia mostra "2 itens já têm cópia conferida em: Destino agrupadas. Copiar de novo dá mais uma cópia em outro lugar." e a cópia continua permitida (cancele). Agora escolha o destino "Destino agrupadas" e a pasta `Mais uma`: a prévia diz que os itens já estão em "Destino agrupadas" e mostra **Pular os que já têm cópia neste destino** (marcado: nada a copiar). Desmarque: "… vão ganhar mais uma cópia na pasta escolhida" e o botão vira **Copiar 4 arquivos**. Cancele (ou copie, se quiser ver a cópia extra em `Destino agrupadas\Mais uma`).

> **[automático]** Inteiro, até "Copiar 4 arquivos" com "Pular…" desmarcado (capturas `j8-*`).

**j.9. Backup, passo 1, sem confusão** (refeito na `1.3.0-beta.13`: duas telas). No **Início › Fazer backup para um HD**:
- **"Para qual HD vai o backup?"** (Passo 1 de 7): só HDs externos, pendrives e cartões (e pastas que já receberam uma cópia); o último HD usado num backup já vem escolhido ("usado no último backup"). O disco do Windows **não** aparece — nem como "Unidade sem nome (C:\)", o bug da beta.12 —, e há a linha "O disco do Windows (C:) não aparece aqui…". Sem nada escolhido, o **Continuar** fica cinza e diz ao lado **"Escolha para qual HD vai o backup"**. Abra **Outros lugares (avançado)**, escolha o "HD" e clique em **Continuar**.
- **"De onde vêm as fotos?"** (Passo 2 de 7): grupos **Celular**, **Pastas do computador** (atalhos **Imagens**, **Downloads** e **Área de Trabalho**, com os seus caminhos de verdade; uma pasta já cadastrada no mesmo caminho aparece uma vez só) e **Outros HDs e pendrives**. O "HD" escolhido **não aparece**; nada vem marcado; o **Continuar** cinza diz **"Escolha pelo menos uma origem"**. Nomes amigáveis ("Este computador (C:)", nunca "Unidade sem nome") e caminhos longos encurtados (`C:\…\Pasta\Subpasta`), com o caminho completo ao parar o mouse sobre o nome.
- **Escolher outra pasta…** › `%USERPROFILE%\AppData\Local\Temp\fotoatlas_demo_persistente\celular\HD\Backup do celular`: ela aparece **em cinza**, com o motivo curto em texto normal (não vermelho): **"Fica dentro do HD do backup"**; parando o mouse sobre o nome, o motivo completo.
- **Voltar**, escolha "Destino agrupadas" (em **Outros lugares (avançado)**) e **Continuar**: o "HD" e a pasta voltam a poder ser marcados (sem virem marcados), e "Destino agrupadas" some das origens.
- O disco do Windows como origem: em **Dispositivos › Adicionar dispositivo**, cadastre a unidade `C:\` (**não escaneie**) e abra o assistente de novo. Na 1ª tela o `C:` continua fora. Na 2ª, ele fica escondido em **Avançado** ("O disco do computador inteiro (C:)"); aberto, aparece como **"Este computador (C:)"** com o aviso "Vai ler o disco do computador inteiro… Prefira uma pasta, como Imagens." (ou em cinza, "O HD do backup fica dentro dela", se o HD escolhido for uma pasta do `C:`, como na demonstração). Feche o assistente e, em **Dispositivos**, esqueça a unidade `C:\` (só o cadastro).

> **[automático]** As duas telas: o disco do Windows fora dos destinos, o Continuar cinza com o motivo nas duas, os grupos, o HD escolhido fora das origens, os atalhos, o disco do PC em "Avançado" (em cinza com o motivo), a pasta dentro do HD em cinza com o motivo curto em texto normal, a volta para trocar o HD (capturas `j9-*`); e, nos testes de tela, o último HD usado já escolhido, nada repetido (pasta cadastrada × atalho × "Escolher outra pasta…" × unidade), o caminho longo encurtado com o completo no tooltip e o `C:\` sem o aviso de sistema fora dos destinos. No teste automático, o `C:\` é simulado (uma pasta do temp marcada como disco do Windows), os atalhos apontam para pastas vazias do temp e a janela "Escolher uma pasta" do Windows é trocada pela resposta da pasta, para nunca tocar no seu disco. **Para você olhar:** a janela de verdade do "Escolher outra pasta…", os atalhos com as suas pastas de verdade (só olhe; não precisa marcar) e o `C:\` de verdade cadastrado (sem escanear), como descrito acima.

**j.10. A tarefa travada do uso real** (no FotoAtlas instalado, com o catálogo de verdade, depois de instalar a beta.10): em **Tarefas**, a cópia para "LuccaHD › Trilhas" pausada pela beta.8 continua com **Continuar**, sem recomeçar e sem duplicar. Passo a passo na conversa da beta.10.

## k. Correções de segurança de uma revisão de código (1.3.0-beta.11)

Uma revisão de código focada em segurança dos arquivos achou casos raros, todos de falha (disco que sai, componente que cai, energia que acaba), em que o FotoAtlas podia registrar algo diferente do que aconteceu no disco ou deixar o catálogo sem abrir. Todos foram corrigidos e cada um tem teste automático; nada muda no uso normal. Detalhes no `CHANGELOG.md` (`1.3.0-beta.11`).

> **[automático]** Sem passo manual: as falhas são simuladas nos testes do core (migração que falha no meio, Lixeira que não responde ou não confirma, disco fora na recuperação, Continuar sem o componente, origem do zip desconectada).

## Resultado

Anote o que não funcionou ou ficou confuso (número do passo + o que aconteceu) e mande na conversa. Quando tudo estiver aprovado, publicamos a 1.3.0 estável.
