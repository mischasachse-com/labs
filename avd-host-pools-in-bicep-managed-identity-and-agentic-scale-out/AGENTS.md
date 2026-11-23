# AGENTS.md - AVD host pool lab

You are working in an Azure Virtual Desktop lab. Infrastructure is Bicep, deployed by an Azure DevOps pipeline.
Keep this file short. The detailed procedure lives in `docs/playbook.md`.

## What lives where
- `bicep/main.bicep` - orchestration: host pool -> role assignment -> session host batch
- `bicep/hostPool.bicep` - host pool with system-assigned managed identity, rotates the registration token on every run
- `bicep/sessionHost.bicep` - deploys ONE batch of session hosts (`<vmPrefix>-<startIndex>` ... )
- `parameters/main.bicepparam` - the ONLY file you edit for a scale-out
- `pipeline/deploy.yml` - runs what-if on PRs, deploys on merge to main
- `docs/playbook.md` - step-by-step procedures. ALWAYS follow it.

## Hard rules
1. Any request to add, extend or scale out session hosts ("add 4 session hosts", "extend the pool with 4 hosts")
   -> follow `docs/playbook.md`, procedure **SCALE-OUT**, step by step. Do not improvise. Skill: `/avd-scale-out`.
2. Change only `sessionHostStartIndex` and `sessionHostsToAdd` in `parameters/main.bicepparam`. Never touch other values.
3. Never deploy from your own shell. Deployments run only through the pipeline after a human approves and merges the PR.
4. Never commit secrets, subscription IDs, tenant IDs or principal IDs. Passwords come from Key Vault.
5. Never delete, restart, drain or modify existing session hosts. Scale-in is out of scope: stop and ask.
6. Maximum 10 session hosts per request. More? Stop and ask the user to confirm in batches.
7. If any check in the playbook fails: stop, report what you saw, and do not retry blindly.

## Environment facts
- Azure DevOps org/project: configured with `az devops configure --defaults` (check with `az devops configure --list`)
- Pipeline name: `avd-host-pools-in-bicep-managed-identity-and-agentic-scale-out-deploy`
- Resource group: `rg-avd-lab` - Host pool: `hp-avd-lab` - VM prefix: `vm-avdlab`
- Tools you may use: `git`, `az` (with `bicep`, `desktopvirtualization` and `azure-devops` extensions)
