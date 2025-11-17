# DevTeam Infrastructure

## Description
Templates for creating DevTeam infrastructure with a focus on privacy.

## Features
- Azure Container Registry (Premium SKU) with Private Endpoint
- Storage Account with Private Endpoints
- Developer VMs (Ubuntu 24.04 LTS) with AD sign-in (AADSSHLoginForLinux)
- Azure Bastion (Standard SKU) with client connection capability
- Microsoft Graph Security/EntraID Group for simplified RBAC
- Container Instances running azp-agent (Azure DevOps Agent Images) for CI

## Pre-requisites
- Azure CLI should be installed on the machine performing the deployment
- An Azure DevOps Organisation should already be setup
- A personal access token created as the user conducting the deployment

## Usage
Create a `main.bicepparam` file for deployment, with the following content:
```
using './main.bicep'

param resourcePrefix = 'devteam'  
param vmCount = 1 
param vmSize = 'Standard_D2s_v3' 
param vmAdminPublicKey = 'ssh-ed25519 ...'
param devOpsOrganization =  'MyDevOps Organisation'
param personalAccessToken =  'PAT Token'
```
Each parameter should be set to an appropriate value.
- resourcePrefix: A unique prefix to pre-pend to all resources created
- vmCount: The number of developer VMs to create
- vmSize: The developer VM size
- vmAdminPublicKey Your public key - this is used as a break-glass key if Entra ID sign-in fails
- devOpsOrganization: Your Azure DevOps Organisation
- personalAccessToken: A personal access token created in Azure DevOps used for setting up various connections


Create a resource group to deploy to:
```
RG=rg-my-resource-group
az group create -g $RG -l uksouth
```

Deploy the Bicep template to the resource group:
```
RG=rg-my-resource-group
az deployment group create -g $RG --parameters main.bicepparam
```

This will block until the deployment completes. Progress can be tracked by visiting the resource group in Azure Portal, and selecting deployments.

## Post-deployment steps
- Add developers '@daintta.com' Entra ID accounts to the created Microsoft Graph Security/Entra ID Group. 
    - This will grant these developers sufficient access to the created resources. 
    - The Entra ID security group name is outputted from the deployment command (entraSecurityGroupId). 
    - Developers cannot connect to Developer VMs using Entra ID before this is done.
- Create a new Agent pool to Azure DevOps (project settings->agent pools). 
    - The agent pool name is outputted from the deployment command (agentPoolName). 
    - Once added, the agent container instances must be restarted in Azure Portal before they are usable.


## Known Issues
- Identity.bicep occasionally fails to deploy. 
    - This is a result of a race condition of creating the Microsoft Graph Security/EntraID group, then immediately assigning permissions to it. 
    - This is a known issue, that doesn't appear to have a simple solution. Simply delete the resource group and try again with your fingers crossed.
- AADSSHLoginForLinux doesn't always appear functional, preventing developers from access the VMs using their Entra ID accounts.
- Private networking with container instances is still under active development.
    - This means that the ACR task used to build the az-agent linux image is built on a Microsoft hosted agent, and pushed to the private ACR. 
    - The ACR has a firewall rule to allow the IP address of the Microsoft ACR task agent network access. 
    - These IPs are not static and are may be rotated at any time, though Microsoft published these at https://www.microsoft.com/en-us/download/details.aspx?id=56519. 
    - If the build script fails to push to the deployed ACR, then it is more than likely to be the case the this IP address has changed, and needs updating in `modules/ops/build-agent-image.sh`