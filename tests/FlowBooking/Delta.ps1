param([string]$OutputDirectory)
$ErrorActionPreference='Stop'
$bin=Join-Path $PSScriptRoot '../StageBPackage/bin/Debug/net8.0'
[void][Reflection.Assembly]::LoadFrom((Resolve-Path "$bin/Microsoft.Xrm.Sdk.dll"))
$plugin=[Microsoft.Xrm.Sdk.Entity]::new('plugintype',[guid]::NewGuid())
$plugin['typename']='os_sr_cact.FlowBookingPlugin'
$loc=[Microsoft.Xrm.Sdk.Metadata.LookupAttributeMetadata]::new()
$loc.MetadataId=[guid]::NewGuid()
$loc.SchemaName='os_sr_intv_loc'
$loc.Targets=@('os_sr_loc')
$loc.RequiredLevel=[Microsoft.Xrm.Sdk.Metadata.AttributeRequiredLevelManagedProperty]::new([Microsoft.Xrm.Sdk.Metadata.AttributeRequiredLevel]::ApplicationRequired)
foreach($key in 'EntityLogicalName','LogicalName'){
    $loc.GetType().GetProperty($key).SetValue($loc,$(if($key -eq 'LogicalName'){'os_sr_intv_loc'}else{'os_sr_intv'}))
}
$hash=(Get-FileHash "$OutputDirectory/manifest.json").Hash
foreach ($case in 'Missing','VerifiedExisting'){
    $result=& "$OutputDirectory/New-FlowBookingDelta.ps1" -ManifestSha256 $hash -OrganizationId ([guid]::NewGuid()) -PluginType $plugin -Location $loc -Career $case -CareerLookup $case
    $count=if($case -eq 'Missing'){52}else{46}
    if($result.Schema.Count -ne $count -or $result.DisabledGatePair.Count -ne 2 -or
        $result.ApiAfterPackage.Count -ne 17 -or $result.ApiAfterPackage[0].Target['plugintypeid'].Id -ne $plugin.Id -or
        $result.LocationAfterGuardAcceptance.Attribute.RequiredLevel.Value -ne 'None'){throw "Bad delta $case $($result.Schema.Count) $($result.ApiAfterPackage.Count)"}
    "PASS $case schema count $count, disabled pair, 17 API requests, separate Location"
}
