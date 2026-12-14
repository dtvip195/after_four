param(
  [string]$RuntimeRoot = 'C:\AfterFour',
  [string]$DatabaseName = 'after_four_production',
  [string]$DatabaseBootstrapUser = 'after_four_bootstrap',
  [string]$NotificationKeyId = 'production-v1'
)

$ErrorActionPreference = 'Stop'
$SecretRoot = Join-Path $RuntimeRoot 'secrets'
New-Item -ItemType Directory -Force $SecretRoot | Out-Null

function New-RandomBytes([int]$Length) {
  $bytes = New-Object byte[] $Length
  $rng = [Security.Cryptography.RandomNumberGenerator]::Create()
  try { $rng.GetBytes($bytes) } finally { $rng.Dispose() }
  return $bytes
}

function ConvertTo-Base64Url([byte[]]$Bytes) {
  return [Convert]::ToBase64String($Bytes).TrimEnd('=').Replace('+', '-').Replace('/', '_')
}

function Write-NewSecret([string]$Name, [string]$Value) {
  $path = Join-Path $SecretRoot $Name
  if (Test-Path $path) { throw "Refusing to overwrite existing secret: $Name" }
  [IO.File]::WriteAllText($path, "$Value`n", [Text.UTF8Encoding]::new($false))
}

$requiredSecretNames = @(
  'database_bootstrap_password',
  'database_url_provisioning',
  'secret_key_base',
  'platform_notification_encryption_keys',
  'platform_notification_digest_key',
  'security_redis_password',
  'security_redis_url'
)
foreach ($name in $requiredSecretNames) {
  if (Test-Path (Join-Path $SecretRoot $name)) {
    throw "Refusing partial generation because an existing secret would be overwritten: $name"
  }
}

$bootstrapPassword = ConvertTo-Base64Url (New-RandomBytes 48)
$encodedBootstrapPassword = [Uri]::EscapeDataString($bootstrapPassword)
$redisPassword = ConvertTo-Base64Url (New-RandomBytes 48)
$encodedRedisPassword = [Uri]::EscapeDataString($redisPassword)
$secretKeyBase = -join ((New-RandomBytes 64) | ForEach-Object { $_.ToString('x2') })
$notificationKey = [Convert]::ToBase64String((New-RandomBytes 32))
$notificationDigestKey = [Convert]::ToBase64String((New-RandomBytes 32))
$notificationKeyRing = @{ $NotificationKeyId = $notificationKey } | ConvertTo-Json -Compress

Write-NewSecret 'database_bootstrap_password' $bootstrapPassword
Write-NewSecret 'database_url_provisioning' "postgresql://${DatabaseBootstrapUser}:${encodedBootstrapPassword}@database:5432/${DatabaseName}?application_name=after_four_provisioning"
Write-NewSecret 'secret_key_base' $secretKeyBase
Write-NewSecret 'platform_notification_encryption_keys' $notificationKeyRing
Write-NewSecret 'platform_notification_digest_key' $notificationDigestKey
Write-NewSecret 'security_redis_password' $redisPassword
Write-NewSecret 'security_redis_url' "redis://:${encodedRedisPassword}@security_rate_limit:6379/0"

$operator = [System.Security.Principal.WindowsIdentity]::GetCurrent().Name
icacls.exe $SecretRoot /inheritance:r /grant:r "${operator}:(OI)(CI)F" 'SYSTEM:(OI)(CI)F' | Out-Null
Write-Host 'Base secrets created. Raw values were not printed. Run role bootstrap before configure-database-role-passwords.ps1.'
