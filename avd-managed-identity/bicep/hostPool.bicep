// hostPool.bicep
// AVD host pool with a system-assigned managed identity.
// Every deployment also rotates the registration token (registrationTokenOperation: 'Update'),
// so a scale-out run always gets a fresh, short-lived token.

@description('Name of the AVD host pool. Must match the existing pool from the previous lab.')
param hostPoolName string

@description('Friendly name shown in the AVD client.')
param hostPoolFriendlyName string

@description('Azure region for the host pool metadata.')
param location string

@allowed([
  'Pooled'
  'Personal'
])
param hostPoolType string = 'Pooled'

@allowed([
  'BreadthFirst'
  'DepthFirst'
])
param loadBalancerType string = 'BreadthFirst'

@description('Maximum sessions per session host.')
param maxSessionLimit int = 10

@description('Validity of the registration token in hours (keep it short).')
@minValue(1)
@maxValue(24)
param tokenValidityHours int = 4

@description('Do not set manually. Used to calculate the token expiration time.')
param baseTime string = utcNow('u')

// A user-assigned managed identity is a valid alternative (GA since Sept 2026):
// identity: { type: 'UserAssigned', userAssignedIdentities: { '<uaiResourceId>': {} } }
// It requires API 2026-04-16 or newer - this API version only allows SystemAssigned.
resource hostPool 'Microsoft.DesktopVirtualization/hostPools@2025-10-10' = {
  name: hostPoolName
  location: location
  identity: {
    type: 'SystemAssigned'
  }
  properties: {
    friendlyName: hostPoolFriendlyName
    hostPoolType: hostPoolType
    loadBalancerType: loadBalancerType
    maxSessionLimit: maxSessionLimit
    preferredAppGroupType: 'Desktop'
    startVMOnConnect: true
    validationEnvironment: false
    registrationInfo: {
      expirationTime: dateTimeAdd(baseTime, 'PT${tokenValidityHours}H')
      registrationTokenOperation: 'Update'
    }
  }
}

output hostPoolId string = hostPool.id
output hostPoolName string = hostPool.name
output hostPoolPrincipalId string = hostPool.identity.principalId
// NOTE: the registration token is deliberately NOT an output.
// sessionHost.bicep retrieves it at runtime with listRegistrationTokens().
