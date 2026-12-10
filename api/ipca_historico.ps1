# Traz o IPCA mensal do IBGE (inflação) para o banco, para o app comparar o rendimento com a inflação.
# O servidor também busca sozinho todo dia; este script é a reserva, caso o IBGE recuse pedidos vindos da Cloudflare.
# Só número público do IBGE: nenhum dado do casal sai daqui.
#
# Uso:   powershell -ExecutionPolicy Bypass -File .\api\ipca_historico.ps1            (banco do computador, para testes)
#        powershell -ExecutionPolicy Bypass -File .\api\ipca_historico.ps1 -Remoto    (banco do servidor)

param([switch]$Remoto)
$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
$onde = if ($Remoto) { '--remote' } else { '--local' }
$br = [Globalization.CultureInfo]::InvariantCulture

# tabela 1737 do IBGE, variável 63 = variação do IPCA no mês (%), últimos 24 meses
$url = 'https://servicodados.ibge.gov.br/api/v3/agregados/1737/periodos/-24/variaveis/63?localidades=N1%5Ball%5D'
$resp = Invoke-RestMethod -Uri $url -Headers @{ Accept = 'application/json' } -TimeoutSec 60 -ErrorAction Stop
$serie = $resp[0].resultados[0].series[0].serie
$linhas = New-Object System.Collections.Generic.List[string]
foreach ($p in $serie.PSObject.Properties) {
    $v = 0.0
    if ($p.Name -match '^\d{6}$' -and [double]::TryParse("$($p.Value)", [Globalization.NumberStyles]::Float, $br, [ref]$v) -and [math]::Abs($v) -lt 50) {
        $linhas.Add("('$($p.Name.Substring(0, 4))-$($p.Name.Substring(4, 2))', $($v.ToString($br)))")
    }
}
if (-not $linhas.Count) { Write-Host 'O IBGE não devolveu meses.'; return }

Push-Location $PSScriptRoot
# o wrangler escreve avisos normais na saída de erro; quem decide se falhou é o código de saída
$ErrorActionPreference = 'Continue'
try {
    $sql = 'INSERT OR REPLACE INTO ipca (mes, variacao) VALUES ' + ($linhas -join ', ') + ';'
    npx wrangler d1 execute fundo-do-casal $onde --command $sql 2>$null | Out-Null
    if ($LASTEXITCODE) { throw 'Não consegui gravar o IPCA no banco.' }
    Write-Host "IPCA: $($linhas.Count) meses gravados." -ForegroundColor Green
}
finally { Pop-Location; $ErrorActionPreference = 'Stop' }
