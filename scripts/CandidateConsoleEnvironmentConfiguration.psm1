Set-StrictMode -Version Latest

$script:CandidateConsoleConfigurationRequiredFields = @(
    'mode',
    'environmentId',
    'organizationId',
    'organizationUrl',
    'candidateCoreEnabled',
    'syntheticDataOnly',
    'normalModeEnabled',
    'devDirectWriteFallbackEnabled',
    'diagnosticsMode'
)
$script:CandidateConsoleConfigurationOptionalFields = @(
    'candidateOperationMode',
    'availabilityEnabled'
)
$script:CandidateConsoleConfigurationKnownFields = @(
    $script:CandidateConsoleConfigurationRequiredFields
    $script:CandidateConsoleConfigurationOptionalFields
)

function New-CandidateConsoleConfigurationException {
    param(
        [Parameter(Mandatory)][string]$Message,
        [Parameter(Mandatory)][object]$Diagnostic
    )
    $exception = [InvalidOperationException]::new($Message)
    $exception.Data['SafeDiagnostic'] = $Diagnostic
    $exception
}

function New-CandidateConsoleConfigurationDiagnostic {
    param(
        [AllowNull()][string]$Format,
        [AllowNull()][System.Collections.IDictionary]$Values,
        [AllowNull()][int]$UnexpectedFieldCount,
        [long]$ByteLength = 0,
        [AllowNull()][string]$Sha256
    )
    $fields = [ordered]@{}
    foreach ($name in $script:CandidateConsoleConfigurationKnownFields) {
        $present = $null -ne $Values -and $Values.Contains($name)
        $type = $null
        if ($present) {
            $type = if ($Values[$name] -is [string]) {
                'STRING'
            } elseif ($Values[$name] -is [bool]) {
                'BOOLEAN'
            } else {
                'UNSUPPORTED'
            }
        }
        $fields[$name] = [ordered]@{
            present = $present
            type = $type
        }
    }
    [ordered]@{
        format = $Format
        byteLength = $ByteLength
        sha256 = $Sha256
        fields = $fields
        unexpectedFieldCount = $UnexpectedFieldCount
    }
}

function Read-CandidateConsoleJsonString {
    param(
        [Parameter(Mandatory)][string]$Text,
        [Parameter(Mandatory)][ref]$Index
    )
    $start = $Index.Value
    $Index.Value++
    $escaped = $false
    while ($Index.Value -lt $Text.Length) {
        $character = $Text[$Index.Value]
        $Index.Value++
        if ($escaped) {
            $escaped = $false
        } elseif ($character -ceq '\') {
            $escaped = $true
        } elseif ($character -ceq '"') {
            $literal = $Text.Substring($start, $Index.Value - $start)
            $document = [System.Text.Json.JsonDocument]::Parse($literal)
            try {
                if ($document.RootElement.ValueKind -ne
                    [System.Text.Json.JsonValueKind]::String) {
                    throw 'CANDIDATE_CONSOLE_CONFIGURATION_STRING_INVALID'
                }
                return $document.RootElement.GetString()
            } finally {
                $document.Dispose()
            }
        }
    }
    throw 'CANDIDATE_CONSOLE_CONFIGURATION_STRING_INVALID'
}

