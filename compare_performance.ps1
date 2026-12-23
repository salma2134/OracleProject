[CmdletBinding()]
param([string]$LogDir=(Join-Path $PSScriptRoot 'results/logs'))
$ErrorActionPreference='Stop'
function Median($Values) {
  $a=@($Values | Sort-Object)
  if ($a.Count -eq 0){throw 'No observations'}
  $m=[int][math]::Floor($a.Count/2)
  if ($a.Count % 2 -eq 1){return $a[$m]}
  return ($a[$m-1]+$a[$m])/2
}
$dir=Join-Path $LogDir 'performance'
$ref=@{}
$rows=foreach($phase in @('baseline','rewrite_only','index','rewrite','single_index','r23_rewrite','r23_index')){
  $csv=Import-Csv (Join-Path $dir "${phase}_metrics.csv")
  foreach($group in ($csv | Group-Object case)){
    if($group.Count -ne 5){throw "Expected five observations for $phase $($group.Name)"}
    $time=Median @($group.Group | ForEach-Object {[double]::Parse($_.elapsed_ms,[Globalization.CultureInfo]::InvariantCulture)})
    $reads=Median @($group.Group | ForEach-Object {[int64]$_.buffer_gets})
    $n=@($group.Group | Select-Object -ExpandProperty rows_processed -Unique)
    if($n.Count -ne 1){throw "Inconsistent rows for $($group.Name)"}
    if($phase -eq 'baseline'){$ref[$group.Name]=$time}
    if(-not $ref.ContainsKey($group.Name)){throw 'Missing baseline'}
    [pscustomobject]@{case=$group.Name;variant=$phase;median_ms=$time;median_buffer_gets=$reads;rows_processed=$n[0];gain_time_pct_vs_baseline=[math]::Round(100*($ref[$group.Name]-$time)/$ref[$group.Name],2)}
  }
}
$rows | Export-Csv (Join-Path $dir 'comparison_measured.csv') -NoTypeInformation -Encoding UTF8
$rows | Format-Table -AutoSize
