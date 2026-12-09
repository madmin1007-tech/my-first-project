#requires -Version 5.1
<#
    复现 notes/eol-deep-dive.md 里的行尾转换矩阵。

    只在 %TEMP% 下新建若干临时仓库，不碰调用它的仓库本身，
    不需要管理员权限，不会改动任何全局 git 配置。

    用法：
        powershell -ExecutionPolicy Bypass -File notes/repro/check-eol.ps1
        powershell -ExecutionPolicy Bypass -File notes/repro/check-eol.ps1 -WorkDir D:\tmp\eol-lab
#>
[CmdletBinding()]
param(
    [string]$WorkDir = (Join-Path $env:TEMP ("git-eol-" + (Get-Date -Format 'yyyyMMdd-HHmmss')))
)

$ErrorActionPreference = 'Continue'
$utf8 = New-Object Text.UTF8Encoding($false)

function Section($title) {
    Write-Host ""
    Write-Host ("=" * 64) -ForegroundColor DarkGray
    Write-Host $title -ForegroundColor Cyan
    Write-Host ("=" * 64) -ForegroundColor DarkGray
}

function Show($label, $value) {
    Write-Host ("{0,-30} {1}" -f $label, $value)
}

function HexHead([byte[]]$bytes, [int]$n) {
    if (-not $bytes -or $bytes.Length -eq 0) { return "(空)" }
    $len = [Math]::Min($n, $bytes.Length)
    ($bytes[0..($len - 1)] | ForEach-Object { $_.ToString('X2') }) -join ' '
}

function GitBytes([string]$repo, [string]$gitArgs, [string]$relFile) {
    $out = Join-Path $repo ('_probe-' + [Guid]::NewGuid().ToString('N') + '.bin')
    $cmd = "git -C `"$repo`" $gitArgs > `"$out`""
    cmd /c $cmd 2>$null | Out-Null
    if (Test-Path $out) { $b = [IO.File]::ReadAllBytes($out); Remove-Item $out -Force -ErrorAction SilentlyContinue; return $b }
    return @()
}

