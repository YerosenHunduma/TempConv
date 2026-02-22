#!/usr/bin/env bash
# Finish deployment (Cookbook §8.6–§9): get Envoy IP, rebuild frontend, restart, print URLs.
# Prerequisites: Billing enabled on project, and ./deploy-gke.sh has run once (cluster + first deploy exist).
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
# Use gcloud SDK in project so kubectl/gcloud are found
export PATH="${ROOT}/google-cloud-sdk/bin:${PATH:-}"

echo "▶ Checking cluster access..."
if ! kubectl cluster-info &>/dev/null; then
  echo "Getting GKE credentials..."
  gcloud container clusters get-credentials tempconv-cluster \
    --zone europe-west1-b \
    --project subtle-arcade-485913-g2
fi

echo "▶ Checking namespace and workloads..."
if ! kubectl get ns tempconv &>/dev/null; then
  echo "ERROR: Namespace tempconv not found. Run ./deploy-gke.sh first."
  exit 1
fi

kubectl get deployments -n tempconv
kubectl get services -n tempconv

ENVOY_IP=$(kubectl get svc envoy -n tempconv -o jsonpath='{.status.loadBalancer.ingress[0].ip}' 2>/dev/null || true)
if [[ -z "${ENVOY_IP}" || "${ENVOY_IP}" == "null" ]]; then
  echo ""
  echo "Envoy EXTERNAL-IP is not ready yet. Wait 1–2 minutes, then run this script again:"
  echo "  ./scripts/finish-deploy.sh"
  echo "Or get the IP manually: kubectl get service envoy -n tempconv"
  exit 1
fi

echo ""
echo "▶ Envoy EXTERNAL-IP: ${ENVOY_IP}"
echo "▶ Rebuilding and pushing frontend with ENVOY_HOST=http://${ENVOY_IP}:8080..."
cd "${ROOT}"
ENVOY_IP="${ENVOY_IP}" ./deploy-gke.sh

echo "▶ Restarting frontend deployment..."
kubectl rollout restart deployment/frontend -n tempconv
kubectl rollout status deployment/frontend -n tempconv --timeout=120s

FRONTEND_IP=$(kubectl get svc frontend -n tempconv -o jsonpath='{.status.loadBalancer.ingress[0].ip}' 2>/dev/null || true)
echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "✅ Deployment finished (Cookbook §8.7)"
echo "  App URL:    http://${FRONTEND_IP:-<pending>}"
echo "  Envoy IP:   ${ENVOY_IP} (gRPC-web :8080)"
echo ""
echo "Smoke test (grpcurl):"
echo "  kubectl port-forward -n tempconv svc/backend 50051:50051 &"
echo "  grpcurl -plaintext -d '{\"celsius\":0}' localhost:50051 tempconv.TempConverter/CelsiusToFahrenheit"
echo ""
echo "Load test (k6):"
echo "  k6 run --env ENVOY_HOST=${ENVOY_IP}:8080 tests/load_test.js"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
