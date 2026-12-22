[CmdletBinding()]
param(
  [ValidateSet('Verify','RoleTests','BuildFresh')]
  [string]$Mode='Verify',
  [switch]$ConfirmFresh,
  [string]$OracleHome='C:\app\oracle\product\19.0.0\dbhome_1',
  [string]$OracleSid='ORCL'
)
$ErrorActionPreference='Stop'
$root=$PSScriptRoot
$env:ORACLE_HOME=$OracleHome
$env:ORACLE_SID=$OracleSid
$env:PATH="$OracleHome\bin;$env:PATH"
$sqlplus=Join-Path $OracleHome 'bin\sqlplus.exe'
$expdp=Join-Path $OracleHome 'bin\expdp.exe'
$impdp=Join-Path $OracleHome 'bin\impdp.exe'
$net=Join-Path $root 'config\recovery_net'
$previousTns=$env:TNS_ADMIN
$logRoot=Join-Path $root 'results\logs'
$stamp=Get-Date -Format 'yyyyMMdd_HHmmss'
$masterLogs=Join-Path $logRoot "master_$stamp"
$stepsOk=[Collections.Generic.List[string]]::new()
foreach($dir in @('phase2','phase3','recovery','performance','security','final')) {
  New-Item -ItemType Directory -Force (Join-Path $logRoot $dir) | Out-Null
}
New-Item -ItemType Directory -Force $masterLogs | Out-Null
if (-not (Test-Path $sqlplus)) { throw "SQLPlus not found: $sqlplus" }
function Local-Auth { Remove-Item Env:TNS_ADMIN -ErrorAction SilentlyContinue }
function Net-Auth { $env:TNS_ADMIN=$net }
function Run-Admin {
  param([string]$Script,[string[]]$Parameters=@(),[switch]$Interactive)
  Local-Auth
  if (-not (Test-Path $Script)) { throw "Missing: $Script" }
  Write-Host "RUN $Script" -ForegroundColor Cyan
  $log=Join-Path $masterLogs ([IO.Path]::GetFileNameWithoutExtension($Script)+'.log')
  if ($Interactive) {
    # No pipeline, no echo, no passwords on command line.
    & $sqlplus -L '/ as sysdba' "@$Script" @Parameters
    $code=$LASTEXITCODE
  } else {
    $out=& $sqlplus -L '/ as sysdba' "@$Script" @Parameters 2>&1
    $code=$LASTEXITCODE
    $out | Tee-Object -FilePath $log
    if (($out -join "`n") -match '(?m)^\s*SP2-\d+') { throw "SQLPlus command error: $Script (see $log)" }
  }
  if ($code -ne 0) { throw "SQLPlus exit $code in $Script" }
  $stepsOk.Add($Script)
}
function Run-Account {
  param([string]$User,[string]$Script,[string]$Proof,[string]$ProofLog)
  Net-Auth
  if (Test-Path -LiteralPath $ProofLog) {
    Copy-Item -LiteralPath $ProofLog -Destination (Join-Path $masterLogs ("previous_" + [IO.Path]::GetFileName($ProofLog)))
    Remove-Item -LiteralPath $ProofLog
  }
  Write-Host "RUN $Script as $User; enter existing password at prompt" -ForegroundColor Cyan
  & $sqlplus -L "$User@ECOM_PDB" "@$Script"
  $code=$LASTEXITCODE
  if ($code -ne 0) { throw "SQLPlus exit $code in $Script" }
  if (-not (Test-Path $ProofLog) -or -not (Select-String -LiteralPath $ProofLog -Pattern ("^"+[regex]::Escape($Proof)+"\s*$") -Quiet)) { throw "Proof not found: $Proof" }
  if (Select-String -LiteralPath $ProofLog -Pattern "^\s*SP2-\d+" -Quiet) { throw "SQLPlus error in $ProofLog" }
  $stepsOk.Add($Script)
}
function Run-DataPump {
  param([string]$Exe,[string]$User,[string[]]$Parameters,[string]$ServerLog)
  Net-Auth
  if (-not (Test-Path $Exe)) { throw "Missing Data Pump executable: $Exe" }
  & $Exe "$User@ECOM_PDB" @Parameters
  $code=$LASTEXITCODE
  if ($code -ne 0) { throw "Data Pump exit $code; inspect $ServerLog" }
  if (-not (Test-Path $ServerLog)) { throw "Data Pump log missing: $ServerLog" }
  Copy-Item -LiteralPath $ServerLog -Destination (Join-Path $logRoot 'recovery') -Force
  $stepsOk.Add([IO.Path]::GetFileName($ServerLog))
}
function Test-Roles {
  Run-Account 'ECOM_REPORTING' 'scripts/07_tests/10_reporting_role.sql' 'REPORTING_ROLE_PASS' 'results/logs/final/10_reporting_role.log'
  Run-Account 'ECOM_OPERATEUR' 'scripts/07_tests/09_operator_role.sql' 'OPERATOR_ROLE_PASS' 'results/logs/final/09_operator_role.log'
}
function Run-Recovery {
  # The Windows client is on the Oracle server; use the server's Data Pump folder.
  $pathOutput=@(Run-Admin 'scripts/06_backup_recovery/00_directory_path.sql')
  $pathLine=$pathOutput | Where-Object { "$_".Trim().StartsWith('DP_PATH=') } | Select-Object -Last 1
  if (-not $pathLine){throw 'DATA_PUMP_DIR path not found'}
  $serverBase=("$pathLine".Trim().Substring(8)).Replace('/','\')
  if (-not (Test-Path -LiteralPath $serverBase)) { throw "Server Data Pump folder inaccessible: $serverBase" }
  $serverDir=Join-Path $serverBase 'ECOM_BACKUP'
  if ($serverDir -match "['&]") { throw 'Unsafe directory path; choose another Oracle path' }
  New-Item -ItemType Directory -Force -Path $serverDir | Out-Null
  Run-Admin 'scripts/06_backup_recovery/00_prepare_datapump.sql' -Parameters @($serverDir) -Interactive
  Run-Admin 'scripts/06_backup_recovery/00_t0.sql'
  $t0row=Get-Content 'results/logs/recovery/t0_metadata.txt' | Where-Object { $_ -match '^\s*\d+\|\d{4}-\d\d-' } | Select-Object -First 1
  if (-not $t0row) { throw 'T0 metadata missing' }
  $parts=$t0row.Trim().Split('|')
  $scn=$parts[0]
  if ($scn -notmatch '^\d+$') { throw 'Invalid SCN' }
  $dump="ECOM_T0_${scn}_$stamp.dmp"
  $exportLog="ecom_T0_${scn}_$stamp.log"
  Run-DataPump $expdp 'ECOM_OWNER' @('DIRECTORY=ECOM_BACKUP_DIR',"DUMPFILE=$dump","LOGFILE=$exportLog",'SCHEMAS=ECOM_OWNER',"FLASHBACK_SCN=$scn",'METRICS=YES','LOGTIME=ALL') (Join-Path $serverDir $exportLog)
  $import1="restore_${scn}_$stamp.log"
  Run-DataPump $impdp 'ECOM_RESTORE' @('DIRECTORY=ECOM_BACKUP_DIR',"DUMPFILE=$dump","LOGFILE=$import1",'SCHEMAS=ECOM_OWNER','REMAP_SCHEMA=ECOM_OWNER:ECOM_RESTORE','EXCLUDE=GRANT','METRICS=YES','LOGTIME=ALL') (Join-Path $serverDir $import1)
  Run-Admin 'scripts/06_backup_recovery/01_scenario.sql'
  $import2="recovery_final_${scn}_$stamp.log"
  Run-DataPump $impdp 'ECOM_RECOVERED' @('DIRECTORY=ECOM_BACKUP_DIR',"DUMPFILE=$dump","LOGFILE=$import2",'SCHEMAS=ECOM_OWNER','REMAP_SCHEMA=ECOM_OWNER:ECOM_RECOVERED','EXCLUDE=GRANT','METRICS=YES','LOGTIME=ALL') (Join-Path $serverDir $import2)
  Run-Admin 'scripts/06_backup_recovery/02_restauration.sql'
  $t1=(Get-Content 'results/logs/recovery/t1_timestamp.txt' | Where-Object { $_ -match '^\s*\d{4}-\d\d-\d\dT' } | Select-Object -First 1).Trim()
  $dt0=[datetimeoffset]::Parse($parts[1],[Globalization.CultureInfo]::InvariantCulture)
  $dt1=[datetimeoffset]::Parse($t1,[Globalization.CultureInfo]::InvariantCulture)
  $rpo=($dt1-$dt0).TotalSeconds
  $rto=$null
  $raw=Get-Content (Join-Path $serverDir $import2) -Raw
  if ($raw -match 'elapsed\s+(\d+)\s+(\d{2}):(\d{2}):(\d{2})') {
    $rto=86400*[int]$Matches[1]+3600*[int]$Matches[2]+60*[int]$Matches[3]+[int]$Matches[4]
  }
  [pscustomobject]@{T0=$dt0.ToString('o');T1=$dt1.ToString('o');SCN=$scn;RPO_seconds=$rpo;RTO_import_job_seconds=$rto;Dump=$dump} |
    Export-Csv 'results/logs/recovery/recovery_timing.csv' -NoTypeInformation -Encoding UTF8
  Run-Admin 'scripts/06_backup_recovery/03_close_recovery_accounts.sql'
}
Push-Location $root
try {
  switch($Mode) {
    'Verify' {
      Run-Admin 'scripts/07_tests/04_validation_finale.sql'
    }
    'RoleTests' {
      Test-Roles
      Run-Admin 'scripts/07_tests/04_validation_finale.sql'
    }
    'BuildFresh' {
      if (-not $ConfirmFresh) { throw 'BuildFresh requires -ConfirmFresh and a fresh ORCLPDB; never use it on the completed database.' }
      Run-Admin 'scripts/00_admin/00_guard_fresh.sql'
      Run-Admin 'scripts/00_admin/00_environment.sql'
      Run-Admin 'scripts/00_admin/01_tablespaces.sql'
      Run-Admin 'scripts/00_admin/02_users.sql' -Interactive
      foreach($s in @('03_schema','04_indexes','05_views','06_roles_grants')) {
        Run-Admin "scripts/01_schema/$s.sql"
      }
      Run-Admin 'scripts/07_tests/07_test_schema.sql'
      Run-Admin 'scripts/02_data/02_chargement.sql' -Parameters @('20000','30','5000','200000')
      Run-Admin 'scripts/02_data/03_validation_donnees.sql'
      Run-Recovery
      foreach($s in @('01_baseline','02_index','03_rewrite','05a_prepare_cout','05_cout_index')) {
        Run-Admin "scripts/04_performance/$s.sql"
      }
      & (Join-Path $root 'compare_performance.ps1')
      foreach($s in @('00_preflight_accounts','01_profiles','04a_prepare_audit','04b_replay_audit','04c_audit_cost','05_privacy','06_injection')) {
        Run-Admin "scripts/05_security/$s.sql"
      }
      Run-Account 'ECOM_REPORTING' 'scripts/05_security/07_test_reporting.sql' 'REPORTING_PII_ACCESS_PASS' 'results/logs/security/09_reporting_test.log'
      Run-Account 'ECOM_OPERATEUR' 'scripts/05_security/08_test_operator.sql' 'OPERATOR_SECURE_SEARCH_PASS' 'results/logs/security/11_operator_test.log'
      Test-Roles
      Net-Auth
      $fake='WrongDemo9'+[guid]::NewGuid().ToString('N').Substring(0,12)
      for($i=1;$i -le 6;$i++){
        $o=& $sqlplus -L "ECOM_OPERATEUR/$fake@ECOM_PDB" 2>&1
        $o | Out-File "results/logs/security/login_attempt_$i.log" -Encoding utf8
        if (($o -join "`n") -notmatch 'ORA-(01017|28000)') {throw "Unexpected failed-login result $i"}
        if ($i -eq 6 -and (($o -join "`n") -notmatch 'ORA-28000')){throw 'Sixth login did not show account locked'}
      }
      Run-Admin 'scripts/05_security/02_verify_lockout.sql'
      Run-Admin 'scripts/05_security/03_unlock_operator.sql'
      Run-Admin 'scripts/07_tests/04_validation_finale.sql'
    }
  }
  Write-Host "MASTER COMPLETED: $Mode; $($stepsOk.Count) completed steps" -ForegroundColor Green
} catch {
  Write-Host "STOP: $_" -ForegroundColor Red
  throw
} finally {
  $stepsOk | Set-Content (Join-Path $masterLogs 'completed_steps.txt')
  Pop-Location
  if ($null -eq $previousTns) { Local-Auth } else { $env:TNS_ADMIN=$previousTns }
}
