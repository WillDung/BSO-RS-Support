# Offline only. Return SDK requests to the approved deployment host. No service connection.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$ManifestSha256,
    [Parameter(Mandatory)][guid]$OrganizationId,
    [Parameter(Mandatory)][Microsoft.Xrm.Sdk.Entity]$PluginType,
    [Parameter(Mandatory)][Microsoft.Xrm.Sdk.Metadata.LookupAttributeMetadata]$Location,
    [Parameter(Mandatory)][ValidateSet('Missing','VerifiedExisting')][string]$Career,
    [Parameter(Mandatory)][ValidateSet('Missing','VerifiedExisting')][string]$CareerLookup
)
$ErrorActionPreference = 'Stop'
$path = Join-Path $PSScriptRoot manifest.json
if ((Get-FileHash $path).Hash -ne $ManifestSha256 -or $OrganizationId -eq [guid]::Empty) {
    throw 'Release or organization mismatch'
}
$manifest = Get-Content $path -Raw | ConvertFrom-Json
if ($manifest.bookingEnabled -ne $false -or $manifest.deployable -ne $false -or
    $PluginType.LogicalName -ne 'plugintype' -or $PluginType.Id -eq [guid]::Empty -or
    $PluginType['typename'] -cne 'os_sr_cact.FlowBookingPlugin' -or
    $Location.EntityLogicalName -ne 'os_sr_intv' -or $Location.LogicalName -ne 'os_sr_intv_loc' -or
    $Location.MetadataId -eq $null -or $Location.Targets.Count -ne 1 -or $Location.Targets[0] -ne 'os_sr_loc' -or
    ($Career -eq 'Missing' -and $CareerLookup -ne 'Missing')) { throw 'Wrong release binding' }
$files = @($manifest.files | Where-Object name -like '*.xml' | Sort-Object name)
if ($files.Count -ne 69) { throw 'Unexpected request count' }
$requests = [Collections.Generic.List[Microsoft.Xrm.Sdk.OrganizationRequest]]::new()
$api = [Microsoft.Xrm.Sdk.EntityReference]::new('customapi',[guid]::NewGuid())
foreach ($file in $files) {
    if ($file.name -notmatch '^\d{2}-(Create(Entity|Attribute|EntityKey|OneToMany)?Request)\.xml$') { throw 'Unexpected type' }
    $type = ('Microsoft.Xrm.Sdk.Messages.' + $Matches[1]) -as [type]
    $filePath = Join-Path $PSScriptRoot $file.name
    if (!$type -or (Get-FileHash $filePath).Hash -ne $file.sha256) { throw 'Invalid request' }
    $stream = [IO.File]::OpenRead($filePath)
    try { $request = [Runtime.Serialization.DataContractSerializer]::new($type).ReadObject($stream) }
    finally { $stream.Dispose() }
    if ($request['SolutionUniqueName'] -ne 'os_sr_bso_rs_support') { throw 'Wrong solution' }
    if ($request.RequestName -eq 'Create') {
        $row = $request.Target
        if ($row.LogicalName -eq 'customapi' -and $row['uniquename'] -eq 'os_sr_flowbook') {
            $row.Id = $api.Id
            $row['plugintypeid'] = $PluginType.ToEntityReference()
        } elseif ($row.LogicalName -in 'customapirequestparameter','customapiresponseproperty') {
            $row['customapiid'] = $api
        } else { throw 'Unexpected registration' }
    }
    if ($Career -eq 'VerifiedExisting' -and ($request.Entity.SchemaName -eq 'os_sr_lgcar' -or
        ($request.EntityName -eq 'os_sr_lgcar' -and $request.Attribute.SchemaName -ne 'os_sr_lgcar_bkfenc'))) { continue }
    if ($CareerLookup -eq 'VerifiedExisting' -and $request.Lookup.SchemaName -eq 'os_sr_cand_lgcar') { continue }
    $requests.Add($request)
}
# Separate phases. Never relax Location in the additive stage.
$gate = [Microsoft.Xrm.Sdk.Entity]::new('environmentvariabledefinition')
$gate['schemaname'] = 'os_sr_flowcfg'
$gate['displayname'] = 'Round 1 Booking control'
$gate['type'] = [Microsoft.Xrm.Sdk.OptionSetValue]::new(100000000)
$gate['defaultvalue'] = "v1|$OrganizationId|disabled"
$value = [Microsoft.Xrm.Sdk.Entity]::new('environmentvariablevalue')
$gate.Id = [guid]::NewGuid()
$value['environmentvariabledefinitionid'] = $gate.ToEntityReference()
$value['value'] = $gate['defaultvalue']
$gateRequests = foreach ($record in @($gate,$value)) {
    $create = [Microsoft.Xrm.Sdk.Messages.CreateRequest]::new()
    $create.Target = $record
    $create['SolutionUniqueName'] = 'os_sr_bso_rs_support'
    $create
}
$locationRequest = $null
if ($Location.RequiredLevel.Value -ne 'None') {
    if (!$Location.RequiredLevel.CanBeChanged -or $Location.RequiredLevel.Value -eq 'SystemRequired') {
        throw 'Location is not customizable'
    }
    $copy = [Microsoft.Xrm.Sdk.Metadata.LookupAttributeMetadata]::new()
    $copy.MetadataId = $Location.MetadataId
    $copy.SchemaName = $Location.SchemaName
    $copy.RequiredLevel = [Microsoft.Xrm.Sdk.Metadata.AttributeRequiredLevelManagedProperty]::new(
        [Microsoft.Xrm.Sdk.Metadata.AttributeRequiredLevel]::None)
    $locationRequest = [Microsoft.Xrm.Sdk.Messages.UpdateAttributeRequest]::new()
    $locationRequest.EntityName = 'os_sr_intv'
    $locationRequest.Attribute = $copy
    $locationRequest.SolutionUniqueName = 'os_sr_bso_rs_support'
}
[pscustomobject]@{
    Schema = @($requests | Where-Object RequestName -ne Create)
    DisabledGatePair = $gateRequests
    ApiAfterPackage = @($requests | Where-Object RequestName -eq Create)
    LocationAfterGuardAcceptance = $locationRequest
}
