# Read-only. Default output lists candidates, never a deletion command.
# -All includes protected assets. -Check rejects broken literal paths and sidecars.
[CmdletBinding()]
param([switch]$All, [switch]$Check, [switch]$FailOnCandidate)

$ErrorActionPreference = 'Stop'
$project = (Get-Item -LiteralPath "$PSScriptRoot/..").FullName
$repo = Split-Path (Split-Path $project)
$media = '(?:png|jpe?g|webp|svg|wav|ogg|mp3|glb|obj)'
$references = [Collections.Generic.Dictionary[string,string]]::new([StringComparer]::Ordinal)
$paths = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
$issues = [Collections.Generic.List[string]]::new()
$images = [Collections.Generic.List[IO.FileInfo]]::new()
$sidecars = [Collections.Generic.List[string]]::new()

function Read-AssetReferences([string]$file, [string]$label, [bool]$local) {
    $body = [IO.File]::ReadAllText($file).Replace('\','/')
    # A reference can be a full URI, a relative texture path, or an import UID.
    foreach ($hit in [regex]::Matches($body, "uid://[a-z0-9]+|(?:[\w.-]+/)*[\w.-]+\.$media\b")) {
        $key = $hit.Value -creplace '^.*?AlchemyGodot/', ''
        if (!$local -and $key -notmatch '/') { continue }
        if (!$references.ContainsKey($key)) { $references[$key] = $label }
    }
    if ($local) {
        foreach ($hit in [regex]::Matches($body, "res://([\w./-]+\.$media)[\x22\x27]")) {
            $key = $hit.Groups[1].Value
            if ($key.StartsWith('.godot/')) { continue }
            if ($key.StartsWith('../')) {
                if (!(Test-Path -LiteralPath "$project/$key")) { $issues.Add("$label missing $key") }
            } elseif (!$paths.Contains($key)) { $issues.Add("$label missing $key") }
        }
    }
}

$top = Get-ChildItem -LiteralPath $project -File
foreach ($dir in Get-ChildItem -LiteralPath $project -Directory) {
    if ($dir.Name -in '.godot','Evidence','.git' -or $dir.Attributes -band [IO.FileAttributes]::ReparsePoint) { continue }
    $top += @(Get-ChildItem -LiteralPath $dir.FullName -File -Recurse)
}
foreach ($file in $top) {
    $path = $file.FullName.Substring($project.Length+1).Replace('\','/')
    [void]$paths.Add($path)
    if ($path -match '^Docs/') { continue }
    if ($path -match "\.$media$") { $images.Add($file) }
    if ($path -match "\.$media\.import$") { $sidecars.Add($path) }
}
foreach ($path in $paths) {
    if ($path -match '\.(gd|tscn|tres|res|gdshader|gdshaderinc|godot|cfg|json|csv|tsv|mjs|js|py|ps1|cmd)$' -and
        $path -ne 'tools/audit_unused_art.ps1') {
        Read-AssetReferences "$project/$path" $path ($path -match '\.(gd|tscn|tres|godot)$')
    }
}
foreach ($dir in '05_Art','04_工具与协作/交付物','04_工具与协作/项目检查','01_Skill/安装脚本','03_Build','04_Web') {
    if (!(Test-Path -LiteralPath "$repo/$dir" -PathType Container)) { continue }
    foreach ($file in Get-ChildItem -LiteralPath "$repo/$dir" -Recurse -File) {
        if ($file.Extension -match '^\.(md|py|js|mjs|ts|cs|ps1|cmd|bat|gd|json|cfg|tscn|tres)$') {
            Read-AssetReferences $file.FullName $file.FullName.Substring($repo.Length+1) $false
        }
    }
}
foreach ($path in $sidecars) {
    if (!$paths.Contains($path.Substring(0,$path.Length-7))) { $issues.Add("Orphan $path") }
}

# Map indirect loads that would otherwise look like unreferenced files.
$dynamic = [ordered]@{
    '^art/hd2d/' = 'tools/hd2d/verify_pack.py'
    '^art/village_hd/npcs/hd2d/' = 'scripts/hd2d/character_art.gd'
    '^art/ui/wilds_atlas/' = 'scripts/expedition_rebuild/atlas_v5.gd'
    '^art/vfx/family/' = 'scripts/fx/skill_family_palette.gd'
    '^art/village_v2/full_restoration/' = 'scripts/village_v2_faceted_landmark.gd'
    '^art/village_v2/farm_crops/' = 'scripts/village_v2_full_layout.gd'
    '^art/lilita_motion/(front|back)\.png$' = 'Lilita source art'
}
$bake = 'tools/bake_skill_family_palettes.gd'
$recipe = [IO.File]::ReadAllText("$project/$bake")
$candidates = 0
foreach ($file in $images) {
    $path = $file.FullName.Substring($project.Length+1).Replace('\','/')
    $bytes = $file.Length
    $uid = ''
    if ($paths.Contains("$path.import")) {
        $meta = Get-Item -LiteralPath "$project/$path.import"
        $bytes += $meta.Length
        $text = [IO.File]::ReadAllText($meta.FullName)
        $uid = [regex]::Match($text,'uid://[a-z0-9]+').Value
        if (!$text.Contains('source_file="res://' + $path + '"')) { $issues.Add("Stale $path.import") }
    } elseif ($path -notmatch '^tools/') {
        $issues.Add("Missing $path.import")
    }
    $reason = $references[$path]
    if (!$reason -and $uid) { $reason = $references[$uid] }
    if (!$reason) { $reason = $references[$file.Name] }
    if (!$reason -and $path -match '^art/village_v2/') {
        $reason = $references[$path.Substring('art/village_v2/'.Length)]
    }
    if (!$reason -and $path -match '^art/vfx/(.+)/[^/]+$') {
        $folder = $Matches[1] + '/'
        $constant = [regex]::Match($recipe,'const (\w+) := "' + [regex]::Escape($folder) + '"')
        $group = if ($constant.Success) { $constant.Groups[1].Value } else { '"' + $folder + '"' }
        if ($recipe -cmatch ([regex]::Escape($group) + ':\s*(?:CONTACT \+ )?"[^"]*\b' +
                [regex]::Escape($file.BaseName) + '\b')) { $reason = $bake }
    }
    if (!$reason) {
        foreach ($pattern in $dynamic.Keys) {
            if ($path -cmatch $pattern) { $reason = $dynamic[$pattern]; break }
        }
    }
    if (!$reason) { $candidates++ }
    if ($All -or !$reason) {
        [pscustomobject]@{ Path=$path; Bytes=$bytes; Candidate=!$reason; KeptBy=$reason }
    }
}
Write-Verbose "$($images.Count) assets, $candidates candidates, $($issues.Count) broken references or imports."
if ($Check -and $issues.Count) { throw ($issues -join [Environment]::NewLine) }
if ($FailOnCandidate -and $candidates) { throw "$candidates assets need review" }
