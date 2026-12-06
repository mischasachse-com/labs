param location string = resourceGroup().location
param hostPoolId string

resource applicationGroup 'Microsoft.DesktopVirtualization/applicationGroups@2024-04-03' = {
  name: 'ag-ai-chat-remoteapp'
  location: location
  properties: {
    applicationGroupType: 'RemoteApp'
    hostPoolArmPath: hostPoolId
    friendlyName: 'AI Chat'
    description: 'Private AI chat powered by Azure OpenAI'
  }
}

resource application 'Microsoft.DesktopVirtualization/applicationGroups/applications@2024-04-03' = {
  name: 'AIChatApp'
  parent: applicationGroup
  properties: {
    friendlyName: 'AI Chat'
    description: 'Chat with Azure OpenAI — no API key, no public endpoint'
    filePath: 'C:\\AVDApps\\ai_chat\\launch.bat'
    commandLineSetting: 'DoNotAllow'
    showInPortal: true
    applicationType: 'InBuilt'
    iconPath: 'C:\\Windows\\System32\\cmd.exe'
    iconIndex: 0
  }
}

output applicationGroupId string = applicationGroup.id
output applicationGroupName string = applicationGroup.name
