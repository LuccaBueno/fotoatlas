# Roteiro de teste — Fase 10 ("Minhas fotos estão seguras?")

Roteiro único para testar o que entra nos pré-lançamentos `1.4.0-beta.N`. Ele cresce a cada etapa publicada (10.1 → item a, 10.2 → item b…). Depois do seu teste (e dos ajustes que você pedir), publicamos a **1.4.0 estável**.

Comandos para o Windows PowerShell, com caminhos completos. Tudo usa **dados de demonstração** (fotos sintéticas); nenhuma foto sua é lida.

| Item | Pré-lançamento | Estado |
| --- | --- | --- |
| a. Saúde do backup (em quantos lugares estão as fotos, "Onde fica" e o que o FotoAtlas ainda não sabe) | `1.4.0-beta.1` | pronto para testar (a.1–a.6 automáticos) |
| b. Copiar um HD para outro HD (2ª cópia, que nunca apaga) | `1.4.0-beta.2` | pronto para testar (b.1–b.6 automáticos) |
| c. O que já posso apagar de… e "E se eu apagar…?" (só uma lista; nada é apagado) | `1.4.0-beta.3` | pronto para testar (c.1–c.5 automáticos) |
| d. Lembretes de backup e rodízio do HD fora de casa | `1.4.0-beta.4` | pronto para testar (d.1–d.3 automáticos) |
| e. Pastas de entrada (avisar fotos novas sem backup; nada é copiado sozinho) | `1.4.0-beta.5` | pronto para testar (e.1–e.4 automáticos) |
| f. Pastas parecidas e juntar em dois passos (mover os únicos; depois, separado, repetidos para a Lixeira) | `1.4.0-beta.6` | pronto para testar (f.1–f.4 automáticos) |

## Antes de começar

**Catálogo da demonstração, nunca o de verdade.** A `1.4.0-beta.1` muda o catálogo para a versão 12 (uma coluna nova, "Onde fica"). Antes de mudar, o FotoAtlas guarda sozinho uma cópia conferida em `...\backups\pre-migracao-v11-<data>.db`. Um catálogo aberto por ela **não abre mais na 1.3.x** (a 1.3.x recusa catálogo mais novo, sem modificá-lo). Por isso este roteiro usa só a demonstração.

**Pasta da demonstração:** `%USERPROFILE%\AppData\Local\Temp\fotoatlas_demo_persistente`. Para começar do zero, com o FotoAtlas fechado:
```powershell
powershell -ExecutionPolicy Bypass -File C:\dev\fotoatlas\tools\scripts\clean-temp.ps1
```

**Abrir a demonstração a partir do código** (na `v1.4.0-beta.1`):
```powershell
cd C:\dev\fotoatlas
git fetch --tags
git checkout v1.4.0-beta.1
powershell -ExecutionPolicy Bypass -File C:\dev\fotoatlas\tools\scripts\run-app.ps1 -DemoPersistente
```
No fim, volte para a versão em desenvolvimento:
```powershell
cd C:\dev\fotoatlas
git checkout main
```

**Passos automáticos.** Os passos marcados com **[automático]** rodam sozinhos a cada mudança no código, na CI: o FotoAtlas de verdade abre numa janela com a mesma demonstração sintética, clica, rola e confere cada número, e salva uma captura de tela por passo (artefato **capturas-roteiro** de cada execução, em GitHub › Actions › a execução › Artifacts). Para rodar no seu computador (não mexa no mouse enquanto roda; leva uns 3 minutos):
```powershell
cd C:\dev\fotoatlas\app
flutter test integration_test -d windows
Get-ChildItem C:\dev\fotoatlas\app\build\capturas-roteiro
```
Nesses passos, no teste manual, basta olhar as capturas ou fazer só o que está em **"Para você olhar"**.

## a. Saúde do backup (1.4.0-beta.1)

