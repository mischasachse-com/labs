using '../bicep/main.bicep'

// ---------------------------------------------------------------
// Scale-out batch. The ONLY two values the agent changes per request.
// sessionHostStartIndex = highest existing index + 1 (from the live pool)
// sessionHostsToAdd     = the number the user asked for
// ---------------------------------------------------------------
param sessionHostStartIndex = 1
param sessionHostsToAdd = 2

// ---------------------------------------------------------------
// Static lab values. Do not change these during a scale-out.
// All names below are lab placeholders - no real IDs in Git.
// ---------------------------------------------------------------
param hostPoolName = 'hp-avd-lab'
param hostPoolFriendlyName = 'AVD Lab'
param maxSessionLimit = 10

// Region of the host pool metadata. Must match the region of the existing host
// pool - Azure rejects a region change for an existing pool. Session hosts
// always deploy in the region of the VNet below.
param location = 'uksouth'

param vmPrefix = 'vm-avdlab'
param vmSize = 'Standard_D2s_v6'
param virtualNetworkResourceGroup = 'rg-avd-network'
param virtualNetworkName = 'vnet-avd'
param subnetName = 'snet-sessionhosts'

param adminUsername = 'avdadmin'

// Session hosts are Microsoft Entra joined - no domain join parameters needed.

// Copy the current value from a portal export or the previous lab - see playbook, section "Static values".
param avdArtifactUrl = 'https://wvdportalstorageblob.blob.core.windows.net/galleryartifacts/Configuration_1.0.03537.1471.zip'

param keyVaultName = 'kv-avd-lab-01'
