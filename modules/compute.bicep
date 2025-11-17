/*

Virtual machines suitable for development.
VMs are accessible using the local administrator account and ssh key provided on deployment.
Subsequently, they are accessible via Entra ID, for authorised users (with necessary RBAC scoped to containing resource group).
VMs use cloud config (see compute.cloud-config.yaml) to install software for development.

*/

@description('A resource name template for use with the format() function, with one substitution.')
param resourceNameTemplate string

@description('Size of the virtual machines.')
param vmSize string = 'Standard_D2s_v3'

@description('Admin username for the VMs.')
@minLength(3)
@maxLength(32)
param vmAdminUsername string = 'localadmin'

@description('Specifies the public SSH Key for the virtual machine.')
@secure() 
param vmAdminPublicKey string

@description('The virtual network subnet ID for vm assignment.')
param vmSubnetId resourceInput<'Microsoft.Network/virtualNetworks/subnets@2024-05-01'>.id

// NICs for VMs
resource nic 'Microsoft.Network/networkInterfaces@2024-07-01' = {
  name: format(resourceNameTemplate, 'vm-ubuntu-nic')
  location: resourceGroup().location
  properties: {
    ipConfigurations: [
      {
        name: format(resourceNameTemplate, 'vm-ubuntu-ipconfig')
        properties: {
          privateIPAllocationMethod: 'Dynamic'
          subnet: {
            id: vmSubnetId
          }
        }
      }
    ]
  }
}

// Login configuration for VMs
var linuxConfiguration = {
  disablePasswordAuthentication: true
  ssh: {
    publicKeys: [
      {
        path: '/home/${vmAdminUsername}/.ssh/authorized_keys'
        keyData: vmAdminPublicKey
      }
    ]
  }
  provisionVMAgent: true
}

// VM OS disk
var osDisk = {
  caching: 'ReadOnly'
  createOption: 'FromImage'
  deleteOption: 'Delete'
  diskSizeGB: 64
  managedDisk: {
    storageAccountType: 'StandardSSD_LRS'
  }
  name: format(resourceNameTemplate, 'vm-ubuntu-osdisk')
}

// Define ubuntu-24_04-lts VMs
// These use linux configuration for initial deployment, but rely on AD/Entra ID for usage
// See vm-config.yaml for cloud-init config
resource virtualMachine 'Microsoft.Compute/virtualMachines@2024-11-01' = {
  name:  format(resourceNameTemplate, 'vm-ubuntu')
  location: resourceGroup().location
  identity: {
    type: 'SystemAssigned' // system identity required for Entra ID login
  }
  properties: {
    hardwareProfile: {
      vmSize: vmSize
    }
    storageProfile: {
      imageReference: {
        publisher: 'Canonical'
        offer: 'ubuntu-24_04-lts'
        sku: 'server'
        version: 'latest'
      }
      osDisk: osDisk
    }
    osProfile: {
      computerName: format(resourceNameTemplate, 'vm-ubuntu')
      adminUsername: vmAdminUsername
      adminPassword: vmAdminPublicKey
      linuxConfiguration: linuxConfiguration
      customData: loadFileAsBase64('compute/cloud-config.yaml')
    }
    networkProfile: {
      networkInterfaces: [
        {
          id: nic.id
        }
      ]
    }
  }
}

// Ensure extension for ssh via AD/Entra ID is added
resource aadSshLoginForLinux 'Microsoft.Compute/virtualMachines/extensions@2024-11-01' = {
  name: format(resourceNameTemplate, 'vm-ubuntu-aadsshloginforlinux')
  parent: virtualMachine
  location: resourceGroup().location
  properties: {
    publisher: 'Microsoft.Azure.ActiveDirectory'
    type: 'AADSSHLoginForLinux'
    typeHandlerVersion: '1.0'
    settings: {}
    autoUpgradeMinorVersion: true
  }
}
