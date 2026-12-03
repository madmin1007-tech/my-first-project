#requires -Version 5.1
<#
    复现 notes/windows-git-pitfalls.md 里的 6 条结论。

    只在 %TEMP% 下新建一个临时仓库，不碰调用它的仓库本身，
    不需要管理员权限，不会改动任何全局 git 配置。

    用法：
        powershell -ExecutionPolicy Bypass -File notes/repro/check-env.ps1
        powershell -ExecutionPolicy Bypass -File notes/repro/check-env.ps1 -WorkDir D:\tmp\lab
#>
[CmdletBinding()]
param(
    [string]$WorkDir = (Join-Path $env:TEMP ("git-pitfalls-" + (Get-Date -Format 'yyyyMMdd-HHmmss')))
)

$ErrorActionPreference = 'Continue'
$script:failed = 0

function Section($title) {
    Write-Host ""
    Write-Host ("=" * 60) -ForegroundColor DarkGray
    Write-Host $title -ForegroundColor Cyan
    Write-Host ("=" * 60) -ForegroundColor DarkGray
}

function Show($label, $value) {
    Write-Host ("{0,-28} {1}" -f $label, $value)
}

# ---------- 0. 环境事实 ----------
Section "0. 环境"
$gitVersion = (& git --version) 2>&1
Show "git" $gitVersion
Show "PowerShell" $PSVersionTable.PSVersion.ToString()
Show "ANSI 代码页" (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Nls\CodePage' -ErrorAction SilentlyContinue).ACP
Show "控制台输出编码" ([Console]::OutputEncoding).WebName

$autocrlf = (& git config --show-origin --get core.autocrlf) 2>&1
Show "core.autocrlf" ($autocrlf -replace '\s+', ' ')

if ((& git --version) -match 'windows') {
    Write-Host "  -> Windows 版本 Git，行尾转换和大小写问题才会出现" -ForegroundColor DarkYellow
} else {
    Write-Host "  -> 非 Windows 版 Git，下面多数结论不适用" -ForegroundColor DarkYellow
}

# ---------- 建临时仓库 ----------
New-Item -ItemType Directory -Path $WorkDir -Force | Out-Null
Push-Location $WorkDir
& git init -q . | Out-Null
& git config user.name 'repro'
& git config user.email 'repro@example.invalid'

# ---------- 1. autocrlf 只影响 checkout ----------
Section "1. core.autocrlf=true 改了 index，没改你的文件"
[IO.File]::WriteAllText((Join-Path $WorkDir 'lf-only.txt'), "line1`nline2`n")
$addOut = (& git add lf-only.txt) 2>&1
Write-Host "git add 的输出：" -ForegroundColor DarkGray
if ($addOut) { $addOut | ForEach-Object { "    $_" } } else { "    （无输出，可能 autocrlf=false）" }

$indexContent = (& git cat-file -p ':lf-only.txt') -join ([char]10)
$workContent = [IO.File]::ReadAllText((Join-Path $WorkDir 'lf-only.txt'))
Show "index 里有 CR (0D)" ([bool]($indexContent -match "`r"))
Show "工作区里有 CR (0D)" ([bool]($workContent -match "`r"))
Write-Host "  -> 两边都没有 CR：警告说的是「下次 checkout 会写 CRLF」" -ForegroundColor DarkYellow

& git commit -qm 'seed' | Out-Null
Write-Host ""
Write-Host "git ls-files --eol:" -ForegroundColor DarkGray
(& git ls-files --eol) | ForEach-Object { "    $_" }

# ---------- 2. 中文文件名被转义 ----------
Section "2. core.quotepath 把中文文件名写成八进制"
[IO.File]::WriteAllText((Join-Path $WorkDir '中文 文件名.txt'), "x`n")
$qp = (& git config --get core.quotepath) 2>$null; if (-not $qp) { $qp = "(未设置，默认 true = 转义)" }; Show "core.quotepath" $qp
Write-Host "默认：" -ForegroundColor DarkGray
(& git status --short) | ForEach-Object { "    $_" }
Write-Host "关掉之后：" -ForegroundColor DarkGray
(& git -c core.quotepath=false status --short) | ForEach-Object { "    $_" }

# ---------- 3. 只改大小写 ----------
Section "3. 只改大小写，git 看不见"
[IO.File]::WriteAllText((Join-Path $WorkDir 'readme.md'), "x`n")
& git add readme.md 2>$null | Out-Null
& git commit -qm 'add readme' 2>$null | Out-Null
$tracked = (& git ls-files) | Where-Object { $_ -match '(?i)^readme\.md$' } | Select-Object -First 1
Rename-Item (Join-Path $WorkDir $tracked) 'README.md'
Write-Host "把磁盘上的 $tracked 改名成 README.md 之后：" -ForegroundColor DarkGray
$st = (& git status --short 2>$null) | Where-Object { $_ -match '(?i)readme' }
if ($st) { $st | ForEach-Object { "    $_" } } else { "    （git 认为没有变化）" }
Write-Host "git mv 时 source 要写 index 里的名字（这里就是 $tracked）：" -ForegroundColor DarkGray
& git mv $tracked Readme.md 2>&1 | ForEach-Object { "    $_" }
(& git status --short 2>$null) | Where-Object { $_ -match '(?i)readme' } | ForEach-Object { "    $_" }
& git commit -qm 'rename' 2>$null | Out-Null

# ---------- 4. Format-Hex 的字符串陷阱 ----------
Section "4. 把字符串喂给 Format-Hex 会把中文变成 ?"
$probe = "修复"
$stringHex = ($probe | Format-Hex | Out-String)
if ($stringHex -match '3F 3F') {
    Write-Host "  字符串输入里的非 ASCII 全变成 3F（问号），是测量工具的问题" -ForegroundColor Yellow
} else {
    Write-Host "  这个 PowerShell 版本没有该行为，输出：" -ForegroundColor DarkYellow
    Write-Host $stringHex
}
$binPath = Join-Path $WorkDir 'msg.bin'
[IO.File]::WriteAllText($binPath, $probe, (New-Object Text.UTF8Encoding($false)))
$fileHex = (Format-Hex $binPath | Out-String)
Write-Host "  同样两个字写进文件 -> " -ForegroundColor Green -NoNewline
Write-Host (($fileHex -split "`n" | Where-Object { $_ -match '^0000' }) -join '')
Write-Host "  -> 文件字节正常，说明坏的是尺子" -ForegroundColor DarkYellow

# ---------- 5. BOM ----------
Section "5. PowerShell 5.1 的 -Encoding utf8 带 BOM"
$bomPath = Join-Path $WorkDir 'bom.txt'
"x" | Set-Content -Path $bomPath -Encoding utf8
$bytes = [IO.File]::ReadAllBytes($bomPath)
$head = ($bytes[0..2] | ForEach-Object { $_.ToString('X2') }) -join ' '
Show "文件头三字节" $head
if ($head -eq 'EF BB BF') {
    Write-Host "  -> 确认带 BOM；JSON / 脚本解析器可能因此报错" -ForegroundColor Yellow
} else {
    Write-Host "  -> 没带 BOM（换 PowerShell 7 时会是这个结果）" -ForegroundColor DarkYellow
}

# ---------- 6. 936 代码页的乱码 ----------
Section "6. UTF-8 字节被当 GBK 解码的样子"
$gbk = [Text.Encoding]::GetEncoding(936)
$mojibake = $gbk.GetString([Text.Encoding]::UTF8.GetBytes('默认工作区'))
Show "原文" '默认工作区'
Show "被当 GBK 读" $mojibake
Write-Host "  -> 看到这类生僻字堆，说明产生方写 UTF-8、读取方按 GBK 读" -ForegroundColor DarkYellow

# ---------- 收尾 ----------
Pop-Location
Section "结束"
Show "临时仓库" $WorkDir
Write-Host "  里面是一次性内容，留着还是删掉自己决定。" -ForegroundColor DarkGray
