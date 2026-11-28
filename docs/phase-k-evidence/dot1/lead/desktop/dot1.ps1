param([string]$Mode, [string]$Tables, [string]$OutDir)
$ErrorActionPreference = 'Stop'
$inv = [Globalization.CultureInfo]::InvariantCulture
$msm = (Get-Process msmdsrv | Select-Object -First 1).Id
$port = (Get-NetTCPConnection -OwningProcess $msm -State Listen | Where-Object { $_.LocalAddress -in '127.0.0.1','::1','0.0.0.0','::' } | Select-Object -First 1).LocalPort
$inst = (Get-AppxPackage Microsoft.MicrosoftPowerBIDesktop).InstallLocation
$bin = Join-Path $inst 'bin'
[AppDomain]::CurrentDomain.add_AssemblyResolve({ param($s, $e) $n = ($e.Name -split ',')[0]; $p = Join-Path $bin "$n.dll"; if (Test-Path $p) { [Reflection.Assembly]::LoadFrom($p) } else { $null } })
[void][Reflection.Assembly]::LoadFrom((Join-Path $bin 'Microsoft.PowerBI.AdomdClient.dll'))
$conn = New-Object Microsoft.AnalysisServices.AdomdClient.AdomdConnection("Data Source=localhost:$port")
$conn.Open(); $db = $conn.Database
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
$log = New-Object Text.StringBuilder
[void]$log.AppendLine("port=$port db=$db version=" + (Get-AppxPackage Microsoft.MicrosoftPowerBIDesktop).Version)
if ($Mode -eq 'tmsl') {
  try { $cmd = $conn.CreateCommand(); $cmd.CommandText = [IO.File]::ReadAllText($Tables).Replace('DBNAME', $db); [void]$cmd.ExecuteNonQuery(); [void]$log.AppendLine("tmsl`tOK") }
  catch { [void]$log.AppendLine("tmsl`tLOI`t" + ($_.Exception.Message -replace '\s+', ' ')) }
  $Tables = ''
}
if ($Mode -eq 'query') {
  try { $cmd = $conn.CreateCommand(); $cmd.CommandText = [IO.File]::ReadAllText($Tables); $r = $cmd.ExecuteReader()
        while ($r.Read()) { $vals = @(); for ($i = 0; $i -lt $r.FieldCount; $i++) { $vals += $r.GetName($i) + '=' + [Convert]::ToString($r.GetValue($i), $inv) }; [void]$log.AppendLine(($vals -join "`t")) }; $r.Close() }
  catch { [void]$log.AppendLine("query`tLOI`t" + ($_.Exception.Message -replace '\s+', ' ')) }
  $Tables = ''
}
foreach ($t in ($Tables.Split(',') | Where-Object { $_ })) {
  try {
    $cmd = $conn.CreateCommand()
    if ($Mode -eq 'refresh') {
      $cmd.CommandText = '{"refresh":{"type":"full","objects":[{"database":"' + $db + '","table":"' + $t + '"}]}}'
      [void]$cmd.ExecuteNonQuery()
      [void]$log.AppendLine("$t`tOK")
    } else {
      $cmd.CommandText = "EVALUATE '$t'"
      $r = $cmd.ExecuteReader()
      $sb = New-Object Text.StringBuilder
      $names = @(); for ($i = 0; $i -lt $r.FieldCount; $i++) { $n = $r.GetName($i); $names += $n.Substring($n.IndexOf('[') + 1).TrimEnd(']') }
      [void]$sb.AppendLine(($names -join "`t"))
      $rows = 0
      while ($r.Read()) {
        $vals = @()
        for ($i = 0; $i -lt $r.FieldCount; $i++) {
          $v = $r.GetValue($i)
          if ($v -eq $null -or $v -is [DBNull]) { $vals += 'NULL' }
          elseif ($v -is [DateTime]) { $vals += 'd:' + $v.ToOADate().ToString('R', $inv) }
          elseif ($v -is [string]) { $vals += 's:' + $v }
          elseif ($v -is [bool]) { $vals += 'b:' + $v }
          else { $vals += 'n:' + [Convert]::ToString($v, $inv) }
        }
        [void]$sb.AppendLine(($vals -join "`t")); $rows++
      }
      $r.Close()
      [IO.File]::WriteAllText((Join-Path $OutDir "$t.tsv"), $sb.ToString(), (New-Object Text.UTF8Encoding($false)))
      [void]$log.AppendLine("$t`tOK`t$rows")
    }
  } catch { [void]$log.AppendLine("$t`tLOI`t" + ($_.Exception.Message -replace '\s+', ' ')) }
}
$conn.Close()
[IO.File]::WriteAllText((Join-Path $OutDir "_$Mode.log"), $log.ToString(), (New-Object Text.UTF8Encoding($false)))
