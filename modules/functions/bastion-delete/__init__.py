import logging
import azure.functions as func
from azure.identity import DefaultAzureCredential
from azure.mgmt.network import NetworkManagementClient
from azure.mgmt.resource import ResourceManagementClient


def main(mytimer: func.TimerRequest) -> None:
    logging.info("Bastion deletion function triggered")

    credential = DefaultAzureCredential()

    # Discover subscription + RG from managed identity metadata
    # Since Functions don’t have IMDS access to RG name directly,
    # we enumerate current resource group by finding our app’s RG.
    resource_client = ResourceManagementClient(credential, credential._credential._client._subscription_id)  # actual subscription auto-detected
    subscription_id = resource_client.config.subscription_id

    # Find the resource group we’re deployed into by querying for the Function App resource
    # The Function App name is available through environment variable WEBSITE_SITE_NAME
    import os
    function_name = os.environ.get("WEBSITE_SITE_NAME")

    rg_name = None
    for rg in resource_client.resource_groups.list():
        # Look for the function app resource inside this RG
        resources = resource_client.resources.list_by_resource_group(rg.name)
        if any(function_name.lower() in r.name.lower() for r in resources):
            rg_name = rg.name
            break

    if not rg_name:
        logging.error("Unable to determine resource group for function app.")
        return

    logging.info(f"Discovered resource group: {rg_name}")

    network_client = NetworkManagementClient(credential, subscription_id)

    # Auto-discover Bastion host in this RG
    bastions = list(network_client.bastion_hosts.list_by_resource_group(rg_name))

    if not bastions:
        logging.info("No Bastion Host found in this resource group.")
        return

    bastion = bastions[0]
    bastion_name = bastion.name

    logging.info(f"Found Bastion host to delete: {bastion_name}")

    try:
        poller = network_client.bastion_hosts.begin_delete(rg_name, bastion_name)
        poller.result()
        logging.info(f"Successfully deleted Bastion: {bastion_name}")
    except Exception as ex:
        logging.error(f"Failed to delete Bastion: {ex}")
