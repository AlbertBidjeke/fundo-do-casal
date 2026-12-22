# Publica uma nova versão do app "Fundo do Casal" no GitHub.
# O app no celular encontra a versão nova sozinho e oferece o botão "Atualizar agora".
#
# Uso:   .\publicar.ps1 "O que mudou nesta versão"
#        .\publicar.ps1 "Texto" -Versao 2.0.0     (para escolher o número; sem isso, sobe 1 no último número)
#        .\publicar.ps1 "Texto" -SoServidor        (só atualiza o servidor, sem APK novo)

param(
    [Parameter(Mandatory = $true)][string]$Novidades,
    [string]$Versao,
    [switch]$SoServidor
)
$ErrorActionPreference = 'Stop'
$app = Join-Path $PSScriptRoot 'app'
$api = Join-Path $PSScriptRoot 'api'

# 1) Servidor (Cloudflare Worker): sempre publica junto, para app e servidor andarem juntos
Push-Location $api
# o wrangler escreve avisos normais na saída de erro; quem decide se falhou é o código de saída
$ErrorActionPreference = 'Continue'
try {
    npx wrangler d1 execute fundo-do-casal --remote --file=schema.sql 2>$null | Out-Null
    if ($LASTEXITCODE) { throw 'Não consegui atualizar o banco do servidor.' }
    # migrações: cada uma roda só se a coluna ainda faltar (bancos antigos)
    $migracoes = @(
        @('metas', 'moeda', '002_moeda_metas.sql'), @('metas', 'orcamento', '003_orcamento_metas.sql'),
        @('metas', 'ida', '004_ida_metas.sql'), @('metas', 'plano_moeda', '005_plano_moeda.sql'),
        @('selic', 'estimada', '006_selic_estimada.sql'), @('metas', 'ipca_desde', '007_ipca_metas.sql'),
        @('metas', 'pausa', '008_pausa_metas.sql'), @('cartelas', 'tipo', '009_tipo_cartelas.sql'),
        @('pessoas', 'cor', '010_cor_pessoas.sql'), @('metas', 'secreta', '011_secreta_metas.sql'),
        @('metas', 'revelada_em', '012_revelada_metas.sql'), @('desejos', 'preco_em', '013_preco_desejos.sql'),
        @('desejos', 'preco_anterior_centavos', '014_preco_anterior.sql'), @('desejos', 'preco_anterior_em', '015_preco_anterior_em.sql'))
    $colunas = @{}
    foreach ($mig in $migracoes) {
        if (-not $colunas.ContainsKey($mig[0])) {
            $colunas[$mig[0]] = npx wrangler d1 execute fundo-do-casal --remote --json --command "SELECT name FROM pragma_table_info('$($mig[0])')" 2>$null | Out-String
            if ($LASTEXITCODE) { throw 'Não consegui ler o banco do servidor.' }
        }
        if ($colunas[$mig[0]] -notmatch ('"' + $mig[1] + '"')) {
            npx wrangler d1 execute fundo-do-casal --remote --file=migracoes/$($mig[2]) 2>$null | Out-Null
            if ($LASTEXITCODE) { throw "Não consegui migrar o banco do servidor ($($mig[2]))." }
        }
    }
    # Selic desde janeiro de 2026, conferida com o Banco Central: grava o que faltar e troca os dias que o servidor estimou
    # pelos números reais (o Banco Central recusa a Cloudflare). Se falhar, publica assim mesmo.
    try { & (Join-Path $api 'selic_historico.ps1') -Remoto } catch { Write-Warning "O histórico da Selic ficou para depois: $_" }
    # inflação (IPCA do IBGE): o servidor também busca sozinho; aqui garante os meses caso o IBGE recuse a Cloudflare
    try { & (Join-Path $api 'ipca_historico.ps1') -Remoto } catch { Write-Warning "O IPCA ficou para depois: $_" }
    npx wrangler deploy 2>$null
    if ($LASTEXITCODE) { throw 'Não consegui publicar o servidor.' }
}
finally { Pop-Location; $ErrorActionPreference = 'Stop' }
if ($SoServidor) { Write-Host 'Servidor atualizado.' -ForegroundColor Green; return }

if (-not (Get-Command gh -ErrorAction SilentlyContinue)) {
    throw 'Falta o GitHub CLI. Instale com:  winget install --id GitHub.cli   e depois rode:  gh auth login'
}
$repo = (Select-String -Path (Join-Path $app 'lib\config.dart') -Pattern "updateRepo = '([^']+)'").Matches[0].Groups[1].Value

# 2) Número da versão (pubspec.yaml): sobe sozinho, para nunca esquecer
$pubspec = Join-Path $app 'pubspec.yaml'
$m = (Select-String -Path $pubspec -Pattern '^version:\s*(\d+)\.(\d+)\.(\d+)\+(\d+)').Matches[0].Groups
$build = [int]$m[4].Value + 1
if (-not $Versao) { $Versao = "$($m[1].Value).$($m[2].Value).$([int]$m[3].Value + 1)" }
$linhas = (Get-Content $pubspec -Encoding utf8) -replace '^version:.*', "version: $Versao+$build"
[IO.File]::WriteAllLines($pubspec, $linhas, (New-Object Text.UTF8Encoding $false))  # sem BOM: o Flutter exige
Write-Host "Versão $Versao (build $build)" -ForegroundColor Yellow

# 3) Gera os APKs (sempre neste computador: a assinatura precisa ser a mesma)
Push-Location $app
try { flutter build apk --release --split-per-abi; if ($LASTEXITCODE) { throw 'O build falhou.' } }
finally { Pop-Location }

$out = Join-Path $app 'build\app\outputs\flutter-apk'
Copy-Item (Join-Path $out 'app-arm64-v8a-release.apk') (Join-Path $out 'FundoDoCasal-arm64.apk') -Force
Copy-Item (Join-Path $out 'app-armeabi-v7a-release.apk') (Join-Path $out 'FundoDoCasal-armv7.apk') -Force
Copy-Item (Join-Path $out 'FundoDoCasal-arm64.apk') (Join-Path $PSScriptRoot 'FundoDoCasal.apk') -Force

# 4) Guarda o código e publica a versão
# (o git escreve avisos inofensivos na saída de erro; não devem parar o script)
$ErrorActionPreference = 'Continue'
Push-Location $PSScriptRoot
try {
    # só o que é do projeto: o repositório é público, então extratos, planilhas e outros arquivos soltos na pasta nunca entram
    git add -A -- app api publicar.ps1 convite.ps1 .gitignore COMO-CONFIGURAR.md
    if ($LASTEXITCODE) { throw 'Não consegui preparar o código para o GitHub.' }
    git commit -m "Versão ${Versao}: $Novidades" -m "Co-Authored-By: Claude Opus 5.6 <noreply@anthropic.com>" | Out-Null
    git push
    gh release create "v$Versao" (Join-Path $out 'FundoDoCasal-arm64.apk') (Join-Path $out 'FundoDoCasal-armv7.apk') `
        --repo $repo --title "Versão $Versao" --notes $Novidades
    if ($LASTEXITCODE) { throw 'Não consegui publicar no GitHub.' }
}
finally { Pop-Location }

Write-Host "Publicado! O app vai oferecer a versão $Versao na próxima vez que for aberto." -ForegroundColor Green
