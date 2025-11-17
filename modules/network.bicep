/*

Virtual network with two subnets, one for compute resources and one for a bastion host.
A bastion host with a static public ip address.
A network security group rule ensures only inbound traffic from bastion subnet is allowed.

*/

@description('A resource name template for use with the format() function, with one substitution.')
param resourceNameTemplate string

// Virtual network and subnets address ranges
var virtualNetworkCIDR string = '10.10.0.0/16'
var bastionSubnetCIDR string = '10.10.100.0/27'
var privateEndpointCIDR string = '10.10.1.0/24'
var computeSubnetCIDR string = '10.10.2.0/24'
var agentSubnetCIDR string = '10.10.3.0/24'

module virtualNetwork 'br/public:avm/res/network/virtual-network:0.7.1' = {
  name: 'virtualNetworkDeployment'
  params: {
    addressPrefixes: [
      virtualNetworkCIDR
    ]
    name: format(resourceNameTemplate, 'vnet')
    enableTelemetry: false
  }
}

module bastionSubnet 'br/public:avm/res/network/virtual-network/subnet:0.1.3' = {
  name: 'bastionSubnetDeployment'
  params: {
    name: 'AzureBastionSubnet' // Must be named AzureBastionSubnet, as linkage with bastion host is performed via name resolution
    addressPrefix: bastionSubnetCIDR
    virtualNetworkName: virtualNetwork.outputs.name
    enableTelemetry: false
  }
}

module privateEndpointSubnet 'br/public:avm/res/network/virtual-network/subnet:0.1.3' = {
  name: 'privateEndpointSubnetDeployment'
  params: {
    name: format(resourceNameTemplate, 'private-endpoint-subnet')
    addressPrefix: privateEndpointCIDR
    virtualNetworkName: virtualNetwork.outputs.name
    enableTelemetry: false
  }
  dependsOn: [
    bastionSubnet // While not a strict dependency, it ensures serial subnet rollout to prevent 'another operation in progress' errors
  ]
}

module computeSubnetNetworkSecurityGroup 'br/public:avm/res/network/network-security-group:0.5.1' = {
  name: 'computeSubnetNetworkSecurityGroupDeployment'
  params: {
    name: format(resourceNameTemplate, 'compute-subnet-nsg')
    securityRules: [
      {
        name: 'AllowInboundSSHFromBastion'
        properties: {
          priority: 1000
          direction: 'Inbound'
          access: 'Allow'
          protocol: 'Tcp'
          sourcePortRange: '*'
          destinationPortRange: '22'
          sourceAddressPrefix: bastionSubnetCIDR
          destinationAddressPrefix: '*'
        }
      }
    ]
    enableTelemetry: false
  }
}

module computeSubnet 'br/public:avm/res/network/virtual-network/subnet:0.1.3' = {
  name: 'computeSubnetDeployment'
  params: {
    name: format(resourceNameTemplate, 'compute-subnet')
    addressPrefix: computeSubnetCIDR
    networkSecurityGroupResourceId: computeSubnetNetworkSecurityGroup.outputs.resourceId
    virtualNetworkName: virtualNetwork.outputs.name
    enableTelemetry: false
  }
  dependsOn: [
    privateEndpointSubnet // While not a strict dependency, it ensures serial subnet rollout to prevent 'another operation in progress' errors
  ]
}

resource natPublicIp 'Microsoft.Network/publicIPAddresses@2024-07-01' = {
  name: format(resourceNameTemplate, 'agent-nat-pip')
  location: resourceGroup().location
  sku: {
    name: 'Standard'
  }
  properties: {
    publicIPAllocationMethod: 'Static'
  }
}

resource natGateway 'Microsoft.Network/natGateways@2024-07-01' = {
  name: format(resourceNameTemplate, 'agent-nat')
  location: resourceGroup().location
  sku: {
    name: 'Standard'
  }
  properties: {
    publicIpAddresses: [
      {
        id: natPublicIp.id
      }
    ]
  }
}

