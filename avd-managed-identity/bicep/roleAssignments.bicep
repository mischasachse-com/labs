// roleAssignments.bicep
// Grants the host pool's managed identity the rights it needs on the session host resource group.
// Deployed at the scope of the session host resource group.

@description('Principal ID of the host pool system-assigned identity.')
param hostPoolPrincipalId string

@description('Resource ID of the host pool (used to build a stable role assignment name).')
param hostPoolId string

// Desktop Virtualization Power On Off Contributor
// Needed for Start VM on Connect and Autoscale when they use the host pool managed identity.
var powerOnOffContributorRoleId = '40c5ff49-9181-41f8-ae61-143b0e78555e'

resource powerOnOff 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(hostPoolId, resourceGroup().id, powerOnOffContributorRoleId)
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', powerOnOffContributorRoleId)
    principalId: hostPoolPrincipalId
    principalType: 'ServicePrincipal'
    description: 'AVD host pool MI - Start VM on Connect / Autoscale'
  }
}