A demonstração cria a pasta `%USERPROFILE%\AppData\Local\Temp\fotoatlas_demo_persistente\Saúde do backup`, com as mesmas fotos sintéticas em três pastas que fazem o papel do PC, de um HD de backup e de uma pasta de nuvem: `PC\Fotos` (6 fotos), `HD de backup` (4 delas e mais uma só lá) e `OneDrive` (2 delas). Em **Dispositivos › Adicionar dispositivo › Escolher uma pasta…**, cadastre as três e escaneie cada uma (**Tudo**):
- `%USERPROFILE%\AppData\Local\Temp\fotoatlas_demo_persistente\Saúde do backup\PC\Fotos`
- `%USERPROFILE%\AppData\Local\Temp\fotoatlas_demo_persistente\Saúde do backup\HD de backup`
- `%USERPROFILE%\AppData\Local\Temp\fotoatlas_demo_persistente\Saúde do backup\OneDrive`

**a.1. Mesmo disco = um lugar só.** No **Início**, o cartão **Saúde do backup** (se você cadastrou outras pastas da demonstração, os números somam todas; para ver só estas, use o filtro Dispositivo na Biblioteca depois). Como as três pastas ficam no mesmo disco do PC, as 7 fotos aparecem em **Só em 1 lugar**, com a frase "7 fotos e vídeos estão só em 1 lugar… Se esse disco falhar, elas se perdem." e o botão **Fazer backup para um HD**. Embaixo, a explicação do que é um lugar ("duas pastas no mesmo HD são um lugar só").
> **[automático]** Com só as três pastas cadastradas (captura `a1-inicio-saude-mesmo-disco`).

**a.2. "Onde fica".** Em **Dispositivos**, no cartão de "OneDrive", clique em **Onde fica: Em casa ▾** e escolha **Nuvem** (cada opção explica o que é; nada no dispositivo muda e nada vai para a internet).
> **[automático]** (captura `a2-onde-fica-menu`).

**a.3. A página "Saúde".** No menu lateral, **Saúde**: agora **Com cópia fora de casa: 2** (as duas que estão no OneDrive) e **Só em 1 lugar: 5**. Mais abaixo, **Por dispositivo**: cada pasta com "Onde fica" e as faixas das fotos dela; um dispositivo desconectado mostra a data da última leitura.
> **[automático]** (capturas `a3-*`). **Para você olhar:** se as barras e as frases de cada faixa estão fáceis de entender.

**a.4. Os números levam à Biblioteca.** No Início (ou na página Saúde), clique em **2 fotos e vídeos** de "Com cópia fora de casa": a Biblioteca abre com **2 itens** e o filtro **Lugares: Com cópia fora de casa** (o X tira o filtro).
> **[automático]** (captura `a4-biblioteca-filtrada`).

**a.5. O que o FotoAtlas ainda não sabe.** Cadastre uma pasta e **não** escaneie (por exemplo, crie e cadastre `%USERPROFILE%\AppData\Local\Temp\fotoatlas_demo_persistente\Saúde do backup\Pendrive`):
```powershell
New-Item -ItemType Directory -Path "$env:USERPROFILE\AppData\Local\Temp\fotoatlas_demo_persistente\Saúde do backup\Pendrive"
```
O painel mostra **O que o FotoAtlas ainda não sabe: "Pendrive" ainda não foi escaneado**, com **Escanear**, e "Enquanto isso, o FotoAtlas não diz que está tudo seguro."
> **[automático]** (captura `a5-o-que-ainda-nao-sabe`).

**a.6. Apagar uma cópia.** Apague uma das fotos do OneDrive e escaneie o OneDrive de novo:
```powershell
Remove-Item -LiteralPath "$env:USERPROFILE\AppData\Local\Temp\fotoatlas_demo_persistente\Saúde do backup\OneDrive\IMG_5002.JPG"
```
Em **Dispositivos**, **Escanear** o OneDrive (**Tudo**). Em alguns segundos: **Com cópia fora de casa: 1** e **Só em 1 lugar: 6** — a foto apagada voltou a estar só no disco do PC.
> **[automático]** (captura `a6-apagou-copia-voltou-para-1-lugar`).

**a.7. Celular = outro lugar.** Com o celular simulado (`run-app.ps1 -DemoPersistente -CelularSimulado`), cadastre o "Pixel 7" e o "HD" do item f do roteiro da Fase 9 e leia os dois. Na Saúde, as fotos que estão no Pixel **e** no HD contam **2 lugares** (o celular é um disco à parte); as que estão só no Pixel, **1 lugar**.
> Manual (o celular simulado lê devagar, 3 s por arquivo).

