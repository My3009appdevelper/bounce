$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$catalog = Get-Content -Raw -Encoding UTF8 (Join-Path $root 'artwork/catalog.json') | ConvertFrom-Json
function DartString([string]$s) { ($s | ConvertTo-Json -Compress).Replace('$','\$') }
function GetWebpSize([string]$path) {
  $bytes = [IO.File]::ReadAllBytes($path)
  if ([Text.Encoding]::ASCII.GetString($bytes, 0, 4) -cne 'RIFF' -or
      [Text.Encoding]::ASCII.GetString($bytes, 8, 4) -cne 'WEBP') {
    throw "Invalid WebP: $path"
  }
  $offset = 12
  while ($offset + 8 -le $bytes.Length) {
    $tag = [Text.Encoding]::ASCII.GetString($bytes, $offset, 4)
    $length = [BitConverter]::ToUInt32($bytes, $offset + 4)
    $data = $offset + 8
    if ($tag -ceq 'VP8L') {
      if ($length -lt 5 -or $bytes[$data] -ne 0x2f) { throw "Invalid VP8L: $path" }
      $width = 1 + ([int]$bytes[$data + 2] -band 0x3f) * 256 + [int]$bytes[$data + 1]
      $height = 1 + ([int]$bytes[$data + 4] -band 0x0f) * 1024 +
        [int]$bytes[$data + 3] * 4 + (([int]$bytes[$data + 2] -band 0xc0) -shr 6)
      return [pscustomobject]@{ Width = $width; Height = $height }
    }
    $offset += 8 + [int]$length + ([int]$length % 2)
  }
  throw "Lossless WebP data not found: $path"
}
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
  if ($e.file -cnotmatch '^[a-zA-Z0-9_-]+\.webp$' -or $e.color -notmatch '^[0-9a-fA-F]{6}$' -or $e.size -lt 1 -or $e.size -ne [int]$e.size -or $e.sides -lt 3 -or $e.sides -ne [int]$e.sides) { throw "Invalid entry: $id" }
  $asset = "assets/images/fruits/$($e.file)"
  $image = GetWebpSize (Join-Path $root $asset)
  if ($image.Width -ne $e.size -or $image.Height -ne $e.size) { throw "Invalid dimensions: $id" }
  $lines.Add('  PixelArt.fromAsset(')
  $lines.Add("    $(DartString $e.id), $(DartString $e.title), $(DartString $e.englishTitle),")
  $lines.Add("    asset: $(DartString $asset),")
  $lines.Add("    size: $($e.size), sides: $($e.sides), color: 0xff$($e.color.ToLowerInvariant()),")
  $lines.Add('  ),')
}
$lines.Add('];')
$output = Join-Path $root 'lib/shared/artwork/catalog_data.dart'
[IO.File]::WriteAllLines($output, $lines, [Text.UTF8Encoding]::new($false))
dart format $output
if ($LASTEXITCODE -ne 0) { throw 'dart format failed' }
