#!/usr/bin/env bash
# Add project-level 'environment' tag so GCP stops warning.
# Run from project root: ./scripts/add-environment-tag.sh
set -euo pipefail

PROJECT_ID="${PROJECT_ID:-subtle-arcade-485913-g2}"
PROJECT_NUMBER=$(gcloud projects describe "$PROJECT_ID" --format="value(projectNumber)")

echo "▶ Project: $PROJECT_ID (number: $PROJECT_NUMBER)"
echo "▶ Creating tag key 'environment' under project..."
TAG_KEY_OUT=$(gcloud resource-manager tags keys create \
  --short-name=environment \
  --parent=projects/"$PROJECT_ID" \
  --format="value(name)" 2>/dev/null) || true

if [[ -z "${TAG_KEY_OUT}" ]]; then
  echo "  (Tag key may already exist, listing to get ID...)"
  TAG_KEY_ID=$(gcloud resource-manager tags keys list --parent=projects/"$PROJECT_ID" --format="value(name)" --filter="shortName:environment" 2>/dev/null | head -1)
  TAG_KEY_ID=${TAG_KEY_ID#tagKeys/}
else
  TAG_KEY_ID=${TAG_KEY_OUT#tagKeys/}
fi

if [[ -z "${TAG_KEY_ID}" ]]; then
  echo "ERROR: Could not get or create tag key. Check permissions (roles/resourcemanager.tagAdmin)."
  exit 1
fi

echo "▶ Tag key ID: $TAG_KEY_ID"
echo "▶ Creating tag value 'Development'..."
TAG_VALUE_OUT=$(gcloud resource-manager tags values create Development \
  --parent=tagKeys/"$TAG_KEY_ID" \
  --description="Development environment" \
  --format="value(name)" 2>/dev/null) || true

if [[ -z "${TAG_VALUE_OUT}" ]]; then
  echo "  (Tag value may exist, listing...)"
  TAG_VALUE_ID=$(gcloud resource-manager tags values list --parent=tagKeys/"$TAG_KEY_ID" --format="value(name)" 2>/dev/null | head -1)
  TAG_VALUE_ID=${TAG_VALUE_ID#tagValues/}
else
  TAG_VALUE_ID=${TAG_VALUE_OUT#tagValues/}
fi

if [[ -z "${TAG_VALUE_ID}" ]]; then
  echo "ERROR: Could not get or create tag value."
  exit 1
fi

echo "▶ Binding tag to project..."
gcloud resource-manager tags bindings create \
  --parent=//cloudresourcemanager.googleapis.com/projects/"$PROJECT_NUMBER" \
  --tag-value=tagValues/"$TAG_VALUE_ID"

echo "✅ Environment tag added to project $PROJECT_ID"
