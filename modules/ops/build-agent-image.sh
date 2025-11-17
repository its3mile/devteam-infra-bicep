#!/bin/bash
# Deployment script to build a Azure DevOps Agent image as a registry task on Microsoft hosted infrastructure.
#
# DESCRIPTION
#     Deployment script to build a Azure DevOps Agent image as a registry task on Microsoft hosted infrastructure.
#     This is required for bootstrapping self-hosted, privately networked Azure DevOps agents as Microsoft do not provide a pre-built image for Azure DevOps agents.
#     As the deployment script requires a build agent, it must be executed on existing infrastructure, which should be whitelisted in the Azure Container Registry firewall.
# 
# ENV IMAGE_NAME
#     The dockerfile image name.
#     This excludes any registry compoent and tag component.    
#
# ENV REGISTRY_NAME
#     The Azure Container Registry the docker image is pushed to.
#     This must be of at least Premium SKU, as tasks are not available for lower SKUs.
#     It must also allow public network access, for selected networks as a minumum.
#     Note that at the time of wiriting, Azure Container Registry Tasks are not considered trusted Azure services, so are not allowed access by bypass options (Allow trusted Microsoft services to access this container registry), hense the need for whitelisting.
#
# ENV LOCATION
#     The location of the Azure Container Registry, e.g., `uksouth`.
#
# ENV SERVICE_TAG
#     The service tag used to identifiy Microsoft infrastructure e.g., `AzureContainerRegistry.UKSouth`.
#     Operations on this are performed in a case insensitive manner.
#     See `az network list-service-tags --location $Location` and https://www.microsoft.com/en-us/download/details.aspx?id=56519 for additional examples.
#     The ip addresses linked with the service tag are whitelisted in the Azure Container Registry firewall.
#     Due to the complexity of NAT/Loadbalancing in Microsoft infrastructure, the agent executing this script may not be the agent uploading to the Azure Container Registry, hense all ip prefixes in the service tag are whitelisted, for the duration of the deployment script execution.
#
# ENV DOCKERFILE_CONTENT
#     The dockerfile content DOCKERFILE_CONTENT environment variable
#     As this is expected to run in a cloud environment, providing files via environment variables simplifies the storage requirements.
#
# ENV DOCKERFILE_ENTRYPOINT_SCRIPT_CONTENT
#    The docker file entrypoint script content
#     As this is expected to run in a cloud environment, providing files via environment variables simplifies the storage requirements.
#
set -x

# Output the dockerfile from the environment variable to a file
echo "${DOCKERFILE_CONTENT}" > ${IMAGE_NAME}.dockerfile

# Output the docker entrypoint script from the environment variable to a file
echo "${DOCKERFILE_ENTRYPOINT_SCRIPT_CONTENT}" > start.sh

# As this is to run on a microsoft hosted agent, its ip address must be whitelisted in the container registry firewall
# It is not as simple as allowing this agent's IP through due to NAT/load balancing complexity
# So the current service tag listing is retrieved and filtered for the ip prefixes that may be used
# N.b., a case insensitive match is performed on the service tag name
az network list-service-tags --location "${LOCATION}" > network-loc-service-tags.json
jq -c '.values[] | select(.id == "AzureContainerRegistry.UKSouth") | .properties.addressPrefixes[]' network-loc-service-tags.json > ip-prefixes.json

# debug
# az network list-service-tags --location "${LOCATION}" >&2
# cat network-loc-service-tags.json >&2
# jq -c '.values[] | select((.id == "AzureContainerRegistry.UKSouth") | .properties.addressPrefixes[]' network-loc-service-tags.json >&2
# ip-prefixes.json>&2

# Add to whitelist
cat ip-prefixes.json | while read IP_PREFIX
do
    echo "Adding ${IP_PREFIX} to whitelist"
    az acr network-rule add --name "${REGISTRY_NAME}" --ip-address "${IP_PREFIX}"
done

az acr network-rule add --name "${REGISTRY_NAME}" --ip-address "172.187.84.0/24" # HACK

# build and push the agent image to the container registry
az acr build \
    --image "${IMAGE_NAME}:latest" \
    --file "${IMAGE_NAME}.dockerfile" \
    --registry "${REGISTRY_NAME}" \
    --verbose \
    .

# Remove from whitelist
# cat ip-prefixes.json | while read IP_PREFIX
# do
#     echo "Removing ${IP_PREFIX} to whitelist"
#     az acr network-rule remove --name "${REGISTRY_NAME}" --ip-address ${IP_PREFIX}
# done
