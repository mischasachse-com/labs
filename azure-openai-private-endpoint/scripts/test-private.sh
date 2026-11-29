#!/usr/bin/env sh
set -eu
FQDN="$1"
DEPLOYMENT="$2"
API_VERSION="${3:-2024-10-21}"

echo "== DNS =="
getent ahostsv4 "$FQDN" | head -n 3

echo "== TCP 443 =="
python3 -c "import socket,sys; socket.create_connection((sys.argv[1],443),5); print('tcp ok')" "$FQDN"

echo "== token from IMDS =="
TOKEN=$(curl -s -H Metadata:true \
  "http://169.254.169.254/metadata/identity/oauth2/token?api-version=2018-02-01&resource=https%3A%2F%2Fcognitiveservices.azure.com" \
  | python3 -c 'import sys,json;print(json.load(sys.stdin)["access_token"])')
echo "token acquired (length ${#TOKEN})"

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
