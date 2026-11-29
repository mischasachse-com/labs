#!/usr/bin/env sh
set -eu
FQDN="$1"
DEPLOYMENT="$2"
API_VERSION="${3:-2024-10-21}"

TOKEN=$(az account get-access-token --resource https://cognitiveservices.azure.com --query accessToken -o tsv)
echo "token acquired (length ${#TOKEN})"

echo "== DNS =="
if command -v getent >/dev/null 2>&1; then
  getent ahostsv4 "$FQDN" | head -n 3
else
  nslookup "$FQDN"
fi

echo "== model list =="
CODE=$(curl -s -o /tmp/models.json -w '%{http_code}' \
  -H "Authorization: Bearer $TOKEN" \
  "https://$FQDN/openai/models?api-version=$API_VERSION")
echo "HTTP $CODE"; head -c 300 /tmp/models.json; echo

echo "== chat completion =="
CODE=$(curl -s -o /tmp/chat.json -w '%{http_code}' \
  -H "Authorization: Bearer $TOKEN" -H "Content-Type: application/json" \
  -d '{"messages":[{"role":"user","content":"Reply with the single word: ok"}],"max_completion_tokens":256}' \
  "https://$FQDN/openai/deployments/$DEPLOYMENT/chat/completions?api-version=$API_VERSION")
echo "HTTP $CODE"; head -c 300 /tmp/chat.json; echo
