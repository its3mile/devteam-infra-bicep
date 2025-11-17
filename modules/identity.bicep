/*

Entra ID group and RBAC for developers.

Rule based access control providing contributor role scoped to resource group for any users in the specified Entra ID group.
This allows anyone in this group to fully manage resources in this resource group.
As this is scoped to the resource group this is pragmatic while still remaining safe enough, but can be scoped specifically if needed.

*/

extension microsoftGraphV1

@description('A resource name template for use with the format() function, with one substitution.')
param resourceNameTemplate string

var entraSecurityGroupName string = format(resourceNameTemplate, 'grp-devs')

resource entraSecurityGroup 'Microsoft.Graph/groups@v1.0' = {
  displayName: entraSecurityGroupName
  description: 'This group provides contibutor role to users scoped to ${resourceGroup().name}. This is intended that developers are added to this group for simple resource management.'
  mailEnabled: false
  mailNickname: entraSecurityGroupName
  securityEnabled: true
  uniqueName: entraSecurityGroupName
}

resource contributorRoleDefinition 'Microsoft.Authorization/roleDefinitions@2022-04-01' existing = {
  scope: resourceGroup()
  name: 'b24988ac-6180-42a0-ab88-20f7382dd24c'
}

resource contributorRoleAssignment 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(resourceGroup().id, contributorRoleDefinition.id, entraSecurityGroupName)
  scope: resourceGroup()
  properties: {
    roleDefinitionId: contributorRoleDefinition.id
    principalId: entraSecurityGroup.id
    principalType: 'Group'
  }
}

resource virtualMachineAdministratorLoginRoleDefinition 'Microsoft.Authorization/roleDefinitions@2022-04-01' existing = {
  scope: resourceGroup()
  name: '1c0163c0-47e6-4577-8991-ea5c82e286e4'
}

resource virtualMachineAdministratorLoginRoleAssignment 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(resourceGroup().id, virtualMachineAdministratorLoginRoleDefinition.id, entraSecurityGroupName)
  scope: resourceGroup()
  properties: {
    roleDefinitionId: virtualMachineAdministratorLoginRoleDefinition.id
    principalId: entraSecurityGroup.id
    principalType: 'Group'
  }
}
resource virtualMachineUserLoginRoleDefinition 'Microsoft.Authorization/roleDefinitions@2022-04-01' existing = {
  scope: resourceGroup()
  name: 'fb879df8-f326-4884-b1cf-06f3ad86be52'
}

resource virtualMachineUserLoginRoleAssignment 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(resourceGroup().id, virtualMachineUserLoginRoleDefinition.id, entraSecurityGroupName)
  scope: resourceGroup()
  properties: {
    roleDefinitionId: virtualMachineUserLoginRoleDefinition.id
    principalId: entraSecurityGroup.id
    principalType: 'Group'
  }
}

@description('The Entra ID security group ID to add users (developers) to.')
output id resourceOutput<'Microsoft.Graph/groups@v1.0'>.id = entraSecurityGroup.id
