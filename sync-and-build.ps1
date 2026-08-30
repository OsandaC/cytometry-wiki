# sync-and-build.ps1
# Copies the FCM wiki markdown into Quartz's content folder, verifies nothing
# excluded leaked through, builds the site, and pushes (which triggers a
# Cloudflare Pages redeploy).
#
# Run from the fcmwebshare/ directory:  .\sync-and-build.ps1
#
# Publication asymmetry: everything under fcm-panel-wiki/wiki/ that is NOT in
# sync-exclude.txt becomes public, and nothing else gates it. The guard below
# exists because that failure is silent and irreversible.

$ErrorActionPreference = "Stop"

$scriptDir  = Split-Path -Parent $MyInvocation.MyCommand.Path
$wikiDir    = Join-Path $scriptDir "..\fcm-panel-wiki\wiki"
$contentDir = Join-Path $scriptDir "content"
$excludeFile = Join-Path $scriptDir "sync-exclude.txt"

if (-not (Test-Path $wikiDir)) {
    Write-Host "FATAL: wiki source not found at $wikiDir" -ForegroundColor Red
    exit 1
}

Write-Host "Syncing wiki -> content..." -ForegroundColor Cyan
# robocopy /XF matches on FILENAME, not path, so the excluded files are dropped
# wherever they sit in the tree. /PURGE removes anything in content/ that is no
# longer in the wiki, so a page deleted upstream also disappears from the site.
$excludes = Get-Content $excludeFile -ErrorAction SilentlyContinue | Where-Object { $_ -and -not $_.StartsWith("#") }
robocopy $wikiDir $contentDir /E /PURGE /XF $excludes /XD ".obsidian" | Out-Null
if ($LASTEXITCODE -ge 8) {
    Write-Host "FATAL: robocopy failed with exit code $LASTEXITCODE" -ForegroundColor Red
    exit 1
}
Write-Host "Sync complete." -ForegroundColor Green

# ---------------------------------------------------------------------------
# PRE-PUBLISH GUARD — runs before anything is built or pushed.
# ---------------------------------------------------------------------------
Write-Host "Running pre-publish checks..." -ForegroundColor Cyan
$failed = $false

# 1. Operational files must never reach content/. These hold the queue, the
#    decision log and the full ingest history.
$leaked = Get-ChildItem -Path $contentDir -Recurse -File -Include "state.md","state-archive.md","log.md" -ErrorAction SilentlyContinue
if ($leaked) {
    Write-Host "  FAIL: excluded operational files reached content/:" -ForegroundColor Red
    $leaked | ForEach-Object { Write-Host "        $($_.FullName)" -ForegroundColor Red }
    $failed = $true
} else {
    Write-Host "  OK: no state.md / state-archive.md / log.md in content/" -ForegroundColor Green
}

# 2. PDFs. Source papers in raw/ are copyrighted and must never publish. raw/ is
#    not a sync source so this should be impossible, but a PDF placed inside
#    wiki/ would sail straight through. Warn rather than fail: a curator-authored
#    figure or protocol PDF may be intentional.
$pdfs = Get-ChildItem -Path $contentDir -Recurse -File -Filter "*.pdf" -ErrorAction SilentlyContinue
if ($pdfs) {
    Write-Host "  WARN: PDFs found in content/ and WILL be published:" -ForegroundColor Yellow
    $pdfs | ForEach-Object { Write-Host "        $($_.Name)" -ForegroundColor Yellow }
    Write-Host "        If any is a downloaded paper, stop and remove it from wiki/." -ForegroundColor Yellow
} else {
    Write-Host "  OK: no PDFs in content/" -ForegroundColor Green
}

# 3. Personal and third-party material. Paper authors inside citations are
#    expected. Titled names, email addresses and named colleagues are not.
$pattern = '(Prof|Dr)\.? [A-Z][a-z]{2,}|[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}'
$hits = Get-ChildItem -Path $contentDir -Recurse -File -Filter "*.md" -ErrorAction SilentlyContinue |
        Select-String -Pattern $pattern -AllMatches -ErrorAction SilentlyContinue
if ($hits) {
    Write-Host "  WARN: possible personal / third-party identifiers:" -ForegroundColor Yellow
    $hits | Select-Object -First 20 | ForEach-Object {
        Write-Host "        $($_.Filename):$($_.LineNumber)  $($_.Matches[0].Value)" -ForegroundColor Yellow
    }
    Write-Host "        Review before pushing. An omission is recoverable; a publication is not." -ForegroundColor Yellow
} else {
    Write-Host "  OK: no personal identifiers matched" -ForegroundColor Green
}

if ($failed) {
    Write-Host ""
    Write-Host "ABORTED before build. Fix the failures above and re-run." -ForegroundColor Red
    exit 1
}

# ---------------------------------------------------------------------------
Write-Host "Installing dependencies..." -ForegroundColor Cyan
Set-Location $scriptDir
npm install

Write-Host "Building Quartz site..." -ForegroundColor Cyan
npx quartz build

Write-Host ""
Write-Host "Built site is in: fcmwebshare\public\" -ForegroundColor Green
Write-Host "Preview locally:  npx quartz build --serve --port 1330" -ForegroundColor Yellow

Write-Host ""
$answer = Read-Host "Push to GitHub? This publishes to the public site. (y/N)"
if ($answer -eq "y") {
    git add -A
    git commit -m "wiki update $(Get-Date -Format 'yyyy-MM-dd HH:mm')"
    git push
    Write-Host "Push complete. Cloudflare will redeploy in ~1 minute." -ForegroundColor Green
} else {
    Write-Host "Not pushed. Content is synced and built locally only." -ForegroundColor Yellow
}
