# Roda um comando de testes (dart test / flutter test) e, SÓ se algum teste
# estourar o prazo ("Test timed out"), escreve no log o uso da máquina no
# intervalo: CPU do antivírus do Windows (MsMpEng), CPU total, fila e ocupação
# do disco e memória livre, segundo a segundo, de 90 s antes do primeiro
# estouro até 10 s depois do último. Sem estouro, o log fica igual.
#
# Motivo: o travamento de ~40 s da CI na 1.4.0-beta.6 (run 47930957848) veio
# da máquina inteira lenta, não do FotoAtlas, e não se repetiu localmente;
# sem os números do intervalo não dá para dizer se foi o disco ou o antivírus
# (ADR 0007, atualização de 2026-12-08).
#
# Uso (CI): ./tools/scripts/test-probe.ps1 dart test -x perf --reporter expanded
# O código de saída é o do comando de testes. Só lê contadores do Windows.
if ($args.Count -eq 0) { Write-Error 'uso: test-probe.ps1 <comando> [argumentos...]'; exit 2 }
$comando = $args[0]
$argumentos = @($args | Select-Object -Skip 1)

$amostras = Join-Path ([IO.Path]::GetTempPath()) ("fotoatlas_sonda_" + [guid]::NewGuid().ToString('N') + '.csv')
$sonda = Start-Job -ArgumentList $amostras -ScriptBlock {
  param($saida)
  $contadores = @(
    '\Process(MsMpEng)\% Processor Time',
    '\Processor(_Total)\% Processor Time',
    '\PhysicalDisk(_Total)\Current Disk Queue Length',
    '\PhysicalDisk(_Total)\% Disk Time',
    '\Memory\Available MBytes'
  )
  while ($true) {
    $linha = @{ msmpeng = 'n/d'; cpu = 'n/d'; fila = 'n/d'; disco = 'n/d'; mem = 'n/d' }
    try {
      foreach ($s in (Get-Counter $contadores -ErrorAction SilentlyContinue).CounterSamples) {
        $v = [math]::Round($s.CookedValue)
        switch -Wildcard ($s.Path) {
          '*msmpeng*' { $linha.msmpeng = $v }
          '*processor(_total)*' { $linha.cpu = $v }
          '*disk queue length' { $linha.fila = $v }
          '*% disk time' { $linha.disco = $v }
          '*available mbytes' { $linha.mem = $v }
        }
      }
    } catch {}
    '{0:o};{1};{2};{3};{4};{5}' -f (Get-Date), $linha.msmpeng, $linha.cpu, $linha.fila, $linha.disco, $linha.mem |
      Out-File -Append -Encoding utf8 $saida
    Start-Sleep -Milliseconds 500
  }
}

$estouros = [Collections.Generic.List[datetime]]::new()
try {
  & $comando @argumentos 2>&1 | ForEach-Object {
    $l = "$_"
    if ($l.Contains('Test timed out')) { $estouros.Add((Get-Date)) }
    $l
  }
  $codigo = $LASTEXITCODE
} finally {
  Stop-Job $sonda -ErrorAction SilentlyContinue
  Remove-Job $sonda -Force -ErrorAction SilentlyContinue
}

if ($estouros.Count -gt 0) {
  $de = $estouros[0].AddSeconds(-90)
  $ate = $estouros[$estouros.Count - 1].AddSeconds(10)
  Write-Host ''
  Write-Host "=== $($estouros.Count) teste(s) estouraram o prazo. Uso da máquina de $($de.ToString('HH:mm:ss')) a $($ate.ToString('HH:mm:ss')) ==="
  Write-Host 'estouros: ' -NoNewline
  Write-Host (($estouros | ForEach-Object { $_.ToString('HH:mm:ss') }) -join ', ')
  Write-Host 'hora      antivírus(% de 1 núcleo)  CPU total %  fila do disco  disco ocupado %  memória livre MB'
  if (Test-Path -LiteralPath $amostras) {
    foreach ($a in (Get-Content -LiteralPath $amostras -Encoding utf8)) {
      $c = $a.Split(';')
      $t = [datetime]::Parse($c[0], $null, [Globalization.DateTimeStyles]::RoundtripKind)
      if ($t -ge $de -and $t -le $ate) {
        Write-Host ('{0}  {1,24}  {2,11}  {3,13}  {4,15}  {5,16}' -f $t.ToString('HH:mm:ss'), $c[1], $c[2], $c[3], $c[4], $c[5])
      }
    }
  } else {
    Write-Host '(sem amostras: a coleta não chegou a gravar)'
  }
  Write-Host '=== fim do uso da máquina ==='
}
Remove-Item -LiteralPath $amostras -ErrorAction SilentlyContinue
exit $codigo
