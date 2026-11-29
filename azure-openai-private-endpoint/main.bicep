targetScope = 'resourceGroup'

@description('Short name used as the prefix for every resource.')
@minLength(3)
@maxLength(16)
param baseName string = 'aoai-pe'

@description('Region for the OpenAI account, the virtual network and the test VM.')
param location string = resourceGroup().location

@description('Enabled exposes the data plane to the internet. Disabled is the target state.')
@allowed([
  'Enabled'
  'Disabled'
])
param publicNetworkAccess string = 'Disabled'

@description('Deploy the private endpoint, the private DNS zone and the VNet link.')
param deployPrivateEndpoint bool = true

@description('Model to deploy. Leave modelVersion empty to skip the model deployment.')
param modelName string = 'gpt-5.4-mini'
param modelVersion string = ''
@description('Model capacity in thousands of tokens per minute.')
param modelCapacity int = 10

@description('Optional. Object ID of the human operator, granted Cognitive Services OpenAI User for the laptop tests.')
param deployerObjectId string = ''

@description('Admin username for the test VM.')
param vmAdminUsername string = 'azureuser'

@secure()
@description('Admin password for the test VM, supplied through the VM_ADMIN_PASSWORD environment variable.')
param vmAdminPassword string

var suffix = uniqueString(resourceGroup().id)
var accountName = toLower('${baseName}-${suffix}')
var vnetName = '${baseName}-vnet'
var peSubnetName = 'snet-pe'
var vmSubnetName = 'snet-vm'
var vmName = '${baseName}-vm'
// Allow only while public access is Enabled (phase 1 baseline). Deny whenever it is Disabled.
var networkDefaultAction = publicNetworkAccess == 'Enabled' ? 'Allow' : 'Deny'

resource account 'Microsoft.CognitiveServices/accounts@2025-06-01' = {
  name: accountName
  location: location
  kind: 'OpenAI'
  sku: {
    name: 'S0'
  }
  identity: {
    type: 'SystemAssigned'
  }
  properties: {
    customSubDomainName: accountName
    disableLocalAuth: true
    publicNetworkAccess: publicNetworkAccess
    networkAcls: {
      defaultAction: networkDefaultAction
      ipRules: []
      virtualNetworkRules: []
    }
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
  }
}

// No inbound rules on purpose: the test uses az vm run-command, not SSH.
resource nsg 'Microsoft.Network/networkSecurityGroups@2024-05-01' = {
  name: '${baseName}-nsg-vm'
  location: location
}

resource vnet 'Microsoft.Network/virtualNetworks@2024-05-01' = {
  name: vnetName
  location: location
  properties: {
    addressSpace: {
      addressPrefixes: [
        '10.40.0.0/16'
      ]
    }
    subnets: [
      {
        name: peSubnetName
        properties: {
          addressPrefix: '10.40.1.0/24'
          privateEndpointNetworkPolicies: 'Disabled'
        }
      }
      {
        name: vmSubnetName
        properties: {
          addressPrefix: '10.40.2.0/24'
          networkSecurityGroup: {
            id: nsg.id
          }
        }
      }
    ]
  }
}

resource peSubnet 'Microsoft.Network/virtualNetworks/subnets@2024-05-01' existing = {
  parent: vnet
  name: peSubnetName
}

resource pe 'Microsoft.Network/privateEndpoints@2024-10-01' = if (deployPrivateEndpoint) {
  name: '${accountName}-pe'
  location: location
  properties: {
    subnet: {
      id: peSubnet.id
    }
    privateLinkServiceConnections: [
      {
        name: '${accountName}-plsc'
        properties: {
          privateLinkServiceId: account.id
          groupIds: [
            'account'
          ]
        }
      }
    ]
  }
}

resource dnsZone 'Microsoft.Network/privateDnsZones@2020-06-01' = if (deployPrivateEndpoint) {
  name: 'privatelink.openai.azure.com'
  location: 'global'
}

resource dnsLink 'Microsoft.Network/privateDnsZones/virtualNetworkLinks@2024-06-01' = if (deployPrivateEndpoint) {
  parent: dnsZone
  name: '${vnetName}-link'
  location: 'global'
  properties: {
    registrationEnabled: false
    virtualNetwork: {
      id: vnet.id
    }
  }
}

resource dnsGroup 'Microsoft.Network/privateEndpoints/privateDnsZoneGroups@2024-10-01' = if (deployPrivateEndpoint) {
  parent: pe
  name: 'default'
  properties: {
    privateDnsZoneConfigs: [
      {
        name: 'openai'
        properties: {
          privateDnsZoneId: dnsZone.id
        }
      }
    ]
  }
  dependsOn: [
    dnsLink
  ]
}

// The public IP gives the VM outbound access and keeps an SSH fallback possible.
// The NSG has no inbound allow rule, so nothing is reachable from the internet.
resource vmPublicIp 'Microsoft.Network/publicIPAddresses@2024-05-01' = {
  name: '${vmName}-pip'
  location: location
  sku: {
    name: 'Standard'
  }
  properties: {
    publicIPAllocationMethod: 'Static'
  }
}

resource vmNic 'Microsoft.Network/networkInterfaces@2024-05-01' = {
  name: '${vmName}-nic'
  location: location
  properties: {
    ipConfigurations: [
      {
        name: 'ipconfig1'
        properties: {
          subnet: {
            id: resourceId('Microsoft.Network/virtualNetworks/subnets', vnetName, vmSubnetName)
          }
          publicIPAddress: {
            id: vmPublicIp.id
          }
        }
      }
    ]
  }
  dependsOn: [
    vnet
  ]
}

resource vm 'Microsoft.Compute/virtualMachines@2024-11-01' = {
  name: vmName
  location: location
  identity: {
    type: 'SystemAssigned'
  }
  properties: {
    hardwareProfile: {
      vmSize: 'Standard_D2s_v6'
    }
    osProfile: {
      computerName: vmName
      adminUsername: vmAdminUsername
      adminPassword: vmAdminPassword
    }
    storageProfile: {
      imageReference: {
        publisher: 'Canonical'
        offer: 'ubuntu-24_04-lts'
        sku: 'server'
        version: 'latest'
      }
      osDisk: {
        createOption: 'FromImage'
        deleteOption: 'Delete'
      }
    }
    networkProfile: {
      networkInterfaces: [
        {
          id: vmNic.id
        }
      ]
    }
  }
}

resource openAiUserRole 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(account.id, vm.id, 'openai-user')
  scope: account
  properties: {
    principalId: vm.identity.principalId
    principalType: 'ServicePrincipal'
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', '5e0bd9bd-7b93-4f28-af87-19fc36ad61bd')
  }
}

resource deployerRole 'Microsoft.Authorization/roleAssignments@2022-04-01' = if (!empty(deployerObjectId)) {
  name: guid(account.id, deployerObjectId, 'openai-user-human')
  scope: account
  properties: {
    principalId: deployerObjectId
    principalType: 'User'
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', '5e0bd9bd-7b93-4f28-af87-19fc36ad61bd')
  }
}

output accountName string = account.name
output endpoint string = 'https://${accountName}.openai.azure.com'
output privateEndpointName string = deployPrivateEndpoint ? pe.name : ''
output testVmName string = vm.name
