/*

Operations related resources.
CI/CD 'self hosted' agents for Azure DevOps using Azure Container Instances

*/

@description('A resource name template for use with the format() function, with one substitution.')
param resourceNameTemplate string

@description('The Azure DevOps organization name.')
param devOpsOrganization string

@description('''The Azure DevOps persoanl access token with permissions to create and manage self-hosted agents. 
  See https://learn.microsoft.com/azure/container-apps/tutorial-ci-cd-runners-jobs?tabs=bash&pivots=container-apps-jobs-self-hosted-ci-cd-azure-pipelines#get-an-azure-devops-personal-access-token for PAT permissions.''')
@secure()
param personalAccessToken string

@description('''The subnet to which the agents are deployed.
  The subnet should have the 'Microsoft.ContainerInstance/containerGroups' delegation and privateEndpointNetworkPolicies set as 'Disabled' ''')
param agentSubnetId resourceInput<'Microsoft.Network/virtualNetworks/subnets@2024-05-01'>.id

@description('The number of Azure DevOps agents.')
@minValue(1)
@maxValue(32)
param agentCount int = 2

@description('The registry name the agents needs ArcPull and ArcPush permission for.')
param registryName resourceInput<'Microsoft.ContainerRegistry/registries@2025-05-01-preview'>.name

resource registry 'Microsoft.ContainerRegistry/registries@2025-05-01-preview' existing = {
  name: registryName
}

resource storageAccount 'Microsoft.Storage/storageAccounts@2025-01-01' existing = {
  name: storageAccountName
}

@description('The storage account for the agent build script.')
param storageAccountName resourceInput<'Microsoft.Storage/storageAccounts@2025-01-01'>.name

// The created Azure DevOps Agent Pool name to use in Azure Pipelines Yaml files.
var agentsPoolName string = format(resourceNameTemplate, 'agents-pool')

// The URL of the DevOps organisation
var devOpsOrgURL = 'https://dev.azure.com/${devOpsOrganization}'

resource agentUserAssignedIdentity 'Microsoft.ManagedIdentity/userAssignedIdentities@2024-11-30' = {
  name: format(resourceNameTemplate, 'mi-agents')
  location: resourceGroup().location
}

resource agentAcrPullDefinition 'Microsoft.Authorization/roleDefinitions@2022-04-01' existing = {
  scope: agentUserAssignedIdentity
  name: '7f951dda-4ed3-4680-a7ca-43fe172d538d'
}

resource agentAcrPullRoleAssignment 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(registry.id, agentAcrPullDefinition.id, agentAcrPullDefinition.name)
  scope: registry
  properties: {
    roleDefinitionId: agentAcrPullDefinition.id
    principalId: agentUserAssignedIdentity.properties.principalId
    principalType: 'ServicePrincipal'
  }
}

resource agentAcrPushDefinition 'Microsoft.Authorization/roleDefinitions@2022-04-01' existing = {
  scope: agentUserAssignedIdentity
  name: '8311e382-0749-4cb8-b61a-304f252e45ec'
}

resource agentAcrPushRoleAssignment 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(registry.id, agentAcrPushDefinition.id, agentAcrPushDefinition.name)
  scope: registry
  properties: {
    roleDefinitionId: agentAcrPushDefinition.id
    principalId: agentUserAssignedIdentity.properties.principalId
    principalType: 'ServicePrincipal'
  }
}

resource agentAcrContributorDefinition 'Microsoft.Authorization/roleDefinitions@2022-04-01' existing = {
  scope: agentUserAssignedIdentity
  name: '3bc748fc-213d-45c1-8d91-9da5725539b9'
}

resource agentAcrContributorRoleAssignment 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(registry.id, agentAcrContributorDefinition.id, agentAcrContributorDefinition.name)
  scope: registry
  properties: {
    roleDefinitionId: agentAcrContributorDefinition.id
    principalId: agentUserAssignedIdentity.properties.principalId
    principalType: 'ServicePrincipal'
  }
}

