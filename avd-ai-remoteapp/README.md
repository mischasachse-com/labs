# Lab: AI on AVD — a private AI app as a RemoteApp

Blog post: **AI on AVD: a private AI app as a RemoteApp**
Repo path: `labs/avd-ai-remoteapp/`

## What this lab contains

This lab combines the building blocks from three earlier posts:

1. Azure OpenAI with Entra ID authentication and no API keys.
2. AVD session hosts with managed identities.
3. Azure OpenAI behind a private endpoint and private DNS.

The templates here add the missing pieces: the data-plane role assignment for
the session host identity, the small Python chat app, and the RemoteApp
application group/application resources.

## Files

| File | Purpose |
| --- | --- |
| `role-assignment.bicep` | Assigns **Cognitive Services OpenAI User** (`5e0bd9bd-7b93-4f28-af87-19fc36ad61bd`) to the session host managed identity, scoped to the Azure OpenAI account |
| `role-assignment.bicepparam` | Placeholder parameters for the OpenAI resource ID and session host principal ID |
| `remoteapp.bicep` | Creates the RemoteApp application group and the `AIChatApp` application |
| `remoteapp.bicepparam` | Placeholder parameters for region and host pool resource ID |
| `app/ai_chat.py` | Console chat client using `DefaultAzureCredential` and the Azure OpenAI SDK |
| `app/requirements.txt` | Python dependencies |
| `app/launch.bat` | Launcher published as the RemoteApp executable |

## Prerequisites

- An Azure OpenAI account with a custom subdomain, `disableLocalAuth: true`,
  a private endpoint, and working private DNS resolution from the session
  host VNet.
- A deployed model whose deployment name matches `DEPLOYMENT_NAME` in
  `app/ai_chat.py`.
- An AVD host pool with at least one available session host. The session host
  must have a system-assigned managed identity, or you must adapt the role
  assignment to a user-assigned identity.
- An existing AVD workspace and permission to assign the **Desktop
  Virtualization User** role.
- Python 3.11 or later on the session host.

## Deploy the role assignment

Deploy this template **to the resource group that contains the Azure OpenAI
account**. Bicep cannot use a full resource ID as the scope of an `existing`
resource; the template derives the account name from the resource ID and uses
the resource-group deployment scope.

```bash
az deployment group create \
  --resource-group <openai-resource-group> \
  --template-file role-assignment.bicep \
  --parameters role-assignment.bicepparam
```

Role assignments can take several minutes to propagate.

## Install and test the app on the session host

Copy `app/ai_chat.py` and `app/launch.bat` to `C:\AVDApps\ai_chat` on the
session host, update the endpoint and deployment name in `ai_chat.py`, then:

```powershell
Set-Location C:\AVDApps\ai_chat
python -m venv venv
venv\Scripts\pip install -r requirements.txt
venv\Scripts\python.exe ai_chat.py
```

Before testing inference, confirm that the endpoint resolves to a private IP:

```powershell
Resolve-DnsName <your-resource-name>.openai.azure.com
```

## Publish the RemoteApp

Deploy the application group and application **to the resource group in which
you want the AVD application group to live**:

```bash
az deployment group create \
  --resource-group <avd-resource-group> \
  --template-file remoteapp.bicep \
  --parameters remoteapp.bicepparam
```

Then add the new application group to the existing workspace. Preserve the
current references before appending the new one:

```bash
existing=$(az desktopvirtualization workspace show \
  --name <workspace-name> \
  --resource-group <avd-resource-group> \
  --query 'properties.applicationGroupReferences' -o tsv)

az desktopvirtualization workspace update \
  --name <workspace-name> \
  --resource-group <avd-resource-group> \
  --application-group-references $existing \
    "<application-group-id-from-deployment-output>"
```

Finally assign users or groups the **Desktop Virtualization User** role on the
application group.

## Validation status in this repository

The files are statically validated (`az bicep build` and `az bicep
build-params`). Live deployment evidence, DNS output, RemoteApp screenshots and
the model/API-version validation are intentionally not included until the lab
prerequisites have been recreated and the run has been executed.
