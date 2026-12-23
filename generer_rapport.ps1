# Lit results/logs et ecrit CORRECTIONS_RAPPORT.html : les chiffres et phrases a changer dans le rapport.
# Aucun chiffre n'est invente : une valeur absente des journaux est affichee "non trouve".
$ErrorActionPreference='Stop'
$log=Join-Path $PSScriptRoot 'results/logs'
$ci=[Globalization.CultureInfo]::InvariantCulture
$nf='<b style="color:#b00">non trouv&eacute;</b>'
function Text([string]$Rel) { $p=Join-Path $log $Rel; if (Test-Path $p) { return [IO.File]::ReadAllText($p) }; return '' }
function Grab([string]$Rel,[string]$Pattern) { $m=[regex]::Match((Text $Rel),$Pattern); if ($m.Success) { return $m.Groups[1].Value.Trim() }; return $nf }
function Num($Value,[int]$Decimals) { return ([double]$Value).ToString("F$Decimals",$ci).Replace('.',',') }
function Csv([string]$Rel) { $p=Join-Path $log $Rel; if (Test-Path $p) { return @(Import-Csv $p) }; return @() }
function Median($Values) { $a=@($Values | Sort-Object); if ($a.Count -eq 0) { return 0 }; $m=[int][math]::Floor($a.Count/2); if ($a.Count % 2) { return $a[$m] }; return ($a[$m-1]+$a[$m])/2 }
function Row { return '<tr>'+(($args | ForEach-Object { "<td>$_</td>" }) -join '')+'</tr>' }
function Head { return '<tr>'+(($args | ForEach-Object { "<th>$_</th>" }) -join '')+'</tr>' }

