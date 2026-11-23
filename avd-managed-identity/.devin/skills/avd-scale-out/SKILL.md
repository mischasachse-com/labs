---
name: avd-scale-out
description: Add N session hosts to the AVD lab host pool by following docs/playbook.md, procedure SCALE-OUT. Use when the user asks to add, extend or scale out session hosts.
allowed-tools:
  - read
  - grep
  - glob
  - exec
triggers:
  - user
  - model
---

# AVD scale-out

1. Read `docs/playbook.md`, section **Procedure SCALE-OUT**.
2. Execute Step 0 to Step 10 in order. Show the command output of every check.
3. Respect every "Stop if" condition. When you stop, explain which step failed and why.
4. Edit only `sessionHostStartIndex` and `sessionHostsToAdd` in `parameters/main.bicepparam`.
5. Never run `az deployment group create` yourself. The pipeline deploys after a human merges the PR.
6. End with the report from Step 10.
