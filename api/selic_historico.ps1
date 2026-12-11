# Confere a Selic diária (série 11 do Banco Central) desde janeiro de 2026 (quando o casal começou) com o banco:
# grava os dias que faltam, troca os dias estimados pelo número real e tira os dias estimados que não têm Selic (feriados).
# Serve para o rendimento, a retrospectiva do ano e os outros investimentos. Só grava o que mudou.
# Roda neste computador porque o Banco Central recusa pedidos vindos da Cloudflare: lá, o servidor estima os dias
# novos com a Selic atual (coluna estimada = 1) até este script trazer os números reais.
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
    # o que já está guardado (a coluna estimada vem da migração 006, que o publicar.ps1 roda antes deste script)
    $saida = npx wrangler d1 execute fundo-do-casal $onde --json --command "SELECT data, taxa, estimada FROM selic WHERE data >= '$Desde' ORDER BY data" 2>$null | Out-String
    if ($LASTEXITCODE) { throw 'Não consegui ler o banco.' }
    $guardados = @{}
    foreach ($g in ($saida | ConvertFrom-Json)[0].results) { $guardados[$g.data] = $g }

    # o Banco Central entrega no máximo 10 anos por pedido: pede de 5 em 5 anos, até hoje
    $reais = [ordered]@{}
    $hoje = (Get-Date).Date
    $de = [datetime]::ParseExact($Desde, 'yyyy-MM-dd', $br)
    while ($de -le $hoje) {
        $fim = $de.AddYears(5).AddDays(-1)
        if ($fim -gt $hoje) { $fim = $hoje }
        $url = 'https://api.bcb.gov.br/dados/serie/bcdata.sgs.11/dados?formato=json&dataInicial=' + $de.ToString('dd/MM/yyyy', $br) + '&dataFinal=' + $fim.ToString('dd/MM/yyyy', $br)
        try { $lista = Invoke-RestMethod -Uri $url -Headers @{ Accept = 'application/json' } -TimeoutSec 90 -ErrorAction Stop }
        catch {
            # período sem nenhum dia útil (por exemplo, só o feriado de 1º de janeiro): o Banco Central responde 404 "Value(s) not found"
            $codigo = if ($_.Exception.Response) { [int]$_.Exception.Response.StatusCode } else { 0 }
            if ($codigo -eq 404 -and "$($_.ErrorDetails.Message)" -match 'not found') { $lista = @() } else { throw }
        }
        foreach ($x in $lista) {
            $p = "$($x.data)".Split('/')
            $taxa = [double]::Parse("$($x.valor)", $br)
            if ($p.Count -eq 3 -and $taxa -gt 0 -and $taxa -lt 1) { $reais["$($p[2])-$($p[1])-$($p[0])"] = $taxa }
        }
        $de = $fim.AddDays(1)
    }
    if (-not $reais.Count) { Write-Host 'O Banco Central não devolveu nenhum dia.'; return }
    $ultimoReal = @($reais.Keys)[-1]

    # 1) dia que falta, estimado ou com outra taxa: fica com o número do Banco Central
    $gravar = New-Object System.Collections.Generic.List[string]
    $trocados = 0
    foreach ($d in $reais.Keys) {
        $g = $guardados[$d]
        if ($g -and [int]$g.estimada -eq 0 -and [Math]::Abs([double]$g.taxa - $reais[$d]) -lt 1e-9) { continue }
        if ($g) { $trocados++ }
        $gravar.Add("('$d', $($reais[$d].ToString($br)), 0)")
    }
    # 2) dia estimado que o Banco Central não tem (feriado): sai da conta
    $apagar = @($guardados.Keys | Where-Object { $_ -le $ultimoReal -and -not $reais.Contains($_) -and [int]$guardados[$_].estimada -eq 1 } | Sort-Object)
    # 3) dia depois do último publicado pelo Banco Central ainda é estimativa: fica marcado, para a próxima vez trocar
    $marcar = @($guardados.Keys | Where-Object { $_ -gt $ultimoReal -and [int]$guardados[$_].estimada -eq 0 } | Sort-Object)
    if (-not ($gravar.Count + $apagar.Count + $marcar.Count)) { Write-Host 'A Selic já está igual à do Banco Central.' -ForegroundColor Green; return }

    # grava em blocos de 200 dias
    $sql = New-Object System.Text.StringBuilder
    for ($i = 0; $i -lt $gravar.Count; $i += 200) {
        $bloco = $gravar.GetRange($i, [Math]::Min(200, $gravar.Count - $i))
        [void]$sql.AppendLine('INSERT OR REPLACE INTO selic (data, taxa, estimada) VALUES ' + ($bloco -join ', ') + ';')
    }
    if ($apagar.Count) { [void]$sql.AppendLine("DELETE FROM selic WHERE estimada = 1 AND data IN ('" + ($apagar -join "', '") + "');") }
    if ($marcar.Count) { [void]$sql.AppendLine("UPDATE selic SET estimada = 1 WHERE data IN ('" + ($marcar -join "', '") + "');") }
    $arquivo = Join-Path $env:TEMP 'fundo_selic_historico.sql'
    [IO.File]::WriteAllText($arquivo, $sql.ToString(), (New-Object Text.UTF8Encoding $false))
    npx wrangler d1 execute fundo-do-casal $onde "--file=$arquivo" 2>$null | Out-Null
    $falhou = $LASTEXITCODE
    Remove-Item $arquivo -ErrorAction SilentlyContinue
    if ($falhou) { throw 'Não consegui gravar a Selic.' }
    $ate = [datetime]::ParseExact($ultimoReal, 'yyyy-MM-dd', $br).ToString('dd/MM/yyyy', $br)
    Write-Host "Selic conferida com o Banco Central até ${ate}: $($gravar.Count - $trocados) dias novos, $trocados trocados pelo número real, $($apagar.Count) feriados tirados, $($marcar.Count) ainda estimados." -ForegroundColor Green
}
finally { Pop-Location }
