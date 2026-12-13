<#
.SYNOPSIS
    Converts the melody of a Standard MIDI File (.mid) into ram128x8.mif, the Memory
    Initialization File for the 128-step sequence RAM (ram128x8port2). Recompile in Quartus
    after changing it; the RAM is loaded when the FPGA is configured.

.DESCRIPTION
    Each output word is {enable, note[6:0]}: 0x80 + MIDI note plays that note, 00 is a rest.
    The memory is monophonic, so:
      * one track is used (by default the track with the most notes, ignoring drums on
        MIDI channel 10); run with -List to see the tracks and pick one with -Track.
      * when several notes start on the same step (a chord), the highest note is kept.
    Note starts are rounded to the nearest step. By default a step only holds a note on
    the step where it starts and longer notes are followed by rests; with -Hold the note
    is repeated on every step it is held (the sequencer re-strikes it each step).
    The output is always 128 steps: extra notes are dropped, a short melody is padded with rests.

.PARAMETER MidiFile
    The .mid file to convert.
.PARAMETER OutFile
    Output path. Default: ram128x8.mif next to this script. An existing file is only
    overwritten with -Force.
.PARAMETER Track
    Track index to use (see -List). Default: the track with the most notes.
.PARAMETER Channel
    Only use notes on this MIDI channel, 1-16. Default: all channels (except 10 when the
    track is picked automatically).
.PARAMETER StepNote
    Note value of one step: 4 = quarter, 8 = eighth (default), 16 = sixteenth, 32.
    With the current TICK_CYCLES a step is 150 ms, so 8 plays at quarter = 100 BPM.
.PARAMETER StartBeat
    Skip this many quarter-note beats from the start of the file (e.g. an introduction).
.PARAMETER Transpose
    Semitones added to every note.
.PARAMETER PerLine
    Steps between measure comments in the output (cosmetic). Default: one measure, from the
    file's time signature.
.PARAMETER Hold
    Repeat each note on every step it is held instead of following it with rests.
.PARAMETER List
    Only print the tracks in the file; write nothing.
.PARAMETER Force
    Overwrite OutFile if it exists.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\midi2hex.ps1 tune.mid -List
.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\midi2hex.ps1 tune.mid -Track 1 -StartBeat 8 -Force
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true, Position = 0)] [string] $MidiFile,
    [string] $OutFile = (Join-Path $PSScriptRoot 'ram128x8.mif'),
    [int] $Track = -1,
    [ValidateRange(0, 16)] [int] $Channel = 0,
    [ValidateSet(4, 8, 16, 32)] [int] $StepNote = 8,
    [ValidateRange(0, 100000)] [double] $StartBeat = 0,
    [ValidateRange(-127, 127)] [int] $Transpose = 0,
    [ValidateRange(0, 128)] [int] $PerLine = 0,
    [switch] $Hold,
    [switch] $List,
    [switch] $Force
)

$ErrorActionPreference = 'Stop'
$STEPS = 128                                   # entries in step_memory

# ---------------------------------------------------------------- MIDI file reader
$bytes = [IO.File]::ReadAllBytes((Resolve-Path -LiteralPath $MidiFile).ProviderPath)
$script:pos = 0

function Read-U8 {
    if ($script:pos -ge $bytes.Length) { throw "Unexpected end of file (MIDI file is truncated or corrupt)." }
    $b = [int]$bytes[$script:pos]; $script:pos++; return $b
}
function Read-UInt([int]$n) {                  # big-endian unsigned
    [int64]$v = 0
    for ($i = 0; $i -lt $n; $i++) { $v = $v * 256 + (Read-U8) }
    return $v
}
function Read-VarLen {                         # MIDI variable-length quantity
    [int64]$v = 0
    do { $b = Read-U8; $v = ($v -shl 7) -bor ($b -band 0x7F) } while ($b -band 0x80)
    return $v
}
function Read-Ascii([int]$n) {
    $s = [Text.Encoding]::ASCII.GetString($bytes, $script:pos, [Math]::Min($n, $bytes.Length - $script:pos))
    $script:pos += $n; return $s
}

if ((Read-Ascii 4) -ne 'MThd') { throw "$MidiFile is not a Standard MIDI File (no MThd header)." }
$hdrLen   = Read-UInt 4
$format   = Read-UInt 2
$nTracks  = Read-UInt 2
$division = Read-UInt 2
$script:pos += $hdrLen - 6
if ($division -band 0x8000) { throw "SMPTE time division is not supported (only ticks per quarter note)." }
$ppq = [int]$division

$notes      = New-Object System.Collections.Generic.List[object]
$trackNames = @{}
$timeSig    = $null                            # first time signature: @{Num; Den}

