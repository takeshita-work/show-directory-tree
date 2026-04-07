<#
.SYNOPSIS
    指定パス以下のディレクトリツリーと各ディレクトリ内のファイル数・ディレクトリ数・最新更新日を表示します。

.PARAMETER Path
    ツリー表示の起点となるディレクトリパス（デフォルト: カレントディレクトリ）

.PARAMETER Depth
    表示する階層の深さ（デフォルト: 0 = 無制限）

.PARAMETER Recurse
    再帰的にカウントする（配下すべてを合算）

.PARAMETER After
    指定日付以降に更新されたファイル数を追加表示（yyyy-MM-dd 形式）

.EXAMPLE
    .\Show-DirectoryTree.ps1 -p "C:\Users\yuya\Documents"
    .\Show-DirectoryTree.ps1 -p ".\html" -d 2
    .\Show-DirectoryTree.ps1 -p ".\html" -d 1 -r
    .\Show-DirectoryTree.ps1 -p ".\html" -d 1 -r -a 2025-01-01
#>

param(
    [Alias("p")][string]$Path = ".",
    [Alias("d")][int]$Depth = 0,
    [Alias("r")][switch]$Recurse,
    [Alias("a")][string]$After = ""
)

[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$OutputEncoding = [System.Text.Encoding]::UTF8

$Path = (Resolve-Path $Path).Path.TrimEnd('\')

# -a オプションの日付パース
$afterDate = $null
if ($After -ne "") {
    try {
        $afterDate = [datetime]::ParseExact($After, "yyyy-MM-dd", $null)
    } catch {
        Write-Error "Invalid date format for -a. Use yyyy-MM-dd (e.g. 2025-01-01)"
        exit 1
    }
}

# --- Phase 1: 全ファイル・全ディレクトリを1回で走査しインデックス構築 ---
Write-Progress -Activity "Scanning..." -Status "Collecting all files and directories..." -PercentComplete 0

$allFiles = Get-ChildItem -Path $Path -File -Recurse -ErrorAction SilentlyContinue
$allDirs  = Get-ChildItem -Path $Path -Directory -Recurse -ErrorAction SilentlyContinue

Write-Progress -Activity "Scanning..." -Status "Building index..." -PercentComplete 50

$dirIndex = @{}
$dirIndex[$Path] = @{ DirectFiles = [System.Collections.ArrayList]::new(); DirectDirs = [System.Collections.ArrayList]::new() }

foreach ($d in $allDirs) {
    $dirIndex[$d.FullName] = @{ DirectFiles = [System.Collections.ArrayList]::new(); DirectDirs = [System.Collections.ArrayList]::new() }
}

foreach ($f in $allFiles) {
    $parentPath = $f.DirectoryName
    if ($dirIndex.ContainsKey($parentPath)) {
        [void]$dirIndex[$parentPath].DirectFiles.Add($f)
    }
}

foreach ($d in $allDirs) {
    $parentPath = $d.Parent.FullName
    if ($dirIndex.ContainsKey($parentPath)) {
        [void]$dirIndex[$parentPath].DirectDirs.Add($d)
    }
}

Write-Progress -Activity "Scanning..." -Completed

# --- 再帰集計関数（インデックスから計算、ディスクアクセスなし） ---
$statsCache = @{}

function Get-CachedStats {
    param(
        [string]$DirPath,
        [bool]$IsRecurse,
        [nullable[datetime]]$AfterDate
    )
    $cacheKey = "${DirPath}|${IsRecurse}"
    if ($statsCache.ContainsKey($cacheKey)) {
        return $statsCache[$cacheKey]
    }

    $entry = $dirIndex[$DirPath]
    if (-not $entry) {
        $result = @{ FileCount = 0; DirCount = 0; Latest = $null; AfterCount = 0 }
        $statsCache[$cacheKey] = $result
        return $result
    }

    $fileCount  = $entry.DirectFiles.Count
    $dirCount   = $entry.DirectDirs.Count
    $latest     = $null
    $afterCount = 0

    if ($fileCount -gt 0) {
        $latest = ($entry.DirectFiles | Sort-Object LastWriteTime -Descending | Select-Object -First 1).LastWriteTime
        if ($AfterDate) {
            $afterCount = @($entry.DirectFiles | Where-Object { $_.LastWriteTime -ge $AfterDate }).Count
        }
    }

    if ($IsRecurse) {
        foreach ($subDir in $entry.DirectDirs) {
            $subStats = Get-CachedStats -DirPath $subDir.FullName -IsRecurse $true -AfterDate $AfterDate
            $fileCount  += $subStats.FileCount
            $dirCount   += $subStats.DirCount
            $afterCount += $subStats.AfterCount
            if ($subStats.Latest -and ((-not $latest) -or $subStats.Latest -gt $latest)) {
                $latest = $subStats.Latest
            }
        }
    }

    $result = @{ FileCount = $fileCount; DirCount = $dirCount; Latest = $latest; AfterCount = $afterCount }
    $statsCache[$cacheKey] = $result
    return $result
}

# --- Phase 2: ツリー構造のデータ収集 ---
$results = [System.Collections.ArrayList]::new()
$totalDirs = $allDirs.Count
$processed = 0

function Collect-Tree {
    param(
        [string]$DirPath,
        [string]$Prefix,
        [int]$CurrentDepth,
        [int]$MaxDepth,
        [bool]$IsRecurse,
        [nullable[datetime]]$AfterDate,
        [System.Collections.ArrayList]$Results,
        [ref]$ProcessedCount,
        [int]$TotalCount
    )

    if ($MaxDepth -gt 0 -and $CurrentDepth -ge $MaxDepth) {
        return
    }

    $entry = $dirIndex[$DirPath]
    if (-not $entry) { return }
    $dirs = $entry.DirectDirs | Sort-Object Name

    for ($i = 0; $i -lt $dirs.Count; $i++) {
        $dir = $dirs[$i]
        $isLast = ($i -eq $dirs.Count - 1)

        $ProcessedCount.Value++
        $percent = if ($TotalCount -gt 0) { [math]::Min(100, [math]::Floor($ProcessedCount.Value / $TotalCount * 100)) } else { 0 }
        Write-Progress -Activity "Building tree..." -Status "$($dir.FullName)" -PercentComplete $percent

        $stats = Get-CachedStats -DirPath $dir.FullName -IsRecurse $IsRecurse -AfterDate $AfterDate

        if ($isLast) {
            $connector = "+-- "
            $childPrefix = "    "
        } else {
            $connector = "+-- "
            $childPrefix = "|   "
        }

        $treeLine = "${Prefix}${connector}$($dir.Name)"
        [void]$Results.Add(@{
            Tree       = $treeLine
            FileCount  = $stats.FileCount
            DirCount   = $stats.DirCount
            Latest     = $stats.Latest
            AfterCount = $stats.AfterCount
        })

        Collect-Tree -DirPath $dir.FullName -Prefix "${Prefix}${childPrefix}" -CurrentDepth ($CurrentDepth + 1) -MaxDepth $MaxDepth -IsRecurse $IsRecurse -AfterDate $AfterDate -Results $Results -ProcessedCount $ProcessedCount -TotalCount $TotalCount
    }
}

# ルートディレクトリ
$rootStats = Get-CachedStats -DirPath $Path -IsRecurse $Recurse.IsPresent -AfterDate $afterDate
[void]$results.Add(@{
    Tree       = $Path
    FileCount  = $rootStats.FileCount
    DirCount   = $rootStats.DirCount
    Latest     = $rootStats.Latest
    AfterCount = $rootStats.AfterCount
})

Collect-Tree -DirPath $Path -Prefix "" -CurrentDepth 0 -MaxDepth $Depth -IsRecurse $Recurse.IsPresent -AfterDate $afterDate -Results $results -ProcessedCount ([ref]$processed) -TotalCount $totalDirs

Write-Progress -Activity "Building tree..." -Completed

# --- 全角文字の表示幅を考慮した幅計算関数 ---
function Get-DisplayWidth {
    param([string]$Text)
    $width = 0
    foreach ($c in $Text.ToCharArray()) {
        $code = [int]$c
        if (($code -ge 0x3000 -and $code -le 0x9FFF) -or
            ($code -ge 0xF900 -and $code -le 0xFAFF) -or
            ($code -ge 0xFF01 -and $code -le 0xFF60) -or
            ($code -ge 0xFFE0 -and $code -le 0xFFE6) -or
            ($code -ge 0xAC00 -and $code -le 0xD7AF)) {
            $width += 2
        } else {
            $width += 1
        }
    }
    return $width
}

function Pad-Right {
    param([string]$Text, [int]$TotalWidth)
    $displayWidth = Get-DisplayWidth $Text
    $padding = $TotalWidth - $displayWidth
    if ($padding -lt 0) { $padding = 0 }
    return $Text + (" " * $padding)
}

# --- Phase 3: 揃えて出力 ---
if ($afterDate) {
    # -a 指定時: 対象0件のディレクトリを除外（ルートは常に表示）
    $isFirst = $true
    $outputRows = @($results | Where-Object { if ($isFirst) { $script:isFirst = $false; $true } else { $_.AfterCount -gt 0 } })

    $maxTreeWidth = ($outputRows | ForEach-Object { Get-DisplayWidth $_.Tree } | Measure-Object -Maximum).Maximum
    $maxAfterLen  = ($outputRows | ForEach-Object { "$($_.AfterCount)".Length } | Measure-Object -Maximum).Maximum

    foreach ($row in $outputRows) {
        $treePad   = Pad-Right -Text $row.Tree -TotalWidth $maxTreeWidth
        $afterPad  = "$($row.AfterCount)".PadLeft($maxAfterLen)
        $latestStr = if ($row.Latest) { $row.Latest.ToString("yyyy-MM-dd") } else { "----------" }
        Write-Output "${treePad}  ${afterPad} files  latest: ${latestStr}"
    }
} else {
    $maxTreeWidth = ($results | ForEach-Object { Get-DisplayWidth $_.Tree } | Measure-Object -Maximum).Maximum
    $maxFileLen   = ($results | ForEach-Object { "$($_.FileCount)".Length } | Measure-Object -Maximum).Maximum
    $maxDirLen    = ($results | ForEach-Object { "$($_.DirCount)".Length } | Measure-Object -Maximum).Maximum

    foreach ($row in $results) {
        $treePad   = Pad-Right -Text $row.Tree -TotalWidth $maxTreeWidth
        $filePad   = "$($row.FileCount)".PadLeft($maxFileLen)
        $dirPad    = "$($row.DirCount)".PadLeft($maxDirLen)
        $latestStr = if ($row.Latest) { $row.Latest.ToString("yyyy-MM-dd") } else { "----------" }
        Write-Output "${treePad}  ${filePad} files  ${dirPad} dirs  latest: ${latestStr}"
    }
}
