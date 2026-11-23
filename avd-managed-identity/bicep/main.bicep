// main.bicep
// Orchestrates: host pool (managed identity + fresh token) -> role assignment -> batch of session hosts.
// Deployed at resource group scope (the AVD resource group from the previous lab).

targetScope = 'resourceGroup'

// ---------- Host pool ----------
param hostPoolName string
param hostPoolFriendlyName string
@description('Region of the host pool metadata. Session hosts always deploy in the region of their VNet.')
param location string = resourceGroup().location
param maxSessionLimit int = 10

// ---------- Scale-out batch ----------
@description('First index of the new batch. Calculated by the agent from the live session host list.')
@minValue(1)
param sessionHostStartIndex int

@description('Number of session hosts to add in this run.')
@minValue(1)
@maxValue(10)
param sessionHostsToAdd int

param vmPrefix string
param vmSize string = 'Standard_D2s_v6'
param virtualNetworkResourceGroup string
param virtualNetworkName string
param subnetName string
param adminUsername string
param avdArtifactUrl string

// ---------- Secrets come from Key Vault, never from the repo ----------
@description('Key Vault holding the local admin password.')
param keyVaultName string
param keyVaultResourceGroup string = resourceGroup().name
param adminPasswordSecretName string = 'avd-local-admin-password'

resource kv 'Microsoft.KeyVault/vaults@2023-07-01' existing = {
  name: keyVaultName
  scope: resourceGroup(keyVaultResourceGroup)
}

// NICs must share their VNet's region, so the session host batch always follows the VNet.
resource vnet 'Microsoft.Network/virtualNetworks@2024-05-01' existing = {
  name: virtualNetworkName
  scope: resourceGroup(virtualNetworkResourceGroup)
}

module hostPool 'hostPool.bicep' = {
  name: 'hostPool-${uniqueString(deployment().name)}'
  params: {
    hostPoolName: hostPoolName
    hostPoolFriendlyName: hostPoolFriendlyName
    location: location
    maxSessionLimit: maxSessionLimit
  }
}

module roles 'roleAssignments.bicep' = {
  name: 'roles-${uniqueString(deployment().name)}'
  params: {
    hostPoolId: hostPool.outputs.hostPoolId
    hostPoolPrincipalId: hostPool.outputs.hostPoolPrincipalId
  }
}

module sessionHosts 'sessionHost.bicep' = {
  name: 'sessionHosts-${sessionHostStartIndex}-${sessionHostsToAdd}'
  dependsOn: [
    hostPool // the token must be rotated before the batch reads it
  ]
  params: {
    hostPoolName: hostPoolName
    hostPoolResourceGroup: resourceGroup().name
    vmPrefix: vmPrefix
    startIndex: sessionHostStartIndex
    count: sessionHostsToAdd
    location: vnet.location
    vmSize: vmSize
    virtualNetworkResourceGroup: virtualNetworkResourceGroup
    virtualNetworkName: virtualNetworkName
    subnetName: subnetName
    adminUsername: adminUsername
    adminPassword: kv.getSecret(adminPasswordSecretName)
    avdArtifactUrl: avdArtifactUrl
  }
}

output hostPoolPrincipalId string = hostPool.outputs.hostPoolPrincipalId
output deployedSessionHosts array = sessionHosts.outputs.deployedSessionHosts
