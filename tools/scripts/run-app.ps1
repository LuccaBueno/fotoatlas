# Compila o helper e abre o app em modo de desenvolvimento.
# Uso: powershell -ExecutionPolicy Bypass -File tools\scripts\run-app.ps1 [-Demo] [-CelularSimulado] [-ManterDemo] [-DemoPersistente]
#   -Demo: usa um catálogo temporário (não toca no catálogo real em %APPDATA%).
#     Tudo é descartado ao fechar; o app mostra uma faixa avisando.
#   -CelularSimulado: catálogo temporário + celulares simulados (Pixel e iPhone)
#     e uma pasta "HD" com parte das fotos, para testar a Fase 3 sem celular.
#     Nenhum celular real é lido nesse modo.
#   -ManterDemo: não apaga as pastas temporárias ao fechar o app (para inspecionar;
#     a próxima abertura usa outra pasta, então nada continua de onde parou).
#   -DemoPersistente: usa sempre a mesma pasta, %TEMP%\fotoatlas_demo_persistente,
#     e não a apaga ao fechar: serve para testar a retomada de verdade (fechar no
#     meio de um scan ou conferência e abrir de novo). Combina com -CelularSimulado
#     (os celulares simulados e o "HD" são gerados uma vez, na mesma pasta; o Pixel
#     lê devagar, 3 s por arquivo, para dar tempo de fechar no meio da conferência).
#     Para começar do zero: tools\scripts\clean-temp.ps1 (com o app fechado).
#     Também gera, uma vez, a pasta "HD bagunçado" (fotos sintéticas espalhadas)
#     para testar "Reorganizar…" (Fase 6), e a pasta "Integridade" ("HD fotos" e
#     "HD cópia", com as mesmas fotos) para testar a verificação de integridade
#     (Fase 7; o dano no disco é simulado com tools\scripts\demo-danificar.ps1),
#     a pasta "Fotos parecidas" (cenas sintéticas e variações; Fase 9) e a pasta
#     "Fotos agrupadas" (RAW+JPEG e Live Photos sintéticos; Fase 9) e a pasta
#     "Google Takeout" (pasta extraída e zips sintéticos; Fase 9) e a pasta
#     "Viagens (mapa)" (fotos sintéticas com local no EXIF; Fase 9) e a pasta
#     "Repetidos" (a mesma foto sintética em vários lugares; Fase 9) e a pasta
#     "Saúde do backup" (as mesmas fotos no PC, num HD e numa pasta de nuvem; Fase 10) e a pasta
#     "Pastas parecidas" (duas pastas quase iguais, para juntar; Fase 10).
# As pastas temporárias (%TEMP%\fotoatlas_*) de -Demo/-CelularSimulado são
# apagadas quando o app fecha.
param([switch]$Demo, [switch]$CelularSimulado, [switch]$ManterDemo, [switch]$DemoPersistente)

$ErrorActionPreference = 'Stop'
$root = Resolve-Path (Join-Path $PSScriptRoot '..\..')
$temporarias = @()

