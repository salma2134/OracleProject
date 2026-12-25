[CmdletBinding()]
param(
  # BuildFresh : reconstruction sur une PDB vide seulement (garde-fou 00_guard_fresh.sql)
  # Verify (defaut) / RoleTests : controles en lecture seule sur la base deja construite
  # Aucun mode ne supprime les comptes, roles, tablespaces ou donnees existants.
  [ValidateSet('BuildFresh','Verify','RoleTests')]
  [string]$Mode='Verify',
  [switch]$ConfirmFresh,
  [string]$OracleHome=$env:ORACLE_HOME,
  [string]$OracleSid=$env:ORACLE_SID
)
$ErrorActionPreference='Stop'
$root=$PSScriptRoot
$onWindows=($env:OS -eq 'Windows_NT')
$exe=if($onWindows){'.exe'}else{''}
$ascii=[Text.Encoding]::ASCII
$utf8=New-Object Text.UTF8Encoding($false)

# --- Oracle Home and SID: parameter, then environment, then the Windows service, then the default path.
if ($onWindows -and (-not $OracleHome -or -not $OracleSid)) {
  $svc=@(Get-CimInstance Win32_Service -Filter "Name LIKE 'OracleService%'" -ErrorAction SilentlyContinue | Where-Object { $_.State -eq 'Running' }) | Select-Object -First 1
  if ($svc) {
    if (-not $OracleSid) { $OracleSid=$svc.Name.Substring(13) }
    if (-not $OracleHome -and $svc.PathName -match '(?i)"?(.+?)\\bin\\oracle\.exe') { $OracleHome=$Matches[1].Trim('"') }
  }
}
if (-not $OracleHome) { $OracleHome='C:\app\oracle\product\19.0.0\dbhome_1' }
if (-not $OracleSid) { $OracleSid='ORCL' }
$env:ORACLE_HOME=$OracleHome
$env:ORACLE_SID=$OracleSid
$binDir=Join-Path $OracleHome 'bin'
$env:PATH=$binDir+[IO.Path]::PathSeparator+$env:PATH
$sqlplus=Join-Path $binDir "sqlplus$exe"
$expdp=Join-Path $binDir "expdp$exe"
$impdp=Join-Path $binDir "impdp$exe"
$secretsFile=Join-Path $root 'config/secrets_local.sql'
$tmpDir=Join-Path $root 'results/tmp'
$net=Join-Path $root 'config/recovery_net'
$previousTns=$env:TNS_ADMIN
$logRoot=Join-Path $root 'results/logs'
$stamp=Get-Date -Format 'yyyyMMdd_HHmmss'
$masterLogs=Join-Path $logRoot "master_$stamp"
$stepsOk=New-Object 'Collections.Generic.List[string]'
$durations=New-Object 'Collections.Generic.List[object]'
$info=@{}

function New-LogFolders {
  foreach($dir in @('phase2','phase3','recovery','performance','security','final')) {
    New-Item -ItemType Directory -Force (Join-Path $logRoot $dir) | Out-Null
  }
  New-Item -ItemType Directory -Force $masterLogs | Out-Null
  New-Item -ItemType Directory -Force $tmpDir | Out-Null
  Protect-LocalFile $tmpDir
}
function Local-Auth { Remove-Item Env:TNS_ADMIN -ErrorAction SilentlyContinue }
function Net-Auth { $env:TNS_ADMIN=$script:net }

function Protect-LocalFile([string]$Path) {
  # Restrict a local file or folder containing passwords to the current account.
  try {
    if ($onWindows) {
      $me=[Security.Principal.WindowsIdentity]::GetCurrent().Name
      & icacls.exe $Path /inheritance:r /grant:r "${me}:(F)" '*S-1-5-18:(F)' '*S-1-5-32-544:(F)' | Out-Null
    } else {
      if (Test-Path $Path -PathType Leaf) { & chmod 600 $Path } else { & chmod 700 $Path }
    }
  } catch { Write-Host "    Attention : permissions non restreintes sur $Path" -ForegroundColor Yellow }
}
function Archive-PreviousLogs {
  # Copy the previous run's logs before anything overwrites them. Never touches evidence_20261222.
  if ((Test-Path $logRoot) -and (Get-ChildItem $logRoot -Recurse -File -ErrorAction SilentlyContinue | Select-Object -First 1)) {
    $dest=Join-Path $root "results/logs_archive/logs_$stamp"
    New-Item -ItemType Directory -Force $dest | Out-Null
    Copy-Item (Join-Path $logRoot '*') $dest -Recurse -Force
    Write-Host "    Anciens journaux preserves dans results/logs_archive/logs_$stamp" -ForegroundColor DarkGray
  }
}