resource buildscriptUserAssignedIdentity 'Microsoft.ManagedIdentity/userAssignedIdentities@2024-11-30' = {
  name: format(resourceNameTemplate, 'mi-buildscript')
  location: resourceGroup().location
}

resource buildscriptAcrPushDefinition 'Microsoft.Authorization/roleDefinitions@2022-04-01' existing = {
  scope: buildscriptUserAssignedIdentity
  name: '8311e382-0749-4cb8-b61a-304f252e45ec'
}

resource buildscriptAcrPushDefinitionAssignment 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(registry.id, buildscriptUserAssignedIdentity.id, 'AcrPushRole')
  scope: registry
  properties: {
    roleDefinitionId: buildscriptAcrPushDefinition.id
    principalId: buildscriptUserAssignedIdentity.properties.principalId
    principalType: 'ServicePrincipal'
  }
}

resource buildscriptAcrTaskContributorDefinition 'Microsoft.Authorization/roleDefinitions@2022-04-01' existing = {
  scope: buildscriptUserAssignedIdentity
  name: 'fb382eab-e894-4461-af04-94435c366c3f'
}

resource buildscriptAcrTaskContributorDefinitionAssignment 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(registry.id, buildscriptUserAssignedIdentity.id, 'AcrReaderRole')
  scope: registry
  properties: {
    roleDefinitionId: buildscriptAcrTaskContributorDefinition.id
    principalId: buildscriptUserAssignedIdentity.properties.principalId
    principalType: 'ServicePrincipal'
  }
}

resource buildScriptFileDataPrivilegedContributorDefinition 'Microsoft.Authorization/roleDefinitions@2022-04-01' existing = {
  scope: buildscriptUserAssignedIdentity
  name: '69566ab7-960f-475b-8e7c-b3118f30c6bd'
}

resource buildscriptFileDataPrivilegedContributorDefinitionAssignment 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(storageAccount.id, buildscriptUserAssignedIdentity.id, 'StorageFileDataPrivilegedContributor')
  scope: storageAccount
  properties: {
    roleDefinitionId: buildScriptFileDataPrivilegedContributorDefinition.id
    principalId: buildscriptUserAssignedIdentity.properties.principalId
    principalType: 'ServicePrincipal'
  }
}

resource buildScriptStorageBlobDataContributorDefinition 'Microsoft.Authorization/roleDefinitions@2022-04-01' existing = {
  scope: buildscriptUserAssignedIdentity
  name: 'ba92f5b4-2d11-453d-a403-e96b0029c9fe'
}

resource buildScriptStorageBlobDataContributorDefinitionAssignment 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(storageAccount.id, buildscriptUserAssignedIdentity.id, 'StorageBlobDataContributorDefinition')
  scope: storageAccount
  properties: {
    roleDefinitionId: buildScriptStorageBlobDataContributorDefinition.id
    principalId: buildscriptUserAssignedIdentity.properties.principalId
    principalType: 'ServicePrincipal'
  }
}

resource buildScriptContainerRegistryContributorandDataAccessConfigurationAdministratorDefinition 'Microsoft.Authorization/roleDefinitions@2022-04-01' existing = {
  scope: buildscriptUserAssignedIdentity
  name: '3bc748fc-213d-45c1-8d91-9da5725539b9'
}

resource buildScriptContainerRegistryContributorandDataAccessConfigurationAdministratorDefinitionAssignment 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(storageAccount.id, buildscriptUserAssignedIdentity.id, 'ContainerRegistryContributorandDataAccessConfigurationAdministrator')
  scope: registry
  properties: {
    roleDefinitionId: buildScriptContainerRegistryContributorandDataAccessConfigurationAdministratorDefinition.id
    principalId: buildscriptUserAssignedIdentity.properties.principalId
    principalType: 'ServicePrincipal'
  }
}

// Forced update
param utcValue string = utcNow()