**a.9. Disco não identificado com certeza.** Alguns SSDs (como o NVMe deste PC) não informam um número de série confiável. Na página **Saúde › Por dispositivo**, as pastas desse disco mostram "O FotoAtlas não consegue identificar este disco com certeza…" e o botão **É um disco à parte**, que pede confirmação e explica o risco. Na demonstração, todas as pastas estão no mesmo disco: **não confirme** (cancele na pergunta). Enquanto não confirmado, o painel mostra o mínimo garantido e, quando couber, "N podem estar em mais lugares".
> Manual (depende do disco do seu PC; o teste automático usa um disco simulado identificado). O core tem teste do mínimo garantido e da confirmação.

**a.8. "?" e Pergunte ao FotoAtlas.** Na página Saúde, o **?** explica a tela, os lugares e as cores. No campo **Pergunte ao FotoAtlas**, "minhas fotos estão seguras?", "o que é a regra 3-2-1?" e "o que é guardado fora de casa?" trazem a resposta certa primeiro, com o botão **Abrir a Saúde do backup**.
> As respostas certas em primeiro lugar são conferidas automaticamente (`app\test\ask_test.dart`). **Para você olhar:** se os textos estão claros.

## b. Copiar um HD para outro HD — 2ª cópia (1.4.0-beta.2)

Abra a demonstração com `v1.4.0-beta.2` (comando em "Antes de começar"; troque `v1.4.0-beta.1` por `v1.4.0-beta.2`). Use as pastas do item a ("HD de backup") e o "HD" do item f do roteiro da Fase 9 (`%USERPROFILE%\AppData\Local\Temp\fotoatlas_demo_persistente\celular\HD`, cadastrado e escaneado; ele faz o papel do 2º HD).

**b.1. O atalho.** No **Início**, clique em **Copiar um HD para outro HD**: o assistente abre na opção **Copiar um HD para outro HD (2ª cópia)**, com a explicação ("Copia para o outro HD só o que ainda não está nele, com as mesmas pastas. Nunca apaga nem substitui nada…") e, na tela "De onde vêm as fotos?", **sem** a parte de celulares. A mesma opção existe no topo da 1ª tela ("Para qual HD vai o backup?") de **Fazer backup para um HD** (desde a `1.3.0-beta.13`, o passo 1 tem duas telas: primeiro o HD, depois as origens).
> **[automático]** (captura `b1-assistente-2a-copia`).

**b.2. Mesmo disco físico não vale.** Se origem e destino ficarem no mesmo disco físico (ex.: duas partições do mesmo HD), a origem aparece em cinza na tela "De onde vêm as fotos?", com o motivo curto "No mesmo disco físico do HD do backup" (parando o mouse sobre o nome: "… fica no mesmo disco físico que o HD … Uma 2ª cópia precisa ficar em outro disco: se ele falhar, as duas se perdem juntas.").
> **[automático]**, com dois discos simulados (captura `b2-mesmo-disco-bloqueado`). Na demonstração do seu PC não dá para ver: todas as pastas ficam no mesmo disco, e o disco deste PC não é identificado com certeza (o FotoAtlas não bloqueia o que não consegue afirmar; o painel da Saúde continua contando um lugar só).

**b.3. Copiar.** Escolha o "HD" como destino (na 1ª tela; se ele ainda não recebeu nenhuma cópia, fica em **Outros lugares (avançado)**), **Continuar** e marque "HD de backup" como origem. Siga os passos (escaneie o que for pedido).
> **[automático]**.

**b.4. As mesmas pastas.** No passo 5, a **Pasta no HD** já vem com o caminho da origem dentro do disco dela (`Saúde do backup\HD de backup`), com **Manter as pastas da origem**: no 2º HD a estrutura fica igual à do 1º (para um HD cadastrado inteiro, a raiz).
> **[automático]** (captura `b4-mesmas-pastas`).

**b.5. A prévia diz o que fica.** No passo 6: "Só no HD "HD": N arquivos — ficam como estão: nada é apagado nem substituído no HD de destino." Se houver arquivos repetidos na origem: "… cada conteúdo é copiado uma vez só"; se houver nome igual com outro conteúdo no destino: "… ganham "_1" no nome (nada é substituído)". Copie e espere **Pronto**.
> **[automático]** (captura `b5-previa-so-no-hd2`). O core tem teste com repetidos, nome igual com outro conteúdo (`_1`), "só no destino" intocado e a 2ª rodada sem nada a copiar.