$t = 0
while ($t -lt $nTracks -and $script:pos -lt $bytes.Length) {
    $id  = Read-Ascii 4
    $len = Read-UInt 4
    $end = $script:pos + $len
    if ($id -ne 'MTrk') { $script:pos = $end; continue }   # skip unknown chunks

    [int64]$tick = 0
    $status = 0
    $open = @{}                                # "channel:pitch" -> queue of start ticks
    while ($script:pos -lt $end) {
        $tick += Read-VarLen
        $b = Read-U8
        if ($b -eq 0xFF) {                     # meta event
            $type = Read-U8; $mlen = Read-VarLen
            if ($type -eq 0x03 -and -not $trackNames.ContainsKey($t)) {
                $trackNames[$t] = [Text.Encoding]::ASCII.GetString($bytes, $script:pos, $mlen)
            } elseif ($type -eq 0x58 -and $null -eq $timeSig -and $mlen -ge 2) {
                $timeSig = @{ Num = [int]$bytes[$script:pos]; Den = [int][Math]::Pow(2, $bytes[$script:pos + 1]) }
            }
            $script:pos += $mlen; $status = 0
        } elseif ($b -eq 0xF0 -or $b -eq 0xF7) {  # sysex
            $script:pos += Read-VarLen; $status = 0
        } else {                               # channel event (with running status)
            if ($b -band 0x80) { $status = $b; $d1 = Read-U8 }
            else {
                if ($status -eq 0) { throw "Corrupt track $t (data byte without a status byte)." }
                $d1 = $b
            }
            $kind = $status -band 0xF0
            $ch   = $status -band 0x0F
            $d2 = 0
            if ($kind -ne 0xC0 -and $kind -ne 0xD0) { $d2 = Read-U8 }
            $key = "$($ch):$d1"
            if ($kind -eq 0x90 -and $d2 -gt 0) {
                if (-not $open.ContainsKey($key)) { $open[$key] = New-Object System.Collections.Generic.Queue[int64] }
                $open[$key].Enqueue($tick)
            } elseif ($kind -eq 0x80 -or $kind -eq 0x90) {
                if ($open.ContainsKey($key) -and $open[$key].Count -gt 0) {
                    $notes.Add([pscustomobject]@{ Track = $t; Channel = $ch + 1; Pitch = $d1
                                                  Start = $open[$key].Dequeue(); End = $tick })
                }
            }
        }
    }
    foreach ($key in $open.Keys) {             # notes never switched off end with the track
        $parts = $key.Split(':')
        foreach ($s in $open[$key]) {
            $notes.Add([pscustomobject]@{ Track = $t; Channel = [int]$parts[0] + 1; Pitch = [int]$parts[1]
                                          Start = $s; End = $tick })
        }
    }
    $script:pos = $end
    $t++
}

# ---------------------------------------------------------------- helpers
$NAMES = 'C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'
function Get-NoteName([int]$n) { return $NAMES[$n % 12] + ([Math]::Floor($n / 12) - 1) }

# ---------------------------------------------------------------- track list
Write-Host ("{0}: format {1}, {2} track(s), {3} ticks per quarter note" -f (Split-Path $MidiFile -Leaf), $format, $nTracks, $ppq)
if ($timeSig) { Write-Host ("Time signature: {0}/{1}" -f $timeSig.Num, $timeSig.Den) }
$summary = $notes | Group-Object Track | Sort-Object { [int]$_.Name } | ForEach-Object {
    $p = $_.Group | Measure-Object Pitch -Minimum -Maximum
    [pscustomobject]@{
        Track    = [int]$_.Name
        Name     = $trackNames[[int]$_.Name]
        Notes    = $_.Count
        Channels = (($_.Group | Select-Object -ExpandProperty Channel -Unique | Sort-Object) -join ',')
        Range    = "{0}-{1}" -f (Get-NoteName $p.Minimum), (Get-NoteName $p.Maximum)
    }
}
$summary | Format-Table -AutoSize | Out-String | Write-Host
if ($List) { return }

# ---------------------------------------------------------------- pick the melody notes
$candidates = $notes
if ($Channel -gt 0) {
    $candidates = $candidates | Where-Object Channel -eq $Channel
} elseif ($Track -lt 0) {
    $candidates = $candidates | Where-Object Channel -ne 10      # skip drums when guessing
}
if ($Track -lt 0) {
    $best = $candidates | Group-Object Track | Sort-Object Count -Descending | Select-Object -First 1
    if (-not $best) { throw "No notes found in $MidiFile." }
    $Track = [int]$best.Name
    Write-Host "Using track $Track (most notes). Pick another with -Track."
}
$melody = @($candidates | Where-Object Track -eq $Track | Sort-Object Start, Pitch)
if ($melody.Count -eq 0) { throw "Track $Track has no notes (with the chosen -Channel)." }

# ---------------------------------------------------------------- quantize to steps
$ticksPerStep = $ppq * 4.0 / $StepNote
$startTick    = $StartBeat * $ppq
$attack  = New-Object 'int[]' $STEPS; for ($i = 0; $i -lt $STEPS; $i++) { $attack[$i] = -1 }
$endStep = New-Object 'int[]' $STEPS
$before = 0; $beyond = 0; $chordDrops = 0; $offGrid = 0; $outOfRange = 0

