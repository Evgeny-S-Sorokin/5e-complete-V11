[CmdletBinding()]
param(
  [Parameter(Mandatory)][string]$Source,
  [Parameter(Mandatory)][string]$Destination,
  [Parameter(Mandatory)][string]$Manifest
)
$ErrorActionPreference='Stop'
$src=(Resolve-Path -LiteralPath $Source).Path
$dst=[IO.Path]::GetFullPath($Destination)
$manifestPath=[IO.Path]::GetFullPath($Manifest)
if($dst.StartsWith($src.TrimEnd('\')+'\',[StringComparison]::OrdinalIgnoreCase) -or $dst.Equals($src,[StringComparison]::OrdinalIgnoreCase)){throw 'Destination must be outside source'}
if(Test-Path -LiteralPath $dst){throw 'Destination exists; select a new staging directory'}
if(Test-Path -LiteralPath $manifestPath){throw 'Manifest exists; select a new manifest path'}
if($manifestPath.StartsWith($src.TrimEnd('\')+'\',[StringComparison]::OrdinalIgnoreCase) -or $manifestPath.StartsWith($dst.TrimEnd('\')+'\',[StringComparison]::OrdinalIgnoreCase)){throw 'Manifest must be outside source and stage'}
$package=Get-Content -LiteralPath (Join-Path $src 'module.json') -Raw|ConvertFrom-Json
# Preserve numeric *.log WAL files. Only LevelDB process lock and diagnostic logs are excluded.
$locks=[Collections.Generic.List[IO.FileStream]]::new()
$excluded=[Collections.Generic.List[string]]::new()
function Get-PersistentFiles([string]$Base){
  $files=@(Get-ChildItem -LiteralPath $Base -Recurse -File -Force|Sort-Object FullName)
  foreach($file in $files){
    $rel=$file.FullName.Substring($Base.Length).TrimStart('\').Replace('\','/')
    if(($file.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0){throw "Reparse point: $rel"}
    if($rel -match '^packs/[^/]+/(LOCK|LOG|LOG\.old)$'){continue}
    [pscustomobject]@{Path=$rel;Bytes=$file.Length;SHA256=(Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash.ToLowerInvariant()}
  }
}
try {
  $dirs=@(Get-ChildItem -LiteralPath $src -Recurse -Directory -Force)
  foreach($d in $dirs){if(($d.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0){throw 'Source contains a directory reparse point'}}
  foreach($p in $package.packs){
    $path=Join-Path $src $p.path
    $pack=(Resolve-Path -LiteralPath $path).Path
    if(-not $pack.StartsWith((Join-Path $src 'packs')+'\',[StringComparison]::OrdinalIgnoreCase)){throw "Pack path outside source: $($p.name)"}
    $lock=Join-Path $pack 'LOCK'
    # Never create or remove a source LOCK. Fail if active or unavailable.
    $locks.Add([IO.File]::Open($lock,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::None))
    $current=(Get-Content -LiteralPath (Join-Path $pack 'CURRENT') -Raw).Trim()
    if($current -notmatch '^MANIFEST-\d+$' -or -not(Test-Path -LiteralPath (Join-Path $pack $current) -PathType Leaf)){throw "Missing manifest target: $($p.name)"}
  }
  $before=@(Get-PersistentFiles $src)
  foreach($f in Get-ChildItem -LiteralPath $src -Recurse -File -Force){$r=$f.FullName.Substring($src.Length).TrimStart('\').Replace('\','/');if($r -match '^packs/[^/]+/(LOCK|LOG|LOG\.old)$'){$excluded.Add($r)}}
  New-Item -ItemType Directory -Path $dst |Out-Null
  foreach($f in $before){
    $from=Join-Path $src $f.Path; $to=Join-Path $dst $f.Path
    $dir=Split-Path $to -Parent
    if(-not(Test-Path -LiteralPath $dir)){New-Item -ItemType Directory -Path $dir -Force|Out-Null}
    [IO.File]::Copy($from,$to,$false)
  }
  $after=@(Get-PersistentFiles $src); $staged=@(Get-PersistentFiles $dst)
  $b=ConvertTo-Json -InputObject $before -Depth 4 -Compress
  if($b -cne (ConvertTo-Json -InputObject $after -Depth 4 -Compress)){throw 'Source changed during copy; do not use stage'}
  if($b -cne (ConvertTo-Json -InputObject $staged -Depth 4 -Compress)){throw 'Staged asset mismatch; do not use stage'}
  $digest=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($b))).ToLowerInvariant()
  $result=[ordered]@{verified=$true;sourceModuleId=$package.id;version=$package.version;packCount=@($package.packs).Count;persistentFileCount=$before.Count;persistentBytes=($before|Measure-Object -Property Bytes -Sum).Sum;manifestSHA256=$digest;excludedTransient=$excluded.ToArray();files=$before}
  $result|ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $manifestPath -Encoding utf8
  [pscustomobject]@{verified=$true;packCount=$result.packCount;persistentFileCount=$result.persistentFileCount;persistentBytes=$result.persistentBytes;excludedCount=$excluded.Count;manifestSHA256=$digest}|ConvertTo-Json -Compress
} finally {
  foreach($handle in $locks){$handle.Dispose()}
}
