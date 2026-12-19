FROM debian:bookworm-slim AS flutter
RUN apt-get update && apt-get install -y --no-install-recommends git curl unzip xz-utils zip ca-certificates && rm -rf /var/lib/apt/lists/*
RUN git clone --depth 1 --branch 3.50.3 https://github.com/flutter/flutter.git /opt/flutter
ENV PATH="/opt/flutter/bin:${PATH}" TAR_OPTIONS="--no-same-owner"
WORKDIR /app/mobile
COPY mobile/pubspec.yaml mobile/pubspec.lock ./
RUN flutter pub get
COPY mobile/lib ./lib
COPY mobile/assets ./assets
COPY mobile/web ./web
RUN flutter build web --release --no-web-resources-cdn
FROM python:3.12-slim
WORKDIR /app
COPY backend/requirements.txt backend/requirements.txt
RUN pip install --no-cache-dir -r backend/requirements.txt
COPY backend/ backend/
COPY --from=flutter /app/mobile/build/web mobile/build/web
ENV PYTHONUNBUFFERED=1
CMD ["sh", "-c", "uvicorn backend.main:app --host 0.0.0.0 --port ${PORT:-10000} --proxy-headers --forwarded-allow-ips='*'"]