foreach ($n in $melody) {
    $rel = ($n.Start - $startTick) / $ticksPerStep
    $s = [int][Math]::Floor($rel + 0.5)
    if ($rel -lt -0.5) { $before++; continue }
    if ($s -ge $STEPS) { $beyond++; continue }
    if ([Math]::Abs($rel - $s) -gt 0.25) { $offGrid++ }
    $p = $n.Pitch + $Transpose
    if ($p -lt 0 -or $p -gt 127) { $outOfRange++; continue }
    $e = [int][Math]::Floor(($n.End - $startTick) / $ticksPerStep + 0.5)
    if ($e -le $s) { $e = $s + 1 }
    if ($attack[$s] -ge 0) {
        $chordDrops++
        if ($p -le $attack[$s]) { continue }   # keep the highest note of a chord
    }
    $attack[$s] = $p; $endStep[$s] = $e
}

$data = New-Object 'int[]' $STEPS            # 0 = rest, else 0x80 | note
$held = -1; $heldEnd = 0
for ($i = 0; $i -lt $STEPS; $i++) {
    if ($attack[$i] -ge 0) {
        $data[$i] = 0x80 -bor $attack[$i]; $held = $attack[$i]; $heldEnd = $endStep[$i]
    } elseif ($Hold -and $held -ge 0 -and $i -lt $heldEnd) {
        $data[$i] = 0x80 -bor $held
    }
}

# ---------------------------------------------------------------- write the .mif
if ($PerLine -eq 0) {
    $PerLine = $StepNote                     # 4/4 measure
    if ($timeSig) {
        $spm = $timeSig.Num * $StepNote / $timeSig.Den
        if ($spm -ge 1 -and $spm -le 32 -and $spm -eq [Math]::Floor($spm)) { $PerLine = [int]$spm }
    }
}

$out = New-Object System.Collections.Generic.List[string]
$out.Add("-- Memory Initialization File for ram128x8port2 (128-step sequence).")
$out.Add("-- Generated by midi2hex.ps1 from $(Split-Path $MidiFile -Leaf): track $Track" +
         $(if ($Channel -gt 0) { ", channel $Channel" } else { "" }) +
         ", 1/$StepNote note per step, start beat $StartBeat, transpose $Transpose" +
         $(if ($Hold) { ", held notes repeated" } else { "" }) + ".")
$out.Add("-- Each word is {enable, note[6:0]}: 0x80 + MIDI note = play that note, 00 = rest.")
$out.Add("")
$out.Add("WIDTH=8;")
$out.Add("DEPTH=$STEPS;")
$out.Add("")
$out.Add("ADDRESS_RADIX=UNS;")
$out.Add("DATA_RADIX=HEX;")
$out.Add("")
$out.Add("CONTENT BEGIN")
for ($i = 0; $i -lt $STEPS; $i++) {
    if ($i % $PerLine -eq 0) { $out.Add("`t-- measure $([Math]::Floor($i / $PerLine) + 1)") }
    $nm = if ($data[$i]) { Get-NoteName ($data[$i] -band 0x7F) } else { 'rest' }
    $out.Add(("`t{0,-4} :   {1:X2};   -- {2}" -f $i, $data[$i], $nm))
}
$out.Add("END;")

$outPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutFile)
if ((Test-Path -LiteralPath $outPath) -and -not $Force) {
    throw "$outPath already exists. Add -Force to overwrite it, or choose another -OutFile."
}
[IO.File]::WriteAllText($outPath, (($out -join "`r`n") + "`r`n"), (New-Object Text.UTF8Encoding $false))

# ---------------------------------------------------------------- report
$placed = @($attack | Where-Object { $_ -ge 0 }).Count
$lastStep = -1; for ($i = 0; $i -lt $STEPS; $i++) { if ($data[$i]) { $lastStep = $i } }
Write-Host "Wrote $outPath"
Write-Host "  $placed note(s) placed; last sounding step: $lastStep of 0-127"
if ($beyond)     { Write-Host "  $beyond note(s) after step 127 were dropped (try -StartBeat to choose a different 128-step window)" -ForegroundColor Yellow }
if ($before)     { Write-Host "  $before note(s) before -StartBeat were skipped" }
if ($chordDrops) { Write-Host "  $chordDrops note(s) shared a step with another note; only the highest was kept" -ForegroundColor Yellow }
if ($offGrid)    { Write-Host "  $offGrid note(s) were more than 1/4 step off the grid; a smaller -StepNote (e.g. 16) may fit the rhythm better" -ForegroundColor Yellow }
if ($outOfRange) { Write-Host "  $outOfRange note(s) fell outside MIDI 0-127 after -Transpose and were dropped" -ForegroundColor Yellow }
