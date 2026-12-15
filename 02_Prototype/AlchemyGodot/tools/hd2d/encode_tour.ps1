#requires -Version 7.0
<#
.SYNOPSIS
    Encode the 69 second in-engine review captured by tests/hd2d_tour.gd.
    Requires FFmpeg with libx264 and AAC. Uses only the game's own WAVs.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Frames,
    [Parameter(Mandatory)][string]$Output,
    [string]$FFmpeg = 'ffmpeg'
)
$ErrorActionPreference = 'Stop'
$folder = (Resolve-Path -LiteralPath $Frames).Path
$game = (Resolve-Path -LiteralPath "$PSScriptRoot/../..").Path
$film = [IO.Path]::GetFullPath($Output, (Get-Location).Path)
if ([IO.Path]::GetExtension($film) -ne '.mp4' -or (Test-Path -LiteralPath $film)) {
    throw 'Choose an unused output path ending in .mp4'
}
$actual = @(Get-ChildItem -LiteralPath $folder -Filter '*.jpg' -File | Sort-Object Name)
if ($actual.Count -ne 4140) { throw "Expected 4140 frames, found $($actual.Count)" }
for ($n = 0; $n -lt $actual.Count; $n++) {
    if ($actual[$n].Name -ne ('{0:d5}.jpg' -f $n) -or $actual[$n].Length -eq 0) {
        throw "Missing or empty frame $n"
    }
}
# Use the unaltered 60 Hz engine frame indices for chapter boundaries.
$chapters = [ordered]@{
    '格雷弗德的晨光' = 0
    '沿河过桥' = 240
    '暮色与夜雨' = 660
    '广场初雪' = 1020
    '药房与队长' = 1200
    '工房与出战' = 1620
    '格雷弗德外围' = 2040
    '四系与组合技' = 2340
    '峡谷与古树' = 2700
    '贵族庄园' = 3180
    '五场首领战' = 3360
    '归途' = 4050
}
$meta = @(';FFMETADATA1','title=冒牌炼金术士 · HD-2D 实机导览',
    'comment=脚本控制的游戏画面。部分镜头加速昼夜、调整相机或隐藏界面。配乐剪自工程音轨。')
$times = @($chapters.Values) + @(4140)
$index = 0
foreach ($title in $chapters.Keys) {
    $meta += '[CHAPTER]', 'TIMEBASE=1/60', "START=$($times[$index])", "END=$($times[$index + 1])", "title=$title"
    $index++
}
$manifest = "$film.ffmetadata"
if (Test-Path -LiteralPath $manifest) { throw "Chapter file exists $manifest" }
$meta | Set-Content -LiteralPath $manifest -Encoding utf8NoBOM
$mix = '[1:a][2:a]acrossfade=d=1.10:c1=qsin:c2=qsin[ab];' +
    '[ab][3:a]acrossfade=d=1.10:c1=qsin:c2=qsin[abc];' +
    '[abc][4:a]acrossfade=d=1.10:c1=qsin:c2=qsin,atrim=duration=69,' +
    'afade=t=in:st=0:d=0.45,afade=t=out:st=67.7:d=1.3,alimiter=limit=0.9:level=0[a]'
$argsFilm = @('-nostdin','-n','-hide_banner','-loglevel','error','-framerate','60','-start_number','0',
    '-i',"$folder/%05d.jpg")
foreach ($track in 'Menu','Village','Field','Boss') {
    $argsFilm += '-i',"$game/audio/Music_$track.wav"
}
$argsFilm += '-f','ffmetadata','-i',$manifest,'-map_metadata','5','-map_chapters','5',
    '-filter_complex',$mix,'-map','0:v:0','-map','[a]',
    '-vf','scale=in_range=full:out_range=tv:in_color_matrix=bt601:out_color_matrix=bt709,format=yuv420p',
    '-c:v','libx264','-threads','10','-preset','fast','-crf','16',
    '-colorspace','bt709','-color_primaries','bt709','-color_trc','bt709',
    '-c:a','aac','-b:a','192k','-movflags','+faststart','-t','69',$film
& $FFmpeg @argsFilm
if ($LASTEXITCODE) { throw "Encoding failed ($LASTEXITCODE)" }
$result = & $FFmpeg -nostdin -hide_banner -v error -xerror -i $film -map 0:v:0 -map 0:a:0 -progress pipe:1 -f null -
if ($LASTEXITCODE -or $result -notcontains 'frame=4140' -or $result -notcontains 'progress=end') {
    throw 'Decode check failed'
}
"TOUR_MP4 frames=4140 chapters=$($chapters.Count) sha256=$((Get-FileHash -LiteralPath $film).Hash)"
