param(
  [string]$RuntimeRoot = 'C:\AfterFour',
  [string]$DatabaseName = 'after_four_production',
  [string]$DatabaseBootstrapUser = 'after_four_bootstrap',
  [string]$RolePrefix = 'after_four'
)

$ErrorActionPreference = 'Stop'

function Assert-PostgresIdentifier([string]$Name, [string]$Value) {
  if ($Value -notmatch '^[a-z][a-z0-9_]*$') {
    throw "$Name must be a lowercase PostgreSQL identifier."
  }
}

Assert-PostgresIdentifier 'Database name' $DatabaseName
Assert-PostgresIdentifier 'Database bootstrap user' $DatabaseBootstrapUser
Assert-PostgresIdentifier 'Role prefix' $RolePrefix

$SecretRoot = Join-Path $RuntimeRoot 'secrets'
Set-Location $RuntimeRoot

$operator = [System.Security.Principal.WindowsIdentity]::GetCurrent().Name
icacls.exe $SecretRoot /inheritance:r /grant:r "${operator}:(OI)(CI)F" 'SYSTEM:(OI)(CI)F' | Out-Null
if ($LASTEXITCODE -ne 0) {
  throw 'Failed to restrict the secret directory ACLs.'
}

function New-RandomPassword {
  $bytes = New-Object byte[] 48
  $rng = [Security.Cryptography.RandomNumberGenerator]::Create()
  try { $rng.GetBytes($bytes) } finally { $rng.Dispose() }
  return [Convert]::ToBase64String($bytes).TrimEnd('=').Replace('+', '-').Replace('/', '_')
}

function Write-NewSecret([string]$Name, [string]$Value) {
  $path = Join-Path $SecretRoot $Name
  if (Test-Path $path) { throw "Refusing to overwrite existing secret: $Name" }
  [IO.File]::WriteAllText($path, "$Value`n", [Text.UTF8Encoding]::new($false))
}

$databaseUrlSecretNames = @(
  'database_url_migration',
  'database_url_identity_authentication',
  'database_url_runtime',
  'database_url_backup'
)
foreach ($name in $databaseUrlSecretNames) {
  if (Test-Path (Join-Path $SecretRoot $name)) {
    throw "Refusing password rotation without a rotation plan because a URL secret exists: $name"
  }
}

$migrationPassword = New-RandomPassword
$authenticationPassword = New-RandomPassword
$runtimePassword = New-RandomPassword
$backupPassword = New-RandomPassword
$sql = @"
BEGIN;
ALTER ROLE ${RolePrefix}_migration PASSWORD '$migrationPassword';
ALTER ROLE ${RolePrefix}_identity_authentication_executor PASSWORD '$authenticationPassword';
ALTER ROLE ${RolePrefix}_runtime PASSWORD '$runtimePassword';
ALTER ROLE ${RolePrefix}_backup_reader PASSWORD '$backupPassword';
COMMIT;
"@

$sql | docker compose --env-file .env -f compose.yml exec -T database `
  psql --set ON_ERROR_STOP=1 --username $DatabaseBootstrapUser --dbname $DatabaseName
if ($LASTEXITCODE -ne 0) { throw 'Role password assignment failed; no URL file was written.' }

$migrationEncoded = [Uri]::EscapeDataString($migrationPassword)
$authenticationEncoded = [Uri]::EscapeDataString($authenticationPassword)
$runtimeEncoded = [Uri]::EscapeDataString($runtimePassword)
$backupEncoded = [Uri]::EscapeDataString($backupPassword)
Write-NewSecret 'database_url_migration' "postgresql://${RolePrefix}_migration:${migrationEncoded}@database:5432/${DatabaseName}?application_name=after_four_migration"
Write-NewSecret 'database_url_identity_authentication' "postgresql://${RolePrefix}_identity_authentication_executor:${authenticationEncoded}@database:5432/${DatabaseName}?application_name=after_four_identity_authentication_executor"
Write-NewSecret 'database_url_runtime' "postgresql://${RolePrefix}_runtime:${runtimeEncoded}@database:5432/${DatabaseName}?application_name=after_four_runtime"
Write-NewSecret 'database_url_backup' "postgresql://${RolePrefix}_backup_reader:${backupEncoded}@database:5432/${DatabaseName}?application_name=after_four_backup"

Write-Host 'Role passwords and URL files created. Raw values were not printed.'