$cmp=Csv 'performance/comparison_measured.csv'
$cost=Csv 'performance/index_write_cost.csv'
$rec=@(Csv 'recovery/recovery_timing.csv')[0]
$dur=Csv 'durees.csv'
function Cell([string]$Case,[string]$Variant) {
  $r=$cmp | Where-Object { $_.case -eq $Case -and $_.variant -eq $Variant } | Select-Object -First 1
  if (-not $r) { return '&mdash;' }
  $t=[double]::Parse(([string]$r.median_ms).Replace(',','.'),$ci)
  return "$(Num $t 3) / $($r.median_buffer_gets)"
}
function Ms([string]$Case,[string]$Variant) {
  $r=$cmp | Where-Object { $_.case -eq $Case -and $_.variant -eq $Variant } | Select-Object -First 1
  if (-not $r) { return $null }
  return [double]::Parse(([string]$r.median_ms).Replace(',','.'),$ci)
}
function Gain([string]$Case,[string]$Variant) {
  $a=Ms $Case 'baseline'; $b=Ms $Case $Variant
  if (($null -eq $a) -or ($null -eq $b) -or $a -eq 0) { return $nf }
  return "$(Num (100*($a-$b)/$a) 2) %"
}
$load=$dur | Where-Object { $_.step -like '*02_chargement*' } | Select-Object -First 1
$total=$dur | Where-Object { $_.step -eq 'TOTAL' } | Select-Object -First 1
$loadS=if ($load) { [string]$load.seconds } else { $nf }
$totalS=if ($total) { [string]$total.seconds } else { $nf }
$h=New-Object 'Collections.Generic.List[string]'
$h.Add('<!DOCTYPE html><html lang="fr"><head><meta charset="utf-8"><title>Corrections du rapport</title><style>body{font:15px/1.5 Segoe UI,Arial,sans-serif;max-width:1000px;margin:30px auto;padding:0 16px;color:#222}table{border-collapse:collapse;width:100%;margin:10px 0 24px}td,th{border:1px solid #bbb;padding:6px 9px;text-align:left;vertical-align:top}th{background:#e9eef5}h2{margin-top:30px}</style></head><body>')
$h.Add('<h1>Corrections &agrave; faire dans le rapport</h1><p>Valeurs lues dans <code>results/logs</code> apr&egrave;s la reconstruction. Les volumes, distributions et montants ne changent pas : seuls les points ci-dessous sont &agrave; mettre &agrave; jour.</p>')
$h.Add('<h2>1. Phrases &agrave; remplacer</h2><table>'); $h.Add((Head 'Page' 'Phrase actuelle' 'Nouvelle phrase'))
$h.Add((Row '3' '&laquo; elle n&rsquo;a pas &eacute;t&eacute; rejou&eacute;e int&eacute;gralement sur une base vide apr&egrave;s correction &raquo;' "La reconstruction compl&egrave;te a &eacute;t&eacute; ex&eacute;cut&eacute;e apr&egrave;s nettoyage. Le chargement dure $loadS s."))
$h.Add((Row '3' '&laquo; La dur&eacute;e compl&egrave;te du premier chargement n&rsquo;a pas &eacute;t&eacute; mesur&eacute;e&hellip; &raquo;' "Le chargement complet dure $loadS s ; la reconstruction enti&egrave;re (toutes les &eacute;tapes) dure $totalS s. Source : results/logs/durees.csv."))
$h.Add((Row '10' 'Comptes de restauration &laquo; leur acc&egrave;s doit &ecirc;tre contr&ocirc;l&eacute; &raquo; (section 9.1)' 'ECOM_RESTORE et ECOM_RECOVERED sont verrouill&eacute;s et leurs privil&egrave;ges de connexion retir&eacute;s en fin de reconstruction.'))
$h.Add((Row '10' '&laquo; L&rsquo;orchestrateur complet et la version FORALL n&rsquo;ont pas encore &eacute;t&eacute; ex&eacute;cut&eacute;s&hellip; Les mots de passe sont demand&eacute;s au prompt &raquo;' 'Le script ma&icirc;tre nettoie puis reconstruit tout le projet sans saisie. Il est relan&ccedil;able. Les mots de passe sont g&eacute;n&eacute;r&eacute;s al&eacute;atoirement dans config/secrets_local.sql, exclu du d&eacute;p&ocirc;t.'))
$h.Add((Row '10' 'D&eacute;claration IA inachev&eacute;e : &laquo; ChatGPT ont assist&eacute;&hellip; Oracle 19c ; &raquo;' 'Finir la phrase vous-m&ecirc;mes : citer tous les outils d&rsquo;IA r&eacute;ellement utilis&eacute;s, dont celui qui a pr&eacute;par&eacute; ce script de reconstruction et les essais 01b, 03b et 04, et dire ce que vous avez v&eacute;rifi&eacute;.'))
$h.Add((Row '10' 'Annexes_Oracle_Ecommerce.docx' 'Annexes_Oracle_Ecommerce(screenshots).docx (ou renommer le fichier)'))
$h.Add('</table><h2>2. Sauvegarde et restauration (page 6)</h2><table>'); $h.Add((Head 'Mesure' 'Nouvelle valeur'))
if ($rec) {
  $h.Add((Row 'T0 (UTC)' $rec.T0)); $h.Add((Row 'T1 (UTC)' $rec.T1)); $h.Add((Row 'SCN de T0' $rec.SCN))
  $h.Add((Row 'RPO (T1 &minus; T0)' "$($rec.RPO_seconds) s")); $rto=if ($rec.RTO_import_job_seconds) { "$($rec.RTO_import_job_seconds) s" } else { $nf }
  $h.Add((Row 'RTO (job d&rsquo;import)' $rto))
} else { $h.Add((Row 'Chronologie' $nf)) }
$h.Add('</table><p>Le RPO est court car tout s&rsquo;encha&icirc;ne automatiquement. En situation r&eacute;elle, il d&eacute;pend de la fr&eacute;quence des sauvegardes.</p>')
$h.Add('<h2>3. Performances (tableau 4, page 8)</h2><p>M&eacute;dianes de cinq ex&eacute;cutions : temps en ms / lectures logiques.</p><table>')
$h.Add((Head 'Cas' 'R&eacute;f&eacute;rence' 'R&eacute;&eacute;criture sans index' 'Index seul' 'Index + r&eacute;&eacute;criture' 'Ancien index masqu&eacute;'))
foreach($c in 'R1_GROS','R1_TYPIQUE') { $h.Add((Row $c (Cell $c 'baseline') (Cell $c 'rewrite_only') (Cell $c 'index') (Cell $c 'rewrite') (Cell $c 'single_index'))) }
$h.Add('</table><table>'); $h.Add((Head 'Cas' 'R&eacute;f&eacute;rence' 'Index R1 seul' 'R&eacute;&eacute;criture R2/R3' 'Index couvrant R2/R3 (essai, puis supprim&eacute;)'))
foreach($c in 'R2_1_MOIS','R2_12_MOIS','R3_3_MOIS') { $h.Add((Row $c (Cell $c 'baseline') (Cell $c 'index') (Cell $c 'r23_rewrite') (Cell $c 'r23_index'))) }
$h.Add('</table>')
$big=Grab 'performance/baseline_parameters.log' '(?s)BIG_CLIENT\s+-+\s+(\d+)'
$typ=Grab 'performance/baseline_parameters.log' '(?s)TYPICAL_CLIENT\s+-+\s+(\d+)'
$h.Add("<ul><li>Clients mesur&eacute;s (page 7) : gros client <b>$big</b>, client typique <b>$typ</b>, &agrave; la place de 20155 et 20202.</li>")
$h.Add("<li>Gain de R1 gros client : r&eacute;&eacute;criture sans index $(Gain 'R1_GROS' 'rewrite_only') ; index seul $(Gain 'R1_GROS' 'index') ; index + r&eacute;&eacute;criture $(Gain 'R1_GROS' 'rewrite'). Remplacer aussi le 74,46 % de la conclusion (page 10).</li>")
$h.Add("<li>Gain de R1 client typique, index + r&eacute;&eacute;criture : $(Gain 'R1_TYPIQUE' 'rewrite').</li>")
$h.Add('<li>Remplacer &laquo; Non test&eacute;e &raquo; pour R2 et R3 par les valeurs ci-dessus.</li><li>Refaire le commentaire de la section 7.1 et les extraits de plans (page 7) avec vos fichiers <code>results/logs/performance/*_plan.log</code>. Si la hausse 59 &rarr; 615 n&rsquo;appara&icirc;t plus, ne la commentez plus.</li></ul>')
$h.Add('<h2>4. Co&ucirc;t de l&rsquo;index sur 10 000 insertions (page 8)</h2><table>'); $h.Add((Head 'Variante' 'M&eacute;diane ms' 'Lectures logiques' 'Redo (octets)'))
$names=@{WITHOUT_COMPOSITE='Sans index composite';WITH_COMPOSITE='Avec index composite';COMPOSITE_ONLY='Index composite &agrave; la place de l&rsquo;index client'}
foreach($v in 'WITHOUT_COMPOSITE','WITH_COMPOSITE','COMPOSITE_ONLY') {
  $g=@($cost | Where-Object { $_.variant -eq $v })
  if ($g.Count) { $h.Add((Row $names[$v] (Num (Median @($g | ForEach-Object { [double]::Parse($_.elapsed_ms,$ci) })) 0) (Median @($g | ForEach-Object { [int64]$_.logical_reads })) (Median @($g | ForEach-Object { [int64]$_.redo_bytes })))) }
}
$it=Grab 'performance/final_storage.log' '(?m)^INDEX\s+\d+\s+([\d.,]+)\s*$'
$tt=Grab 'performance/final_storage.log' '(?m)^TABLE\s+\d+\s+([\d.,]+)\s*$'
$h.Add("</table><p>Espace final (tableau 3, page 4) : tables $tt Mio, index $it Mio. D&eacute;tail : <code>results/logs/performance/final_storage.log</code>.</p>")
$h.Add('<h2>5. Contr&ocirc;les r&eacute;ussis</h2><table>'); $h.Add((Head 'Contr&ocirc;le' 'Preuve' 'R&eacute;sultat'))
foreach($t in @(
 @('Restauration identique &agrave; T0','recovery/03_validation_restauration.log','RECOVERY_VALIDATION_PASS'),
 @('R1 : double MINUS','performance/rewrite_equivalence.log','R1_DOUBLE_MINUS_PASS'),
 @('R2 et R3 : double MINUS','performance/r2_r3_equivalence.log','R2_R3_DOUBLE_MINUS_PASS'),
 @('Op&eacute;rateur : droits et refus','final/09_operator_role.log','OPERATOR_ROLE_PASS'),
 @('Op&eacute;rateur : ORA-01031','final/09_operator_role.log','ORA-01031'),
 @('Reporting : droits et refus','final/10_reporting_role.log','REPORTING_ROLE_PASS'),
 @('Verrouillage : ORA-28000','security/login_attempt_6.log','ORA-28000'),
 @('Injection bloqu&eacute;e','security/11_operator_test.log','OPERATOR_SECURE_SEARCH_PASS'),
 @('Validation finale','final/04_validation_finale.log','FINAL_STATE_PASS'))) {
  $ok=(Text $t[1]).Contains($t[2]); $h.Add((Row $t[0] "<code>$($t[1])</code>" $(if ($ok) { 'OK' } else { $nf })))
}
$h.Add('</table></body></html>')
$out=Join-Path $PSScriptRoot 'CORRECTIONS_RAPPORT.html'
[IO.File]::WriteAllLines($out,[string[]]$h.ToArray(),(New-Object Text.UTF8Encoding($false)))
Write-Host "Corrections du rapport : $out" -ForegroundColor Green
