/*

Bastion Host deployment

This is separated logically from the network deployment as it is a long operation that would block dependenents on network, but not bastion host specifically.

*/


@description('A resource name template for use with the format() function, with one substitution.')
param resourceNameTemplate string

@description('''The virtual network ID.
This must contain a subnet named AzureBastionSubnet''')
param virtualNetworkId resourceInput<'Microsoft.Network/virtualNetworks@2024-07-01'>.id

module bastionHost 'br/public:avm/res/network/bastion-host:0.8.0' = {
  name: 'bastionHostDeployment'
  params: {
    name: format(resourceNameTemplate, 'bh')
    skuName: 'Standard'
    virtualNetworkResourceId: virtualNetworkId
    publicIPAddressObject: {
      name: format(resourceNameTemplate, 'pip')
      publicIPAllocationMethod: 'Static'
    }
    enableTelemetry: false
  }
}

resource 
