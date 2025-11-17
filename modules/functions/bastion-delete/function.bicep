@description('A resource name template for use with the format() function, with one substitution.')
param resourceNameTemplate string

@description('The storage account for the agent build script.')
param storageAccountName resourceInput<'Microsoft.Storage/storageAccounts@2025-01-01'>.name

resource storageAccount 'Microsoft.Storage/storageAccounts@2025-01-01' existing = {
  name: storageAccountName
}

var storageConnectionString = 'DefaultEndpointsProtocol=https;AccountName=${storageAccount.name};AccountKey=${storageAccount.listKeys().keys[0].value};EndpointSuffix=${environment().suffixes.storage}'

@description('Cron expression for timer trigger')
param schedule string = '0 0 7 * * MON-FRI' // At 07:00 AM, Monday through Friday

resource plan 'Microsoft.Web/serverfarms@2024-11-01' = {
  name: '${resourceNameTemplate}-plan'
  location: resourceGroup().location
  sku: {
    name: 'Y1'
    tier: 'Dynamic'
  }
}

var functionAppName string = 'BastionDeleteFunction'

resource functionApp 'Microsoft.Web/sites@2024-11-01' = {
  name: '${resourceNameTemplate}-${functionAppName}'
  location: resourceGroup().location
  identity: {
    type: 'SystemAssigned'
  }
  kind: 'functionapp'
  properties: {
    serverFarmId: plan.id
    siteConfig: {
      appSettings: [
        {
          name: 'AzureWebJobsStorage'
          value: storageConnectionString
        }
        {
          name: 'FUNCTIONS_WORKER_RUNTIME'
          value: 'python'
        }
        {
          name: 'TIMER_SCHEDULE'
          value: schedule
        }
      ]
    }
  }
}

output functionAppUrl string = 'https://${functionAppName}.azurewebsites.net'
