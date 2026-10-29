# NihongoShadowing

Standalone snapshot of the Flutter learning app and FastAPI backend.

## Project layout

- `flutter_application_1/` — Flutter client.
- `api/` — FastAPI backend and database code.
- `docs/` — project assignment workbook.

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
