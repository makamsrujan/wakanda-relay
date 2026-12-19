#!/bin/sh
set -eu
cd "$(dirname "$0")"
export PYTHONPATH="$PWD/.deps:$PWD/backend"
if [ ! -f mobile/build/web/main.dart.js ] || [ mobile/lib/main.dart -nt mobile/build/web/main.dart.js ]; then
  export PATH="$PWD/.flutter-sdk/bin:$PATH"
  (cd mobile && flutter build web --no-web-resources-cdn)
fi
exec python3 -m uvicorn main:app --port 8000
