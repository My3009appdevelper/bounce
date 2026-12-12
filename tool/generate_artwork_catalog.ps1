$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$root = Split-Path -Parent $PSScriptRoot
$catalog = Get-Content -Raw -Encoding UTF8 (Join-Path $root 'artwork/catalog.json') | ConvertFrom-Json
function DartString([string]$s) { ($s | ConvertTo-Json -Compress).Replace('$','\$') }
$lines = [System.Collections.Generic.List[string]]::new()
$lines.Add('// Generated from artwork/catalog.json.')
$lines.Add("part of 'pixel_art.dart';")
$lines.Add('const _campaignOrder = [')
$order = @($catalog.campaign)
if ($order.Count -eq 0 -or @($order | Select-Object -Unique).Count -ne $order.Count) { throw 'Invalid campaign' }
foreach ($id in $order) { $lines.Add("  $(DartString $id),") }
$lines.Add('];')
$lines.Add('final _importedArtwork = <PixelArt>[')
foreach ($id in $order) {
  $matches = @($catalog.images | Where-Object { $_.id -ceq $id })
  if ($matches.Count -ne 1) { throw "Missing or duplicate ID: $id" }
  $e = $matches[0]
  if ($e.file -cnotmatch '^[a-zA-Z0-9_-]+\.png$' -or $e.color -notmatch '^[0-9a-fA-F]{6}$' -or $e.size -lt 1 -or $e.size -ne [int]$e.size -or $e.sides -lt 3 -or $e.sides -ne [int]$e.sides) { throw "Invalid entry: $id" }
  $asset = "assets/images/fruits/$($e.file)"
  $image = [Drawing.Bitmap]::new((Join-Path $root $asset))
  try { if ($image.Width -ne $e.size -or $image.Height -ne $e.size) { throw "Invalid dimensions: $id" } } finally { $image.Dispose() }
  $lines.Add('  PixelArt.fromAsset(')
  $lines.Add("    $(DartString $e.id), $(DartString $e.title), $(DartString $e.englishTitle),")
  $lines.Add("    asset: $(DartString $asset),")
  $lines.Add("    size: $($e.size), sides: $($e.sides), color: 0xff$($e.color.ToLowerInvariant()),")
  $lines.Add('  ),')
}
$lines.Add('];')
$output = Join-Path $root 'lib/catalog_data.dart'
[IO.File]::WriteAllLines($output, $lines, [Text.UTF8Encoding]::new($false))
dart format $output
if ($LASTEXITCODE -ne 0) { throw 'dart format failed' }