resource agentRouteTable 'Microsoft.Network/routeTables@2024-07-01' = {
  name: format(resourceNameTemplate, 'agent-subnet-rt')
  location: resourceGroup().location
  properties: {
    routes: [
      {
        name: 'default-route-to-nat'
        properties: {
          addressPrefix: '0.0.0.0/0'
          nextHopType: 'Internet'
          nextHopIpAddress: null
        }
      }
    ]
  }
}

module agentSubnetNetworkSecurityGroup 'br/public:avm/res/network/network-security-group:0.5.1' = {
  name: 'agentNetworkSecurityGroupDeployment'
  params: {
    name: format(resourceNameTemplate, 'agent-subnet-nsg')
    securityRules: [
      {
        name: 'Allow-HTTPS-Inbound'
        properties: {
          priority: 1000
          direction: 'Inbound'
          access: 'Allow'
          protocol: 'Tcp'
          sourcePortRange: '*'
          destinationPortRange: '443'
          sourceAddressPrefix: '*'
          destinationAddressPrefix: '*'
        }
      }
      {
        name: 'Allow-HTTPS-Outbound'
        properties: {
          priority: 1010
          direction: 'Outbound'
          access: 'Allow'
          protocol: 'Tcp'
          sourcePortRange: '*'
          destinationPortRange: '443'
          sourceAddressPrefix: '*'
          destinationAddressPrefix: '*'
        }
      }
    ]
    enableTelemetry: false
  }
}

module agentSubnet 'br/public:avm/res/network/virtual-network/subnet:0.1.3' = {
  name: 'agentSubnetDeployment'
  params: {
    name: format(resourceNameTemplate, 'agent-subnet')
    addressPrefix: agentSubnetCIDR
    virtualNetworkName: virtualNetwork.outputs.name
    networkSecurityGroupResourceId: agentSubnetNetworkSecurityGroup.outputs.resourceId
    // specific options to allow for paas service
    // delegations require that no private endpoint exists in subnet, hense resolution to ACR must be via private DNS 
    delegation: 'Microsoft.ContainerInstance/containerGroups'
    privateEndpointNetworkPolicies: 'Disabled'
    // agents require nat for registering with Azure DevOps
    natGatewayResourceId: natGateway.id
    routeTableResourceId: agentRouteTable.id
    enableTelemetry: false
  }
  dependsOn: [
    computeSubnet // While not a strict dependency, it ensures serial subnet rollout to prevent 'another operation in progress' errors
  ]
}

@description('The virtual network name.')
output virtualNetworkName resourceOutput<'Microsoft.Network/virtualNetworks@2024-07-01'>.name = virtualNetwork.outputs.name

@description('The virtual network ID.')
output virtualNetworkId resourceOutput<'Microsoft.Network/virtualNetworks@2024-07-01'>.id = virtualNetwork.outputs.resourceId

@description('The virtual network subnet name for private endpoint assignments.')
output privateEndpointSubnetName resourceOutput<'Microsoft.Network/virtualNetworks/subnets@2024-05-01'>.name = privateEndpointSubnet.outputs.name

@description('The virtual network subnet id for private endpoint assignments.')
output privateEndpointSubnetId resourceOutput<'Microsoft.Network/virtualNetworks/subnets@2024-05-01'>.id = privateEndpointSubnet.outputs.resourceId

@description('The virtual network subnet name for compute assignments.')
output computeSubnetName resourceOutput<'Microsoft.Network/virtualNetworks/subnets@2024-05-01'>.name = computeSubnet.outputs.name

@description('The virtual network subnet id for compute assignments.')
output computeSubnetId resourceOutput<'Microsoft.Network/virtualNetworks/subnets@2024-05-01'>.id = computeSubnet.outputs.resourceId

@description('The virtual network subnet name for agent assignments.')
output agentSubnetName resourceOutput<'Microsoft.Network/virtualNetworks/subnets@2024-05-01'>.name = agentSubnet.outputs.name

@description('The virtual network subnet ID for agent assignments.')
output agentSubnetId resourceOutput<'Microsoft.Network/virtualNetworks/subnets@2024-05-01'>.id = agentSubnet.outputs.resourceId
