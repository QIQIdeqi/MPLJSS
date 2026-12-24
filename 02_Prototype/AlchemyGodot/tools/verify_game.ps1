# PowerShell 7. Pass an external output folder and the path to the Godot executable.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Godot,
    [Parameter(Mandatory)][string]$Output,
    [switch]$SkipImport,
    [string[]]$Only = @(),
    [switch]$Benchmark,
    [switch]$Visual
)
$ErrorActionPreference = 'Stop'
$project = (Get-Item -LiteralPath "$PSScriptRoot/..").FullName
$engine = (Get-Command -Name $Godot -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
$root = [IO.Path]::GetFullPath($Output)
if ($root -eq $project -or $root.StartsWith($project+[IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase)) {
    throw 'Use an output directory outside the game.'
}
$batch = Join-Path $root ("verify-" + (Get-Date -Format 'yyyyMMdd-HHmmss') + '-' + $PID)
[void][IO.Directory]::CreateDirectory($batch)
$cases = [ordered]@{
    'guided_departure_smoke' = 'GUIDED DEPARTURE (\d+)/\1\b'
    'village_short_dialogue_smoke' = 'VILLAGE_SHORT_DIALOGUE .*failures=0'
    'story_dialogue_smoke' = 'STORY_DIALOGUE .*failures=0'
    'hd2d_menu_smoke' = 'HD2D_MENU .*failures=0'
    'workshop_lookup' = 'LOOKUP .*"failures":0'
    'workshop_menu_furnace_smoke' = 'WORKSHOP_MENU_FURNACE_PASS'
    'quality_build_flow' = 'QUALITY_BUILD_FLOW .*failures=0'
    'quality_fusion_rules' = 'FUSION_RULES .*failures=0'
    'quality_resonance_catalysts' = 'CATALYST_FLOW .*failures=0'
    'skill_test_stage_smoke' = 'SKILL_TEST_STAGE .*failures=0'
    'hd2d_characters_smoke' = 'HD2D_CHARACTERS_PASS .*failures=0'
    'hd2d_village_smoke' = 'VILLAGE_MAIN_V2 failures=0'
    'hd2d_alchemy_smoke' = 'HD2D_ALCHEMY .*failures=0'
}
$render = [ordered]@{
    'hd2d_review' = 'REVIEW_END .*failures=0'
    'hd2d_combat_review' = 'HD2D COMBAT review .*failures=0'
    'skill_art_pass' = 'SKILL_ART cases=49 failures=0'
    'resonance_ultimate_visual_review' = 'ULTIMATE_FX_REVIEW .*failures=0'
}
function Invoke-IsolatedGodot([string]$Name,[string]$Marker,[bool]$WithDisplay) {
    $dir = Join-Path $batch $Name
    $log = Join-Path $dir 'engine.log'
    [void][IO.Directory]::CreateDirectory($dir)
    $opts = [Diagnostics.ProcessStartInfo]::new()
    $opts.FileName = $engine
    $opts.UseShellExecute = $false
    $opts.WorkingDirectory = $project
    $opts.CreateNoWindow = $true
    $opts.WindowStyle = 'Hidden'
    foreach ($variable in 'APPDATA','LOCALAPPDATA','USERPROFILE','HOME','TEMP','TMP','TMPDIR','XDG_DATA_HOME','XDG_CONFIG_HOME','XDG_CACHE_HOME') {
        $opts.Environment[$variable] = $dir
    }
    $opts.Environment['HD_FRAMES'] = $dir
    $argv = @('--path',$project,'--log-file',$log,'--audio-driver','Dummy')
    if ($WithDisplay) {
        $argv += @('--windowed','--resolution','1280x720','--disable-vsync','--fixed-fps',$(if ($Name -eq 'skill_art_pass') {'30'} else {'60'}))
    } else {
        $argv += '--headless'
    }
    if ($Name -eq 'import') {
        $argv += '--import'
    } else {
        $argv += @('--script',"res://tests/$Name.gd",'--')
        # The guided entry test needs the real save transaction in this run's isolated profile.
        if ($Name -ne 'guided_departure_smoke') { $argv += '--migration-test' }
        if ($Name -eq 'workshop_lookup' -and $Benchmark) { $argv += '--lookup-benchmark' }
        if ($Name -eq 'skill_art_pass') { $argv += '--verify-hits' }
    }
    foreach ($arg in $argv) { $opts.ArgumentList.Add($arg) }
    $process = [Diagnostics.Process]::Start($opts)
    try {
        $timer = [Diagnostics.Stopwatch]::StartNew()
        while (!$process.WaitForExit(1000)) {
            $failed = (Test-Path -LiteralPath $log) -and
                (Select-String -LiteralPath $log -Quiet -Pattern '^(SCRIPT ERROR|SHADER ERROR):')
            if ($failed -or $timer.Elapsed.TotalMinutes -ge 5) {
                if (!$process.HasExited) { $process.Kill($true) }
                throw "Script failure or timeout running $Name. See $log"
            }
        }
        $text = [IO.File]::ReadAllText($log)
        if ($process.ExitCode -ne 0 -or $text -match '(?m)^(SCRIPT ERROR|SHADER ERROR|ERROR|FAIL)[: ]' -or $text -notmatch $Marker) {
            throw "Failed $Name (exit $($process.ExitCode)). See $log"
        }
        Write-Host "PASS $Name"
    } finally {
        $process.Dispose()
    }
}
Write-Host "Logs $batch"
if ($Visual) {
    foreach ($name in $render.Keys) { $cases.Add($name,$render[$name]) }
}
foreach ($name in $Only) {
    if (!$cases.Contains($name)) { throw "Unknown or disabled check $name" }
}
if (!$SkipImport) { Invoke-IsolatedGodot 'import' 'Godot Engine' $false }
foreach ($entry in $cases.GetEnumerator()) {
    if (!$Only.Count -or $entry.Key -in $Only) {
        Invoke-IsolatedGodot $entry.Key $entry.Value ($render.Contains($entry.Key))
    }
}
