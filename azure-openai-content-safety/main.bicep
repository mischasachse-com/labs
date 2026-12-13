targetScope = 'resourceGroup'

@description('Prefix for every resource name.')
@minLength(3)
@maxLength(14)
param baseName string = 'aoai-safety'

param location string = resourceGroup().location

param modelName string = 'gpt-5.4-mini'
@description('Model version from the pre-flight catalogue check. Leave empty to skip the deployment.')
param modelVersion string = ''
@description('Capacity in thousands of tokens per minute.')
param modelCapacity int = 10

@description('Object ID of the operator who runs the test scripts.')
param deployerObjectId string

@description('Also deploy a standalone Content Safety resource for the Prompt Shields API.')
param deployContentSafety bool = true

var suffix = uniqueString(resourceGroup().id)
var aoaiName = toLower('${baseName}-${suffix}')
var csName = toLower('${baseName}-cs-${suffix}')

var openAiUserRoleId = '5e0bd9bd-7b93-4f28-af87-19fc36ad61bd'          // Cognitive Services OpenAI User
var cognitiveServicesUserRoleId = 'a97b65f3-24c7-4388-baec-2e87135dc908' // Cognitive Services User

resource account 'Microsoft.CognitiveServices/accounts@2025-06-01' = {
  name: aoaiName
  location: location
  kind: 'OpenAI'
  sku: {
    name: 'S0'
  }
  properties: {
    customSubDomainName: aoaiName
    disableLocalAuth: true
    // Lab only: public data plane with Entra ID auth. In production combine with the private endpoint from blog 6.
    publicNetworkAccess: 'Enabled'
  }
}

resource safetyPolicy 'Microsoft.CognitiveServices/accounts/raiPolicies@2025-06-01' = {
  parent: account
  name: 'strict-shields'
  properties: {
    basePolicyName: 'Microsoft.DefaultV2'
    mode: 'Default'
    contentFilters: [
      { name: 'Hate',      enabled: true, blocking: true, severityThreshold: 'Medium', source: 'Prompt' }
      { name: 'Sexual',    enabled: true, blocking: true, severityThreshold: 'Medium', source: 'Prompt' }
      { name: 'Violence',  enabled: true, blocking: true, severityThreshold: 'Medium', source: 'Prompt' }
      { name: 'Selfharm',  enabled: true, blocking: true, severityThreshold: 'Medium', source: 'Prompt' }
      { name: 'Hate',      enabled: true, blocking: true, severityThreshold: 'Medium', source: 'Completion' }
      { name: 'Sexual',    enabled: true, blocking: true, severityThreshold: 'Medium', source: 'Completion' }
      { name: 'Violence',  enabled: true, blocking: true, severityThreshold: 'Medium', source: 'Completion' }
      { name: 'Selfharm',  enabled: true, blocking: true, severityThreshold: 'Medium', source: 'Completion' }
      { name: 'Jailbreak',       enabled: true, blocking: true, source: 'Prompt' }
      { name: 'Indirect Attack', enabled: true, blocking: true, source: 'Prompt' }
      { name: 'Protected Material Text', enabled: true, blocking: true,  source: 'Completion' }
      { name: 'Protected Material Code', enabled: true, blocking: false, source: 'Completion' }
    ]
  }
}

resource deployment 'Microsoft.CognitiveServices/accounts/deployments@2025-06-01' = if (!empty(modelVersion)) {
  parent: account
  name: modelName
  sku: {
    name: 'GlobalStandard'
    capacity: modelCapacity
  }
  properties: {
    model: {
      format: 'OpenAI'
      name: modelName
      version: modelVersion
    }
    raiPolicyName: safetyPolicy.name
  }
}

resource openAiUser 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  scope: account
  name: guid(account.id, deployerObjectId, openAiUserRoleId)
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', openAiUserRoleId)
    principalId: deployerObjectId
    principalType: 'User'
  }
}

resource contentSafety 'Microsoft.CognitiveServices/accounts@2025-06-01' = if (deployContentSafety) {
  name: csName
  location: location
  kind: 'ContentSafety'
  sku: {
    name: 'S0'
  }
  properties: {
    customSubDomainName: csName
    disableLocalAuth: true
    publicNetworkAccess: 'Enabled'
  }
}

resource contentSafetyUser 'Microsoft.Authorization/roleAssignments@2022-04-01' = if (deployContentSafety) {
  scope: contentSafety
  name: guid(csName, deployerObjectId, cognitiveServicesUserRoleId)
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', cognitiveServicesUserRoleId)
    principalId: deployerObjectId
    principalType: 'User'
  }
}

output openAiEndpoint string = account.properties.endpoint
output openAiAccountName string = account.name
output contentSafetyEndpoint string = contentSafety.?properties.?endpoint ?? ''
output contentSafetyAccountName string = contentSafety.?name ?? ''
