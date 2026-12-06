param(
    [string]$PackagePath = (Join-Path $PSScriptRoot '..\solutions\CandidateCorePackage\bin\Release\os_sr_cact_pkg.1.0.15.nupkg'),
    [string]$DebugAssemblyPath = (Join-Path $PSScriptRoot '..\solutions\CandidateCorePackage\bin\Debug\net462\os_sr_cact.dll')
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Reflection.Metadata
Add-Type -AssemblyName System.IO.Compression.FileSystem

function Get-AssemblyTypes([IO.Stream]$Stream) {
    $pe = [System.Reflection.PortableExecutable.PEReader]::new($Stream)
    try {
        $metadata = [System.Reflection.Metadata.PEReaderExtensions]::GetMetadataReader($pe)
        $types = @()
        $plugins = @()
        foreach ($handle in $metadata.TypeDefinitions) {
            $type = $metadata.GetTypeDefinition($handle)
            $name = $metadata.GetString($type.Namespace) + '.' + $metadata.GetString($type.Name)
            $types += $name
            foreach ($interfaceHandle in $type.GetInterfaceImplementations()) {
                $interface = $metadata.GetInterfaceImplementation($interfaceHandle)
                if ($interface.Interface.Kind.ToString() -ne 'TypeReference') { continue }
                $reference = $metadata.GetTypeReference([System.Reflection.Metadata.TypeReferenceHandle]$interface.Interface)
                if ($metadata.GetString($reference.Namespace) -eq 'Microsoft.Xrm.Sdk' -and
                    $metadata.GetString($reference.Name) -eq 'IPlugin' -and
                    -not ($type.Attributes -band [Reflection.TypeAttributes]::Abstract)) {
                    $plugins += $name
                }
            }
        }
        return @{ Types = $types; Plugins = $plugins }
    } finally {
        $pe.Dispose()
    }
}

$archive = [IO.Compression.ZipFile]::OpenRead((Resolve-Path -LiteralPath $PackagePath).Path)
try {
    $entry = $archive.GetEntry('lib/net462/os_sr_cact.dll')
    if ($null -eq $entry) { throw 'Package assembly is missing' }
    $stream = [IO.MemoryStream]::new()
    try {
        $inputStream = $entry.Open()
        try { $inputStream.CopyTo($stream) } finally { $inputStream.Dispose() }
        $stream.Position = 0
        $release = Get-AssemblyTypes $stream
    } finally {
        $stream.Dispose()
    }
} finally {
    $archive.Dispose()
}

$expected = @(
    'os_sr_cact.ApplyCandidateAction',
    'os_sr_cact.ProtectCandidateCore',
    'os_sr_cact.SyntheticIsolationGuard',
    'os_sr_cact.SyntheticIsolationReadGuard'
) | Sort-Object
if ((($release.Plugins | Sort-Object) -join '|') -cne ($expected -join '|')) {
    throw "Unexpected package plug-in types: $($release.Plugins -join ', ')"
}
if (@($release.Types | Where-Object { $_ -like '*ObservedRound1V2*' }).Count -ne 0) {
    throw 'Compatibility package contains ObservedRound1V2'
}

$debugStream = [IO.File]::OpenRead((Resolve-Path -LiteralPath $DebugAssemblyPath).Path)
try { $debug = Get-AssemblyTypes $debugStream } finally { $debugStream.Dispose() }
if ((($debug.Plugins | Sort-Object) -join '|') -cne ((($expected + 'os_sr_cact.ObservedRound1V2') | Sort-Object) -join '|')) {
    throw "Unexpected normal Debug plug-in types: $($debug.Plugins -join ', ')"
}
Write-Host 'PASS: compatibility package type set, V2 exclusion, and normal Debug V2 availability (3 assertions)'
