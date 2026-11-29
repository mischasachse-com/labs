using './main.bicep'

param baseName = 'aoai-pe'
param publicNetworkAccess = 'Enabled'
param deployPrivateEndpoint = false
param vmAdminPassword = readEnvironmentVariable('VM_ADMIN_PASSWORD')