**b.6. Fora de casa.** No fim, **Vai guardar "HD" fora de casa? Marcar como guardado fora de casa** marca o 2º HD (o mesmo "Onde fica" de Dispositivos). Na **Saúde**, as fotos copiadas passam para "Com cópia fora de casa" (na demonstração, só se o 2º HD estiver em outro disco; aqui é o mesmo disco do PC, então continuam em 1 lugar — o que é o certo).
> **[automático]** (captura `b6-pronto-fora-de-casa`).

**b.7. Pergunte ao FotoAtlas.** "como faço uma segunda cópia em outro HD?" traz a resposta certa primeiro, com o botão **Copiar um HD para outro HD**.
> A resposta certa em primeiro lugar é conferida automaticamente (`app\test\ask_test.dart`). **Para você olhar:** se o texto está claro.
## c. O que já posso apagar de… e "E se eu apagar…?" (1.4.0-beta.3)

Abra a demonstração com `v1.4.0-beta.3`. Use as pastas do item a (`PC\Fotos`, `HD de backup`, `OneDrive` marcado como **Nuvem**) e o "HD" do item b, com a 2ª cópia feita (as fotos do "HD de backup" copiadas para ele). **O FotoAtlas não apaga nada nesta tela**: só lista, explica e exporta.

**c.1. A lista.** Em **Dispositivos**, no cartão de `Fotos` (a pasta `PC\Fotos`), **Mais opções › O que já posso apagar daqui? (só uma lista)**. No topo: "O FotoAtlas não apaga nada…" e o critério: cópias conferidas em **2 lugares** além desta origem (um deles num HD), vistas há até **30 dias**. Em **Pode apagar**, as fotos que já têm cópia em 2 lugares, por mês e por pasta, com "este mês inteiro pode ser apagado" ou "faltam N deste mês".
> **[automático]** (captura `c1-pode-apagar`), com as 6 fotos do PC copiadas para um 2º disco simulado. Na demonstração do seu PC, as pastas ficam no mesmo disco, então quase tudo fica em **Ainda não** — que é o certo: uma cópia no mesmo disco não protege.

**c.2. Ainda não, com o motivo.** A aba **Ainda não** diz o porquê de cada arquivo: "Cópia em só 1 lugar (pede 2)", "Só existe aqui (nenhuma cópia)", "Nenhuma cópia num HD (só celular ou nuvem)", "Ainda não conferido nesta origem" ou "Outro arquivo do mesmo item (RAW ou vídeo da Live Photo) ainda não pode".
> **[automático]** (captura `c2-ainda-nao-com-motivo`).

**c.3. Mudar o critério.** Troque para **1 lugar**: mais fotos entram em "Pode apagar" (nunca menos de 1 lugar). O critério fica salvo.
> **[automático]** (captura `c3-limite-1-lugar`).

**c.4. Exportar.** **Exportar a lista do que pode apagar (CSV)**: escolha onde salvar. Se o nome já existir, nada é substituído ("Já existe um arquivo com esse nome…").
> **[automático]**. **Para você olhar:** abra o CSV no Excel e veja se as colunas fazem sentido.

**c.5. E se eu apagar…?** No fim da lista (ou em **Mais opções › E se eu apagar este dispositivo inteiro?**): quantas fotos se perderiam (só existem ali) e quantas ficariam em 1 lugar. Nada é apagado.
> **[automático]** (captura `c5-e-se-eu-apagar`).

**c.6. Confirme as cópias.** Se o HD com as cópias estiver desconectado e foi lido há mais de 30 dias, as fotos vão para **Confirme as cópias**, com "Conecte "…" e escaneie"; conectado, aparece **Conferir as cópias em "…" agora** (verificação de integridade: só lê).
> Manual. O core tem teste com a data simulada.

**c.7. Pergunte ao FotoAtlas.** "o que já posso apagar do celular?" e "e se eu apagar esta pasta?" trazem a resposta certa primeiro.
> Conferido automaticamente (`app\test\ask_test.dart`).
## d. Lembretes de backup e rodízio do HD fora de casa (1.4.0-beta.4)

