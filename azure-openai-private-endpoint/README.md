# Lab: Locking down Azure OpenAI — private endpoints and private DNS with Bicep

Blog post: **Locking down Azure OpenAI: private endpoints and private DNS with Bicep**
Series: Azure AI with Bicep (part 6 of ongoing series)
Repo path: `labs/azure-openai-private-endpoint/`

## What this lab proves

One Bicep template deploys Azure OpenAI (`kind: 'OpenAI'`,
`disableLocalAuth: true`) plus a VNet, a test VM and — optionally — a private
endpoint with a private DNS zone. The same API call returns **HTTP 200** from
inside the virtual network and **HTTP 403** ("Public access is disabled.
Please configure private endpoint.") from the internet, on the same hostname.
What changes is not the client or the token — only the network path and the
DNS answer.

## The two phases

| Phase | `publicNetworkAccess` | `deployPrivateEndpoint` | derived `networkAcls.defaultAction` |
|---|---|---|---|
| 1 — public baseline | `Enabled` | `false` | `Allow` (otherwise the "public" baseline blocks itself) |
| 2 — private | `Disabled` | `true` | `Deny` |

`defaultAction` is not a free choice here: leaving it on `Deny` while public
access is `Enabled` blocks your own laptop and the baseline is meaningless.
The template derives it from `publicNetworkAccess` so the two can never
drift apart.

## The three DNS objects — and what each one does

`privatelink.openai.azure.com` resolution inside the VNet needs all three:

1. **The private DNS zone** (`Microsoft.Network/privateDnsZones`) — the
   authoritative container. Without it the endpoint's name has nowhere to
   register; VNet clients fall back to public DNS, get the public IP and hit
   `403`.
2. **The VNet link** (`privateDnsZones/virtualNetworkLinks`) — makes clients
   in the VNet actually *query* the zone. Missing link: the zone and its
   record exist but the VNet never asks; the client resolves the public IP
   through the public chain and gets `403` — the endpoint is healthy, the
   private path is simply never used.
3. **The DNS zone group on the private endpoint**
   (`privateEndpoints/privateDnsZoneGroups`) — writes the `A` record for
   `<name>` into the zone. Missing zone group: the linked zone is
   authoritative for the `privatelink.openai.azure.com` name (the public
   CNAME chain points there once the endpoint exists) but holds no record,
   so the name **does not resolve at all** for VNet clients — a worse
   failure than a `403`.

Observed in this run: the healthy path (zone + link + record → `10.40.1.4`,
HTTP 200) and the public path (`68.221.40.0` → `403`). The failure modes of
each missing object are documented in the blog's sources; they were not all
reproduced here.

## Prerequisites

Tested with:

- Azure CLI ≥ 2.20, signed in (`az login`)
- Bicep CLI (bundled with Azure CLI)
- **Owner** or equivalent on the resource group — the template assigns the
  *Cognitive Services OpenAI User* role (`5e0bd9bd-…`) to the VM's managed
  identity and optionally to your own user (`deployerObjectId`)
- A region where the model, **and** a VM size with quota, are available.
  This run used **`spaincentral`**: `swedencentral` offered `gpt-5.4-mini`
  but had no `Standard_B1s`/`standardBsv2Family` capacity — the lab VM is a
  `Standard_D2s_v6` instead. Check both before deploying:
  `az cognitiveservices model list -l <region>` and
  `az vm list-usage -l <region>`.

## Files

| File | Purpose |
|---|---|
| `main.bicep` | OpenAI account + optional model deployment, VNet (snet-pe + snet-vm), NSG (no inbound rules), private endpoint, private DNS zone + link + zone group, test VM with managed identity |
| `main.bicepparam` | Phase-1 parameters; `vmAdminPassword` read from `VM_ADMIN_PASSWORD` env var — nothing secret in source control |
| `scripts/test-public.sh` | Laptop test: Entra token, DNS check, `GET /openai/models`, one chat completion |
| `scripts/test-private.sh` | VM test (via `az vm run-command`): DNS, TCP 443, IMDS token, same two calls |

## Deploy

```bash
export VM_ADMIN_PASSWORD='<throwaway>'
export MODEL_NAME='gpt-5.4-mini'
export MODEL_VERSION='<from az cognitiveservices model list>'   # 2026-03-17 here
RG=rg-openai-private-lab
DEPLOYER_OID="$(az ad signed-in-user show --query id -o tsv)"   # do not print

az group create -n $RG -l spaincentral

# Phase 1 — public baseline
az deployment group create -g $RG -n phase1 \
  --parameters main.bicepparam \
  --parameters modelVersion="$MODEL_VERSION" deployerObjectId="$DEPLOYER_OID"

FQDN=$(az deployment group show -g $RG -n phase1 \
  --query properties.outputs.accountName.value -o tsv).openai.azure.com

sh scripts/test-public.sh "$FQDN" "$MODEL_NAME"
```

Phase-1 output (account name redacted):

```text
token acquired (length 2360)
== model list ==
HTTP 200
{"data":[{"status":"succeeded","capabilities":{"inference":true,...
== chat completion ==
HTTP 200
{"choices":[{"content_filter_results":{"hate":{"filtered":false,...
```

API version note: `2024-10-21` with `max_completion_tokens` was accepted by
`gpt-5.4-mini` (`2026-03-17`) — both calls returned 200.

```bash
# Phase 2 — private endpoint + DNS, public access off
az deployment group create -g $RG -n phase2 \
  --parameters main.bicepparam \
  --parameters modelVersion="$MODEL_VERSION" deployerObjectId="$DEPLOYER_OID" \
               publicNetworkAccess=Disabled deployPrivateEndpoint=true
```

`deployerObjectId` is passed again so a `403` in the laptop test cannot be a
missing role.

Laptop, phase 2 — same script, same identity, same name:

```text
== DNS ==
Name:    <...>.spaincentral.cloudapp.azure.com
Address:  68.221.40.0
Aliases:  aoai-pe-xxxx.openai.azure.com
          aoai-pe-xxxx.privatelink.openai.azure.com
          ...
== model list ==
HTTP 403
{"error":{"code":"403","message": "Public access is disabled. Please configure private endpoint."}}
== chat completion ==
HTTP 403
{"error":{"code":"403","message": "Public access is disabled. Please configure private endpoint."}}
```

Public DNS still resolves the name — including the
`<name>.privatelink.openai.azure.com` CNAME that appears once the endpoint
exists. The call dies at the front door, not in DNS.

Inside the VNet — via `az vm run-command` (works with **no inbound NSG
rule**, it goes through the VM agent):

```bash
az vm run-command invoke -g $RG -n <vm-name> \
  --command-id RunShellScript \
  --scripts @scripts/test-private.sh \
  --parameters "$FQDN" "$MODEL_NAME"
```

```text
Enable succeeded:
[stdout]
== DNS ==
10.40.1.4       STREAM aoai-pe-xxxx.privatelink.openai.azure.com
== TCP 443 ==
tcp ok
== token from IMDS ==
token acquired (length 1944)
== model list ==
HTTP 200
== chat completion ==
HTTP 200
```

Verify the connection state:

```bash
az network private-endpoint show -g $RG -n <pe-name> \
  --query privateLinkServiceConnections[0].privateLinkServiceConnectionState.status
# "Approved"
```

## What breaks when you flip the switch

- **Portal playground** — the browser calls `*.openai.azure.com` directly;
  without line of sight to the private endpoint you need Bastion + a jump
  box, a VPN gateway or ExpressRoute.
- **New Microsoft Foundry portal** — per Microsoft's documentation it does
  not support end-to-end network isolation; use the classic portal, SDK or
  CLI.
- **Agents** — Foundry Agent Service has its own networking model (delegated
  subnet, VNet injection); a private endpoint for inference does not make an
  agent private.
- **On-premises clients** — need a conditional forwarder for the *public*
  zone `openai.azure.com` pointing at a DNS forwarder or Private DNS
  Resolver inbound endpoint; forwarding `privatelink.openai.azure.com`
  alone does not work.
- **CI/CD runners outside the VNet** — lose data-plane access; self-hosted
  runners in a peered VNet or a gateway solve it.
- **Control plane** — unaffected: `az cognitiveservices account show`,
  deployments and policy keep working over ARM.

## Cost

- Private endpoint: ≈ **USD 0.01/hour** (~USD 7.30/month) + ~USD 0.01/GB
  processed per direction
- Private DNS zone: **USD 0.50/month** (first 25 zones), queries USD 0.40
  per million
- Test VM `Standard_D2s_v6` + Standard static public IP: the priciest part
  of this lab if left running (estimate — check the pricing pages for your
  region)
- Model usage: a few hundred tokens

Delete the whole lab when done:

```bash
az group delete -n rg-openai-private-lab --yes --no-wait
az cognitiveservices account list-deleted -o table    # note soft-deleted names
az cognitiveservices account purge -g rg-openai-private-lab -n <account> -l spaincentral
az cognitiveservices account list-deleted -o table    # verify empty
```

Delete the resource group, not individual resources — a leftover private DNS
zone linked to a deleted VNet is exactly the kind of thing that breaks the
next lab.
