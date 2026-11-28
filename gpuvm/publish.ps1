# Copies the files GpuVM ships from this fork's build into GpuVM's repo (..\gpu-vm\sunshine, git-ignored there):
# sunshine.exe, tools\sunshine_wgc_capture.exe and VERSION (upstream tag + this fork's commit), and pins them in
# GpuVM's streaming\forks.json (version and SHA-256 of each), which GpuVM's build checks.
param([string]$GpuVM = (Join-Path $PSScriptRoot '..\..\gpu-vm'))
$ErrorActionPreference = 'Stop'
$root = Resolve-Path (Join-Path $PSScriptRoot '..')
$GpuVM = Resolve-Path $GpuVM
$out = Join-Path $GpuVM 'sunshine'
New-Item -ItemType Directory -Force (Join-Path $out 'tools') | Out-Null
Copy-Item (Join-Path $root 'build\sunshine.exe') $out -Force
Copy-Item (Join-Path $root 'build\tools\sunshine_wgc_capture.exe') (Join-Path $out 'tools') -Force
$commit = (git -C $root rev-parse --short HEAD).Trim()
$dirty = if (git -C $root status --porcelain -- src tools cmake) { '-dirty' } else { '' }
$version = "v2026.914.233613+gpuvm.$commit$dirty"
Set-Content (Join-Path $out 'VERSION') $version -Encoding ASCII

$record = Join-Path $GpuVM 'streaming\forks.json'
$text = [IO.File]::ReadAllText($record)
$hashes = @{
    'sunshine.exe' = (Get-FileHash (Join-Path $out 'sunshine.exe') -Algorithm SHA256).Hash.ToLower()
    'tools/sunshine_wgc_capture.exe' = (Get-FileHash (Join-Path $out 'tools\sunshine_wgc_capture.exe') -Algorithm SHA256).Hash.ToLower()
}
$pattern = '(?s)("sunshine"\s*:\s*\{.*?"version"\s*:\s*")[^"]*(")'
if ($text -notmatch $pattern) { throw "$record has no sunshine entry with a version." }
$text = [regex]::Replace($text, $pattern, { param($m) $m.Groups[1].Value + $version + $m.Groups[2].Value })
foreach ($file in $hashes.Keys) {
    $p = '(?s)("sunshine"\s*:\s*\{.*?"' + [regex]::Escape($file) + '"\s*:\s*")[0-9a-fA-F]*(")'
    if ($text -notmatch $p) { throw "$record has no SHA-256 for $file in the sunshine entry." }
    $text = [regex]::Replace($text, $p, { param($m) $m.Groups[1].Value + $hashes[$file] + $m.Groups[2].Value })
}
[IO.File]::WriteAllText($record, $text, (New-Object Text.UTF8Encoding $false))
$hashes.GetEnumerator() | ForEach-Object { '{0}  {1}  {2}' -f $_.Value.Substring(0, 12), $_.Key, $version }
