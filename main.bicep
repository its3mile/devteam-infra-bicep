/*

This bicep template defines development team infrastructure, including:

A number of virtual machines running Ubuntu 24.04 for developers to use
  - Developer authentication & account management via Azure Entra ID
  - Secure access via Azure Bastion

A private azure container registry

This template makes extensive use of Azure Verified Modules (avm) to ensure compliance with Microsoft's Well Architected Framework.

*/

@description('Prefix for all resource names.')
@minLength(3)
param resourcePrefix string = 'devteam'

@description('Number of virtual machines to deploy.')
@minValue(1)
@maxValue(16)
param vmCount int = 2

@description('Size of the virtual machines.')
param vmSize string = 'Standard_D2s_v3'

@description('Admin username for the VMs.')
@minLength(3)
@maxLength(32)
param vmAdminUsername string = 'localadmin'

@description('Specifies the public SSH Key for the virtual machine.')
@secure()
param vmAdminPublicKey string

@description('The Azure DevOps organization name.')
param devOpsOrganization string

@description('''The Azure DevOps personal access token with permissions to create and manage self-hosted agents. 
  See https://learn.microsoft.com/azure/container-apps/tutorial-ci-cd-runners-jobs?tabs=bash&pivots=container-apps-jobs-self-hosted-ci-cd-azure-pipelines#get-an-azure-devops-personal-access-token for PAT permissions.''')
@secure()
param personalAccessToken string

// Deterministic identifier
var resourceSuffix string = uniqueString(guid(subscription().id, resourceGroup().id, 'seed'))

// Environment string
// Used to provide resource name scoping
var environment string = 'dev'

// Provide a consistent naming convention/scheme for all resources
var resourceNameTemplate string = '${resourcePrefix}-{0}-${environment}-${resourceSuffix}'

module identity './modules/identity.bicep' = {
  name: 'identity'
  params: {
    resourceNameTemplate: resourceNameTemplate
  }
}

module network './modules/network.bicep' = {
  name: 'network'
  params: {
    resourceNameTemplate: resourceNameTemplate
  }
}

module bastion './modules/bastion.bicep' = {
  name: 'bastion'
  params: {
    resourceNameTemplate: resourceNameTemplate
    virtualNetworkId: network.outputs.virtualNetworkId
  }
}

module registry './modules/acr.bicep' = {
  name: 'registry'
  params: {
    resourceNameTemplate: resourceNameTemplate
    registryName: 'registry${resourceSuffix}'
    virtualNetworkId: network.outputs.virtualNetworkId
    privateEndpointSubnetId: network.outputs.privateEndpointSubnetId
  }
}

module storage './modules/storage.bicep' = {
  name: 'storage'
  params: {
    resourceNameTemplate: resourceNameTemplate
    storageAccountName: 'storage${resourceSuffix}'
    virtualNetworkId: network.outputs.virtualNetworkId
    privateEndpointSubnetId: network.outputs.privateEndpointSubnetId
  }
}

module compute './modules/compute.bicep' = [
  for ii in range(0, vmCount): {
    name: 'compute-${ii}'
    params: {
      resourceNameTemplate: concat(resourceNameTemplate, '-', ii)
      vmSize: vmSize
      vmAdminUsername: vmAdminUsername
      vmAdminPublicKey: vmAdminPublicKey
      vmSubnetId: network.outputs.computeSubnetId
    }
  }
]

module ops './modules/ops.bicep' = {
  name: 'ops'
  params: {
    resourceNameTemplate: resourceNameTemplate
    devOpsOrganization: devOpsOrganization
    personalAccessToken: personalAccessToken
    agentSubnetId: network.outputs.agentSubnetId
    agentCount: 1
    registryName: registry.outputs.name
    storageAccountName: storage.outputs.name
  }
}

@description('The Entra ID security group ID to add users (developers) to.')
output entraSecurityGroupId string = identity.outputs.id

@description('The created Azure DevOps Agent Pool name to use in Azure Pipelines Yaml files.')
output agentPoolName string = ops.outputs.agentPoolName
