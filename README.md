# Wakanda Relay

Wakanda Relay is an emergency messaging proof of concept for Wakanda Protocol — The Broken Signal. It simulates five interconnected universes and shows how a communication service can detect abnormal links, choose alternative routes, queue messages during a blackout, and retry them when connectivity returns.

**Live demo:** https://wakanda-relay.onrender.com. The public demo requires no login. All visitors share the same simulation and can read messages and change its state. Use synthetic data only. Do not commit keys to this repository.

The universes, link conditions and transmission between simulated nodes are fictional. The mobile and web clients, backend API, model, routing logic, storage and acknowledgement flow are functional prototype components. This service is not a production emergency network.

## End-to-end workflow

![Wakanda Relay workflow](docs/images/workflow-flowchart.svg)

1. A visitor opens the Network view. The dashboard polls simulated latency, packet loss and availability approximately every two seconds while connected.
2. The Sender selects a source, destination, priority and message. The backend assigns an ID, encrypts the message body and stores the record in SQLite.
3. An Isolation Forest flags unusual simulated link metrics. The graph routing service excludes offline links and applies a penalty to anomalous links before selecting the lowest-cost available route.
4. If a route exists, the application simulates arrival in the destination inbox and displays the path, decision explanation and attempt count. The animation illustrates that path.
5. If no route exists, the message remains queued. A change in the simulated network triggers retries, with critical messages processed before high and normal messages.
6. The Receiver opens the destination inbox, can verify integrity, and acknowledges the message. Acknowledgement updates the existing record to delivered.

The message ID remains the same during a retry. Message arrival is simulated immediately when a path exists. Acknowledgement is manual, and the two interfaces share a single operator identity.

## Implementation flowchart

![Wakanda Relay implementation flowchart](docs/images/implementation-flowchart.svg)

## Technology stack

| Layer | Technology | Role |
| --- | --- | --- |
| Mobile and web | Flutter, Dart | Responsive network dashboard, sender and receiver views, route animation, and Android client |
| API | Python, FastAPI, Uvicorn | Network simulation, message operations, retry and static web hosting |
| AI/ML | scikit-learn Isolation Forest | Flags unusual latency and packet-loss observations |
| Data analytics | Python | Generates simulated telemetry, evaluates link costs and displays charts and delivery counts |
| Routing | NetworkX | Finds a lowest-cost path through available simulated links |
| Storage | SQLite | Stores messages, status, attempts and simulation state |
| Security | HTTPS, Fernet | Protects transport and encrypts message bodies at rest |
| Hosting | Docker and Render | Builds Flutter Web and runs the Python service |

These components demonstrate the team's registered AI/ML, mobile application development, and data analytics technologies. The prototype does not require or claim a distributed big-data platform.

## Network and model

The simulated topology connects Wakanda to Stark and Nexus, Stark to Sanctuary, Nexus to Sanctuary and Asgard, and Asgard to Sanctuary. Live charts show the most recent 30 sampled readings for the Wakanda–Stark link. Readings vary slightly every two seconds and are generated locally by the backend.

The model is trained at startup on 1,500 seeded synthetic normal examples. Normal training readings use latency of 10–60 ms and packet loss of 0–4%. The Interference scenario injects higher readings. Isolation Forest detects unusual metrics; it does not identify the cause of interference or prove an attacker is present. No real-world accuracy figure has been established.

For each online link, the route cost is:

```text
cost = latency in ms + 2 × packet loss percentage + 100 if anomalous
```

NetworkX finds the path with the lowest sum. The weights are demonstration parameters, not calibrated real-world measures. The message explanation records the selected cost, number of hops, anomaly penalties and excluded offline links at the time of the attempt.

## Demonstration scenarios

| Mode | What happens | Expected Wakanda → Sanctuary outcome |
| --- | --- | --- |
| Normal | All links are online | Route through Stark |
| Interference | Wakanda–Stark has abnormal synthetic readings | ML penalty makes the route through Nexus preferable |
| Link down | Wakanda–Stark is offline | Route through Nexus |
| Blackout | Both links leaving Wakanda are offline | Message queues until a route is restored |

For the blackout demonstration, send a critical message and return the mode to Normal without sending it again. The original message is retried and appears in the receiver inbox with two attempts. Choose **Test integrity** to verify the original and confirm that an intentionally altered copy is rejected. Then select **Acknowledge receipt**.

The Round 3 surprise crisis must be implemented and demonstrated when its actual details are announced.

## Security and limitations

Render terminates HTTPS. The public application has no authentication or separate accounts. Anyone can read and modify the shared simulation. It does not provide end-to-end encryption. The server can read message content. Fernet provides authenticated encryption for stored message bodies; message metadata is not encrypted. The integrity demonstration alters a temporary copy of ciphertext and leaves the original unchanged.

The free Render instance can sleep after inactivity and can lose SQLite data when it restarts or redeploys. The environment variables `WAKANDA_ENCRYPTION_SECRET` provides stable key material for the hosted service. Keep them private and retain the encryption secret for any persistent database. Durable storage requires an appropriate persistent disk or external database and plan. Do not use real emergency or sensitive data in this demonstration.

## Run locally

Requires Python 3.11+, Flutter and OpenSSL. Install backend dependencies with `python3 -m pip install -r backend/requirements.txt`, then run `./run.sh` and open https://127.0.0.1:8443. The local certificate is self-signed. Keep `backend/.relay` private and retain its encryption key. Set `WAKANDA_DB` to a fresh path for a clean rehearsal.

The Dockerfile builds Flutter Web and serves it with FastAPI. Render sets `PORT`; its deployment should configure `WAKANDA_ENCRYPTION_SECRET` as a secret environment variable. Configure persistent storage separately if message retention is needed.

## Android prototype

The Android debug APK connects directly to `https://wakanda-relay.onrender.com` over HTTPS using the device's system certificate authorities. It requires internet access and has no login. Install it using `adb install -r wakanda-relay.apk` or transfer it to an Android device and install it there. Since the public simulation is shared, use synthetic messages only.

To rebuild, install Flutter and the Android SDK, then run `flutter build apk --debug` from `mobile`. Override the native backend at build time with `--dart-define=API_URL=https://your-server.example`. A locally generated self-signed certificate is not trusted by default. The debug APK is for demonstration and is not a signed production release.

## Tests

Install `httpx` and run `PYTHONPATH=backend python3 -m unittest discover -s backend/tests -v`. The local Chrome rehearsal is in `tests/browser.py` and requires Playwright, Chrome and a running local service. It sends synthetic messages and restores Normal mode.