function Read-CandidateConsoleObjectLiteral {
    param(
        [Parameter(Mandatory)][string]$Text,
        [Parameter(Mandatory)][ref]$Index,
        [Parameter(Mandatory)][AllowEmptyCollection()][System.Collections.IDictionary]$Values,
        [Parameter(Mandatory)][AllowEmptyCollection()][System.Collections.Generic.HashSet[string]]$Names,
        [switch]$AllowTrailingComma
    )
    if ($Index.Value -ge $Text.Length -or $Text[$Index.Value] -cne '{') {
        throw 'CANDIDATE_CONSOLE_CONFIGURATION_OBJECT_INVALID'
    }
    $Index.Value++
    while ($true) {
        while ($Index.Value -lt $Text.Length -and
            [char]::IsWhiteSpace($Text[$Index.Value])) { $Index.Value++ }
        if ($Index.Value -lt $Text.Length -and $Text[$Index.Value] -ceq '}') {
            $Index.Value++
            return
        }

        if ($Index.Value -lt $Text.Length -and $Text[$Index.Value] -ceq '"') {
            $name = Read-CandidateConsoleJsonString -Text $Text -Index $Index
        } else {
            $remaining = $Text.Substring($Index.Value)
            $keyMatch = [regex]::Match($remaining, '^[A-Za-z][A-Za-z0-9]*')
            if (-not $keyMatch.Success) {
                throw 'CANDIDATE_CONSOLE_CONFIGURATION_KEY_INVALID'
            }
            $name = $keyMatch.Value
            $Index.Value += $keyMatch.Length
        }
        if ([string]::IsNullOrWhiteSpace($name) -or
            -not $Names.Add($name)) {
            throw 'CANDIDATE_CONSOLE_CONFIGURATION_DUPLICATE_KEY'
        }

        while ($Index.Value -lt $Text.Length -and
            [char]::IsWhiteSpace($Text[$Index.Value])) { $Index.Value++ }
        if ($Index.Value -ge $Text.Length -or $Text[$Index.Value] -cne ':') {
            throw 'CANDIDATE_CONSOLE_CONFIGURATION_COLON_MISSING'
        }
        $Index.Value++
        while ($Index.Value -lt $Text.Length -and
            [char]::IsWhiteSpace($Text[$Index.Value])) { $Index.Value++ }

        if ($Index.Value -lt $Text.Length -and $Text[$Index.Value] -ceq '"') {
            $value = Read-CandidateConsoleJsonString -Text $Text -Index $Index
        } else {
            $remaining = $Text.Substring($Index.Value)
            $booleanMatch = [regex]::Match($remaining, '^(true|false)(?=\s*[,}])')
            if (-not $booleanMatch.Success) {
                throw 'CANDIDATE_CONSOLE_CONFIGURATION_VALUE_INVALID'
            }
            $value = [bool]::Parse($booleanMatch.Groups[1].Value)
            $Index.Value += $booleanMatch.Length
        }
        $Values[$name] = $value

        while ($Index.Value -lt $Text.Length -and
            [char]::IsWhiteSpace($Text[$Index.Value])) { $Index.Value++ }
        if ($Index.Value -ge $Text.Length) {
            throw 'CANDIDATE_CONSOLE_CONFIGURATION_OBJECT_UNCLOSED'
        }
        if ($Text[$Index.Value] -ceq ',') {
            $Index.Value++
            $next = $Index.Value
            while ($next -lt $Text.Length -and [char]::IsWhiteSpace($Text[$next])) { $next++ }
            if (-not $AllowTrailingComma -and $next -lt $Text.Length -and
                $Text[$next] -ceq '}') {
                throw 'CANDIDATE_CONSOLE_CONFIGURATION_SEPARATOR_INVALID'
            }
            continue
        }
        if ($Text[$Index.Value] -ceq '}') {
            $Index.Value++
            return
        }
        throw 'CANDIDATE_CONSOLE_CONFIGURATION_SEPARATOR_INVALID'
    }
}

function Get-CandidateConsoleConfigurationObject {
    param(
        [Parameter(Mandatory)][string]$Text,
        [Parameter(Mandatory)][ref]$DetectedFormat
    )

    $generatedPrefix = [regex]::Match(
        $Text,
        '\A\s*\(function\s*\(\s*global\s*\)\s*\{\s*"use strict"\s*;\s*const\s+configuration\s*=\s*',
        [System.Text.RegularExpressions.RegexOptions]::CultureInvariant
    )
    if ($generatedPrefix.Success) {
        $format = 'GENERATED_JSON_WRAPPER'
        $DetectedFormat.Value = $format
        $suffixPattern = '\s*;\s*Object\.defineProperty\s*\(\s*global\s*,\s*"BsoRsCandidateConsoleConfiguration"\s*,\s*\{\s*configurable\s*:\s*false\s*,\s*enumerable\s*:\s*false\s*,\s*writable\s*:\s*false\s*,\s*value\s*:\s*Object\.freeze\s*\(\s*configuration\s*\)\s*\}\s*\)\s*;\s*\}\s*\)\s*\(\s*window\s*\)\s*;\s*\z'
        $index = $generatedPrefix.Length
    } else {
        $legacyPrefix = [regex]::Match(
            $Text,
            '\A\s*\(function\s*\(\s*global\s*\)\s*\{\s*"use strict"\s*;\s*Object\.defineProperty\s*\(\s*global\s*,\s*"BsoRsCandidateConsoleConfiguration"\s*,\s*\{\s*configurable\s*:\s*false\s*,\s*enumerable\s*:\s*false\s*,\s*writable\s*:\s*false\s*,\s*value\s*:\s*Object\.freeze\s*\(\s*',
            [System.Text.RegularExpressions.RegexOptions]::CultureInvariant
        )
        if (-not $legacyPrefix.Success) {
            throw 'CANDIDATE_CONSOLE_CONFIGURATION_WRAPPER_INVALID'
        }
        $format = 'LEGACY_FROZEN_OBJECT_LITERAL'
        $DetectedFormat.Value = $format
        $suffixPattern = '\s*\)\s*\}\s*\)\s*;\s*\}\s*\)\s*\(\s*window\s*\)\s*;\s*\z'
        $index = $legacyPrefix.Length
    }

    $values = [ordered]@{}
    $names = [System.Collections.Generic.HashSet[string]]::new(
        [StringComparer]::OrdinalIgnoreCase
    )
    Read-CandidateConsoleObjectLiteral `
        -Text $Text -Index ([ref]$index) -Values $values -Names $names `
        -AllowTrailingComma:($format -ceq 'LEGACY_FROZEN_OBJECT_LITERAL')
    $suffix = $Text.Substring($index)
    if (-not [regex]::IsMatch(
            $suffix,
            $suffixPattern,
            [System.Text.RegularExpressions.RegexOptions]::CultureInvariant
        )) {
        throw 'CANDIDATE_CONSOLE_CONFIGURATION_WRAPPER_INVALID'
    }
    [pscustomobject]@{
        Format = $format
        Values = $values
    }
}

