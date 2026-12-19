# Wakanda Relay

A mobile emergency dispatch simulation. Flutter displays a five-node network. FastAPI calculates a weighted path, records messages in SQLite and retries the queue when the scenario changes.

## Start a rehearsal

Install Python 3.11+, OpenSSL 3 and Flutter. Install the backend with `python3 -m pip install -r backend/requirements.txt`. Run `./run.sh` and visit https://127.0.0.1:8443. Sign in as **operator** with the generated password in backend/.relay/password. The local certificate is self-signed. Preserve this private directory, including the message encryption key. Set WAKANDA_DB to a fresh database file in backend for an empty inbox.

## Five-minute presentation

1. Show the simulated network. The latency and packet-loss charts follow Wakanda–Stark for the last 30 samples. On a phone switch between Network and Messages. On desktop use the two panels together.
2. Send a critical dispatch from Wakanda to Sanctuary in Normal mode. Watch the packet pass through Stark. Read the route cost. Open Receiver, run Test integrity and acknowledge. The test changes a copy of the stored ciphertext and confirms Fernet rejects it. The original stays intact.
3. Choose Interference. Isolation Forest evaluates new synthetic samples every two seconds while connected. Show the anomaly penalty and send a second message through Nexus.
4. Link down removes Wakanda–Stark. Send again and show the excluded link count. Blackout disconnects Wakanda entirely. Send once, show the queued record, then restore Normal. Show two attempts and acknowledge the recovered message.
5. Leave time for the event-specific twist.

## Android

Install via `adb install -r wakanda-relay.apk`. Run `adb reverse tcp:8443 tcp:8443` on the connected laptop and enter the operator password on Android. The debug build trusts the demo server's public certificate. For another machine or certificate renewal, replace the PEM in mobile/lib/native.dart with the new **public certificate only**, then run `flutter build apk --debug` in mobile. The private key stays on the server.

## Scope and checks

The model trains on 1,500 seeded synthetic latency/loss pairs. NetworkX minimizes latency plus twice loss percentage plus 100 per flagged link. Offline links are excluded. Scores are simulated, not measurements. Delivery is immediate on a reachable path. Acknowledgement is manual. The two views share one operator identity. TLS protects transport and Fernet protects message bodies on disk. Metadata remains readable to the server.

Run `PYTHONPATH=.deps:backend python3 -m unittest discover -s backend/tests` with httpx installed. Run `python3 tests/browser.py` with Playwright and Chrome installed against an idle local server in Normal mode. This sends four synthetic messages and returns the server to Normal.
