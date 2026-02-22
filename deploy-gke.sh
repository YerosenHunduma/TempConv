#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
# TempConv — GKE Deploy Script
#
# USAGE:
#   1. Fill in the variables below (PROJECT_ID, CLUSTER_NAME, REGION, ZONE).
#   2. Run: chmod +x deploy-gke.sh && ./deploy-gke.sh
#
# What this script does:
#   1. Authenticates Docker with Google Artifact Registry
#   2. Builds amd64 images and pushes them to GAR
#   3. Creates the GKE cluster (if it doesn't exist)
#   4. Applies Kubernetes manifests
#   5. Waits for rollout and prints external IPs
# ─────────────────────────────────────────────────────────────────────────────
set -euo pipefail

# ─── EDIT THESE ──────────────────────────────────────────────────────────────
PROJECT_ID="${PROJECT_ID:-subtle-arcade-485913-g2}"
REGION="${REGION:-europe-west1}"
ZONE="${ZONE:-${REGION}-b}"
CLUSTER_NAME="${CLUSTER_NAME:-tempconv-cluster}"
GAR_REPO="${GAR_REPO:-tempconv}"       # Artifact Registry repo name
GAR_HOST="${REGION}-docker.pkg.dev"
REGISTRY="${GAR_HOST}/${PROJECT_ID}/${GAR_REPO}"
IMAGE_TAG="${1:-latest}"               # pass a tag as first arg, e.g. v1.0.0
# ─────────────────────────────────────────────────────────────────────────────

# Pre-flight: refuse to run with placeholder project
if [[ "${PROJECT_ID}" == "your-gcp-project-id" || -z "${PROJECT_ID}" ]]; then
  echo "ERROR: Set your GCP project ID before deploying."
  echo "  Edit PROJECT_ID in this script, or run:"
  echo "  PROJECT_ID=your-actual-project-id ./deploy-gke.sh"
  exit 1
fi

echo "▶ Project : ${PROJECT_ID}"
echo "▶ Registry: ${REGISTRY}"
echo "▶ Tag     : ${IMAGE_TAG}"

# ── 1. Set active project ─────────────────────────────────────────────────────
gcloud config set project "${PROJECT_ID}"

# ── 2. Enable required APIs (idempotent) ─────────────────────────────────────
echo "▶ Enabling Container and Artifact Registry APIs (if needed)..."
gcloud services enable container.googleapis.com artifactregistry.googleapis.com --quiet 2>/dev/null || true

# ── 3. Create Artifact Registry repo (idempotent) ────────────────────────────
gcloud artifacts repositories create "${GAR_REPO}" \
  --repository-format=docker \
  --location="${REGION}" \
  --description="TempConv Docker images" 2>/dev/null || true

# ── 4. Authenticate Docker → GAR ─────────────────────────────────────────────
gcloud auth configure-docker "${GAR_HOST}" --quiet

# ── 5. Build & push images (linux/amd64 for GKE nodes) ───────────────────────
echo "▶ Building backend..."
docker build --platform linux/amd64 \
  -t "${REGISTRY}/tempconv-backend:${IMAGE_TAG}" \
  ./backend
docker push "${REGISTRY}/tempconv-backend:${IMAGE_TAG}"

echo "▶ Building envoy..."
docker build --platform linux/amd64 \
  -t "${REGISTRY}/tempconv-envoy:${IMAGE_TAG}" \
  ./envoy
docker push "${REGISTRY}/tempconv-envoy:${IMAGE_TAG}"

# For the frontend, inject the Envoy IP at build time.
# We use a placeholder here; after the first deploy you can
# re-run with the actual Envoy external IP.
ENVOY_IP="${ENVOY_IP:-pending}"
echo "▶ Building frontend (ENVOY_HOST=http://${ENVOY_IP}:8080)..."
docker build --platform linux/amd64 \
  --build-arg ENVOY_HOST="http://${ENVOY_IP}:8080" \
  -t "${REGISTRY}/tempconv-frontend:${IMAGE_TAG}" \
  ./frontend
docker push "${REGISTRY}/tempconv-frontend:${IMAGE_TAG}"

# ── 6. Create GKE cluster (Autopilot off, Standard for maximum control) ───────
if ! gcloud container clusters describe "${CLUSTER_NAME}" \
     --zone "${ZONE}" --project "${PROJECT_ID}" &>/dev/null; then
  echo "▶ Creating GKE cluster..."
  gcloud container clusters create "${CLUSTER_NAME}" \
    --zone "${ZONE}" \
    --num-nodes 3 \
    --machine-type e2-standard-2 \
    --disk-size 30 \
    --enable-autoscaling --min-nodes 2 --max-nodes 6 \
    --no-enable-basic-auth \
    --enable-ip-alias
else
  echo "▶ Cluster already exists, skipping creation."
fi

# ── 7. Get credentials ────────────────────────────────────────────────────────
gcloud container clusters get-credentials "${CLUSTER_NAME}" \
  --zone "${ZONE}" --project "${PROJECT_ID}"

# ── 8. Patch image references in manifests and apply ─────────────────────────
TMP=$(mktemp -d)
for f in k8s/*.yaml; do
  sed "s|REGISTRY|${REGISTRY}|g; s|:latest|:${IMAGE_TAG}|g" \
    "$f" > "${TMP}/$(basename $f)"
done

kubectl apply -f "${TMP}/namespace.yaml"
kubectl apply -f "${TMP}/backend-deployment.yaml"
kubectl apply -f "${TMP}/envoy-deployment.yaml"
kubectl apply -f "${TMP}/frontend-deployment.yaml"

# Force new pods so they pull the images we just pushed (same tag "latest" = no spec change = no rollout by default)
echo "▶ Restarting deployments to pick up new images..."
kubectl rollout restart deployment/backend deployment/envoy deployment/frontend -n tempconv

# ── 9. Wait for rollouts ──────────────────────────────────────────────────────
kubectl rollout status deployment/backend  -n tempconv --timeout=180s
kubectl rollout status deployment/envoy    -n tempconv --timeout=180s
kubectl rollout status deployment/frontend -n tempconv --timeout=180s

# ── 10. Print external IPs ─────────────────────────────────────────────────────
echo ""
echo "✅ Deployment complete! External IPs:"
kubectl get services -n tempconv

echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "Next steps:"
echo "  1. Note the EXTERNAL-IP of service 'envoy' (port 8080)"
echo "  2. Rebuild and redeploy frontend with: ENVOY_IP=<that IP> ./deploy-gke.sh"
echo "     (or rebuild/push frontend image and: kubectl rollout restart deployment/frontend -n tempconv)"
echo "  3. Run the load test:"
echo "     k6 run --env ENVOY_HOST=<ENVOY_IP>:8080 tests/load_test.js"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