function Assert-BsoRsCandidateConsoleConfiguration {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][AllowNull()][object]$Configuration,
        [string]$ExpectedEnvironmentId,
        [string]$ExpectedOrganizationId,
        [string]$ExpectedOrganizationUrl
    )

    $targetValueCount = @(
        @($ExpectedEnvironmentId, $ExpectedOrganizationId, $ExpectedOrganizationUrl) |
            Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) }
    ).Count
    if ($null -eq $Configuration -or $targetValueCount -notin @(0, 3)) {
        throw 'BSORS_CANDIDATE_CONSOLE_CONFIGURATION_INVALID'
    }
    $properties = @($Configuration.PSObject.Properties)
    $actualNames = @($properties | ForEach-Object { [string]$_.Name })
    $expectedNames = @(
        $script:CandidateConsoleConfigurationRequiredFields +
        @($script:CandidateConsoleConfigurationOptionalFields |
            Where-Object { $actualNames -ccontains $_ })
    )
    if ($properties.Count -ne $expectedNames.Count -or
        [string]::Join('|', @($actualNames | Sort-Object -CaseSensitive)) -cne
            [string]::Join('|', @($expectedNames | Sort-Object -CaseSensitive))) {
        throw 'BSORS_CANDIDATE_CONSOLE_CONFIGURATION_INVALID'
    }

    $values = [ordered]@{}
    foreach ($property in $properties) {
        $name = [string]$property.Name
        if ($name -cin @(
                'mode', 'environmentId', 'organizationId', 'organizationUrl',
                'diagnosticsMode', 'candidateOperationMode'
            )) {
            if ($property.Value -isnot [string]) {
                throw 'BSORS_CANDIDATE_CONSOLE_CONFIGURATION_INVALID'
            }
        } elseif ($property.Value -isnot [bool]) {
            throw 'BSORS_CANDIDATE_CONSOLE_CONFIGURATION_INVALID'
        }
        $values[$name] = $property.Value
    }

    if ([string]$values.mode -cnotin @('DEV', 'TEST', 'PROD') -or
        [string]$values.diagnosticsMode -cnotin @('OFF', 'SAFE') -or
        ($values.Contains('candidateOperationMode') -and
            [string]$values.candidateOperationMode -cnotin @('BsoSynthetic', 'SingleUserDev')) -or
        ($values.Contains('availabilityEnabled') -and $values.availabilityEnabled) -or
        ([string]$values.mode -in @('DEV', 'TEST') -and
            -not $values.syntheticDataOnly) -or
        ($values.devDirectWriteFallbackEnabled -and
            [string]$values.mode -cne 'DEV')) {
        throw 'BSORS_CANDIDATE_CONSOLE_CONFIGURATION_INVALID'
    }

    $operationMode = if ($values.Contains('candidateOperationMode')) {
        [string]$values.candidateOperationMode
    } else {
        'BsoSynthetic'
    }
    if (($operationMode -ceq 'SingleUserDev' -and (
            [string]$values.mode -cne 'DEV' -or
            -not $values.candidateCoreEnabled -or
            -not $values.syntheticDataOnly -or
            $values.devDirectWriteFallbackEnabled -or
            [string]$values.diagnosticsMode -cne 'OFF' -or
            ($values.Contains('availabilityEnabled') -and $values.availabilityEnabled)
        )) -or
        ($values.normalModeEnabled -and (
            [string]$values.mode -cne 'DEV' -or
            $operationMode -cne 'SingleUserDev' -or
            -not $values.candidateCoreEnabled -or
            -not $values.syntheticDataOnly -or
            $values.devDirectWriteFallbackEnabled -or
            [string]$values.diagnosticsMode -cne 'OFF' -or
            ($values.Contains('availabilityEnabled') -and $values.availabilityEnabled)
        ))) {
        throw 'BSORS_CANDIDATE_CONSOLE_CONFIGURATION_INVALID'
    }

    $environmentId = [Guid]::Empty
    $organizationId = [Guid]::Empty
    if (-not [Guid]::TryParse([string]$values.environmentId, [ref]$environmentId) -or
        $environmentId -eq [Guid]::Empty -or
        -not [Guid]::TryParse([string]$values.organizationId, [ref]$organizationId) -or
        $organizationId -eq [Guid]::Empty) {
        throw 'BSORS_CANDIDATE_CONSOLE_CONFIGURATION_INVALID'
    }
    $organizationUri = $null
    if (-not [Uri]::TryCreate(
            [string]$values.organizationUrl,
            [UriKind]::Absolute,
            [ref]$organizationUri
        ) -or
        $organizationUri.Scheme -cne 'https' -or
        $organizationUri.UserInfo -or
        $organizationUri.AbsolutePath -ne '/' -or
        $organizationUri.Query -or
        $organizationUri.Fragment) {
        throw 'BSORS_CANDIDATE_CONSOLE_CONFIGURATION_INVALID'
    }

    if (-not [string]::IsNullOrWhiteSpace($ExpectedEnvironmentId) -and (
        [string]$values.environmentId -ine $ExpectedEnvironmentId -or
        [string]$values.organizationId -ine $ExpectedOrganizationId -or
        [string]$organizationUri.GetLeftPart([UriPartial]::Authority).TrimEnd('/') -ine
            $ExpectedOrganizationUrl.TrimEnd('/')
    )) {
        throw 'BSORS_CANDIDATE_CONSOLE_CONFIGURATION_TARGET_MISMATCH'
    }

    $normalized = [ordered]@{}
    foreach ($name in $script:CandidateConsoleConfigurationRequiredFields) {
        $normalized[$name] = $values[$name]
    }
    foreach ($name in $script:CandidateConsoleConfigurationOptionalFields) {
        if ($values.Contains($name)) { $normalized[$name] = $values[$name] }
    }
    [pscustomobject]$normalized
}

