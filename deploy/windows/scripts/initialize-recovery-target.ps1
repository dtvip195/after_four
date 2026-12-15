param(
  [string]$RuntimeRoot = 'C:\AfterFour',
  [string]$LiveDatabaseName = 'after_four_production',
  [string]$RecoveryDatabaseName = 'after_four_recovery',
  [string]$RecoveryDatabaseUser = 'after_four_restore'
)

$ErrorActionPreference = 'Stop'
if ($RecoveryDatabaseName -eq $LiveDatabaseName) {
  throw 'Recovery database name must differ from the live database name.'
}
if ($RecoveryDatabaseName -notmatch '^[a-z][a-z0-9_]*$') {
  throw 'Recovery database name must be a lowercase PostgreSQL identifier.'
}
if ($RecoveryDatabaseUser -notmatch '^[a-z][a-z0-9_]*$') {
  throw 'Recovery database user must be a lowercase PostgreSQL identifier.'
}

$SecretRoot = Join-Path $RuntimeRoot 'secrets'
New-Item -ItemType Directory -Force $SecretRoot | Out-Null

$operator = [System.Security.Principal.WindowsIdentity]::GetCurrent().Name
icacls.exe $SecretRoot /inheritance:r /grant:r "${operator}:(OI)(CI)F" 'SYSTEM:(OI)(CI)F' | Out-Null
if ($LASTEXITCODE -ne 0) {
  throw 'Failed to restrict the secret directory ACLs.'
}

$passwordPath = Join-Path $SecretRoot 'recovery_database_bootstrap_password'
$urlPath = Join-Path $SecretRoot 'database_url_restore'
if ((Test-Path $passwordPath) -or (Test-Path $urlPath)) {
  throw 'Refusing to overwrite an existing recovery target secret.'
}

$bytes = New-Object byte[] 48
$rng = [Security.Cryptography.RandomNumberGenerator]::Create()
try { $rng.GetBytes($bytes) } finally { $rng.Dispose() }
$password = [Convert]::ToBase64String($bytes).TrimEnd('=').Replace('+', '-').Replace('/', '_')
$encodedPassword = [Uri]::EscapeDataString($password)
$encoding = [Text.UTF8Encoding]::new($false)
[IO.File]::WriteAllText($passwordPath, "$password`n", $encoding)
[IO.File]::WriteAllText(
  $urlPath,
  "postgresql://${RecoveryDatabaseUser}:${encodedPassword}@recovery_database:5432/${RecoveryDatabaseName}?application_name=after_four_restore`n",
  $encoding
)

Write-Host 'Isolated recovery target secrets created. Raw values were not printed.'
