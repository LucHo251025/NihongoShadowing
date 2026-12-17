import os
import shutil
import sys
from pathlib import Path
from dotenv import load_dotenv
from azure.identity import DefaultAzureCredential
from azure.keyvault.secrets import SecretClient

load_dotenv(Path(__file__).parent / ".env")

VAULT_URL = "https://nihongo-shadowing-be.vault.azure.net/"


def _ensure_azure_cli_on_path():
    """Use the standard Windows install when this process has an older PATH."""
    if sys.platform != "win32" or shutil.which("az"):
        return
    program_files = os.environ.get("ProgramFiles")
    if not program_files:
        return
    cli_dir = Path(program_files) / "Microsoft SDKs" / "Azure" / "CLI2" / "wbin"
    if (cli_dir / "az.cmd").is_file():
        os.environ["PATH"] = os.pathsep.join(filter(None, [os.environ.get("PATH", ""), str(cli_dir)]))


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

    _ensure_azure_cli_on_path()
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
