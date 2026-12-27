"""Puts the web app online for a presentation, with the server on this computer.

Run from the repository root:
    api\\.venv\\Scripts\\python.exe -m api.scripts.run_demo

It opens a temporary Cloudflare address for the local server, builds the web app
for that address and publishes it on Firebase Hosting. Ctrl+C closes the address.
Needs cloudflared, flutter and a signed-in Firebase CLI.
"""
import argparse
import ctypes
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import time

import httpx

ROOT = Path(__file__).resolve().parents[2]
APP = ROOT / "flutter_application_1"
DEMO = APP / "build" / "demo"
LOCAL_SERVER = "http://127.0.0.1:8000"
PROJECT = "nihongotokyo-e9af2"
TUNNEL_URL = re.compile(r"https://[a-z0-9-]+\.trycloudflare\.com")

HOSTING = {
    "hosting": {
        "public": "web",
        "rewrites": [{"source": "**", "destination": "/index.html"}],
        # The server address inside the app changes on every run.
        "headers": [{
            "source": "**",
            "headers": [{"key": "Cache-Control", "value": "no-cache"}],
        }],
    }
}


def find_tool(name: str) -> str:
    path = shutil.which(name)
    if path is None and name == "cloudflared":
        for folder in ("ProgramFiles(x86)", "ProgramFiles"):
            candidate = Path(os.environ.get(folder, "")) / "cloudflared" / "cloudflared.exe"
            if candidate.is_file():
                path = str(candidate)
    if path is None:
        sys.exit(f"Chưa cài {name}.")
    return path


def answers(url: str) -> bool:
    try:
        return httpx.get(f"{url}/", timeout=8).status_code == 200
    except httpx.HTTPError:
        return False


def wait_for(url: str, seconds: int, process: subprocess.Popen) -> bool:
    deadline = time.monotonic() + seconds
    while time.monotonic() < deadline and process.poll() is None:
        if answers(url):
            return True
        time.sleep(2)
    return False


def start_server() -> subprocess.Popen:
    return subprocess.Popen(
        [sys.executable, "-m", "uvicorn", "api.main:app", "--host", "127.0.0.1", "--port", "8000"],
        cwd=ROOT,
    )


def start_tunnel(log: Path) -> subprocess.Popen:
    with log.open("w", encoding="utf-8") as output:
        return subprocess.Popen(
            [find_tool("cloudflared"), "tunnel", "--no-autoupdate", "--url", LOCAL_SERVER],
            stdout=output, stderr=subprocess.STDOUT,
        )


def tunnel_address(log: Path, process: subprocess.Popen) -> str:
    deadline = time.monotonic() + 40
    while time.monotonic() < deadline and process.poll() is None:
        text = log.read_text(encoding="utf-8", errors="replace")
        found = TUNNEL_URL.search(text)
        if found and "Registered tunnel connection" in text:
            return found[0]
        time.sleep(1)
    sys.exit(f"Không mở được đường nối. Xem {log}")


def keep_awake(on: bool) -> None:
    if os.name == "nt":
        # ES_CONTINUOUS, plus ES_SYSTEM_REQUIRED and ES_DISPLAY_REQUIRED while on.
        ctypes.windll.kernel32.SetThreadExecutionState(0x80000003 if on else 0x80000000)


def main() -> None:
    for stream in (sys.stdout, sys.stderr):
        stream.reconfigure(encoding="utf-8", errors="replace")
    parser = argparse.ArgumentParser(description="Đưa app lên mạng cho buổi thuyết trình.")
    parser.add_argument("--no-publish", action="store_true",
                        help="Chỉ mở đường nối và build, không đưa web lên Firebase.")
    options = parser.parse_args()

    flutter = find_tool("flutter")
    firebase = None if options.no_publish else find_tool("firebase")
    DEMO.mkdir(parents=True, exist_ok=True)
    started = []
    try:
        if answers(LOCAL_SERVER):
            print("1/4 Máy chủ đang chạy sẵn.", flush=True)
        else:
            print("1/4 Đang bật máy chủ...", flush=True)
            server = start_server()
            started.append(server)
            if not wait_for(LOCAL_SERVER, 60, server):
                sys.exit("Máy chủ không khởi động được. MySQL đã bật chưa?")

        print("2/4 Đang mở đường nối...", flush=True)
        log = DEMO / "tunnel.log"
        tunnel = start_tunnel(log)
        started.append(tunnel)
        address = tunnel_address(log, tunnel)
        if not wait_for(address, 60, tunnel):
            sys.exit(f"Đường nối chưa thông. Xem {log}")

        print("3/4 Đang build web (1-2 phút)...", flush=True)
        subprocess.run(
            [flutter, "build", "web", "--release", "--no-wasm-dry-run",
             f"--dart-define=API_BASE_URL={address}", "-o", "build/demo/web"],
            cwd=APP, check=True,
        )

        if firebase:
            print("4/4 Đang đưa web lên Firebase...", flush=True)
            (DEMO / "firebase.json").write_text(json.dumps(HOSTING), encoding="utf-8")
            subprocess.run(
                [firebase, "deploy", "--only", "hosting", "--project", PROJECT,
                 "--non-interactive"],
                cwd=DEMO, check=True,
            )
            print(f"\nXong! Link cho thầy: https://{PROJECT}.web.app", flush=True)
        else:
            print("4/4 Bỏ qua bước đưa web lên Firebase.", flush=True)
        print("Giữ cửa sổ này mở. Bấm Ctrl+C khi trình bày xong.", flush=True)

        keep_awake(True)
        while tunnel.poll() is None:
            time.sleep(2)
        sys.exit("Đường nối đã đóng. Hãy chạy lại lệnh này.")
    except KeyboardInterrupt:
        print("\nĐã tắt, máy không còn mở ra ngoài.")
    except subprocess.CalledProcessError as error:
        sys.exit(f"Bước vừa rồi bị lỗi (mã {error.returncode}). Xem thông báo phía trên.")
    finally:
        keep_awake(False)
        for process in reversed(started):
            process.terminate()


if __name__ == "__main__":
    main()
