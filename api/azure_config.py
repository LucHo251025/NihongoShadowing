import os
from pathlib import Path
from dotenv import load_dotenv
from azure.identity import DefaultAzureCredential
from azure.keyvault.secrets import SecretClient

load_dotenv(Path(__file__).parent / ".env")

VAULT_URL = "https://nihongo-shadowing-be.vault.azure.net/"

def load_secrets():
    secrets = {
        "OPENAI_API_KEY": "OPENAI-API-KEY",
        "AZURE_SPEECH_KEY": "AZURE-SPEECH-KEY",
        "AZURE_SPEECH_REGION": "AZURE-SPEECH-REGION",
    }

    missing = {
        env: name
        for env, name in secrets.items()
        if not os.getenv(env)
    }

    if not missing:
        return

    credential = DefaultAzureCredential()
    client = SecretClient(
        vault_url=VAULT_URL,
        credential=credential
    )

    try:
        for env, name in missing.items():
            os.environ[env] = client.get_secret(name).value

        print("[Azure] Loaded secrets successfully")
    finally:
        client.close()
        credential.close()