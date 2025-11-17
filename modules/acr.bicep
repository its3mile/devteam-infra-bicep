/*

Azure Container Registry.
Registry is private, so must be accompanied by private endpoints.
Private access requires premium sku as a minimum.

*/

@description('A resource name template for use with the format() function, with one substitution.')
param resourceNameTemplate string

@description(
  '''
  The name of the container registry.
  This should be globally unique, deterministic on redeployment, and follow this patten: ^[a-zA-Z0-9]*$''')
@minLength(5)
@maxLength(50)
param registryName string

@description('The virtual network ID for DNS linking.')
param virtualNetworkId resourceInput<'Microsoft.Network/virtualNetworks@2024-07-01'>.id

@description('The virtual network subnet ID for private endpoint assignment.')
param privateEndpointSubnetId resourceInput<'Microsoft.Network/virtualNetworks/subnets@2024-05-01'>.id   

// Container registry
resource registry 'Microsoft.ContainerRegistry/registries@2025-05-01-preview' = {
  name: registryName
  location: resourceGroup().location
  sku: {
    name: 'Premium'
  }
  properties: {
    adminUserEnabled: false
    publicNetworkAccess: 'Enabled'
    networkRuleBypassOptions:'AzureServices'
    networkRuleBypassAllowedForTasks: true
    networkRuleSet: {
      defaultAction: 'Deny'
    }
  }
}

resource privateEndpoint 'Microsoft.Network/privateEndpoints@2024-07-01' = {
  name: format(resourceNameTemplate, 'acr-pe')
  location: resourceGroup().location
  properties: {
    subnet: { 
      id: privateEndpointSubnetId
    }
    customNetworkInterfaceName: '${registry.name}-nic'
    privateLinkServiceConnections: [
      {
        name: format(resourceNameTemplate, 'acr-pe-plsc')
        properties: {
          privateLinkServiceId: registry.id
          groupIds: ['registry']
        }
      }
    ]
  }
}

resource privateDnsZone 'Microsoft.Network/privateDnsZones@2024-06-01' = {
  name: 'privatelink${environment().suffixes.acrLoginServer}'
  location: 'global'
}

resource virtualNetworkLink 'Microsoft.Network/privateDnsZones/virtualNetworkLinks@2024-06-01' = {
  name: format(resourceNameTemplate, 'vnl')
  parent: privateDnsZone
  location: 'global'
  properties: {
    virtualNetwork: {
      id: virtualNetworkId
    }
    registrationEnabled: false
  }
}

resource privateEndpointPrivateDnsZoneGroup 'Microsoft.Network/privateEndpoints/privateDnsZoneGroups@2024-07-01' = {
  name: format(resourceNameTemplate, 'acr-pe-pdzg')
  parent: privateEndpoint
  properties: {
    privateDnsZoneConfigs: [
      {
        name: format(resourceNameTemplate, 'acr-pe-pdzg-pdzc')
        properties: {
          privateDnsZoneId: privateDnsZone.id
        }
      }
    ]
  }
}

@description('The registry resource name.')
output name resourceOutput<'Microsoft.ContainerRegistry/registries@2025-05-01-preview'>.name = registry.name
