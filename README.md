# Wakanda Relay

Run `./run.sh` from this checkout and open https://127.0.0.1:8443 in Chrome. A fresh clone needs Flutter on PATH and Python with `python3 -m pip install -r backend/requirements.txt`. The script builds the Flutter web client and serves it alongside FastAPI. Use a narrow window for mobile view. Use synthetic messages only. Sign in as operator using backend/.relay/password. The local certificate is self-signed. Message bodies use Fernet encryption. Keep the .relay folder private and retain its key.

## Five-minute demo

1. Select Normal. Send the prepared message from Wakanda to Sanctuary. Show the route through Stark and acknowledge in the inbox.
2. Select Interference. Show the ML alert. Send a second message and show the switch to Nexus.
3. Select Link down to remove the first edge entirely. Blackout cuts both exits from Wakanda. Send another critical message and point to its queued status.
4. Select Normal. Recovery retries the queue in priority order. Find the recovered message with two attempts and acknowledge it. Reload to demonstrate persistence.
5. Reserve the last minute for the actual event twist.

## How it works

Six simulated links connect five nodes. Isolation Forest learns from 1,500 seeded synthetic latency and loss pairs. NetworkX minimises the sum of latency in ms, twice the loss percentage and a 100-point anomaly penalty per online link. Interference raises the Stark path cost from 44 to 201. Nexus costs 110. Offline edges are excluded. Loss affects scoring only. Reachable messages arrive immediately. Acknowledgements are manual. Every browser sees the same SQLite simulation and polls every two seconds.

Run `PYTHONPATH=.deps:backend python3 -m unittest discover -s backend/tests` with httpx installed. Set WAKANDA_DB to a fresh database path for a clean rehearsal. Scenario definitions are in backend/main.py.