// build and push a minimal devops linux agent to the registry, as microsoft does not provide an up to date one
// this will then need to be customised to install specific tools
// https://learn.microsoft.com/en-us/azure/azure-resource-manager/bicep/deployment-script-vnet-private-endpoint
resource buildScript 'Microsoft.Resources/deploymentScripts@2023-08-01' = {
  name: 'BuildAgentImage'
  location: resourceGroup().location
  kind: 'AzureCLI'
  identity: {
    type: 'UserAssigned'
    userAssignedIdentities: {
      '${buildscriptUserAssignedIdentity.id}': {}
    }
  }
  properties: {
    forceUpdateTag: utcValue
    azCliVersion: '2.73.0'
    storageAccountSettings: {
      storageAccountName: storageAccount.name
      storageAccountKey: storageAccount.listKeys().keys[0].value
    }
    retentionInterval: 'P1D'
    timeout: 'PT1H' 
    cleanupPreference: 'OnExpiration'
    containerSettings: {
      subnetIds: [
        {
          id: agentSubnetId
        }
      ]
    }
    environmentVariables: [
      {
        name: 'DOCKERFILE_CONTENT'
        value: loadTextContent('ops/azp-agent-linux.dockerfile')
      }
      {
        name: 'DOCKERFILE_ENTRYPOINT_SCRIPT_CONTENT'
        value: loadTextContent('ops/start.sh')
      }
      {
        name: 'IMAGE_NAME'
        value: 'azp-agent-linux'
      }
      {
        name: 'LOCATION'
        value: resourceGroup().location
      }
      {
        name: 'REGISTRY_NAME'
        value: registry.name
      }
      {
        name: 'SERVICE_TAG'
        value: 'AzureContainerRegistry.${registry.location}'
      }
    ]
    scriptContent: loadTextContent('ops/build-agent-image.sh')
    }
}

// Container groups share the same resources, so each agent exists in it's own group
module containerGroup 'br/public:avm/res/container-instance/container-group:0.6.1' = [
  for ii in range(0, agentCount): {
    name: 'ContainerGroupDeployment${ii}'
    params: {
      name: format(resourceNameTemplate, 'container-group-${ii}')
      managedIdentities: {
        userAssignedResourceIds: [
          agentUserAssignedIdentity.id
        ]
      }
      osType: 'Linux'
      restartPolicy: 'OnFailure'
      availabilityZone: -1
      imageRegistryCredentials: [
        {
          identity: agentUserAssignedIdentity.id
          server: registry.properties.loginServer
        }
      ]
      subnets: [
        {
          subnetResourceId: agentSubnetId
        }
      ]
      ipAddress: {
        type: 'Private'
        ports: [
          {
            port: 80
            protocol: 'TCP'
          }
          {
            port: 443
            protocol: 'TCP'
          }
        ]
      }
      sku: 'Standard'
      containers: [
        {
          name: format(resourceNameTemplate, 'devops-agent-${ii}')
          properties: {
            image: '${registry.properties.loginServer}/azp-agent-linux:latest'
            ports: [
              {
                port: 80
                protocol: 'TCP'
              }
              {
                port: 443
                protocol: 'TCP'
              }
            ]
            resources: {
              requests: {
                cpu: 2
                memoryInGB: string(4)
              }
            }
            environmentVariables: [
              {
                name: 'AZP_URL'
                value: devOpsOrgURL
              }
              {
                name: 'AZP_POOL'
                value: agentsPoolName
              }
              {
                name: 'AZP_AGENT_NAME'
                value: format(resourceNameTemplate, 'agent-${ii}')
              }
              {
                name: 'AZP_TOKEN'
                secureValue: personalAccessToken
              }
            ]
          }
        }
      ]
      enableTelemetry: false
    }
    dependsOn: [
      buildScript
    ]
  }
]

@description('The created Azure DevOps Agent Pool name to use in Azure Pipelines Yaml files.')
output agentPoolName string = agentsPoolName
