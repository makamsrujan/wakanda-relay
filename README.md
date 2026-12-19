# Wakanda Relay — milestone 1

A simulated emergency messaging prototype. Send a message using Flutter, store it in FastAPI/SQLite, view it in the destination inbox, and acknowledge it. Arrival is simulated immediately. Routing, network failure, queueing, analytics, and ML are future milestones.

## Backend

Python 3.10+ required (3.11 or 3.12 recommended).

```sh
cd backend
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
uvicorn main:app --reload --host 127.0.0.1 --port 8000
```

Visit http://127.0.0.1:8000/docs for the API. SQLite stores data in `backend/wakanda.db`; set `WAKANDA_DB` to change its location.

## Flutter client

Install Flutter and configure the desired platform. Platform folders are intentionally omitted. In the mobile directory run:

```sh
flutter create --project-name wakanda_relay --platforms=web,android,ios .
flutter pub get
flutter run -d chrome --dart-define=API_URL=http://localhost:8000
```

For Android emulator use `--dart-define=API_URL=http://10.0.2.2:8000`. Android development builds may need internet permission and a debug-only cleartext HTTP allowance. For a physical device, bind the server to `0.0.0.0` and use the computer's reachable LAN address. This is an unauthenticated, permissive-CORS development prototype; use synthetic data on a trusted network. Add authentication, restricted CORS and HTTPS before deployment.

## Tests

```sh
cd backend
pip install httpx
python -m unittest discover -s tests -v
```

## Demo

Select Wakanda → Sanctuary and send a message. The receiver inbox displays it as **received**; press **Acknowledge receipt** to mark it **delivered**. Refresh or restart the server to see it retained in SQLite.
