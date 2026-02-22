# ── Stage 1: Build Flutter web (ENVOY_HOST injected at build time) ───────────
FROM --platform=linux/amd64 ghcr.io/cirruslabs/flutter:stable AS builder

WORKDIR /app

ARG ENVOY_HOST=http://localhost:8080
ENV ENVOY_HOST=$ENVOY_HOST

# Dependencies first for better layer caching
COPY pubspec.yaml pubspec.lock ./
RUN flutter pub get

COPY . .
# --pwa-strategy=none: avoids service worker issues over HTTP (white screen)
# --no-tree-shake-icons: include full icon font so icons load on GKE (tree-shaken font can fail in production)
RUN flutter build web --release \
  --dart-define=ENVOY_HOST=${ENVOY_HOST} \
  --pwa-strategy=none \
  --no-tree-shake-icons

# With --pwa-strategy=none Flutter may not emit manifest.json; ensure it exists so /manifest.json doesn't 404
RUN cp /app/web/manifest.json /app/build/web/manifest.json 2>/dev/null || true

# ── Stage 2: Serve with nginx ─────────────────────────────────────────────────
FROM --platform=linux/amd64 nginx:1.27-alpine

COPY --from=builder /app/build/web /usr/share/nginx/html
COPY nginx.conf /etc/nginx/conf.d/default.conf

EXPOSE 80

CMD ["nginx", "-g", "daemon off;"]