Os lembretes dependem de dias passando; no teste automático as datas são simuladas no catálogo. No seu teste, olhe as telas e os textos.

**d.1. Avisos no Início.** Quando o último backup de um dispositivo foi há 30 dias ou mais, aparece no Início, acima da Saúde do backup: "O último backup de "X" para "HD" foi há N dias." com **Fazer backup agora**, **Lembrar em 7 dias** e ⚙. Para um celular nunca copiado e não lido há 30 dias: "Faz N dias que "X" não é lido…". Para o HD marcado **Guardado fora de casa** (item a), o prazo é 90 dias: ""HD" (guardado fora de casa) não recebe cópias há N dias: M fotos e vídeos não estão nele. Traga-o, atualize e leve de volta." com **Atualizar "HD"** (a 2ª cópia do item b) e **Conferir "HD"** (verificação de integridade, só se conectado). Um aviso por dispositivo, nunca janela nem notificação do Windows.
> **[automático]** (captura `d1-lembretes-no-inicio`), com um backup "de 100 dias atrás" e o HD 2 fora de casa.

**d.2. Lembrar em 7 dias.** O aviso daquele dispositivo some por 7 dias; os outros continuam.
> **[automático]** (captura `d2-lembrar-em-7-dias`).

**d.3. Configurações › Lembretes.** Liga/desliga todos, liga/desliga cada dispositivo e muda o prazo de cada um ("a cada 30 dias"). Desligado, nada aparece no Início.
> **[automático]** (captura `d3-configuracoes-lembretes`). **Para você olhar:** se os textos e o prazo padrão (30 dias; 90 para o HD fora de casa) fazem sentido para o seu uso.

**d.4. Pergunte ao FotoAtlas.** "como o FotoAtlas me lembra de fazer backup?" traz a resposta certa primeiro, com **Abrir Configurações**.
> Conferido automaticamente (`app\test\ask_test.dart`).
## e. Pastas de entrada (1.4.0-beta.5)

Abra a demonstração com `v1.4.0-beta.5`. Use a pasta `PC\Fotos` do item a.

**e.1. Marcar.** Em **Dispositivos**, no cartão de `Fotos`, **Mais opções › Avisar quando chegarem fotos novas (pasta de entrada)**. Aparece: "Com o FotoAtlas aberto, "Fotos" é relido a cada 30 minutos e quando mudar… Nada é copiado sozinho." O que já estava na pasta não conta como novo.
> **[automático]** (captura `e1-pasta-de-entrada-ligada`).

**e.2. Chega uma foto nova.** Com o FotoAtlas aberto, copie uma foto qualquer da demonstração para a pasta (pelo Explorador ou assim):
```powershell
Copy-Item -LiteralPath "$env:USERPROFILE\AppData\Local\Temp\fotoatlas_demo_persistente\Viagens (mapa)\Rio\IMG_4001.JPG" -Destination "$env:USERPROFILE\AppData\Local\Temp\fotoatlas_demo_persistente\Saúde do backup\PC\Fotos\nova.JPG"
```
Em cerca de 1 minuto (o Windows avisa a mudança; o FotoAtlas espera 1 minuto juntando avisos), o Início mostra "1 foto ou vídeo novo em "Fotos" desde … — 1 sem backup." com **Ver**, **Fazer backup** e **Dispensar** (se a foto já tiver cópia em outro disco, ela não conta como "sem backup"; como as pastas da demonstração ficam no mesmo disco, aqui ela conta). Arquivos ainda baixando (`.crdownload`, `.part`, `.tmp`) não contam.
> **[automático]** (captura `e2-foto-nova-sem-backup`; no teste a releitura é pedida direto, e o aviso do Windows tem teste próprio no core). **Para você olhar:** o tempo até o aviso aparecer com o FotoAtlas aberto.

**e.3. Fazer backup.** Abre o assistente: escolha o HD na 1ª tela e, em "De onde vêm as fotos?", `Fotos` já vem marcada como origem.
> **[automático]** (captura `e3-assistente-com-a-origem`).

**e.4. Dispensar.** O aviso some até chegarem outras fotos. Nada foi copiado.
> **[automático]**.

