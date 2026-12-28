#!/usr/bin/env bash
# Set the value of a secret, reading it from standard input so that it stays out
# of your shell history and the process list.
#
#   set-secret.sh PROJECT_ID NAME VARIABLE
#   set-secret.sh your-project-id orbit DATABASE_URL < value.txt
#
# A running app keeps the old value until its next deploy or cold start.
# Google bills each stored version beyond the first six, so versions older than
# the previous one are destroyed. Version 1 is Terraform's placeholder: it stays.
set -euo pipefail

if [ $# -ne 3 ]; then
  echo "usage: set-secret.sh PROJECT_ID NAME VARIABLE" >&2
  exit 2
fi
project=$1 secret="$2-$3"

if [ -t 0 ]; then
  read -rsp "Value for $3: " value
  echo >&2
else
  value=$(cat)
fi
if [ -z "$value" ]; then
  echo "The value is empty. Nothing was changed." >&2
  exit 1
fi

printf %s "$value" | gcloud secrets versions add "$secret" --project "$project" --data-file=- --quiet

# Newest first. Keep the new version, the previous one and the placeholder.
gcloud secrets versions list "$secret" --project "$project" --filter="state=ENABLED" \
  --sort-by="~createTime" --format="value(name.basename())" | tail -n +3 | while read -r version; do
  if [ "$version" != 1 ]; then
    gcloud secrets versions destroy "$version" --secret "$secret" --project "$project" --quiet < /dev/null
  fi
done
echo "$3 is set. Deploy again to use it right away."
