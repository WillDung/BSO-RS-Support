[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Inventory,
    [Parameter(Mandatory)][string]$OutputDirectory
)
# Local only. Run with PowerShell 7.4+ and an existing populated NuGet cache.
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true
$repo = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$inputFile = (Resolve-Path -LiteralPath $Inventory).Path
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
    node "$repo/solutions/BookingRuntimeMetadata/stage-b.cjs" $inputFile | Set-Content $schema -Encoding utf8
    $projects = @(
        @('CandidateCorePackage/CandidateCore.Package','os_sr_cact','1.0.21'),
        @('AvailabilityQuery/AvailabilityQuery','os_sr_avqg','1.0.5')
    )
    foreach ($entry in $projects) {
        $project = Join-Path $repo ("solutions/" + $entry[0] + ".csproj")
        $name = $entry[1]
        $version = $entry[2]
        $properties = @('-p:BookingCandidate=true','-p:NuGetAudit=false','-p:ContinuousIntegrationBuild=true')
        if ($name -eq 'os_sr_cact') { $properties += '-p:CandidateV1CompatPackage=true' }
        dotnet build $project -c Release -t:Rebuild --source $cache @properties --nologo |
            Tee-Object -FilePath "$name.log"
        $bin = Join-Path (Split-Path $project) 'bin/Release'
        Copy-Item -LiteralPath "$bin/net462/$name.dll","$bin/${name}_pkg.$version.nupkg" -Destination $output
    }
    $test = "$repo/tests/StageBPackage/StageBPackage.csproj"
    dotnet restore $test --source $cache -p:NuGetAudit=false
    dotnet run --project $test --no-restore -- $schema $output $sha | Tee-Object -FilePath validation.log
    if ((git -C $repo rev-parse HEAD) -ne $sha -or (git -C $repo status --porcelain)) {
        throw 'Source changed while building.'
    }
    $files = Get-ChildItem -File | Where-Object Extension -in '.dll','.nupkg','.json' |
        Sort-Object Name | ForEach-Object {
            [ordered]@{name=$_.Name; bytes=$_.Length; sha256=(Get-FileHash $_.FullName).Hash.ToLowerInvariant()}
        }
    [ordered]@{
        sourceCommit=$sha; tree=(git -C $repo rev-parse 'HEAD^{tree}'); sdk=$sdk
        command='pwsh -File scripts/Build-StageB.ps1 -Inventory <reviewed.json> -OutputDirectory <new external directory>'
        inventorySha256=(Get-FileHash $inputFile).Hash.ToLowerInvariant()
        files=$files; deployable=$false; bookingEnabled=$false
        status='OFFLINE_PLUGIN_CANDIDATES_ONLY'
    } | ConvertTo-Json -Depth 6 | Set-Content manifest.json -Encoding utf8
} finally { Pop-Location }
