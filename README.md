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
cd flutter_application_1
flutter pub get
flutter run -d chrome
```

## Run the API

Install Python 3, then from the repository root:

```powershell
cd api
python -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r requirements.txt
$env:DATABASE_BACKEND = "sqlite"
.\.venv\Scripts\python.exe -m uvicorn main:app --reload --host 0.0.0.0 --port 8000
```

API docs: `http://127.0.0.1:8000/docs`. Flutter Web uses `127.0.0.1:8000`; Android Emulator uses `10.0.2.2:8000`.

Firebase client configuration is in the Flutter project. Keep server API keys in local environment variables, not in Git.
