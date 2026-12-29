param(
    [Parameter(Mandatory = $true)]
    [ValidatePattern('^\d+\.\d+\.\d+$')]
    [string]$Version
)

$ErrorActionPreference = 'Stop'
$project = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
$tag = "v$Version"
$zipName = "Trink-$Version-Forever.zip"
$zipPath = Join-Path $project $zipName
$stage = Join-Path $project 'release\Trink'
$changelog = Join-Path $project "docs\changelog-$tag.md"
$api = 'https://api.github.com/repos/zivanydots/trink'

if ((git -C $project branch --show-current) -ne 'main') { throw 'Publish from the main branch.' }
if (git -C $project status --porcelain) { throw 'Commit all source and release notes before publishing.' }
$head = git -C $project rev-parse HEAD
if ($LASTEXITCODE -ne 0 -or $head -notmatch '^[0-9a-f]{40}$') { throw 'Cannot read the local commit.' }
if (-not (Test-Path -LiteralPath $zipPath -PathType Leaf)) { throw "Missing $zipName." }
if (-not (Test-Path -LiteralPath $changelog -PathType Leaf)) { throw "Missing $changelog." }
if (-not (Test-Path -LiteralPath $stage -PathType Container)) { throw 'Missing staged addon.' }
$toc = Get-Content -LiteralPath (Join-Path $stage 'Trink.toc')
if ($toc -notcontains "## Version: $Version" -or $toc -notcontains '## Interface: 16001') {
    throw 'Staged TOC version or interface does not match the release.'
}
if ((Get-FileHash -LiteralPath (Join-Path $stage 'Trink.toc')).Hash -ne
    (Get-FileHash -LiteralPath (Join-Path $project 'Trink\Trink.toc')).Hash) {
    throw 'The staged TOC differs from the source manifest.'
}
node (Join-Path $PSScriptRoot 'check-release.cjs')
if ($LASTEXITCODE -ne 0) { throw 'Staged files failed the release content checks.' }

Add-Type -AssemblyName System.IO.Compression
$archive = [System.IO.Compression.ZipFile]::OpenRead($zipPath)
try {
    $files = @(Get-ChildItem -LiteralPath $stage -File -Recurse)
    $entries = @($archive.Entries | Where-Object { $_.Name -ne '' })
    if ($entries.Count -ne $files.Count) {
        throw "The release ZIP must contain exactly the $($files.Count) verified staged files."
    }
    foreach ($file in $files) {
        $relative = $file.FullName.Substring($stage.Length).TrimStart('\').Replace('\', '/')
        $entryName = "Trink/$relative"
        $entry = $archive.GetEntry($entryName)
        if (-not $entry -or $entry.Length -ne $file.Length) { throw "ZIP mismatch: $entryName" }
        $stream = $entry.Open()
        try {
            $zipHash = [System.Security.Cryptography.SHA256]::Create()
            try { $entryDigest = [BitConverter]::ToString($zipHash.ComputeHash($stream)).Replace('-', '') }
            finally { $zipHash.Dispose() }
        }
        finally { $stream.Dispose() }
        if ($entryDigest -ne (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash) {
            throw "ZIP content mismatch: $entryName"
        }
    }
    foreach ($entry in $entries) {
        if (-not $entry.FullName.StartsWith('Trink/')) { throw "Unexpected ZIP file: $($entry.FullName)" }
    }
}
finally { $archive.Dispose() }

$credentialInput = "protocol=https`nhost=github.com`n`n"
$credential = $credentialInput | git credential fill 2>$null
if ($LASTEXITCODE -ne 0) { throw 'Git Credential Manager has no GitHub credential.' }
$passwordLines = @($credential | Where-Object { $_ -match '^password=.+$' })
if ($passwordLines.Count -ne 1) { throw 'Git Credential Manager has no GitHub token.' }
$token = $passwordLines[0].Substring(9)
$headers = @{
    Authorization = "Bearer $token"
    Accept = 'application/vnd.github+json'
    'X-GitHub-Api-Version' = '2022-11-28'
}

function Get-Release {
    try { return Invoke-RestMethod -Method Get -Uri "$api/releases/tags/$tag" -Headers $headers }
    catch {
        if ([int]$_.Exception.Response.StatusCode -eq 404) { return $null }
        throw
    }
}

$remote = Invoke-RestMethod -Method Get -Uri "$api/branches/main" -Headers $headers
if ($remote.commit.sha -ne $head) { throw 'GitHub main does not match the local commit. Push main first.' }
$body = (Get-Content -LiteralPath $changelog -Raw).Trim()
if (-not $body) { throw 'The release changelog is empty.' }
$release = Get-Release
if (-not $release) {
    $payload = @{
        tag_name = $tag
        target_commitish = $head
        name = "Trink $tag - WoW Forever"
        body = $body
        draft = $true
        prerelease = $false
    } | ConvertTo-Json
    $release = Invoke-RestMethod -Method Post -Uri "$api/releases" -Headers $headers `
        -ContentType 'application/json' -Body $payload
}
if ($release.tag_name -ne $tag) { throw 'GitHub returned a different release tag.' }

$zipHash = (Get-FileHash -LiteralPath $zipPath -Algorithm SHA256).Hash.ToLowerInvariant()
$zipSize = (Get-Item -LiteralPath $zipPath).Length
$matching = @($release.assets | Where-Object { $_.name -eq $zipName })
if ($matching.Count -gt 1) { throw 'The GitHub release has duplicate ZIP assets.' }
if ($matching.Count -eq 0) {
    if (-not $release.draft) { throw 'The published release has no ZIP asset.' }
    $uploadUrl = "https://uploads.github.com/repos/zivanydots/trink/releases/$($release.id)/assets?name=$zipName"
    $asset = Invoke-RestMethod -Method Post -Uri $uploadUrl -Headers $headers `
        -ContentType 'application/zip' -InFile $zipPath
} else {
    $asset = $matching[0]
}
if ($asset.name -ne $zipName -or $asset.state -ne 'uploaded' -or $asset.size -ne $zipSize) {
    throw 'GitHub did not verify the expected ZIP asset.'
}
if ($asset.digest -and $asset.digest -ne "sha256:$zipHash") {
    throw 'GitHub ZIP digest does not match the local ZIP.'
}
if ($release.draft) {
    $release = Invoke-RestMethod -Method Patch -Uri "$api/releases/$($release.id)" `
        -Headers $headers -ContentType 'application/json' -Body '{"draft":false}'
}
if ($release.draft -or $release.tag_name -ne $tag) { throw 'GitHub release was not published.' }
Write-Output "Published $tag at $($release.html_url) with $zipName (sha256:$zipHash)."
