# avd-host-pools-in-bicep-managed-identity-and-agentic-scale-out

Companion lab for the blog post *"AVD host pools in Bicep: managed identity
and agentic scale-out"* on
[mischasachse.com](https://mischasachse.com/avd-host-pools-in-bicep-managed-identity-and-agentic-scale-out/).

Two ideas in one lab:

1. An **AVD host pool with a system-assigned managed identity**, plus a clean
   registration-token flow: `registrationTokenOperation: 'Update'` on every
   deploy + `listRegistrationTokens()` where the token is needed. No
   deployment script, no token in parameters or outputs.
2. An **agent-driven scale-out**: `AGENTS.md`, `docs/playbook.md` and a skill
   teach a coding agent the exact procedure for "extend the host pool with N
   session hosts" — read the live pool, calculate the start index, check the
   what-if, open a PR, and wait for a human to merge.

## Layout

```
AGENTS.md                      # rules for the agent (map + hard rules)
.devin/skills/avd-scale-out/   # Devin skill wrapper (Cursor: .cursor/rules/)
docs/playbook.md               # the step-by-step SCALE-OUT procedure
bicep/                         # main + hostPool + roleAssignments + sessionHost
parameters/main.bicepparam     # the ONLY file a scale-out edits
pipeline/deploy.yml            # Azure DevOps: what-if on PR, deploy on merge
```

## What you need

- An existing AVD host pool + VNet/subnet for the session hosts
- A Key Vault with `enabledForTemplateDeployment` holding the local admin
  password secret (`avd-local-admin-password`)
- Azure DevOps project with a workload identity federation service connection
  (see `pipeline/deploy.yml` variables)
- The deploying identity needs Contributor + RBAC Administrator on the lab
  resource group, Network Contributor on the network resource group, and Key
  Vault Secrets User (`deploy/action`) on the vault

## Usage

Deploy once through the pipeline (or `az deployment group create`), then hand
scale-outs to your coding agent: *"Extend the host pool with 3 session
hosts."* The agent follows `docs/playbook.md`, changes exactly two parameter
values, opens a PR — and stops. A human approves and merges; the pipeline
deploys only the new batch.

Session hosts are **Microsoft Entra joined** (`aadJoin: true` in the DSC
extension + `AADLoginForWindows`), so no AD DS domain is required.

No subscription IDs, tenant IDs or principal IDs are committed — Key Vault
and VNet are referenced by name through `existing` resources.