function Remove-Temporaria([string]$path) {
    # Só pastas do próprio script em %TEMP%. O helper sai sozinho quando o app
    # fecha (vigia do processo pai) e pode segurar arquivos por instantes.
    $temp = [IO.Path]::GetFullPath($env:TEMP).TrimEnd('\') + '\'
    $full = [IO.Path]::GetFullPath($path)
    if (-not $full.StartsWith($temp, [StringComparison]::OrdinalIgnoreCase) -or -not (Split-Path $full -Leaf).StartsWith('fotoatlas_')) {
        throw "Recusado: $full não é uma pasta temporária do FotoAtlas."
    }
    for ($i = 0; $i -lt 50 -and (Test-Path -LiteralPath $full); $i++) {
        try { Remove-Item -LiteralPath $full -Recurse -Force -ErrorAction Stop } catch { Start-Sleep -Milliseconds 200 }
    }
    if (Test-Path -LiteralPath $full) { Write-Warning "Não deu para apagar $full (ainda em uso). Rode tools\scripts\clean-temp.ps1 depois." }
}

function New-CelularSimulado([string]$out, [switch]$Silencioso, [int]$LeituraLentaMs = 0) {
    Push-Location (Join-Path $root 'tools\fixtures')
    try {
        dart pub get | Out-Null
        $genArgs = @('run', 'bin/gen_phone_demo.dart', '--out', $out)
        if ($LeituraLentaMs -gt 0) { $genArgs += @('--leitura-lenta', $LeituraLentaMs) }
        if ($Silencioso) { dart @genArgs | Out-Null } else { dart @genArgs }
        if ($LASTEXITCODE -ne 0) { throw 'falha ao gerar os celulares simulados' }
    } finally { Pop-Location }
}

if ($DemoPersistente -and ($Demo -or $ManterDemo)) {
    throw '-DemoPersistente já é uma demonstração mantida: não combine com -Demo nem -ManterDemo.'
}

Push-Location (Join-Path $root 'native\fotoatlas_helper')
try { dotnet build -nologo -v quiet; if ($LASTEXITCODE -ne 0) { throw 'build do helper falhou' } } finally { Pop-Location }

try {
    if ($DemoPersistente) {
        $pasta = Join-Path $env:TEMP 'fotoatlas_demo_persistente'
        $env:FOTOATLAS_HOME = Join-Path $pasta 'catalogo'
        $env:FOTOATLAS_DEMO = 'persistente'
        Write-Host "Demonstração mantida entre aberturas: $pasta"
        Write-Host "Para começar do zero, feche o app e rode: powershell -ExecutionPolicy Bypass -File $(Join-Path $root 'tools\scripts\clean-temp.ps1')"
        # Fase 6: HD bagunçado sintético para testar "Reorganizar…" (gerado uma vez).
        $baguncado = Join-Path $pasta 'HD bagunçado'
        if (-not (Test-Path -LiteralPath $baguncado)) {
            $gerando = Join-Path $pasta 'hd_baguncado_gerando'
            if (Test-Path -LiteralPath $gerando) { Remove-Item -LiteralPath $gerando -Recurse -Force }
            Push-Location (Join-Path $root 'tools\fixtures')
            try {
                dart pub get | Out-Null
                dart run bin/gen_reorg_demo.dart --out $gerando | Out-Null
                if ($LASTEXITCODE -ne 0) { throw 'falha ao gerar o HD bagunçado' }
            } finally { Pop-Location }
            Rename-Item -LiteralPath $gerando -NewName 'HD bagunçado'
        }
        Write-Host "HD bagunçado para reorganizar (cadastre como pasta): $baguncado"
        # Fase 7: "HD fotos" e "HD cópia" (mesmas fotos) para testar a verificação de integridade.
        $integridade = Join-Path $pasta 'Integridade'
        if (-not (Test-Path -LiteralPath $integridade)) {
            $gerando = Join-Path $pasta 'integridade_gerando'
            if (Test-Path -LiteralPath $gerando) { Remove-Item -LiteralPath $gerando -Recurse -Force }
            Push-Location (Join-Path $root 'tools\fixtures')
            try {
                dart pub get | Out-Null
                dart run bin/gen_integrity_demo.dart --out $gerando | Out-Null
                if ($LASTEXITCODE -ne 0) { throw 'falha ao gerar a demonstração de integridade' }
            } finally { Pop-Location }
            Rename-Item -LiteralPath $gerando -NewName 'Integridade'
        }
        Write-Host "Verificação de integridade (cadastre as duas como pasta): $(Join-Path $integridade 'HD fotos') e $(Join-Path $integridade 'HD cópia')"
        Write-Host 'Para simular um dano no disco: tools\scripts\demo-danificar.ps1 (só mexe na pasta da demonstração).'
        # Fase 9: "Fotos parecidas" (cenas sintéticas e variações) para a tela Parecidas.
        $parecidas = Join-Path $pasta 'Fotos parecidas'
        if (-not (Test-Path -LiteralPath $parecidas)) {
            $gerando = Join-Path $pasta 'parecidas_gerando'
            if (Test-Path -LiteralPath $gerando) { Remove-Item -LiteralPath $gerando -Recurse -Force }
            Push-Location (Join-Path $root 'tools\fixtures')
            try {
                dart pub get | Out-Null
                dart run bin/gen_similar_demo.dart --out $gerando | Out-Null
                if ($LASTEXITCODE -ne 0) { throw 'falha ao gerar a demonstração de fotos parecidas' }
            } finally { Pop-Location }
            Rename-Item -LiteralPath $gerando -NewName 'Fotos parecidas'
        }
        Write-Host "Fotos parecidas (cadastre como pasta): $parecidas"
        # Fase 9: "Fotos agrupadas" (RAW+JPEG e Live Photos sintéticos) para os itens agrupados.
        $agrupadas = Join-Path $pasta 'Fotos agrupadas'
        if (-not (Test-Path -LiteralPath $agrupadas)) {
            $gerando = Join-Path $pasta 'agrupadas_gerando'
            if (Test-Path -LiteralPath $gerando) { Remove-Item -LiteralPath $gerando -Recurse -Force }
            Push-Location (Join-Path $root 'tools\fixtures')
            try {
                dart pub get | Out-Null
                dart run bin/gen_items_demo.dart --out $gerando | Out-Null
                if ($LASTEXITCODE -ne 0) { throw 'falha ao gerar a demonstração de fotos agrupadas' }
            } finally { Pop-Location }
            Rename-Item -LiteralPath $gerando -NewName 'Fotos agrupadas'
        }
        Write-Host "Fotos agrupadas (cadastre como pasta): $agrupadas"
        # Fase 9: "Google Takeout" (pasta extraída e dois zips sintéticos).
        $takeout = Join-Path $pasta 'Google Takeout'
        if (-not (Test-Path -LiteralPath $takeout)) {
            $gerando = Join-Path $pasta 'takeout_gerando'
            if (Test-Path -LiteralPath $gerando) { Remove-Item -LiteralPath $gerando -Recurse -Force }
            Push-Location (Join-Path $root 'tools\fixtures')
            try {
                dart pub get | Out-Null
                dart run bin/gen_takeout_demo.dart --out $gerando | Out-Null
                if ($LASTEXITCODE -ne 0) { throw 'falha ao gerar a demonstração do Google Takeout' }
            } finally { Pop-Location }
            Rename-Item -LiteralPath $gerando -NewName 'Google Takeout'
        }
        Write-Host "Google Takeout (cadastre as duas como pasta): $(Join-Path $takeout 'Pasta') e $(Join-Path $takeout 'Zips')"
        # Fase 9: "Viagens (mapa)" (fotos sintéticas com local no EXIF) para o mapa.
        $viagens = Join-Path $pasta 'Viagens (mapa)'
        if (-not (Test-Path -LiteralPath $viagens)) {
            $gerando = Join-Path $pasta 'mapa_gerando'
            if (Test-Path -LiteralPath $gerando) { Remove-Item -LiteralPath $gerando -Recurse -Force }
            Push-Location (Join-Path $root 'tools\fixtures')
            try {
                dart pub get | Out-Null
                dart run bin/gen_map_demo.dart --out $gerando | Out-Null
                if ($LASTEXITCODE -ne 0) { throw 'falha ao gerar a demonstração do mapa' }
            } finally { Pop-Location }
            Rename-Item -LiteralPath $gerando -NewName 'Viagens (mapa)'
        }
        Write-Host "Viagens (mapa) (cadastre como pasta): $viagens"
        # Fase 9: "Repetidos" (a mesma foto em vários lugares) para o "Limpar repetidos".
        $repetidos = Join-Path $pasta 'Repetidos'
        if (-not (Test-Path -LiteralPath $repetidos)) {
            $gerando = Join-Path $pasta 'repetidos_gerando'
            if (Test-Path -LiteralPath $gerando) { Remove-Item -LiteralPath $gerando -Recurse -Force }
            Push-Location (Join-Path $root 'tools\fixtures')
            try {
                dart pub get | Out-Null
                dart run bin/gen_dedupe_demo.dart --out $gerando | Out-Null
                if ($LASTEXITCODE -ne 0) { throw 'falha ao gerar a demonstração dos repetidos' }
            } finally { Pop-Location }
            Rename-Item -LiteralPath $gerando -NewName 'Repetidos'
        }
        Write-Host "Repetidos (cadastre como pasta): $repetidos"
        # Fase 10: "Saúde do backup" (as mesmas fotos no PC, num HD de backup e numa pasta de nuvem).
        $saude = Join-Path $pasta 'Saúde do backup'
        if (-not (Test-Path -LiteralPath $saude)) {
            $gerando = Join-Path $pasta 'saude_gerando'
            if (Test-Path -LiteralPath $gerando) { Remove-Item -LiteralPath $gerando -Recurse -Force }
            Push-Location (Join-Path $root 'tools\fixtures')
            try {
                dart pub get | Out-Null
                dart run bin/gen_health_demo.dart --out $gerando | Out-Null
                if ($LASTEXITCODE -ne 0) { throw 'falha ao gerar a demonstração da saúde do backup' }
            } finally { Pop-Location }
            Rename-Item -LiteralPath $gerando -NewName 'Saúde do backup'
        }
        Write-Host "Saúde do backup (cadastre as três como pasta): $(Join-Path $saude 'PC\Fotos'), $(Join-Path $saude 'HD de backup') e $(Join-Path $saude 'OneDrive')"
        # Fase 10: "Pastas parecidas" (duas pastas quase iguais) para juntar pastas.
        $juntar = Join-Path $pasta 'Pastas parecidas'
        if (-not (Test-Path -LiteralPath $juntar)) {
            $gerando = Join-Path $pasta 'juntar_gerando'
            if (Test-Path -LiteralPath $gerando) { Remove-Item -LiteralPath $gerando -Recurse -Force }
            Push-Location (Join-Path $root 'tools\fixtures')
            try {
                dart pub get | Out-Null
                dart run bin/gen_merge_demo.dart --out $gerando | Out-Null
                if ($LASTEXITCODE -ne 0) { throw 'falha ao gerar a demonstração das pastas parecidas' }
            } finally { Pop-Location }
            Rename-Item -LiteralPath $gerando -NewName 'Pastas parecidas'
        }
        Write-Host "Pastas parecidas (cadastre como pasta): $juntar"        if ($CelularSimulado) {
            $celular = Join-Path $pasta 'celular'
            if (-not (Test-Path -LiteralPath $celular)) {
                # Gera ao lado e só então renomeia: geração interrompida não
                # deixa uma pasta pela metade que seria reaproveitada depois.
                $gerando = Join-Path $pasta 'celular_gerando'
                if (Test-Path -LiteralPath $gerando) { Remove-Item -LiteralPath $gerando -Recurse -Force }
                New-CelularSimulado $gerando -Silencioso -LeituraLentaMs 3000
                Rename-Item -LiteralPath $gerando -NewName 'celular'
            } else {
                Write-Host "Celulares simulados já gerados: $celular"
            }
            $env:FOTOATLAS_FAKE_DEVICES = Join-Path $celular 'celulares'
            Write-Host "HD de backup (cadastre como pasta): $(Join-Path $celular 'HD')"
            Write-Host "Câmera com o relógio 1 h adiantado (cadastre como pasta): $(Join-Path $celular 'Câmera')"
            Write-Host 'Esperado (Pixel × HD): faltam 3 · nos dois 3 · só em B 1'
            Write-Host 'O Pixel simulado lê devagar (3 s por arquivo): dá tempo de fechar no meio da conferência ou da cópia.'
            Write-Host "Desplugar o Pixel no meio da cópia: renomeie $(Join-Path $celular 'celulares\pixel.json') para pixel.json.off"
        }
    } elseif ($Demo -or $CelularSimulado) {
        $env:FOTOATLAS_HOME = Join-Path $env:TEMP ('fotoatlas_demo_' + [guid]::NewGuid().ToString('N').Substring(0, 8))
        $env:FOTOATLAS_DEMO = 'descartavel'
        $temporarias += $env:FOTOATLAS_HOME
        Write-Host "Catálogo de demonstração: $env:FOTOATLAS_HOME"
        if ($CelularSimulado) {
            $out = Join-Path $env:TEMP ('fotoatlas_celular_' + [guid]::NewGuid().ToString('N').Substring(0, 8))
            $temporarias += $out
            New-CelularSimulado $out
            $env:FOTOATLAS_FAKE_DEVICES = Join-Path $out 'celulares'
        }
    }

    Push-Location (Join-Path $root 'app')
    try { flutter run -d windows } finally { Pop-Location }
} finally {
    Remove-Item Env:FOTOATLAS_HOME, Env:FOTOATLAS_FAKE_DEVICES, Env:FOTOATLAS_DEMO -ErrorAction SilentlyContinue
    if ($ManterDemo) {
        if ($temporarias) { Write-Host "Mantidas: $($temporarias -join ', ')" }
    } else {
        foreach ($t in $temporarias) { Remove-Temporaria $t }
    }
}
