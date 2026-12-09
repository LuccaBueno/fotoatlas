# Retomar o FotoAtlas

Pausa longa a partir de 2026-12-08. Nada está pela metade: tudo está commitado e enviado.

## Onde as coisas estão

| O quê | Situação |
| --- | --- |
| **1.4.0 estável** | Publicada em 2026-12-09 (Latest no GitHub), a partir da `main`. Fase 10 concluída; o seu teste 10.7 passou. |
| **1.3.0 estável** | Versão anterior. Um catálogo aberto pela 1.4 (v12) não abre mais nela. |
| **`release/1.3.x`** | Ramo só para correções da 1.3 (se aparecer um defeito, corrige-se ali e sai a 1.3.1). |
| **`release/1.2.x`** | Ramo antigo, sem uso. |

## O que falta

Nada obrigatório. Próximo passo possível: instalar a 1.4.0 no seu PC (veja o aviso abaixo) e usar de verdade; ou planejar uma Fase 11 (peça "próxima fase").

**Em aberto (sem urgência):** a causa do travamento de ~40 s que apareceu uma vez na CI (ROADMAP e ADR 0007). Sabe-se que é lentidão da máquina, não do app. O `tools\scripts\test-probe.ps1` já anexa o uso da máquina ao log quando um teste estoura o prazo; se o travamento voltar, a tabela estará no log da CI.

## Como retomar

Abrir o Claude Code:
```powershell
cd C:\dev\fotoatlas
claude
```

Rodar a demonstração (com o FotoAtlas fechado; usa só dados sintéticos, **nunca o seu catálogo**):
```powershell
cd C:\dev\fotoatlas
git checkout main
git pull
powershell -ExecutionPolicy Bypass -File C:\dev\fotoatlas\tools\scripts\run-app.ps1 -DemoPersistente
```
Para começar a demonstração do zero: `powershell -ExecutionPolicy Bypass -File C:\dev\fotoatlas\tools\scripts\clean-temp.ps1`

## Aviso importante: catálogo v12

A 1.4 muda o catálogo para a **versão 12** (coluna nova "Onde fica"). O FotoAtlas guarda sozinho uma cópia em `%USERPROFILE%\AppData\Roaming\FotoAtlas\backups` (`pre-migracao-v11-…`), mas **antes de instalar a 1.4 no seu PC, faça um backup seu** (com o FotoAtlas fechado):
```powershell
Copy-Item "$env:USERPROFILE\AppData\Roaming\FotoAtlas" "$env:USERPROFILE\Documents\FotoAtlas-catalogo-antes-da-1.4" -Recurse
```
Se precisar voltar à 1.3, reinstale a 1.3.0 e copie essa pasta de volta.
