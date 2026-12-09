#!/usr/bin/env bash
# Runs on the GitHub runner (P4). Uploads this commit's compose, nginx config and deploy.sh
# to S3, then asks the SSM agent on the instance to download them and run deploy.sh.
# No SSH, port 22 closed, the repo may be private.
# Needs INSTANCE_ID, IMAGE, TAG, DEPLOY_BUCKET.
set -euo pipefail
src="s3://$DEPLOY_BUCKET/deploy/$TAG"
bundle=$(mktemp -d)
mkdir "$bundle/nginx"
cp deploy/docker-compose.yml scripts/deploy.sh "$bundle/" && cp deploy/nginx/default.conf "$bundle/nginx/"
aws s3 cp --recursive "$bundle" "$src"

dir=/home/ubuntu/ocr
script="set -e
mkdir -p $dir && cd $dir
aws s3 cp --recursive $src .
IMAGE=$IMAGE TAG=$TAG DEPLOY_DIR=$dir bash deploy.sh"

cid=$(aws ssm send-command --instance-ids "$INSTANCE_ID" --document-name AWS-RunShellScript \
  --comment "deploy ${TAG:0:7}" \
  --parameters "$(jq -n --arg s "$script" '{commands: ($s | split("\n"))}')" \
  --query Command.CommandId --output text)
echo "SSM command $cid"

invocation() {
  aws ssm get-command-invocation --command-id "$cid" --instance-id "$INSTANCE_ID" "$@"
}
status=Pending
for _ in $(seq 60); do   # up to 10 minutes
  sleep 10
  status=$(invocation --query Status --output text 2>/dev/null || echo Pending)
  case $status in Pending|InProgress|Delayed) ;; *) break ;; esac
done
invocation --query StandardOutputContent --output text
invocation --query StandardErrorContent --output text >&2 || true
echo "SSM status: $status"
[ "$status" = Success ]
