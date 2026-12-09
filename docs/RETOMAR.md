# Retomar o FotoAtlas

Pausa longa a partir de 2026-12-08. Nada está pela metade: tudo está commitado e enviado.

## Onde as coisas estão

| O quê | Situação |
| --- | --- |
| **1.3.0 estável** | Publicada (Latest no GitHub). É a que está instalada no seu PC. |
| **1.4.0-beta.6** | É o código da `main` (Fase 10 completa). Pré-lançamento; **nenhum teste manual seu ainda**. |
| **`release/1.3.x`** | Ramo só para correções da 1.3 (se aparecer um defeito na 1.3.0, corrige-se ali e sai a 1.3.1). |
| **`release/1.2.x`** | Ramo antigo, sem uso. |

## O que falta

1. **Seu teste 10.7**: `docs\roteiro-teste-fase-10.md`, só pela demonstração (fotos sintéticas). Os passos **[automático]** já rodam na CI (veja as capturas); a mão sobram: **a.7** (celular simulado, lento), **a.9** (disco do seu PC não identificado), **c.6** (cópias velhas, "Confirme as cópias"), **f.5** (fechar o app no meio de juntar pastas) e o que estiver em **"Para você olhar"**.
2. **Publicar a 1.4.0 estável** — só depois do seu teste e dos ajustes que você pedir.
3. **Em aberto:** a causa do travamento de ~40 s que apareceu uma vez na CI (ROADMAP e ADR 0007). Sabe-se que é lentidão da máquina, não do app. O `tools\scripts\test-probe.ps1` já anexa o uso da máquina ao log quando um teste estoura o prazo; se o travamento voltar, a tabela estará no log da CI.

## Como retomar

Abrir o Claude Code:
```powershell
cd C:\dev\fotoatlas
claude
```

Rodar a demonstração da 1.4 (com o FotoAtlas fechado; usa só dados sintéticos, **nunca o seu catálogo**):
```powershell
cd C:\dev\fotoatlas
git fetch --tags
git checkout v1.4.0-beta.6
powershell -ExecutionPolicy Bypass -File C:\dev\fotoatlas\tools\scripts\run-app.ps1 -DemoPersistente
```
Para começar a demonstração do zero: `powershell -ExecutionPolicy Bypass -File C:\dev\fotoatlas\tools\scripts\clean-temp.ps1`

Voltar para a main:
```powershell
cd C:\dev\fotoatlas
git checkout main
git pull
```

Prompt pronto para colar no Claude Code depois do teste:
```
Li docs\RETOMAR.md. Meu teste da Fase 10 (10.7) terminou. Resultado: <tudo certo | lista do que ajustar>. Corrija o que apontei (um item por vez, beta nova se precisar) e, com tudo verde, teste e publique a 1.4.0 estável: build do instalador, SHA-256, notas da versão, tag, release como Latest e atualização de ROADMAP/CHANGELOG.
```

## Aviso importante: catálogo v12

A 1.4 muda o catálogo para a **versão 12** (coluna nova "Onde fica"). Um catálogo convertido **não abre mais na 1.3.x**. O FotoAtlas guarda sozinho uma cópia em `%USERPROFILE%\AppData\Roaming\FotoAtlas\backups` (`pre-migracao-v11-…`), mas **antes de instalar a 1.4 no seu PC, faça um backup seu**:
```powershell
Copy-Item "$env:USERPROFILE\AppData\Roaming\FotoAtlas" "$env:USERPROFILE\Documents\FotoAtlas-catalogo-antes-da-1.4" -Recurse
```
(Feche o FotoAtlas antes. Se precisar voltar à 1.3, reinstale a 1.3.0 e copie essa pasta de volta.)
