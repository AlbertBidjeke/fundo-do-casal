# Gera um código de convite para entrar no Fundo do Casal num celular.
# O código serve uma vez só e vence em 48 horas.
#
# Uso:   .\convite.ps1 Albert            (primeira vez ou celular novo do Albert)
#        .\convite.ps1 Ana
#        .\convite.ps1 Albert -Local     (servidor de teste neste computador)
#
# Celular novo, perdido ou trocado: gere outro convite para a mesma pessoa.
# Os dados continuam os mesmos; só muda o aparelho.

param(
    [Parameter(Mandatory = $true)][string]$Nome,
    [switch]$Local
)
$ErrorActionPreference = 'Stop'

# Identificador interno: o nome sem acentos, em minúsculas ("Ana Júlia" -> "anajulia")
$id = ($Nome.Normalize([Text.NormalizationForm]::FormD) -replace '\p{Mn}', '').ToLower() -replace '[^a-z0-9]', ''
if (-not $id) { throw 'Use um nome com letras.' }
$nomeSql = $Nome.Trim().Replace("'", "''")

# Código aleatório de 8 letras/números, sem os que se confundem (0/O, 1/I/L)
$letras = [char[]]'ABCDEFGHJKMNPQRSTUVWXYZ23456789'
$bytes = New-Object byte[] 8
[Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($bytes)
$codigo = -join ($bytes | ForEach-Object { $letras[$_ % $letras.Length] })

# O banco guarda só o resumo do código, nunca o código
$sha = [Security.Cryptography.SHA256]::Create()
$hash = -join ($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($codigo)) | ForEach-Object { $_.ToString('x2') })

$sql = "INSERT INTO pessoas (email, nome) VALUES ('$id', '$nomeSql') ON CONFLICT(email) DO NOTHING; " +
       "INSERT INTO convites (codigo_hash, pessoa_id, expira_em) SELECT '$hash', id, datetime('now', '+2 days') FROM pessoas WHERE email = '$id';"

Push-Location (Join-Path $PSScriptRoot 'api')
try {
    $onde = if ($Local) { '--local' } else { '--remote' }
    npx wrangler d1 execute fundo-do-casal $onde --command $sql | Out-Null
    if ($LASTEXITCODE) { throw 'Não consegui gravar o convite no servidor.' }
}
finally { Pop-Location }

$mostrar = $codigo.Substring(0, 4) + '-' + $codigo.Substring(4)
Write-Host ''
Write-Host "Convite de $($Nome.Trim()):  $mostrar" -ForegroundColor Green
Write-Host 'Digite no app, na tela de entrada. Vale uma vez, por 48 horas.'
