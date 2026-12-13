using './main.bicep'

param location         = 'swedencentral'
param modelName        = 'gpt-5.4-mini'
param modelVersion     = '<version-from-pre-flight>'
param modelCapacity    = 10
param deployerObjectId = readEnvironmentVariable('DEPLOYER_OBJECT_ID')
