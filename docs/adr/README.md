# Registros de Decisão de Arquitetura (ADRs)

Um arquivo por decisão: `NNNN-titulo-curto.md`.

Modelo:

```markdown
# NNNN — Título

- Status: proposta | aceita | substituída por NNNN
- Data: AAAA-MM-DD

## Contexto
## Alternativas consideradas
## Decisão
## Consequências (licença, manutenção, riscos)
```

## Índice

| ADR | Título | Status |
|---|---|---|
| [0001](0001-flutter-e-core-dart-puro.md) | Flutter para a interface e core em Dart puro com CLI | aceita |
| [0002](0002-sqlite-drift.md) | SQLite via `sqlite3` + `drift` | aceita |
| [0003](0003-helper-csharp-dotnet10.md) | Helper nativo em C# .NET 10, processo separado com JSON-lines | aceita |
| [0004](0004-exiftool.md) | ExifTool para metadados de foto | aceita |
| [0005](0005-ffmpeg-lgpl.md) | FFprobe/FFmpeg em build LGPL | aceita |
| [0006](0006-riverpod.md) | Riverpod para o estado da interface | aceita |
| [0007](0007-testes-de-falha.md) | Estratégia de testes, incluindo testes de falha (kill) | aceita |
| [0008](0008-win32-via-ffi-no-core.md) | Acesso Win32 no core via FFI, com bindings próprios mínimos | aceita |
| [0009](0009-identificacao-de-fontes.md) | Identificação de fontes por pontuação | aceita |
| [0010](0010-fila-de-hash.md) | Fila de conferência de conteúdo (SHA-256) e `package:crypto` | aceita |
| [0011](0011-comparacao-por-escopo.md) | Comparação A × B com escopo livre | aceita |
| [0012](0012-celular-wpd-somente-leitura.md) | Celular pelo WPD, somente leitura (interop próprio, celulares simulados) | aceita |
| [0013](0013-encerramento-com-prazo.md) | Encerramento com prazo: fechar o app sempre funciona (helper finalizado se travar) | aceita |
| [0014](0014-fusos-horarios-timezone.md) | Fusos horários com o pacote `timezone` (base IANA embutida) | aceita |
| [0015](0015-metadados-momentos-miniaturas.md) | Metadados, data efetiva, momentos e miniaturas | aceita |
| [0016](0016-copia-segura.md) | Cópia segura: diário por item, recuperação pelo disco e o que pode ser apagado | aceita |
| [0017](0017-reorganizacao-e-desfazer.md) | Reorganização no mesmo disco, Desfazer e pastas vazias | aceita |
| [0018](0018-verificacao-de-integridade.md) | Verificação periódica de integridade: só leitura, leve, restauração pela cópia segura | aceita |
| [0019](0019-instalador-e-atualizacao.md) | Instalador (Inno Setup, por usuário), atualização que preserva o catálogo e desinstalação que pergunta | aceita |
| [0020](0020-aviso-de-versao-nova.md) | Aviso de versão nova: consulta diária ao GitHub, desligável, sem dados do usuário e sem instalar sozinho | aceita |
| [0021](0021-atualizar-agora.md) | "Atualizar agora": baixa o instalador da release oficial, confere o SHA-256, pergunta, fecha com segurança, instala e reabre | aceita |
| [0022](0022-pre-lancamentos.md) | Pré-lançamentos `1.3.0-beta.N`: versões SemVer, instalador com sufixo, app nunca oferece pré-lançamento | aceita |
| [0023](0023-fotos-parecidas.md) | Fotos parecidas: pHash + dHash das miniaturas em cache, níveis de confiança, só sugestões, nunca recodifica uma foto | aceita |
| [0024](0024-itens-agrupados.md) | Itens agrupados: RAW+JPEG e Live Photos como um item só, só no catálogo; cópia e reorganização levam o grupo todo | aceita |
| [0025](0025-google-takeout.md) | Google Takeout: datas e locais dos `.json` só no catálogo; zip extraído pela cópia segura; `media_metadata` refeita uma vez | aceita |
| [0026](0026-mapa.md) | Mapa: offline com contornos do Natural Earth embutidos; OpenStreetMap só com consentimento em Configurações; filtro por área | aceita |
| [0027](0027-limpar-repetidos.md) | Limpar repetidos: mesmo conteúdo no mesmo dispositivo, reconferido na hora, só para a Lixeira (helper recusa remoção definitiva); `operations` refeita na v11 | aceita |
| [0028](0028-backup-do-celular-e-perguntas.md) | Backup do celular em um assistente (reaproveita escaneamento, comparação e cópia segura; sessão retomável) e "Pergunte ao FotoAtlas" (base offline) | aceita |
| [0029](0029-backup-de-qualquer-origem.md) | Backup para um HD de qualquer origem (uma ou mais: celular, pasta do PC, HD, pendrive, cartão); origem nunca no mesmo lugar do destino; uma cópia por origem; fluxos genéricos por dispositivo | aceita |
| [0030](0030-saude-do-backup.md) | Saúde do backup: conteúdo contado em "lugares" (disco físico), marcação "Onde fica" (schema v12), nunca "tudo seguro" com pendência | proposta |
| [0031](0031-espelhar-para-outro-hd.md) | Copiar o que falta para outro HD: espelho que nunca apaga, pelo assistente de backup | proposta |
| [0032](0032-o-que-ja-posso-apagar.md) | "O que já posso apagar de…" e "E se eu apagar…?": só mostram e exportam; o app nunca apaga da origem | proposta |
| [0033](0033-lembretes-e-pastas-de-entrada.md) | Lembretes de backup e pastas de entrada: só leitura, só com o app aberto, nada copiado sozinho | proposta |
| [0034](0034-juntar-pastas-repetidas.md) | Pastas parecidas: achar é só leitura; juntar = mover os únicos pela reorganização + Limpar repetidos | proposta |
