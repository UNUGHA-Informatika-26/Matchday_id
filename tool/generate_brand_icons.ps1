$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

$root = Split-Path -Parent $PSScriptRoot
$brandDir = Join-Path $root 'assets/branding'
$masterPath = Join-Path $brandDir 'matchday_id_launcher.png'

function New-BrandBitmap([int]$size) {
  $bitmap = [System.Drawing.Bitmap]::new($size, $size)
  $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
  $graphics.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
  $graphics.CompositingQuality = [System.Drawing.Drawing2D.CompositingQuality]::HighQuality
  $graphics.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
  $scale = $size / 1024.0
  $graphics.ScaleTransform([single]$scale, [single]$scale)

  $navy = [System.Drawing.ColorTranslator]::FromHtml('#152640')
  $blue = [System.Drawing.ColorTranslator]::FromHtml('#1769FF')
  $green = [System.Drawing.ColorTranslator]::FromHtml('#183B32')
  $fieldLine = [System.Drawing.Color]::FromArgb(115, 220, 235, 221)
  $ballSeam = [System.Drawing.ColorTranslator]::FromHtml('#152640')
  $gold = [System.Drawing.ColorTranslator]::FromHtml('#D6B879')
  $white = [System.Drawing.Color]::White
  $graphics.Clear($navy)

  $outerPath = New-Object System.Drawing.Drawing2D.GraphicsPath
  $outerPath.AddArc(135,135,210,210,180,90)
  $outerPath.AddArc(679,135,210,210,270,90)
  $outerPath.AddArc(679,679,210,210,0,90)
  $outerPath.AddArc(135,679,210,210,90,90)
  $outerPath.CloseFigure()
  $graphics.FillPath((New-Object System.Drawing.SolidBrush($blue)), $outerPath)

  $fieldPath = New-Object System.Drawing.Drawing2D.GraphicsPath
  $fieldPath.AddArc(215,215,158,158,180,90)
  $fieldPath.AddArc(651,215,158,158,270,90)
  $fieldPath.AddArc(651,651,158,158,0,90)
  $fieldPath.AddArc(215,651,158,158,90,90)
  $fieldPath.CloseFigure()
  $graphics.FillPath((New-Object System.Drawing.SolidBrush($green)), $fieldPath)

  $linePen = New-Object System.Drawing.Pen($fieldLine, 14)
  $graphics.DrawLine($linePen, 512, 222, 512, 802)
  $graphics.DrawLine($linePen, 222, 512, 802, 512)
  $graphics.DrawEllipse($linePen, 386, 386, 252, 252)

  $graphics.FillEllipse((New-Object System.Drawing.SolidBrush($white)), 327,327,370,370)
  $pentagon = New-Object 'System.Drawing.PointF[]' 5
  for ($i = 0; $i -lt 5; $i++) {
    $angle = (-90 + 72 * $i) * [Math]::PI / 180
    $pentagon[$i] = New-Object System.Drawing.PointF([single](512 + 78 * [Math]::Cos($angle)), [single](512 + 78 * [Math]::Sin($angle)))
  }
  $graphics.FillPolygon((New-Object System.Drawing.SolidBrush($ballSeam)), $pentagon)
  $seamPen = New-Object System.Drawing.Pen($ballSeam, 20)
  $seamPen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
  $seamPen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
  for ($i = 0; $i -lt 5; $i++) {
    $angle = (-90 + 72 * $i) * [Math]::PI / 180
    $graphics.DrawLine($seamPen, $pentagon[$i].X, $pentagon[$i].Y, [single](512 + 177 * [Math]::Cos($angle)), [single](512 + 177 * [Math]::Sin($angle)))
  }
  $graphics.DrawEllipse((New-Object System.Drawing.Pen($ballSeam, 15)), 327,327,370,370)
  $graphics.FillEllipse((New-Object System.Drawing.SolidBrush($gold)), 502,502,20,20)

  $graphics.Dispose()
  return $bitmap
}

function Save-BrandPng([int]$size, [string]$path) {
  $bitmap = New-BrandBitmap $size
  $bitmap.Save($path, [System.Drawing.Imaging.ImageFormat]::Png)
  $bitmap.Dispose()
}

Save-BrandPng 1024 $masterPath

$androidSizes = @{
  'mipmap-mdpi' = 48
  'mipmap-hdpi' = 72
  'mipmap-xhdpi' = 96
  'mipmap-xxhdpi' = 144
  'mipmap-xxxhdpi' = 192
}
foreach ($density in $androidSizes.Keys) {
  Save-BrandPng $androidSizes[$density] (Join-Path $root "android/app/src/main/res/$density/ic_launcher.png")
}

$iosDir = Join-Path $root 'ios/Runner/Assets.xcassets/AppIcon.appiconset'
$contents = Get-Content (Join-Path $iosDir 'Contents.json') -Raw | ConvertFrom-Json
foreach ($entry in $contents.images) {
  if ($entry.filename -and $entry.size -match '^([0-9.]+)x') {
    $pixels = [int][Math]::Round(([double]$Matches[1]) * [double]($entry.scale.TrimEnd('x')))
    Save-BrandPng $pixels (Join-Path $iosDir $entry.filename)
  }
}

Save-BrandPng 192 (Join-Path $root 'web/icons/Icon-192.png')
Save-BrandPng 512 (Join-Path $root 'web/icons/Icon-512.png')
Save-BrandPng 192 (Join-Path $root 'web/icons/Icon-maskable-192.png')
Save-BrandPng 512 (Join-Path $root 'web/icons/Icon-maskable-512.png')
Save-BrandPng 64 (Join-Path $root 'web/favicon.png')

$macDir = Join-Path $root 'macos/Runner/Assets.xcassets/AppIcon.appiconset'
$macSizes = @{
  'app_icon_16.png' = 16
  'app_icon_32.png' = 32
  'app_icon_64.png' = 64
  'app_icon_128.png' = 128
  'app_icon_256.png' = 256
  'app_icon_512.png' = 512
  'app_icon_1024.png' = 1024
}
foreach ($name in $macSizes.Keys) {
  Save-BrandPng $macSizes[$name] (Join-Path $macDir $name)
}

$windowsBitmap = New-BrandBitmap 256
$iconHandle = $windowsBitmap.GetHicon()
$windowsIcon = [System.Drawing.Icon]::FromHandle($iconHandle)
$iconStream = [System.IO.File]::Create((Join-Path $root 'windows/runner/resources/app_icon.ico'))
$windowsIcon.Save($iconStream)
$iconStream.Dispose()
$windowsIcon.Dispose()
$windowsBitmap.Dispose()
if (-not ('MatchdayIconCleanup' -as [type])) {
  Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class MatchdayIconCleanup {
  [DllImport("user32.dll", SetLastError = true)]
  public static extern bool DestroyIcon(IntPtr handle);
}
'@
}
[void][MatchdayIconCleanup]::DestroyIcon($iconHandle)
