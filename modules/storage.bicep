@description('A resource name template for use with the format() function, with one substitution.')
param resourceNameTemplate string

@description(
  '''
  The name of the storage account.
  This should be globally unique, deterministic on redeployment, and follow this patten: ^[a-z0-9]+$''')
@minLength(3)
@maxLength(24)
param storageAccountName string

@description('The virtual network ID for DNS linking.')
param virtualNetworkId resourceInput<'Microsoft.Network/virtualNetworks@2024-07-01'>.id

@description('The virtual network subnet name for private endpoint assignment.')
param privateEndpointSubnetId resourceInput<'Microsoft.Network/virtualNetworks/subnets@2024-05-01'>.id

module storageAccount 'br/public:avm/res/storage/storage-account:0.27.1' = {
  name: 'storageAccountDeployment'
  params: {
    name: storageAccountName
    allowBlobPublicAccess: false
    allowSharedKeyAccess: true
    publicNetworkAccess: 'Disabled'
    networkAcls: {
      bypass: 'AzureServices, Logging, Metrics'
      defaultAction: 'Deny'
    }
    enableTelemetry: false
  }
}

resource filePrivateEndpoint 'Microsoft.Network/privateEndpoints@2024-07-01' = {
  name: format(resourceNameTemplate, 'f-pe')
  location: resourceGroup().location
  properties: {
    subnet: {
      id: privateEndpointSubnetId
    }
    customNetworkInterfaceName: '${storageAccount.name}-nic-0'
    privateLinkServiceConnections: [
      {
        name: format(resourceNameTemplate, 'f-pe-plsc')
        properties: {
          privateLinkServiceId: storageAccount.outputs.resourceId
          groupIds: [
            'file' // Only one allowed per private endpoint
          ]
        }
      }
    ]
  }
}

resource filePrivateDnsZone 'Microsoft.Network/privateDnsZones@2024-06-01' = {
  name: 'privatelink.file.${environment().suffixes.storage}'
  location: 'global'
}

resource fileVirtualNetworkLink 'Microsoft.Network/privateDnsZones/virtualNetworkLinks@2024-06-01' = {
  name: format(resourceNameTemplate, 'f-vnl')
  parent: filePrivateDnsZone
  location: 'global'
  properties: {
    virtualNetwork: {
      id: virtualNetworkId
    }
    registrationEnabled: false
  }
}

resource filePrivateEndpointPrivateDnsZoneGroup 'Microsoft.Network/privateEndpoints/privateDnsZoneGroups@2024-07-01' = {
  name: format(resourceNameTemplate, 'f-pe-pdzg')
  parent: filePrivateEndpoint
  properties: {
    privateDnsZoneConfigs: [
      {
        name: format(resourceNameTemplate, 'f-pe-pdzg-pdzc')
        properties: {
          privateDnsZoneId: filePrivateDnsZone.id
        }
      }
    ]
  }
}

resource blobPrivateEndpoint 'Microsoft.Network/privateEndpoints@2024-07-01' = {
  name: format(resourceNameTemplate, 'b-pe')
  location: resourceGroup().location
  properties: {
    subnet: {
      id: privateEndpointSubnetId
    }
    customNetworkInterfaceName: '${storageAccount.name}-nic-1'
    privateLinkServiceConnections: [
      {
        name: format(resourceNameTemplate, 'b-pe-plsc')
        properties: {
          privateLinkServiceId: storageAccount.outputs.resourceId
          groupIds: [
            'blob' // Only one allowed per private endpoint
          ]
        }
      }
    ]
  }
}

resource blobPrivateDnsZone 'Microsoft.Network/privateDnsZones@2024-06-01' = {
  name: 'privatelink.blob.${environment().suffixes.storage}'
  location: 'global'
}

resource blobVirtualNetworkLink 'Microsoft.Network/privateDnsZones/virtualNetworkLinks@2024-06-01' = {
  name: format(resourceNameTemplate, 'b-vnl')
  parent: blobPrivateDnsZone
  location: 'global'
  properties: {
    virtualNetwork: {
      id: virtualNetworkId
    }
    registrationEnabled: false
  }
}

resource blobPrivateEndpointPrivateDnsZoneGroup 'Microsoft.Network/privateEndpoints/privateDnsZoneGroups@2024-07-01' = {
  name: format(resourceNameTemplate, 'b-pe-pdzg')
  parent: blobPrivateEndpoint
  properties: {
    privateDnsZoneConfigs: [
      {
        name: format(resourceNameTemplate, 'b-pe-pdzg-pdzc')
        properties: {
          privateDnsZoneId: blobPrivateDnsZone.id
        }
      }
    ]
  }
}

@description('The storage account name.')
output name resourceOutput<'Microsoft.Storage/storageAccounts@2025-01-01'>.name = storageAccount.outputs.name
