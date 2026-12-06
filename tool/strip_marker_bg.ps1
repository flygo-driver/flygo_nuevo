# PNG transparente: flood-fill de fondo desde los bordes (negro / blanco / verde).
param(
    [string]$Source = "",
    [string]$Dest = "",
    [int]$TargetSize = 384
)
Add-Type -AssemblyName System.Drawing

function Test-Bg([int]$r, [int]$g, [int]$b) {
    if ($r -lt 48 -and $g -lt 48 -and $b -lt 48) { return $true }
    if ($r -gt 235 -and $g -gt 235 -and $b -gt 235) { return $true }
    if ($g -gt 155 -and $r -lt 140 -and $b -lt 140) { return $true }
    $max = [Math]::Max($r, [Math]::Max($g, $b))
    $min = [Math]::Min($r, [Math]::Min($g, $b))
    if (($max - $min) -lt 14 -and $max -gt 175) { return $true }
    return $false
}

$loaded = [System.Drawing.Bitmap]::FromFile($Source)
$scale = [Math]::Min(1.0, $TargetSize / [double][Math]::Max($loaded.Width, $loaded.Height))
$w = [int][Math]::Round($loaded.Width * $scale)
$h = [int][Math]::Round($loaded.Height * $scale)
$src = New-Object System.Drawing.Bitmap $w, $h
$g = [System.Drawing.Graphics]::FromImage($src)
$g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
$g.DrawImage($loaded, 0, 0, $w, $h)
$g.Dispose()
$loaded.Dispose()

$alpha = New-Object byte[] ($w * $h)
for ($y = 0; $y -lt $h; $y++) {
    for ($x = 0; $x -lt $w; $x++) {
        $c = $src.GetPixel($x, $y)
        $alpha[$y * $w + $x] = 255
    }
}

$q = [System.Collections.Generic.Queue[int]]::new()
function TrySeed($x, $y) {
    $i = $y * $w + $x
    if ($alpha[$i] -eq 0) { return }
    $c = $src.GetPixel($x, $y)
    if (-not (Test-Bg $c.R $c.G $c.B)) { return }
    $alpha[$i] = 0
    $q.Enqueue($i)
}
for ($x = 0; $x -lt $w; $x++) {
    TrySeed $x 0
    TrySeed $x ($h - 1)
}
for ($y = 0; $y -lt $h; $y++) {
    TrySeed 0 $y
    TrySeed ($w - 1) $y
}

while ($q.Count -gt 0) {
    $i = $q.Dequeue()
    $x = $i % $w
    $y = [int][Math]::Floor($i / $w)
    foreach ($nb in @(@($x + 1, $y), @($x - 1, $y), @($x, $y + 1), @($x, $y - 1))) {
        $nx = $nb[0]; $ny = $nb[1]
        if ($nx -lt 0 -or $ny -lt 0 -or $nx -ge $w -or $ny -ge $h) { continue }
        $ni = $ny * $w + $nx
        if ($alpha[$ni] -eq 0) { continue }
        $c = $src.GetPixel($nx, $ny)
        if (Test-Bg $c.R $c.G $c.B) {
            $alpha[$ni] = 0
            $q.Enqueue($ni)
        }
    }
}

$out = New-Object System.Drawing.Bitmap $w, $h, ([System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
for ($y = 0; $y -lt $h; $y++) {
    for ($x = 0; $x -lt $w; $x++) {
        $c = $src.GetPixel($x, $y)
        $a = $alpha[$y * $w + $x]
        $out.SetPixel($x, $y, [System.Drawing.Color]::FromArgb($a, $c.R, $c.G, $c.B))
    }
}
$src.Dispose()
$out.Save($Dest, [System.Drawing.Imaging.ImageFormat]::Png)
$out.Dispose()
Write-Host "OK: $Dest (${w}x${h})"