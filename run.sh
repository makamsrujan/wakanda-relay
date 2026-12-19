#!/bin/sh
set -eu
cd "$(dirname "$0")"
export PYTHONPATH="$PWD/.deps:$PWD/backend"
if [ ! -f mobile/build/web/main.dart.js ] || [ mobile/lib/main.dart -nt mobile/build/web/main.dart.js ]; then
  export PATH="$PWD/.flutter-sdk/bin:$PATH"
  (cd mobile && flutter build web --no-web-resources-cdn)
fi
umask 077
mkdir -p backend/.relay
if [ ! -s backend/.relay/cert.pem ]; then
 openssl req -x509 -newkey rsa:2048 -nodes -days 90 -subj /CN=localhost -addext 'subjectAltName=DNS:localhost,IP:127.0.0.1' -keyout backend/.relay/tls.key -out backend/.relay/cert.pem
fi
exec python3 -m uvicorn main:app --port 8443 --ssl-keyfile backend/.relay/tls.key --ssl-certfile backend/.relay/cert.pem
