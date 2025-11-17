<#
.SYNOPSIS
    Deployment script to build a Azure DevOps Agent image as a registry task on Microsoft hosted infrastructure.

.DESCRIPTION
    Deployment script to build a Azure DevOps Agent image as a registry task on Microsoft hosted infrastructure.
    This is required for bootstrapping self-hosted, privately networked Azure DevOps agents as Microsoft do not provide a pre-built image for Azure DevOps agents.
    As the deployment script requires a build agent, it must be executed on existing infrastructure, which should be whitelisted in the Azure Container Registry firewall.

.PARAMETER ImageName
    The dockerfile image name.
    This excludes any registry compoent and tag component.    

.PARAMETER RegistryName
    The Azure Container Registry the docker image is pushed to.
    This must be of at least Premium SKU, as tasks are not available for lower SKUs.
    It must also allow public network access, for selected networks as a minumum.
    Note that at the time of wiriting, Azure Container Registry Tasks are not considered trusted Azure services, so are not allowed access by bypass options (Allow trusted Microsoft services to access this container registry), hense the need for whitelisting.

.PARAMETER Location
    The location of the Azure Container Registry, e.g., `uksouth`.

.PARAMETER ServiceTag
    The service tag used to identifiy Microsoft infrastructure e.g., `AzureContainerRegistry.UKSouth`.
    Operations on this are performed in a case insensitive manner.
    See `az network list-service-tags --location $Location` and https://www.microsoft.com/en-us/download/details.aspx?id=56519 for additional examples.
    The ip addresses linked with the service tag are whitelisted in the Azure Container Registry firewall.
    Due to the complexity of NAT/Loadbalancing in Microsoft infrastructure, the agent executing this script may not be the agent uploading to the Azure Container Registry, hense all ip prefixes in the service tag are whitelisted, for the duration of the deployment script execution.

.Notes 
    Additionally, the dockerfile content should be made available via the DOCKERFILE_CONTENT environment variable, as well as dockerfile's entrypoint script via the DOCKERFILE_ENTRYPOINT_SCRIPT_CONTENT environment variable.
    As this is expected to run in a cloud environment, providing files via environment variables simplifies the storage requirements.
#>
param (
    [string]$ImageName,
    [string]$RegistryName,
    [string]$Location,
    [string]$ServiceTag
)

docker --version

# Validate required environment variable
$dockerfileContent = $env:DOCKERFILE_CONTENT
if (-not $dockerfileContent) {
    Write-Error "No dockerfile content has been provided."
    exit 1
}

$dockerfileEntryPointScriptContent = $env:DOCKERFILE_ENTRYPOINT_SCRIPT_CONTENT
if (-not $dockerfileEntryPointScriptContent) {
    Write-Error "No dockerfile entrypoint script content has been provided."
    exit 1
}

# Output the dockerfile to a file
Set-Content -Path "${ImageName}.dockerfile" -Value $dockerfileContent -NoNewline

# Output the docker entrypoint script to a file
# start.sh must be referenced as the entrypoint in the provided dockerfile.
Set-Content -Path "start.sh" -Value "${dockerfileEntryPointScriptContent}" -NoNewline

# Get service tags
$tags = Get-AzNetworkServiceTag -Location $Location

# Filter by ID, case-insensitive
$prefixes = $tags.values | Where-Object { $_.id -ieq $ServiceTag } | ForEach-Object {
    $_.properties.addressPrefixes
}

if (-not $prefixes) {
    Write-Error "No service tag IP prefixes found for location:$Location and service tag:$ServiceTag"
    exit 1
}

# Get the ACR object
Connect-AzContainerRegistry -Name $RegistryName
$acr = Get-AzContainerRegistry -Name $RegistryName -ResourceGroupName $ResourceGroupName

# Add each ip prefix
foreach ($prefix in $prefixes) {
    $rule = [Microsoft.Azure.Management.ContainerRegistry.Models.NetworkRuleSetIpRule]::new()
    $rule.Action = "Allow"
    $rule.Value  = $prefix
    $acr.NetworkRuleSet.IpRules.Add($rule)
}
Update-AzContainerRegistry -ContainerRegistry $acr

# fully qualified image name
$fqim = "${RegistryName}.azurecr.io/${ImageName}:latest"

# Build
$dockerBuildArgs = @(
    "build"
    "--file"
    "${ImageName}.dockerfile"
    "--tag"
    "$fqim"


)
docker @dockerBuildArgs
if (!$?) {
    throw "Docker Build Operation Failed."
}

$dockerImagePushArgs = @(
    "image"
    "push"
    "$fqim"
)
docker @dockerImagePushArgs
if (!$?) {
    throw "Docker Image Push Operation Failed."
}

# Remove each ip prefix
foreach ($prefix in $prefixes) {
    $acr.NetworkRuleSet.IpRules.RemoveAll({$_.Value -eq $prefix})
}
Update-AzContainerRegistry -ContainerRegistry $acr

return $fqim