function ConvertFrom-BsoRsCandidateConsoleConfiguration {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][AllowEmptyCollection()][byte[]]$Bytes,
        [string]$ExpectedEnvironmentId,
        [string]$ExpectedOrganizationId,
        [string]$ExpectedOrganizationUrl
    )

    $sha256 = [Convert]::ToHexString(
        [System.Security.Cryptography.SHA256]::HashData($Bytes)
    ).ToLowerInvariant()
    $values = [ordered]@{}
    $format = 'UNSUPPORTED'
    $unexpectedCount = $null
    try {
        if ($Bytes.Length -eq 0 -or $Bytes.Length -gt 65536) {
            throw 'CANDIDATE_CONSOLE_CONFIGURATION_SIZE_INVALID'
        }
        $text = [Text.UTF8Encoding]::new($false, $true).GetString($Bytes)
        $parsed = Get-CandidateConsoleConfigurationObject `
            -Text $text -DetectedFormat ([ref]$format)
        $format = $parsed.Format
        $values = $parsed.Values
        $unexpectedCount = @($values.Keys | Where-Object {
            $_ -cnotin $script:CandidateConsoleConfigurationKnownFields
        }).Count
        $configuration = [pscustomobject]$values
        $normalized = Assert-BsoRsCandidateConsoleConfiguration `
            -Configuration $configuration `
            -ExpectedEnvironmentId $ExpectedEnvironmentId `
            -ExpectedOrganizationId $ExpectedOrganizationId `
            -ExpectedOrganizationUrl $ExpectedOrganizationUrl
        return $normalized
    } catch {
        $diagnostic = New-CandidateConsoleConfigurationDiagnostic `
            -Format $format `
            -Values $values `
            -UnexpectedFieldCount $unexpectedCount `
            -ByteLength $Bytes.Length `
            -Sha256 $sha256
        $message = if ($_.Exception.Message -ceq
            'BSORS_CANDIDATE_CONSOLE_CONFIGURATION_TARGET_MISMATCH') {
            'BSORS_CANDIDATE_CONSOLE_CONFIGURATION_TARGET_MISMATCH'
        } else {
            'BSORS_CANDIDATE_CONSOLE_CONFIGURATION_INVALID'
        }
        throw (New-CandidateConsoleConfigurationException `
            -Message $message `
            -Diagnostic $diagnostic)
    }
}

function Get-BsoRsCandidateConsoleConfigurationFailureDiagnostic {
    [CmdletBinding()]
    param([Parameter(Mandatory)][System.Exception]$Exception)

    if ($Exception.Data.Contains('SafeDiagnostic')) {
        return $Exception.Data['SafeDiagnostic']
    }
    $null
}

Export-ModuleMember -Function @(
    'Assert-BsoRsCandidateConsoleConfiguration',
    'ConvertFrom-BsoRsCandidateConsoleConfiguration',
    'Get-BsoRsCandidateConsoleConfigurationFailureDiagnostic'
)
