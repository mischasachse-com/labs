// sessionHost.bicep
// Deploys a BATCH of session hosts: <vmPrefix>-<startIndex> ... <vmPrefix>-<startIndex + count - 1>.
// Existing session hosts are never part of the template, so a scale-out never touches them.
// Session hosts are Microsoft Entra joined - no AD DS domain or domain controller required.

@description('Name of the existing host pool the session hosts register with.')
param hostPoolName string

@description('Resource group of the host pool.')
param hostPoolResourceGroup string

@description('VM name prefix, e.g. vm-avdlab. Max 11 characters so <prefix>-<nn> stays within 15 characters.')
@maxLength(11)
param vmPrefix string

@description('First index of this batch. Example: 3 when vm-avdlab-1 and -2 already exist.')
@minValue(1)
param startIndex int

@description('Number of session hosts in this batch.')
@minValue(1)
@maxValue(10)
param count int

param location string = resourceGroup().location
param vmSize string = 'Standard_D2s_v6'

@description('Resource group that holds the virtual network for the session host NICs.')
param virtualNetworkResourceGroup string

@description('Virtual network name for the session host NICs.')
param virtualNetworkName string

@description('Subnet name for the session host NICs.')
param subnetName string

param adminUsername string

@secure()
param adminPassword string

@description('URL of the AVD DSC configuration package. Take the current value from a portal export or the previous lab.')
param avdArtifactUrl string

// The host pool was (re)deployed earlier in this deployment with registrationTokenOperation: 'Update'.
// listRegistrationTokens() reads that fresh token at runtime; it never appears as a parameter or output.
resource hostPool 'Microsoft.DesktopVirtualization/hostPools@2025-10-10' existing = {
  name: hostPoolName
  scope: resourceGroup(hostPoolResourceGroup)
}

// resourceId() keeps the subscription ID out of the parameter file - only names live in Git.
var subnetId = resourceId(virtualNetworkResourceGroup, 'Microsoft.Network/virtualNetworks/subnets', virtualNetworkName, subnetName)

var vmNames = [for i in range(startIndex, count): '${vmPrefix}-${i}']

resource nics 'Microsoft.Network/networkInterfaces@2024-05-01' = [for vmName in vmNames: {
  name: 'nic-${vmName}'
  location: location
  properties: {
    ipConfigurations: [
      {
        name: 'ipconfig1'
        properties: {
          privateIPAllocationMethod: 'Dynamic'
          subnet: {
            id: subnetId
          }
        }
      }
    ]
  }
}]

// System-assigned identity is required for the Entra join performed by the DSC extension.
resource vms 'Microsoft.Compute/virtualMachines@2024-07-01' = [for (vmName, i) in vmNames: {
  name: vmName
  location: location
  identity: {
    type: 'SystemAssigned'
  }
  properties: {
    hardwareProfile: {
      vmSize: vmSize
    }
    osProfile: {
      computerName: vmName
      adminUsername: adminUsername
      adminPassword: adminPassword
    }
    licenseType: 'Windows_Client'
    securityProfile: {
      securityType: 'TrustedLaunch'
      uefiSettings: {
        secureBootEnabled: true
        vTpmEnabled: true
      }
    }
    storageProfile: {
      imageReference: {
        publisher: 'MicrosoftWindowsDesktop'
        offer: 'windows-11'
        sku: 'win11-24h2-avd'
        version: 'latest'
      }
      osDisk: {
        createOption: 'FromImage'
        deleteOption: 'Delete'
        managedDisk: {
          storageAccountType: 'Premium_LRS'
        }
      }
    }
    networkProfile: {
      networkInterfaces: [
        {
          id: nics[i].id
          properties: {
            deleteOption: 'Delete'
          }
        }
      ]
    }
  }
}]

// The DSC extension registers the VM with the host pool AND performs the Entra join
// (aadJoin: true). It must run before AADLoginForWindows binds Entra sign-in.
resource avdAgent 'Microsoft.Compute/virtualMachines/extensions@2024-07-01' = [for (vmName, i) in vmNames: {
  parent: vms[i]
  name: 'Microsoft.PowerShell.DSC'
  location: location
  properties: {
    publisher: 'Microsoft.Powershell'
    type: 'DSC'
    typeHandlerVersion: '2.73'
    autoUpgradeMinorVersion: true
    settings: {
      modulesUrl: avdArtifactUrl
      configurationFunction: 'Configuration.ps1\\AddSessionHost'
      properties: {
        hostPoolName: hostPoolName
        registrationInfoTokenCredential: {
          UserName: 'PLACEHOLDER_DO_NOT_USE'
          Password: 'PrivateSettingsRef:RegistrationInfoToken'
        }
        aadJoin: true
      }
    }
    protectedSettings: {
      Items: {
        RegistrationInfoToken: first(hostPool.listRegistrationTokens().value)!.token
      }
    }
  }
}]

// Entra sign-in for users. Optional for registration, but part of the standard
// Entra-joined session host pattern - depends on the DSC join completing first.
resource aadLogin 'Microsoft.Compute/virtualMachines/extensions@2024-07-01' = [for (vmName, i) in vmNames: {
  parent: vms[i]
  name: 'AADLoginForWindows'
  location: location
  dependsOn: [
    avdAgent[i]
  ]
  properties: {
    publisher: 'Microsoft.Azure.ActiveDirectory'
    type: 'AADLoginForWindows'
    typeHandlerVersion: '2.0'
    autoUpgradeMinorVersion: true
  }
}]

output deployedSessionHosts array = vmNames