# Runs one native command, keeps its output in a log, never stops on stderr text (Windows PowerShell 5.1).
function Invoke-Native {
  param([string]$Exe,[string[]]$Arguments,[string]$Log)
  $ErrorActionPreference='Continue'
  $out=@(& $Exe @Arguments 2>&1 | ForEach-Object { ("$_" -replace '^System\.Management\.Automation\.RemoteException$','') })
  $script:nativeCode=$LASTEXITCODE
  if ($Log) { [IO.File]::WriteAllLines($Log,[string[]]$out,$script:utf8) }
  return ,$out
}
function Show-Tail([string[]]$Lines,[int]$Count=12) {
  $Lines | Where-Object { "$_".Trim() } | Select-Object -Last $Count | ForEach-Object { Write-Host "    $_" -ForegroundColor DarkGray }
}
function Add-Duration([string]$Step,[Diagnostics.Stopwatch]$Watch) {
  $s=[math]::Round($Watch.Elapsed.TotalSeconds,1)
  $durations.Add([pscustomobject]@{step=$Step;seconds=$s})
  Write-Host ("    OK ({0} s)" -f $s) -ForegroundColor Green
}
function Run-Admin {
  param([string]$Script,[string[]]$Parameters=@())
  Local-Auth
  if (-not (Test-Path (Join-Path $root $Script))) { throw "Script manquant : $Script" }
  Write-Host "[$(Get-Date -Format HH:mm:ss)] $Script" -ForegroundColor Cyan
  $w=[Diagnostics.Stopwatch]::StartNew()
  $log=Join-Path $masterLogs ([IO.Path]::GetFileNameWithoutExtension($Script)+'.log')
  $out=Invoke-Native $sqlplus (@('-L','-S','/ as sysdba',"@$Script")+$Parameters) $log
  if (($nativeCode -ne 0) -or (($out -join "`n") -match '(?m)^\s*SP2-\d+')) {
    Show-Tail $out 25
    throw "Echec dans $Script (code $nativeCode). Journal : $log"
  }
  Add-Duration $Script $w
  $stepsOk.Add($Script)
  $script:lastOutput=$out
}
function Run-Account {
  param([string]$User,[string]$Script,[string]$Proof,[string]$ProofLog)
  Net-Auth
  $proofPath=Join-Path $root $ProofLog
  if (Test-Path -LiteralPath $proofPath) { Remove-Item -LiteralPath $proofPath }
  Write-Host "[$(Get-Date -Format HH:mm:ss)] $Script (compte $User)" -ForegroundColor Cyan
  $w=[Diagnostics.Stopwatch]::StartNew()
  if (Test-Path $secretsFile) {
    $wrapper=if($User -eq 'ECOM_OPERATEUR'){'scripts/07_tests/00_as_operateur.sql'}else{'scripts/07_tests/00_as_reporting.sql'}
    $log=Join-Path $masterLogs ([IO.Path]::GetFileNameWithoutExtension($Script)+'.log')
    $out=Invoke-Native $sqlplus @('-S','/nolog',"@$wrapper",$Script) $log
    if ($nativeCode -ne 0) { Show-Tail $out 25; throw "Echec dans $Script (compte $User). Journal : $log" }
  } else {
    # Base construite avant cette version : le mot de passe est demande par SQL*Plus.
    & $sqlplus -L "$User@ECOM_PDB" "@$Script"
    if ($LASTEXITCODE -ne 0) { throw "Echec dans $Script (compte $User)" }
  }
  if (-not (Test-Path $proofPath) -or -not (Select-String -LiteralPath $proofPath -Pattern ("^"+[regex]::Escape($Proof)+"\s*$") -Quiet)) { throw "Preuve absente : $Proof" }
  if (Select-String -LiteralPath $proofPath -Pattern "^\s*SP2-\d+" -Quiet) { throw "Erreur SQL*Plus dans $ProofLog" }
  Add-Duration $Script $w
  $stepsOk.Add($Script)
}
function Get-Secret([string]$Name) {
  $m=Select-String -LiteralPath $secretsFile -Pattern "^DEFINE $Name = (\S+)\s*$" | Select-Object -First 1
  if (-not $m) { throw "Mot de passe $Name absent de $secretsFile" }
  return $m.Matches[0].Groups[1].Value
}
function New-Secrets {
  # Random passwords, letters digits and underscore only; satisfies ORA12C_VERIFY_FUNCTION.
  $rng=[Security.Cryptography.RandomNumberGenerator]::Create()
  $alphabet='ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789'
  $lines=@('-- Genere automatiquement. Ne pas publier (voir .gitignore).')
  foreach($n in 'owner_pw','operator_pw','reporting_pw','restore_pw','recovered_pw') {
    $b=New-Object byte[] 14; $rng.GetBytes($b)
    $p='Q7'; foreach($x in $b){ $p+=$alphabet[$x % $alphabet.Length] }; $p+='_z4'
    $lines+="DEFINE $n = $p"
  }
  [IO.File]::WriteAllLines($secretsFile,[string[]]$lines,$ascii)
  Protect-LocalFile $secretsFile
}
function Run-DataPump {
  param([string]$Exe,[string]$User,[string]$SecretName,[string[]]$Parameters,[string]$ServerLog)
  Net-Auth
  if (-not (Test-Path $Exe)) { throw "Data Pump introuvable : $Exe" }
  $name=[IO.Path]::GetFileName($ServerLog)
  Write-Host "[$(Get-Date -Format HH:mm:ss)] Data Pump $name (compte $User)" -ForegroundColor Cyan
  $w=[Diagnostics.Stopwatch]::StartNew()
  # Password in a temporary parameter file, not on the command line.
  $par=Join-Path $tmpDir 'datapump.par'
  try {
    [IO.File]::WriteAllLines($par,[string[]](@("USERID=$User/$(Get-Secret $SecretName)@ECOM_PDB")+$Parameters),$ascii)
    Protect-LocalFile $par
    $out=Invoke-Native $Exe @('PARFILE=results/tmp/datapump.par') (Join-Path $masterLogs "console_$name")
  } finally { Remove-Item -LiteralPath $par -Force -ErrorAction SilentlyContinue }
  if ($nativeCode -ne 0) { Show-Tail $out 25; throw "Data Pump code $nativeCode ; voir $ServerLog" }
  if (-not (Test-Path -LiteralPath $ServerLog)) { throw "Journal Data Pump absent : $ServerLog" }
  Copy-Item -LiteralPath $ServerLog -Destination (Join-Path $logRoot 'recovery') -Force
  Add-Duration $name $w
  $stepsOk.Add($name)
}
function Test-Prerequisites {
  Write-Host 'Verification des prerequis...' -ForegroundColor Cyan
  foreach($x in @($sqlplus,$expdp,$impdp)) {
    if (-not (Test-Path $x)) { throw "Introuvable : $x. Relancer avec -OracleHome 'chemin du dossier Oracle'." }
  }
  Local-Auth
  $out=Invoke-Native $sqlplus @('-L','-S','/ as sysdba','@scripts/00_admin/00_infos.sql') $null
  foreach($l in $out) { if ("$l".Trim() -match '^INFO_(\w+)=(.*)$') { $info[$Matches[1]]=$Matches[2].Trim() } }
  if (-not $info['BANNER']) {
    Show-Tail $out 15
    throw "Connexion SYSDBA impossible (SID=$OracleSid). Verifier que le service Oracle est demarre et que votre compte Windows est dans le groupe ORA_DBA."
  }
  if (-not $info['PDB']) { throw 'La PDB ORCLPDB est introuvable. Le projet est prevu pour ORCLPDB (voir README).' }
  if ($info['PDB'] -notlike '*READ WRITE') { throw 'ORCLPDB n''est pas ouverte. Dans sqlplus / as sysdba : ALTER PLUGGABLE DATABASE ORCLPDB OPEN;' }
  if ($info['AUDIT'] -eq 'NONE;FALSE') { throw "L'audit Oracle est desactive (audit_trail=NONE). Dans sqlplus / as sysdba : ALTER SYSTEM SET audit_trail=DB SCOPE=SPFILE; puis redemarrer la base." }
  # Local alias generated from the real listener port and service name.
  $port='1521'; if ($info['LISTENER'] -match 'PORT\s*=\s*(\d+)') { $port=$Matches[1] }
  $service='ORCLPDB'; if ($info['SERVICE']) { $service=$info['SERVICE'] }
  $script:net=Join-Path $root 'config/local_net'
  New-Item -ItemType Directory -Force $script:net | Out-Null
  [IO.File]::WriteAllText((Join-Path $script:net 'sqlnet.ora'),"SQLNET.AUTHENTICATION_SERVICES = (NONE)`nNAMES.DIRECTORY_PATH = (TNSNAMES, EZCONNECT)`n",$ascii)
  [IO.File]::WriteAllText((Join-Path $script:net 'tnsnames.ora'),"ECOM_PDB = (DESCRIPTION = (ADDRESS = (PROTOCOL = TCP)(HOST = localhost)(PORT = $port))(CONNECT_DATA = (SERVICE_NAME = $service)))`n",$ascii)
  # A wrong login must reach the database: ORA-01017 proves that listener and service work.
  Net-Auth
  $out=Invoke-Native $sqlplus @('-L','-S','ECOM_TEST_RESEAU/x@ECOM_PDB') $null
  if (($out -join "`n") -notmatch 'ORA-01017') { Show-Tail $out; throw "Le listener ne repond pas sur le port $port pour le service $service. Demarrer le listener : lsnrctl start" }
  Local-Auth
  Write-Host "    $($info['BANNER'])" -ForegroundColor Green
}
function Test-Roles {
  Run-Account 'ECOM_REPORTING' 'scripts/07_tests/10_reporting_role.sql' 'REPORTING_ROLE_PASS' 'results/logs/final/10_reporting_role.log'
  Run-Account 'ECOM_OPERATEUR' 'scripts/07_tests/09_operator_role.sql' 'OPERATOR_ROLE_PASS' 'results/logs/final/09_operator_role.log'
}
function Run-Recovery {
  # The client runs on the Oracle server; use the server's Data Pump folder.
  Run-Admin 'scripts/06_backup_recovery/00_directory_path.sql'
  $pathLine=$lastOutput | Where-Object { "$_".Trim().StartsWith('DP_PATH=') } | Select-Object -Last 1
  if (-not $pathLine){throw 'DATA_PUMP_DIR introuvable'}
  $serverBase="$pathLine".Trim().Substring(8)
  if ($onWindows) { $serverBase=$serverBase.Replace('/','\') }
  New-Item -ItemType Directory -Force -Path $serverBase | Out-Null
  $serverDir=Join-Path $serverBase 'ECOM_BACKUP'
  if ($serverDir -match "['& ]") { throw "Chemin Data Pump non pris en charge (espace ou caractere special) : $serverDir" }
  New-Item -ItemType Directory -Force -Path $serverDir | Out-Null
  Run-Admin 'scripts/06_backup_recovery/00_prepare_datapump.sql' -Parameters @($serverDir)
  Run-Admin 'scripts/06_backup_recovery/00_t0.sql'
  $t0row=Get-Content (Join-Path $logRoot 'recovery/t0_metadata.txt') | Where-Object { $_ -match '^\s*\d+\|\d{4}-\d\d-' } | Select-Object -First 1
  if (-not $t0row) { throw 'T0 absent' }
  $parts=$t0row.Trim().Split('|')
  $scn=$parts[0]
  if ($scn -notmatch '^\d+$') { throw 'SCN invalide' }
  $dump="ECOM_T0_${scn}_$stamp.dmp"
  $exportLog="ecom_T0_${scn}_$stamp.log"
  Run-DataPump $expdp 'ECOM_OWNER' 'owner_pw' @('DIRECTORY=ECOM_BACKUP_DIR',"DUMPFILE=$dump","LOGFILE=$exportLog",'SCHEMAS=ECOM_OWNER',"FLASHBACK_SCN=$scn",'EXCLUDE=STATISTICS','METRICS=YES','LOGTIME=ALL') (Join-Path $serverDir $exportLog)
  $import1="restore_${scn}_$stamp.log"
  Run-DataPump $impdp 'ECOM_RESTORE' 'restore_pw' @('DIRECTORY=ECOM_BACKUP_DIR',"DUMPFILE=$dump","LOGFILE=$import1",'SCHEMAS=ECOM_OWNER','REMAP_SCHEMA=ECOM_OWNER:ECOM_RESTORE','EXCLUDE=GRANT','METRICS=YES','LOGTIME=ALL') (Join-Path $serverDir $import1)
  Run-Admin 'scripts/06_backup_recovery/01_scenario.sql'
  $import2="recovery_final_${scn}_$stamp.log"
  Run-DataPump $impdp 'ECOM_RECOVERED' 'recovered_pw' @('DIRECTORY=ECOM_BACKUP_DIR',"DUMPFILE=$dump","LOGFILE=$import2",'SCHEMAS=ECOM_OWNER','REMAP_SCHEMA=ECOM_OWNER:ECOM_RECOVERED','EXCLUDE=GRANT','METRICS=YES','LOGTIME=ALL') (Join-Path $serverDir $import2)
  Run-Admin 'scripts/06_backup_recovery/02_restauration.sql'
  $t1=(Get-Content (Join-Path $logRoot 'recovery/t1_timestamp.txt') | Where-Object { $_ -match '^\s*\d{4}-\d\d-\d\dT' } | Select-Object -First 1).Trim()
  $ci=[Globalization.CultureInfo]::InvariantCulture
  $dt0=[datetimeoffset]::Parse($parts[1],$ci)
  $dt1=[datetimeoffset]::Parse($t1,$ci)
  $rto=$null
  $raw=[IO.File]::ReadAllText((Join-Path $serverDir $import2))
  if ($raw -match '(?m)\s(\d+)\s+(\d{2}):(\d{2}):(\d{2})\s*$') {
    $rto=86400*[int]$Matches[1]+3600*[int]$Matches[2]+60*[int]$Matches[3]+[int]$Matches[4]
  }
  $line='T0,T1,SCN,RPO_seconds,RTO_import_job_seconds,Dump'
  $val="$($dt0.ToString('o')),$($dt1.ToString('o')),$scn,$(($dt1-$dt0).TotalSeconds.ToString('0.000',$ci)),$rto,$dump"
  [IO.File]::WriteAllLines((Join-Path $logRoot 'recovery/recovery_timing.csv'),[string[]]@($line,$val),$utf8)
  Run-Admin 'scripts/06_backup_recovery/03_close_recovery_accounts.sql'
}
function Test-Lockout {
  Net-Auth
  Write-Host "[$(Get-Date -Format HH:mm:ss)] Verrouillage : 6 connexions erronees" -ForegroundColor Cyan
  $w=[Diagnostics.Stopwatch]::StartNew()
  $fake='WrongDemo9'+[guid]::NewGuid().ToString('N').Substring(0,12)
  for($i=1;$i -le 6;$i++){
    $o=Invoke-Native $sqlplus @('-L',"ECOM_OPERATEUR/$fake@ECOM_PDB") (Join-Path $logRoot "security/login_attempt_$i.log")
    $expected=if($i -le 5){'ORA-01017'}else{'ORA-28000'}
    if (($o -join "`n") -notmatch $expected) { Show-Tail $o; throw "Tentative $i : $expected attendu" }
  }
  Add-Duration 'Verrouillage (6 tentatives)' $w
}
function Build-All {
  # Guard first: on a non-empty PDB nothing is created and secrets_local.sql is untouched.
  Run-Admin 'scripts/00_admin/00_guard_fresh.sql'
  New-Secrets
  Run-Admin 'scripts/00_admin/00_environment.sql'
  Run-Admin 'scripts/00_admin/01_tablespaces.sql'
  Run-Admin 'scripts/00_admin/02_users.sql'
  foreach($s in @('03_schema','04_indexes','05_views','06_roles_grants')) { Run-Admin "scripts/01_schema/$s.sql" }
  Run-Admin 'scripts/07_tests/07_test_schema.sql'
  Write-Host '    Chargement de 600 000 lignes : plusieurs minutes, ne pas fermer.' -ForegroundColor Yellow
  Run-Admin 'scripts/02_data/02_chargement.sql' -Parameters @('20000','30','5000','200000')
  Run-Admin 'scripts/02_data/03_validation_donnees.sql'
  Copy-Item (Join-Path $masterLogs '03_validation_donnees.log') (Join-Path $logRoot 'phase3') -Force
  foreach($f in '00_environment','01_tablespaces','02_users','03_schema','04_indexes','05_views','06_roles_grants','07_test_schema') { Copy-Item (Join-Path $masterLogs "$f.log") (Join-Path $logRoot 'phase2') -Force }
  Run-Recovery
  foreach($s in @('01_baseline','02_index','03_rewrite','05a_prepare_cout','05_cout_index')) {
    Run-Admin "scripts/04_performance/$s.sql"
  }
  & (Join-Path $root 'compare_performance.ps1') | Out-Null
  foreach($s in @('00_preflight_accounts','01_profiles','04a_prepare_audit','04b_replay_audit','04c_audit_cost','05_privacy','06_injection')) {
    Run-Admin "scripts/05_security/$s.sql"
  }
  Run-Account 'ECOM_REPORTING' 'scripts/05_security/07_test_reporting.sql' 'REPORTING_PII_ACCESS_PASS' 'results/logs/security/09_reporting_test.log'
  Run-Account 'ECOM_OPERATEUR' 'scripts/05_security/08_test_operator.sql' 'OPERATOR_SECURE_SEARCH_PASS' 'results/logs/security/11_operator_test.log'
  Test-Roles
  Test-Lockout
  Run-Admin 'scripts/05_security/02_verify_lockout.sql'
  Run-Admin 'scripts/05_security/03_unlock_operator.sql'
  Run-Admin 'scripts/07_tests/04_validation_finale.sql'
}
Push-Location $root
$total=[Diagnostics.Stopwatch]::StartNew()
try {
  if ($Mode -eq 'BuildFresh') {
    if (-not $ConfirmFresh) { throw 'BuildFresh demande -ConfirmFresh et une ORCLPDB sans objets du projet.' }
    Test-Prerequisites
    # Fresh log folder for the new run; the old one is kept as logs_avant_<stamp>.
    if (Test-Path $logRoot) { Rename-Item $logRoot "logs_avant_$stamp" }
  }
  Archive-PreviousLogs
  New-LogFolders
  switch($Mode) {
    'Verify'    { Test-Prerequisites; Run-Admin 'scripts/07_tests/04_validation_finale.sql' }
    'RoleTests' { Test-Prerequisites; Test-Roles; Run-Admin 'scripts/07_tests/04_validation_finale.sql' }
    'BuildFresh'{ Build-All }
  }
  if ($Mode -eq 'BuildFresh') {
    $durations.Add([pscustomobject]@{step='TOTAL';seconds=[math]::Round($total.Elapsed.TotalSeconds,1)})
    $durations | Export-Csv (Join-Path $logRoot 'durees.csv') -NoTypeInformation -Encoding UTF8
    $lines=@($info.GetEnumerator() | ForEach-Object { "$($_.Key)=$($_.Value)" })
    if ($onWindows) {
      $os=Get-CimInstance Win32_OperatingSystem; $cs=Get-CimInstance Win32_ComputerSystem; $cpu=@(Get-CimInstance Win32_Processor)[0]
      $lines+="MACHINE=$($cs.Manufacturer) $($cs.Model), $($cpu.Name.Trim()), $([math]::Round($cs.TotalPhysicalMemory/1GB,1)) Go de RAM, $($os.Caption)"
    } else { $lines+='MACHINE=Linux (test)' }
    $lines+="DATE=$(Get-Date -Format 'dd/MM/yyyy')"
    [IO.File]::WriteAllLines((Join-Path $logRoot 'environnement.txt'),[string[]]$lines,$utf8)
  }
  Write-Host ''
  Write-Host "TERMINE : MASTER COMPLETED: $Mode; $($stepsOk.Count) completed steps" -ForegroundColor Green
  if ($Mode -eq 'BuildFresh') { Write-Host 'Mots de passe des comptes de test : config/secrets_local.sql' }
} catch {
  Write-Host ''
  Write-Host "ARRET : $_" -ForegroundColor Red
  Write-Host 'Corriger la cause puis relancer. Apres un BuildFresh interrompu, creez une nouvelle PDB vide : le garde-fou refuse de reconstruire sur des objets partiels.' -ForegroundColor Yellow
  $script:failed=$true
} finally {
  if (Test-Path $masterLogs) { [IO.File]::WriteAllLines((Join-Path $masterLogs 'completed_steps.txt'),[string[]]$stepsOk.ToArray(),$utf8) }
  Remove-Item -LiteralPath $tmpDir -Recurse -Force -ErrorAction SilentlyContinue
  Pop-Location
  if ($null -eq $previousTns) { Local-Auth } else { $env:TNS_ADMIN=$previousTns }
}
if ($failed) { exit 1 }
