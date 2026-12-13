# Draws the maps of a KalOcrDiag.euo output file (kaldiag_*.txt) as PNG files.
# Usage: powershell -File RenderKalOcrDiag.ps1 -In kaldiag_x.txt -OutPrefix C:\some\folder\map
param([string]$In, [string]$OutPrefix, [int]$Zoom = 2)
Add-Type -AssemblyName System.Drawing
$lines = Get-Content -LiteralPath $In
$pal = New-Object 'System.Collections.Generic.Dictionary[string,int]'   # case-sensitive: a and A differ
$pal['.'] = 0; $pal['#'] = 16777215
foreach ($l in $lines) { if ($l -match '^colour (\S) (\d+)$') { $pal[$Matches[1]] = [int]$Matches[2] } }
$maps = @(); $cur = $null
foreach ($l in $lines) {
  if ($l -match '^map (-?\d+) (-?\d+) (-?\d+) (-?\d+) step (\d+)') {
    $cur = [pscustomobject]@{ Step = [int]$Matches[5]; Rows = New-Object System.Collections.ArrayList }
    $maps += $cur
  } elseif ($cur -and $l.StartsWith('|')) { [void]$cur.Rows.Add($l.Substring(1)) }
  else { $cur = $null }
}
$n = 0
foreach ($m in $maps) {
  $n++
  $w = [int](($m.Rows | ForEach-Object { $_.Length } | Measure-Object -Maximum).Maximum)
  $h = [int]$m.Rows.Count
  $cell = [int]($m.Step * $Zoom)
  $small = [System.Drawing.Bitmap]::new($w, $h)
  for ($y = 0; $y -lt $h; $y++) {
    $row = $m.Rows[$y]
    for ($x = 0; $x -lt $row.Length; $x++) {
      $ch = [string]$row[$x]
      if ($pal.ContainsKey($ch)) { $c = $pal[$ch]; $col = [System.Drawing.Color]::FromArgb(255, $c -band 255, ($c -shr 8) -band 255, ($c -shr 16) -band 255) }
      else { $col = [System.Drawing.Color]::Magenta }
      $small.SetPixel($x, $y, $col)
    }
  }
  $bmp = [System.Drawing.Bitmap]::new($w * $cell, $h * $cell)
  $g = [System.Drawing.Graphics]::FromImage($bmp)
  $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::NearestNeighbor
  $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::Half
  $g.DrawImage($small, 0, 0, $w * $cell, $h * $cell)
  $g.Dispose(); $small.Dispose()
  $out = "$OutPrefix$n.png"
  $bmp.Save($out, [System.Drawing.Imaging.ImageFormat]::Png)
  $bmp.Dispose()
  "$out  ${w}x$h cells, step $($m.Step)"
}
