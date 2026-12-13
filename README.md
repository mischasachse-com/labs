# Azure labs — mischasachse.com

Hands-on companion code for the blog series on
[mischasachse.com](https://mischasachse.com). Each lab deploys real Azure
resources with Bicep — always Entra ID / RBAC, never API keys — and is meant
to be deployed, tested and cleaned up again.

| Lab | Blog | What it does |
|---|---|---|
| [`azure-openai-bicep`](azure-openai-bicep/) | Azure OpenAI with Bicep: your first AI request without API keys | Azure OpenAI + gpt-5.4-mini deployment, `disableLocalAuth: true`, `DefaultAzureCredential` Python client |
| [`azure-aisearch-rag`](azure-aisearch-rag/) | Chat with your own documents: RAG with Azure AI Search and Bicep | AI Search (Basic) + storage + embedding deployment, managed identity everywhere, hybrid search with citations |
| [`azure-policy-ai`](azure-policy-ai/) | Azure Policy for AI: approved models, no API keys, allowed regions | Policy initiative (subscription scope) + RG assignment: deny local auth, allowed locations, network audit, approved models only |
| [`azure-apim-ai-gateway`](azure-apim-ai-gateway/) | An AI Gateway with Azure API Management: token limits per team | APIM (Developer) in front of Azure OpenAI, managed-identity backend, `llm-token-limit` per APIM subscription — team A throttles while team B keeps working |
| [`avd-host-pools-in-bicep-managed-identity-and-agentic-scale-out`](avd-host-pools-in-bicep-managed-identity-and-agentic-scale-out/) | AVD host pools in Bicep: managed identity and agentic scale-out | AVD host pool with system-assigned identity, token rotation via `listRegistrationTokens()`, Entra-joined session hosts in batches — plus `AGENTS.md`, playbook and skill so a coding agent scales the pool out via a PR |
| [`azure-openai-private-endpoint`](azure-openai-private-endpoint/) | Locking down Azure OpenAI: private endpoints and private DNS with Bicep | Two-phase Bicep lab: public baseline vs private endpoint + private DNS zone/VNet link/zone group — same call returns 403 from the internet and 200 from a VM inside the VNet |
| [`avd-ai-remoteapp`](avd-ai-remoteapp/) | AI on AVD: a private AI app as a RemoteApp | RemoteApp application group plus role assignments: a session-host chat app uses managed identity and reaches Azure OpenAI through the private endpoint |
| [`azure-openai-content-safety`](azure-openai-content-safety/) | Content Safety and Prompt Shields: stopping jailbreaks before they reach your model | Custom `raiPolicies` content filter with jailbreak and indirect-attack Prompt Shields, model deployment attachment, standalone Prompt Shields API — all with Entra ID |

## Conventions

- `main.bicep` + `main.bicepparam` per lab; deploy with `az deployment …`
- Principal/object IDs are never committed — they come from
  `readEnvironmentVariable('AZURE_PRINCIPAL_ID')`
- Clean up after testing: `az group delete --yes`, then
  `az cognitiveservices account purge` (soft-deleted accounts linger)
