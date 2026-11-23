# Playbook - AVD host pool lab

Procedures the agent follows literally. Each step has a command, an expected result and a stop condition.
Variables used below:

| Variable | Value |
| -------- | ----- |
| `RG` | `rg-avd-lab` |
| `HP` | `hp-avd-lab` |
| `PREFIX` | `vm-avdlab` |
| `PIPELINE` | `avd-host-pools-in-bicep-managed-identity-and-agentic-scale-out-deploy` |
| `N` | number of session hosts the user asked for |

---

## Procedure SCALE-OUT - "add N session hosts"

### Step 0 - Preconditions

```bash
az account show --query "{name:name, user:user.name}" -o table
az devops configure --list
git status --porcelain && git switch main && git pull
```

Expected: logged in, DevOps defaults set, clean working tree on an up-to-date `main`.
Stop if: not logged in, no defaults, or uncommitted changes.

### Step 1 - Validate the request

- `N` must be an integer from 1 to 10.
- Stop if: `N` is missing, above 10, or the request mentions removing/replacing hosts.

### Step 2 - Read the live state of the host pool

```bash
az desktopvirtualization sessionhost list \
  --resource-group $RG --host-pool-name $HP \
  --query "[].{name:name, status:status, allowNewSession:allowNewSession}" -o table
```

- Session host names look like `hp-avd-lab/vm-avdlab-2` (Entra joined, no domain suffix). Take the number after `vm-avdlab-`.
- `CURRENT_COUNT` = number of session hosts.
- `HIGHEST_INDEX` = highest number found (0 if the pool is empty).
- `START_INDEX` = `HIGHEST_INDEX + 1`.

Also check that no VM already exists with a name in the new range:

```bash
az vm list -g $RG --query "[?starts_with(name, '$PREFIX-')].name" -o tsv
```

Stop if: any name `PREFIX-START_INDEX` ... `PREFIX-(START_INDEX+N-1)` already exists (orphan VM), or any existing host is not `Available` (report it, the user decides).

### Step 3 - Check regions and quota

```bash
az desktopvirtualization hostpool show -g $RG -n $HP --query location -o tsv
VNET_REGION=$(az network vnet show -g rg-avd-network -n vnet-avd --query location -o tsv)
az vm list-usage --location $VNET_REGION \
  --query "[?name.value=='standardDsv6Family']" -o table
```

The host pool region must equal the `location` value in `parameters/main.bicepparam`. Session hosts deploy in the VNet's region, so quota is checked there. Each `Standard_D2s_v6` needs 2 vCPUs.
Stop if: the host pool region differs from `location`, or `limit - currentValue < 2 * N`.

### Step 4 - Create a branch

```bash
git switch -c scale-out/$HP-add-$N-$(date +%Y%m%d%H%M)
```

### Step 5 - Edit the parameter file

In `parameters/main.bicepparam` set exactly:

```bicep
param sessionHostStartIndex = <START_INDEX>
param sessionHostsToAdd = <N>
```

Nothing else changes. Verify with `git diff --stat` -> exactly 1 file, 2 lines changed.

### Step 6 - Build and what-if

```bash
az bicep build --file bicep/main.bicep
az deployment group what-if -g $RG \
  --template-file bicep/main.bicep \
  --parameters parameters/main.bicepparam \
  --result-format ResourceIdOnly
```

Expected in the what-if:

- **Create**: `N` VMs `PREFIX-START_INDEX` ... with their NICs and extensions.
- **Modify**: the host pool (new registration token expiry). This is normal.
- Role assignment: no change or create.

Stop if: any **Delete**, or any Modify on an existing VM, NIC or disk.

### Step 7 - Commit, push and open a PR

```bash
git add parameters/main.bicepparam
git commit -m "scale-out: add $N session hosts to $HP (start index $START_INDEX)"
git push -u origin HEAD
az repos pr create --source-branch $(git branch --show-current) --target-branch main \
  --title "Scale-out $HP: +$N session hosts" \
  --description "Adds $PREFIX-$START_INDEX to $PREFIX-<last>. What-if: <summary of Step 6>."
```

Report the PR link and the what-if summary to the user. **Wait.** A human approves and merges the PR (branch policy). The agent never merges.

### Step 8 - Follow the pipeline after merge

```bash
az pipelines runs list --pipeline-ids $(az pipelines show --name $PIPELINE --query id -o tsv) \
  --branch main --top 1 --query "[0].{id:id, status:status, result:result}" -o table
az pipelines runs show --id <runId> --query "{status:status, result:result}" -o table
```

Poll at most every 2 minutes. Session host deployment usually takes 15-30 minutes.
Stop if: `result` is `failed` or `canceled` -> report the run URL and the failing step, do not re-run.

### Step 9 - Verify

```bash
az desktopvirtualization sessionhost list -g $RG --host-pool-name $HP \
  --query "[].{name:name, status:status}" -o table
```

Expected: `CURRENT_COUNT + N` session hosts, all new ones `Available`.
A new host can show `Unavailable` for a few minutes after the DSC extension finishes. Re-check after 10 minutes once; if still not `Available`, report it.

### Step 10 - Report

Give the user: PR link, pipeline run ID and result, list of new session hosts with status, and the new total.

---

## Static values

`location`, `avdArtifactUrl`, network, domain and Key Vault values are lab constants. Do not change them during a scale-out.
If `avdArtifactUrl` must be refreshed, that is a separate change with its own PR, never combined with a scale-out.

## Out of scope (stop and ask)

Scale-in, deleting hosts, drain mode, image updates, changing VM size, changing host pool settings.
