# ai_chat.py
# Replace AZURE_OPENAI_ENDPOINT with your resource's endpoint (custom subdomain).
# DEPLOYMENT_NAME must match the deployment name in your Azure OpenAI resource.

from openai import AzureOpenAI
from azure.identity import DefaultAzureCredential, get_bearer_token_provider

AZURE_OPENAI_ENDPOINT = "https://<your-resource-name>.openai.azure.com/"
DEPLOYMENT_NAME       = "gpt-5.4-mini"
API_VERSION           = "2024-10-21"

credential     = DefaultAzureCredential()
token_provider = get_bearer_token_provider(
    credential, "https://cognitiveservices.azure.com/.default"
)

client = AzureOpenAI(
    azure_endpoint          = AZURE_OPENAI_ENDPOINT,
    azure_ad_token_provider = token_provider,
    api_version             = API_VERSION,
)

messages = [{"role": "system", "content": "You are a helpful assistant."}]

print("Private AI Chat - type 'exit' to quit\n")
while True:
    try:
        user_input = input("You: ").strip()
    except (EOFError, KeyboardInterrupt):
        break
    if not user_input:
        continue
    if user_input.lower() in ("exit", "quit"):
        break
    messages.append({"role": "user", "content": user_input})
    response = client.chat.completions.create(
        model    = DEPLOYMENT_NAME,
        messages = messages,
    )
    reply = response.choices[0].message.content
    messages.append({"role": "assistant", "content": reply})
    print(f"\nAssistant: {reply}\n")