# ---------- 0. 环境事实 ----------
Section "0. 环境"
Show "git" ((& git --version) 2>&1)
Show "PowerShell" $PSVersionTable.PSVersion.ToString()
Show "ANSI 代码页" (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Nls\CodePage' -ErrorAction SilentlyContinue).ACP
foreach ($k in @('core.autocrlf', 'core.eol', 'core.safecrlf')) {
    $v = (& git config --global --get $k) 2>$null
    if (-not $v) { $v = '(未设置)' }
    Show ("全局 " + $k) $v
}
Write-Host "  -> 下面每个用例都在独立仓库里把 core.autocrlf 设成 false，只让 .gitattributes 说话" -ForegroundColor DarkYellow

# ---------- 1. 六种组合 ----------
Section "1. 六种属性组合：index 与工作区各是什么"

$cases = @(
    @{ Name = 'case1-noattr';   Attr = $null;                  Desc = '(无 .gitattributes)' },
    @{ Name = 'case2-auto';     Attr = '* text=auto';          Desc = '* text=auto' },
    @{ Name = 'case3-text';     Attr = '* text';               Desc = '* text' },
    @{ Name = 'case4-autolf';   Attr = '* text=auto eol=lf';   Desc = '* text=auto eol=lf' },
    @{ Name = 'case5-notext';   Attr = '* -text';              Desc = '* -text' },
    @{ Name = 'case6-binary';   Attr = '* binary';             Desc = '* binary' }
)

foreach ($c in $cases) {
    $dir = Join-Path $WorkDir $c.Name
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    & git -C $dir init -q . | Out-Null
    & git -C $dir config user.name 'repro' | Out-Null
    & git -C $dir config user.email 'repro@example.invalid' | Out-Null
    & git -C $dir config core.autocrlf false | Out-Null
    if ($c.Attr) {
        [IO.File]::WriteAllText((Join-Path $dir '.gitattributes'), ($c.Attr + "`n"), $utf8)
    }
    # 工作区输入统一为 CRLF：61 0D 0A 62 0D 0A
    $target = Join-Path $dir 'f.txt'
    [IO.File]::WriteAllBytes($target, [byte[]](0x61, 0x0D, 0x0A, 0x62, 0x0D, 0x0A))
    $addOut = (& git -C $dir add -A) 2>&1
    $eolLine = (& git -C $dir ls-files --eol -- f.txt) 2>$null
    $idx = GitBytes $dir 'cat-file -p :f.txt'
    Remove-Item $target -Force
    & git -C $dir checkout -- f.txt 2>$null
    $work = [IO.File]::ReadAllBytes($target)

    Write-Host ""
    Write-Host ("[" + $c.Desc + "]") -ForegroundColor White
    $warnLine = '（无）'
    if ($addOut) {
        $hit = $addOut | Where-Object { $_ -notmatch '\.gitattributes' } | Select-Object -First 1
        if ($hit) { $warnLine = $hit }
    }
    Show "  add 警告" $warnLine
    Show "  ls-files --eol" ($eolLine -join ' ')
    Show "  index 字节" (HexHead $idx 6)
    Show "  checkout 后工作区字节" (HexHead $work 6)
    if ((HexHead $idx 6) -match '0D 0A') {
        Write-Host "  -> index 保留 CRLF" -ForegroundColor Green
    } else {
        Write-Host "  -> index 归成 LF" -ForegroundColor Green
    }
}

# ---------- 2. 二进制安全 ----------
Section "2. 含 NUL 字节的文件不会被当文本改"
$dir = Join-Path $WorkDir 'case7-nul'
New-Item -ItemType Directory -Path $dir -Force | Out-Null
& git -C $dir init -q . | Out-Null
& git -C $dir config core.autocrlf false | Out-Null
[IO.File]::WriteAllText((Join-Path $dir '.gitattributes'), "* text=auto eol=lf`n", $utf8)
[IO.File]::WriteAllBytes((Join-Path $dir 'bin.dat'), [byte[]](0x78, 0x00, 0x79, 0x0D, 0x0A))
& git -C $dir add -A | Out-Null
$idx = GitBytes $dir 'cat-file -p :bin.dat'
Show "index 字节" (HexHead $idx 6)
if ((HexHead $idx 6) -eq '78 00 79 0D 0A') {
    Write-Host "  -> 0D 0A 原样保留：text=auto 会先判二进制" -ForegroundColor Green
} else {
    Write-Host "  -> 0D 被吃掉了：这条规则的 text 生效太早" -ForegroundColor Yellow
}
Write-Host "  对照：把规则换成 * text 或 * eol=lf，同一个文件里的 0D 会被删掉" -ForegroundColor DarkGray

# ---------- 3. safecrlf 拦截 ----------
Section "3. core.safecrlf=true 时，不可逆转换会被拒绝"
$dir = Join-Path $WorkDir 'case8-safecrlf'
New-Item -ItemType Directory -Path $dir -Force | Out-Null
& git -C $dir init -q . | Out-Null
& git -C $dir config core.autocrlf true | Out-Null
& git -C $dir config core.safecrlf true | Out-Null
[IO.File]::WriteAllBytes((Join-Path $dir 'mix.txt'), [byte[]](0x61, 0x0D, 0x0A, 0x62, 0x0A, 0x63))
$out = (& git -C $dir add -A) 2>&1
Show "退出码" $LASTEXITCODE
$out | Select-Object -First 3 | ForEach-Object { "    $_" }
if ($LASTEXITCODE -ne 0) {
    Write-Host "  -> safecrlf 判定这次转换不可逆，直接拒绝" -ForegroundColor Green
} else {
    Write-Host "  -> 没被拒；确认 core.safecrlf 是否真的设成了 true" -ForegroundColor Yellow
}

# ---------- 4. renormalize ----------
Section "4. git add --renormalize . 只改 index，不改工作区"
$dir = Join-Path $WorkDir 'case9-renorm'
New-Item -ItemType Directory -Path $dir -Force | Out-Null
& git -C $dir init -q . | Out-Null
& git -C $dir config user.name 'repro' | Out-Null
& git -C $dir config user.email 'repro@example.invalid' | Out-Null
& git -C $dir config core.autocrlf false | Out-Null
[IO.File]::WriteAllBytes((Join-Path $dir 'r.txt'), [byte[]](0x61, 0x0D, 0x0A, 0x62, 0x0D, 0x0A))
& git -C $dir add -A | Out-Null
& git -C $dir commit -qm 'seed' | Out-Null
[IO.File]::WriteAllText((Join-Path $dir '.gitattributes'), "* text=auto eol=lf`n", $utf8)
$before = HexHead (GitBytes $dir 'cat-file -p :r.txt') 6
& git -C $dir add --renormalize . | Out-Null
$after = HexHead (GitBytes $dir 'cat-file -p :r.txt') 6
$work = [IO.File]::ReadAllBytes((Join-Path $dir 'r.txt'))
Show "renormalize 前 index" $before
Show "renormalize 后 index" $after
Show "工作区（一直没动）" (HexHead $work 6)
if ($work[1] -eq 0x0D) {
    Write-Host "  -> index 归成 LF，工作区仍是 CRLF：要等下次 checkout 才一致" -ForegroundColor Green
} else {
    Write-Host "  -> 工作区也被改了，和笔记里的结论不一致" -ForegroundColor Yellow
}

# ---------- 收尾 ----------
Section "结束"
Show "临时目录" $WorkDir
Write-Host "  每个 case-* 都是一个独立仓库，看过再删。" -ForegroundColor DarkGray