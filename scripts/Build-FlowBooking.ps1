[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$OutputDirectory
)
# Local only. Run with PowerShell 7.4+ and an existing populated NuGet cache.
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true
$repo = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$output = [IO.Path]::GetFullPath($OutputDirectory)
if ((Test-Path -LiteralPath $output) -or $output.StartsWith($repo + [IO.Path]::DirectorySeparatorChar,
        [StringComparison]::OrdinalIgnoreCase)) { throw 'Choose a new output directory outside Git.' }
if (git -C $repo status --porcelain) { throw 'Build from a clean committed source worktree.' }
$sha = git -C $repo rev-parse HEAD
$cache = Join-Path $HOME '.nuget/packages'
$null = New-Item -ItemType Directory -Path $output
Push-Location $output
try {
    '{"sdk":{"version":"10.0.405","rollForward":"disable"}}' | Set-Content global.json -Encoding ascii
    $sdk = dotnet --version
    if ($sdk -ne '10.0.405') { throw 'SDK pin mismatch' }
    $schema = Join-Path $output 'metadata-proposal.json'
    node "$repo/automation/Round1Booking/metadata.cjs" | Set-Content $schema -Encoding utf8
    Copy-Item "$repo/solutions/CandidateConsole/WebResources/os_/bso/manual-career.js","$repo/automation/Round1Booking/career-forms.json" -Destination $output
    Copy-Item "$repo/scripts/New-FlowBookingDelta.ps1" -Destination $output
    node "$repo/automation/Round1Booking/build.cjs" | Set-Content definition.json -Encoding utf8
    Copy-Item "$repo/solutions/CandidateConsole/CustomPageSource/BookingConfirm.*.fx" -Destination $output
    $project = "$repo/solutions/CandidateCorePackage/CandidateCore.Package.csproj"
    dotnet build $project -c Release -t:Rebuild --source $cache -p:FlowBookingCandidate=true -p:NuGetAudit=false --nologo |
        Tee-Object -FilePath os_sr_cact.log
    $bin = Join-Path (Split-Path $project) 'bin/Release'
    Copy-Item -LiteralPath "$bin/net462/os_sr_cact.dll","$bin/os_sr_cact_pkg.1.0.26.nupkg" -Destination $output
    $test = "$repo/tests/StageBPackage/StageBPackage.csproj"
    dotnet restore $test --source $cache -p:NuGetAudit=false
    dotnet run --project $test --no-restore -- $schema $output $sha --flow | Tee-Object -FilePath validation.log
    $hostTest = "$repo/tests/FlowBooking/FlowBooking.Tests.csproj"
    dotnet restore $hostTest --source $cache -p:NuGetAudit=false
    dotnet run --project $hostTest --no-restore -- "$output/os_sr_cact.dll" | Tee-Object -FilePath host-validation.log
    if ((git -C $repo rev-parse HEAD) -ne $sha -or (git -C $repo status --porcelain)) {
        throw 'Source changed while building.'
    }
    $files = Get-ChildItem -File | Where-Object Extension -in '.dll','.nupkg','.json','.fx','.xml','.ps1','.js' |
        Sort-Object Name | ForEach-Object {
            [ordered]@{name=$_.Name; bytes=$_.Length; sha256=(Get-FileHash $_.FullName).Hash.ToLowerInvariant()}
        }
    [ordered]@{
        sourceCommit=$sha; tree=(git -C $repo rev-parse 'HEAD^{tree}'); sdk=$sdk
        command='pwsh -File scripts/Build-FlowBooking.ps1 -OutputDirectory <new external directory>'
        node=(node --version)
        files=$files; deployable=$false; bookingEnabled=$false
        coreVersion='1.0.26'; writerBound=$false; writerModes=@('dedicated','trusted-admin')
        status='OFFLINE_DISABLED_CORE_FLOW_AND_MANUAL_CAREER_SOURCE'
    } | ConvertTo-Json -Depth 6 | Set-Content manifest.json -Encoding utf8
    pwsh -NoProfile -File "$repo/tests/FlowBooking/Delta.ps1" $output
} finally { Pop-Location }
