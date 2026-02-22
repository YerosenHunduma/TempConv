# TempConv

Temperature conversion app: **Go gRPC backend** + **Flutter web frontend** (gRPC-web only, no REST). Deployed as containers on **Google Kubernetes Engine (GKE)**, with **Envoy** as the gRPC-web proxy.

- **API**: Protocol Buffers (`.proto`), gRPC only — no REST, no JSON over HTTP.
- **Backend**: Go, two RPCs — Celsius↔Fahrenheit.
- **Frontend**: Dart/Flutter web, talks to backend via **gRPC-web** (`grpc` package).
- **Platform**: Docker (linux/amd64 for GKE), Kubernetes manifests in `k8s/`.

## Quick start

- **Local with Docker**: `docker compose up --build` → frontend at http://localhost:8090, gRPC-web via Envoy on 8080.
- **GKE**: Edit `deploy-gke.sh` (project, region, cluster), then run `./deploy-gke.sh`. After first deploy, set `ENVOY_IP=<envoy-external-ip>` and run the script again to point the frontend at Envoy.
- **Load test**: From project root, `k6 run --env ENVOY_HOST=<ENVOY_IP>:8080 tests/load_test.js`.

## Layout

- `proto/` — Protocol Buffer definition
- `backend/` — Go gRPC server and generated code
- `frontend/` — Flutter web app (gRPC-web client)
- `envoy/` — Envoy config for gRPC-web → gRPC
- `k8s/` — Kubernetes manifests (namespace, backend, envoy, frontend)
- `tests/` — k6 gRPC load test
