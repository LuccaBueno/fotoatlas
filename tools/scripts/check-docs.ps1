# Confere os documentos .md do repositório:
# - salvos em UTF-8 com BOM (o Get-Content do Windows PowerShell 5.1 troca os
#   acentos de arquivos sem BOM);
# - sem caminhos no formato do cmd (%TEMP%, %APPDATA%) nem estilo Linux
#   (/c/dev/...): as instruções usam PowerShell e caminhos completos.
#   A especificação (docs/FOTOATLAS_SPEC.md) fica de fora da segunda regra;
# - sem o nome de uma pasta de usuário de verdade (C:\Users\<nome>\): o
#   repositório é público. No texto, %USERPROFILE%\...; num comando do
#   PowerShell, "$env:USERPROFILE\..." (o PowerShell não expande %VAR%, então
#   %USERPROFILE% num comando dentro de bloco de código também é recusado).
#   Modelos como C:\Users\<seu usuário>\ e C:\Users\… continuam valendo.
# Só lê. Uso: powershell -ExecutionPolicy Bypass -File tools\scripts\check-docs.ps1
$ErrorActionPreference = 'Stop'
$root = Resolve-Path (Join-Path $PSScriptRoot '..\..')
$problemas = @()
foreach ($rel in (git -C $root ls-files '*.md')) {
    $path = Join-Path $root $rel
    $bytes = [IO.File]::ReadAllBytes($path)
    if (-not ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF)) {
        $problemas += "${rel}: sem BOM (salve como UTF-8 com BOM)"
    }
    if ($rel -eq 'docs/FOTOATLAS_SPEC.md') { continue }
    $texto = [IO.File]::ReadAllText($path, [Text.Encoding]::UTF8)
    foreach ($proibido in @('%TEMP%', '%APPDATA%', '%LOCALAPPDATA%', '/c/dev', '/c/Users')) {
        if ($texto.Contains($proibido)) { $problemas += "${rel}: contém '$proibido' (use o caminho completo do Windows)" }
    }
    $codigo = $false
    $n = 0
    foreach ($linha in ($texto -split "`n")) {
        $n++
        if ($linha.TrimStart().StartsWith('```')) { $codigo = -not $codigo; continue }
        if ($linha -match '[A-Za-z]:\\Users\\(?![<…%]|Public\\)') {
            $problemas += "${rel}:${n}: pasta de usuário de verdade (use %USERPROFILE%\ no texto ou `"`$env:USERPROFILE\...`" no comando)"
        }
        if ($codigo -and -not $linha.TrimStart().StartsWith('#') -and $linha.Contains('%USERPROFILE%')) {
            $problemas += "${rel}:${n}: %USERPROFILE% num comando (o PowerShell não expande; use `"`$env:USERPROFILE\...`")"
        }
    }
}
if ($problemas.Count -gt 0) {
    $problemas | ForEach-Object { Write-Host $_ -ForegroundColor Red }
    exit 1
}
Write-Host 'Documentos .md: todos com BOM, caminhos no formato do Windows e sem pasta de usuário de verdade.'
