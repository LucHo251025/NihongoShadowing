# NihongoShadowing

Standalone snapshot of the Flutter learning app and FastAPI backend.

## Project layout

- `flutter_application_1/` — Flutter client.
- `api/` — FastAPI backend and database code.
- `docs/` — project assignment workbook, project map, and run guide.

Unit N5 pilot: [data import, grading, progression and review API](api/CURRICULUM.vi.md).

## Team contribution

- [CONTRIBUTING.md](CONTRIBUTING.md) — branch, commit, ownership, and pull request rules.
- [Project map](docs/PROJECT_MAP.md) — current Flutter → API → database wiring and known gaps.
- [Run guide](docs/RUN_GUIDE.md) — local API and Flutter startup instructions.
- [Assignment workbook](docs/PhanCong_NihongoShadowing.xlsx) — task IDs, owners, dependencies, and test checklist.

## Run Flutter Web

```powershell
.\run-web.ps1
```

The current dependency lockfile requires Dart 3.13 or newer. The launcher uses
the workspace Flutter 3.50 SDK when present, otherwise checks Flutter on PATH.
To choose another compatible SDK, pass `-FlutterSdk C:\path\to\flutter`.
The app opens at `http://localhost:8081`; use the browser window opened by Flutter
for debugging. If DWDS reports `Not connected to an application`, stop the run
with `q`, close its old app tab and rerun the launcher to create a fresh debug
connection. Avoid keeping app tabs connected to stopped development servers.

## Run the API

Install Python 3, then run these commands from the repository root. Set
`DATABASE_BACKEND` to `mysql` when using the MySQL credentials in `api/.env`;
use `sqlite` for a local SQLite database.

```powershell
py -3 -m venv .\api\.venv
.\api\.venv\Scripts\python.exe -m pip install -r .\api\requirements.txt
$env:DATABASE_BACKEND = "mysql"
.\api\.venv\Scripts\python.exe -m uvicorn api.main:app --reload --host 0.0.0.0 --port 8000
```

API docs: `http://127.0.0.1:8000/docs`. Flutter Web uses `127.0.0.1:8000`; Android Emulator uses `10.0.2.2:8000`.

The N5 curriculum, grading and reviews work without a Gemini key. Gemini is
only needed for the AI features that call it. Use MySQL to access the existing
25-unit curriculum; an empty SQLite database will show an empty learning map.
`api/.env` is loaded from its absolute project path regardless of working directory.

Firebase client configuration is in the Flutter project. Keep server API keys in local environment variables, not in Git.
