Set-StrictMode -Version Latest

function ConvertTo-BsoRsCanonicalPath {
    param(
        [Parameter(Mandatory)][string]$Path,
        [ValidateSet('Current', 'Windows', 'Unix')][string]$PathStyle = 'Current'
    )
    $style = $PathStyle
    if ($style -ceq 'Current') {
        $Path = [IO.Path]::GetFullPath($Path)
        $style = if ($IsWindows) { 'Windows' } else { 'Unix' }
    }

    $segments = [System.Collections.Generic.List[string]]::new()
    if ($style -ceq 'Windows') {
        $normalized = $Path.Replace('/', '\')
        $drive = [regex]::Match($normalized, '^(?<drive>[A-Za-z]:)\\(?<tail>.*)$')
        $unc = [regex]::Match($normalized, '^\\\\(?<server>[^\\]+)\\(?<share>[^\\]+)(?:\\(?<tail>.*))?$')
        if ($drive.Success) {
            $root = $drive.Groups['drive'].Value + '\'
            $tail = $drive.Groups['tail'].Value
        } elseif ($unc.Success) {
            $root = '\\' + $unc.Groups['server'].Value + '\' +
                $unc.Groups['share'].Value + '\'
            $tail = $unc.Groups['tail'].Value
        } else {
            throw 'BSORS_PATH_MUST_BE_ABSOLUTE'
        }
        foreach ($segment in ($tail -split '\\+')) {
            if ([string]::IsNullOrEmpty($segment) -or $segment -ceq '.') { continue }
            if ($segment -ceq '..') {
                if ($segments.Count -gt 0) { $segments.RemoveAt($segments.Count - 1) }
                continue
            }
            $segments.Add($segment)
        }
        return $root + [string]::Join('\', $segments)
    }

    if (-not $Path.StartsWith('/', [StringComparison]::Ordinal)) {
        throw 'BSORS_PATH_MUST_BE_ABSOLUTE'
    }
    foreach ($segment in ($Path -split '/+')) {
        if ([string]::IsNullOrEmpty($segment) -or $segment -ceq '.') { continue }
        if ($segment -ceq '..') {
            if ($segments.Count -gt 0) { $segments.RemoveAt($segments.Count - 1) }
            continue
        }
        $segments.Add($segment)
    }
    '/' + [string]::Join('/', $segments)
}

function Test-BsoRsCanonicalPathEqual {
    param(
        [Parameter(Mandatory)][string]$FirstPath,
        [Parameter(Mandatory)][string]$SecondPath,
        [ValidateSet('Current', 'Windows', 'Unix')][string]$PathStyle = 'Current'
    )
    $first = ConvertTo-BsoRsCanonicalPath -Path $FirstPath -PathStyle $PathStyle
    $second = ConvertTo-BsoRsCanonicalPath -Path $SecondPath -PathStyle $PathStyle
    $comparison = if (($PathStyle -ceq 'Windows') -or
        ($PathStyle -ceq 'Current' -and $IsWindows)) {
        [StringComparison]::OrdinalIgnoreCase
    } else {
        [StringComparison]::Ordinal
    }
    [string]::Equals($first, $second, $comparison)
}

function Test-BsoRsPathWithinDirectory {
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$Directory,
        [ValidateSet('Current', 'Windows', 'Unix')][string]$PathStyle = 'Current'
    )
    $canonicalPath = ConvertTo-BsoRsCanonicalPath -Path $Path -PathStyle $PathStyle
    $canonicalDirectory = ConvertTo-BsoRsCanonicalPath -Path $Directory -PathStyle $PathStyle
    $comparison = if (($PathStyle -ceq 'Windows') -or
        ($PathStyle -ceq 'Current' -and $IsWindows)) {
        [StringComparison]::OrdinalIgnoreCase
    } else {
        [StringComparison]::Ordinal
    }
    if ([string]::Equals($canonicalPath, $canonicalDirectory, $comparison)) { return $true }
    $separator = if (($PathStyle -ceq 'Windows') -or
        ($PathStyle -ceq 'Current' -and $IsWindows)) { '\' } else { '/' }
    $prefix = if ($canonicalDirectory.EndsWith($separator, $comparison)) {
        $canonicalDirectory
    } else {
        $canonicalDirectory + $separator
    }
    $canonicalPath.StartsWith($prefix, $comparison)
}

Export-ModuleMember -Function @(
    'ConvertTo-BsoRsCanonicalPath',
    'Test-BsoRsCanonicalPathEqual',
    'Test-BsoRsPathWithinDirectory'
)
