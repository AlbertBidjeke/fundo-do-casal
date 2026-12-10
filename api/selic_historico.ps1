# Traz o histórico da Selic diária (série 11 do Banco Central) desde janeiro de 2026 (quando o casal começou) para o banco.
# Serve para a retrospectiva do ano e para os outros investimentos. Só baixa os dias que ainda faltam.
# Roda neste computador porque o Banco Central recusa pedidos vindos da Cloudflare.
#
# Uso:   powershell -ExecutionPolicy Bypass -File .\api\selic_historico.ps1            (banco do computador, para testes)
#        powershell -ExecutionPolicy Bypass -File .\api\selic_historico.ps1 -Remoto    (banco do servidor)

param([switch]$Remoto, [string]$Desde = '2026-01-01')
$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
$onde = if ($Remoto) { '--remote' } else { '--local' }
$br = [Globalization.CultureInfo]::InvariantCulture

Push-Location $PSScriptRoot
# o wrangler escreve avisos normais na saída de erro; quem decide se falhou é o código de saída
$ErrorActionPreference = 'Continue'
try {
    $saida = npx wrangler d1 execute fundo-do-casal $onde --json --command "SELECT MIN(data) AS d FROM selic" 2>$null | Out-String
    if ($LASTEXITCODE) { throw 'Não consegui ler o banco.' }
    $primeira = ($saida | ConvertFrom-Json)[0].results[0].d
    $ate = if ($primeira) { [datetime]::ParseExact($primeira, 'yyyy-MM-dd', $br).AddDays(-1) } else { (Get-Date).Date }
    $inicio = [datetime]::ParseExact($Desde, 'yyyy-MM-dd', $br)
    if ($ate -lt $inicio) { Write-Host 'O histórico da Selic já está completo.' -ForegroundColor Green; return }

    # o Banco Central entrega no máximo 10 anos por pedido: pede de 5 em 5 anos
    $linhas = New-Object System.Collections.Generic.List[string]
    $de = $inicio
    while ($de -le $ate) {
        $fim = $de.AddYears(5).AddDays(-1)
        if ($fim -gt $ate) { $fim = $ate }
        $url = 'https://api.bcb.gov.br/dados/serie/bcdata.sgs.11/dados?formato=json&dataInicial=' + $de.ToString('dd/MM/yyyy', $br) + '&dataFinal=' + $fim.ToString('dd/MM/yyyy', $br)
        $lista = Invoke-RestMethod -Uri $url -Headers @{ Accept = 'application/json' } -TimeoutSec 90 -ErrorAction Stop
        foreach ($x in $lista) {
            $p = "$($x.data)".Split('/')
            $taxa = [double]::Parse("$($x.valor)", $br)
            if ($p.Count -eq 3 -and $taxa -gt 0 -and $taxa -lt 1) { $linhas.Add("('$($p[2])-$($p[1])-$($p[0])', $($taxa.ToString($br)))") }
        }
        $de = $fim.AddDays(1)
    }
    if (-not $linhas.Count) { Write-Host 'O Banco Central não devolveu dias novos.'; return }

    # grava em blocos de 200 dias (INSERT OR IGNORE: nunca troca um dia que já existe)
    $sql = New-Object System.Text.StringBuilder
    for ($i = 0; $i -lt $linhas.Count; $i += 200) {
        $bloco = $linhas.GetRange($i, [Math]::Min(200, $linhas.Count - $i))
        [void]$sql.AppendLine('INSERT OR IGNORE INTO selic (data, taxa) VALUES ' + ($bloco -join ', ') + ';')
    }
    $arquivo = Join-Path $env:TEMP 'fundo_selic_historico.sql'
    [IO.File]::WriteAllText($arquivo, $sql.ToString(), (New-Object Text.UTF8Encoding $false))
    npx wrangler d1 execute fundo-do-casal $onde "--file=$arquivo" 2>$null | Out-Null
    $falhou = $LASTEXITCODE
    Remove-Item $arquivo -ErrorAction SilentlyContinue
    if ($falhou) { throw 'Não consegui gravar o histórico da Selic.' }
    Write-Host "Selic: $($linhas.Count) dias gravados ($($inicio.ToString('dd/MM/yyyy', $br)) a $($ate.ToString('dd/MM/yyyy', $br)))." -ForegroundColor Green
}
finally { Pop-Location }
