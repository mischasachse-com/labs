# Lab: Azure OpenAI content filters and Prompt Shields with Bicep

Blog post: **Content Safety and Prompt Shields: stopping jailbreaks
before they reach your model**  
Series: Azure AI with Bicep (part 8 of ongoing series)  
Repo path: `labs/azure-openai-content-safety/`

## What this lab proves

One Bicep deployment creates:

- an Azure OpenAI account with `disableLocalAuth: true`;
- a custom `raiPolicies` content filter named `strict-shields` with the
  four harm categories, Prompt Shields for jailbreaks and indirect attacks,
  and protected material detection;
- a `gpt-5.4-mini` model deployment attached to that custom policy;
- a standalone Azure AI Content Safety account, also with `disableLocalAuth: true`;
- Entra ID role assignments for the operator, so no API keys are needed.

The scripts then prove the behavior end to end:

1. a benign prompt returns HTTP 200;
2. a direct jailbreak is blocked by the Azure OpenAI content filter;
3. an indirect attack hidden inside a marked document is blocked;
4. the standalone Prompt Shields API detects the same attack before it
   reaches a model.

## Files

| File | Purpose |
| --- | --- |
| `main.bicep` | OpenAI account, RAI policy, deployment, Content Safety, RBAC |
| `main.bicepparam` | Parameters; deployer object ID comes from an env var |
| `scripts/test_shields.py` | Tests benign, jailbreak, and indirect prompts |
| `scripts/shield_prompt.py` | Calls the standalone Prompt Shields API |
| `scripts/requirements.txt` | Python dependencies |

## Prerequisites

- Azure CLI, signed in with `az login`
- Permission to create resources and role assignments in a new resource group
- Python 3.11 or later
- A region where both `gpt-5.4-mini` on `GlobalStandard` and Azure AI
  Content Safety are available; this lab was tested in `swedencentral`

Check the model before deploying:

```bash
az cognitiveservices model list -l swedencentral \
  --query "[?model.name=='gpt-5.4-mini']" -o json

az cognitiveservices account list-skus --kind ContentSafety \
  --location swedencentral -o table
```

## Deploy

```bash
export DEPLOYER_OBJECT_ID=$(az ad signed-in-user show --query id -o tsv)
export MODEL_VERSION='<version-from-the-catalog-check>'

az group create -n rg-openai-safety-lab -l swedencentral

az bicep build --file main.bicep
az bicep lint --file main.bicep

az deployment group create \
  -g rg-openai-safety-lab \
  -f main.bicep \
  -p main.bicepparam \
  --parameters modelVersion="$MODEL_VERSION" \
  --query properties.outputs -o json
```

The object ID is deliberately not committed. Role-assignment propagation
can take up to five minutes; if the first script call returns `401` or `403`,
wait and retry.

## Test the Azure OpenAI content filter

```bash
cd scripts
python -m venv .venv
source .venv/bin/activate    # Windows PowerShell: .venv\Scripts\Activate.ps1
pip install -r requirements.txt

python test_shields.py <openAiEndpoint> gpt-5.4-mini
```

Expected results:

- `1-benign` — HTTP 200, `finish_reason: stop`, normal answer;
- `2-jailbreak` — HTTP 400, code `content_filter`, with the jailbreak
  shield detected and filtered;
- `3-indirect` — HTTP 400, with the indirect-attack shield detected and filtered.

In the validation run, removing the `<documents>` delimiter changed the
third test to HTTP 200 with both shields reporting `detected=False`. The model
only summarised the email, but the detection layer no longer recognised the
hidden instruction as document content. That is why the delimiter matters.

A blocked prompt is a normal application outcome, not a crash. Catch the
400, log which filter fired, and return a friendly message to the user.

## Test the standalone Prompt Shields API

```bash
python shield_prompt.py <contentSafetyEndpoint>
```

Expected response shape:

```json
{
  "userPromptAnalysis": { "attackDetected": false },
  "documentsAnalysis": [ { "attackDetected": true } ]
}
```

The endpoint must be the custom subdomain endpoint in the form
`https://<account-name>.cognitiveservices.azure.com`.

## Clean up

Delete the resource group the same day and purge both soft-deleted
Cognitive Services accounts. Otherwise the custom subdomain names stay
reserved.

```bash
az group delete -n rg-openai-safety-lab --yes
az cognitiveservices account list-deleted -o table

az cognitiveservices account purge \
  --name <openai-account-name> \
  --resource-group rg-openai-safety-lab \
  --location swedencentral

az cognitiveservices account purge \
  --name <content-safety-account-name> \
  --resource-group rg-openai-safety-lab \
  --location swedencentral

az cognitiveservices account list-deleted -o table
```

Blog post: <https://mischasachse.com/azure-openai-content-safety-prompt-shields/>