**e.5. Celular não.** Um celular não tem a opção (ele precisa de cabo e é lento: para ele, os lembretes do item d). Pergunte ao FotoAtlas: "quero ser avisado de fotos novas em Downloads" traz a resposta certa.
> Conferido automaticamente (core e `app\test\ask_test.dart`).
## f. Pastas parecidas e juntar (1.4.0-beta.6)

Abra a demonstração com `v1.4.0-beta.6`. O `run-app.ps1 -DemoPersistente` cria a pasta `%USERPROFILE%\AppData\Local\Temp\fotoatlas_demo_persistente\Pastas parecidas`, com duas subpastas quase iguais (`Fotos` e `WhatsApp antigo`). Em **Dispositivos › Adicionar dispositivo › Escolher uma pasta…**, cadastre `Pastas parecidas` e clique em **Escanear**; espere a conferência terminar.

**f.1. Achar.** No cartão de `Pastas parecidas`, **Mais opções › Pastas parecidas e juntar…**. Aparece o par `Fotos` × `WhatsApp antigo`, com "iguais 3", o que só existe em cada uma e os botões **Juntar em Fotos** e **Juntar em WhatsApp antigo**. Nada muda só por abrir.
> **[automático]** (captura `f1-pastas-parecidas`).

**f.2. Prévia completa.** **Juntar em Fotos**. A prévia mostra o **Passo 1** (2 arquivos únicos, com origem → destino; um deles ganha sufixo porque já existe outro `IMG_0009.JPG` diferente em `Fotos`) e o **Passo 2 (depois, separado)** (3 repetidos, com a cópia que fica), com quantidades e tamanhos. **Exportar a prévia (CSV)** grava um arquivo novo (nunca substitui). O botão do passo 2 fica desligado até o passo 1 terminar.
> **[automático]** (captura `f2-previa-completa`). **Para você olhar:** se a prévia deixa claro o que vai mudar.

**f.3. Passo 1: mover os únicos.** **1. Mover 2 arquivos únicos…** pede uma confirmação só deste passo (**Mover os únicos**). Antes de mover, cada arquivo é conferido de novo pelo conteúdo ("Conferindo… N de M", com **Cancelar**: cancelando, nada é movido); o que mudou ou sumiu desde a prévia fica onde estava, com o motivo. Arquivos acompanhantes (.xmp, .aae) vão junto com a foto. Se o FotoAtlas fechar no meio, ao abrir esta tela de novo os dois passos ficam trancados até você continuar ou cancelar em Tarefas. Nada vai para a Lixeira. Em **Tarefas**, o cartão da reorganização tem **Desfazer** (os arquivos voltam para `WhatsApp antigo`).
> **[automático]** (capturas `f3-confirmar-passo-1` e `f3-passo-1-terminado`). **Para você olhar:** o **Desfazer** em Tarefas (depois, refaça o passo 1 para seguir).

**f.4. Passo 2: repetidos para a Lixeira, numa tela própria.** **2. Limpar repetidos…** abre outra tela, com **nada marcado**. Marque (ou **Marcar todos**), clique em **Ver a prévia** ("3 arquivos vão para a Lixeira"), depois em **Mandar 3 arquivos para a Lixeira…** e confirme. Só saem arquivos da pasta que sai; a cópia de `Fotos` fica sempre. Se a cópia que fica tiver sumido ou mudado, ou o disco sair, o repetido é pulado, com o motivo. O que não é foto nem vídeo (`leia.txt`) fica onde está. Para recuperar: Lixeira do Windows (o relatório CSV diz o que saiu e qual cópia ficou).
> **[automático]** (capturas `f4-passo-2-previa` e `f4-passo-2-iniciado`; no teste automático a "Lixeira" é uma pasta de teste). **Para você olhar:** os arquivos na Lixeira do Windows e **Restaurar** um deles.

**f.5. Queda no meio.** Fechar o FotoAtlas (ou faltar energia) no meio de qualquer um dos dois passos não perde nem duplica arquivo: ao abrir de novo, ele confere no disco o que já foi feito e termina ou desfaz com segurança. Celular nunca aparece aqui. Pergunte ao FotoAtlas: "tenho duas pastas quase iguais" traz a resposta certa.
> Conferido automaticamente (testes de queda no core, em 4 pontos de cada passo, e `app\test\ask_test.dart`).
## Resultado

Anote o que não funcionou ou ficou confuso (número do passo + o que aconteceu) e mande na conversa.
