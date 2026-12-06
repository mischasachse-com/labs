param openAiResourceId string
param sessionHostPrincipalId string

var cognitiveServicesOpenAIUserRoleId = '5e0bd9bd-7b93-4f28-af87-19fc36ad61bd'
var openAiAccountName = last(split(openAiResourceId, '/'))

// Deploy this template to the resource group that contains the Azure OpenAI account.
resource openAi 'Microsoft.CognitiveServices/accounts@2024-10-01' existing = {
  name: openAiAccountName
}

resource roleAssignment 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  scope: openAi
  name: guid(openAiResourceId, sessionHostPrincipalId, cognitiveServicesOpenAIUserRoleId)
  properties: {
    roleDefinitionId: subscriptionResourceId(
      'Microsoft.Authorization/roleDefinitions',
      cognitiveServicesOpenAIUserRoleId
    )
    principalId: sessionHostPrincipalId
    principalType: 'ServicePrincipal'
  }
}
