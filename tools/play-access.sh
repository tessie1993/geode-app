#!/usr/bin/env bash
# Lets this repository's "Play upload" workflow (.github/workflows/play-upload.yml) act as one Google
# service account, without any key. Run once by the owner in Google Cloud Shell
# (https://shell.cloud.google.com); running it again changes nothing.
#
# GitHub proves to Google which workflow is running, and Google answers with a token that lasts
# minutes (Workload Identity Federation). No key file exists, so none can leak. The account has no
# role in Google Cloud. What it may do in Play is only what Play Console grants its address.
set -euo pipefail

PROJECT=beatrealms3d-play-7k2q
ACCOUNT=play-upload
POOL=github
PROVIDER=geode-app
REPOSITORY_ID=1344283409 # tessie1993/geode-app. A repository that later takes the name has another id.
WORKFLOW=tessie1993/geode-app/.github/workflows/play-upload.yml@refs/heads/main

EMAIL=$ACCOUNT@$PROJECT.iam.gserviceaccount.com
quiet() { "$@" > /dev/null 2>&1; }

echo "1/4 Google Cloud project"
if ! quiet gcloud projects describe "$PROJECT"; then
  gcloud projects create "$PROJECT" --name="Beat Realms Play upload" --quiet || {
    echo "Could not create the project. If this is your first time in Google Cloud, open"
    echo "https://console.cloud.google.com once, accept the terms, and run this again."
    exit 1
  }
fi
number=$(gcloud projects describe "$PROJECT" --format='value(projectNumber)')

echo "2/4 Google services (up to a minute)"
gcloud services enable androidpublisher.googleapis.com iam.googleapis.com iamcredentials.googleapis.com \
  sts.googleapis.com --project="$PROJECT" --quiet

echo "3/4 Upload account"
quiet gcloud iam service-accounts describe "$EMAIL" --project="$PROJECT" \
  || gcloud iam service-accounts create "$ACCOUNT" --project="$PROJECT" --display-name="Play upload from GitHub" --quiet

echo "4/4 Trust for this one GitHub workflow"
quiet gcloud iam workload-identity-pools describe "$POOL" --project="$PROJECT" --location=global \
  || gcloud iam workload-identity-pools create "$POOL" --project="$PROJECT" --location=global --display-name="GitHub Actions" --quiet
quiet gcloud iam workload-identity-pools providers describe "$PROVIDER" --project="$PROJECT" --location=global \
  --workload-identity-pool="$POOL" \
  || gcloud iam workload-identity-pools providers create-oidc "$PROVIDER" --project="$PROJECT" --location=global \
    --workload-identity-pool="$POOL" --display-name="geode-app" --quiet \
    --issuer-uri=https://token.actions.githubusercontent.com \
    --attribute-mapping="google.subject=assertion.sub,attribute.repository_id=assertion.repository_id" \
    --attribute-condition="assertion.repository_id == '$REPOSITORY_ID' && assertion.workflow_ref == '$WORKFLOW' && assertion.environment == 'play-release'"

# A new account can take a few seconds to exist everywhere.
bound=
for _ in 1 2 3 4 5 6; do
  if quiet gcloud iam service-accounts add-iam-policy-binding "$EMAIL" --project="$PROJECT" --quiet \
    --role=roles/iam.workloadIdentityUser \
    --member="principalSet://iam.googleapis.com/projects/$number/locations/global/workloadIdentityPools/$POOL/attribute.repository_id/$REPOSITORY_ID"; then
    bound=1
    break
  fi
  sleep 5
done
[ -n "$bound" ] || { echo "Google did not accept the last step. Run this again."; exit 1; }

cat <<DONE

Done. Nothing below is secret.

Invite this address in Play Console:
  $EMAIL

Send this to Claude:
  Play access number $number
DONE
