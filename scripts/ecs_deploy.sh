#!/usr/bin/env bash
# Runs on the GitHub runner (P5). Needs IMAGE (uri:tag), ECS_CLUSTER, ECS_SERVICE.
# Copies the running task definition with the new image as a new revision, points the
# service at it and waits. Fails if ECS rolled back: the circuit breaker keeps the
# service up, but the job must still turn red.
set -euo pipefail
current=$(aws ecs describe-services --cluster "$ECS_CLUSTER" --services "$ECS_SERVICE" \
  --query 'services[0].taskDefinition' --output text)
new_td=$(mktemp)
aws ecs describe-task-definition --task-definition "$current" --query taskDefinition \
  | jq --arg image "$IMAGE" '.containerDefinitions[0].image = $image
      | del(.taskDefinitionArn, .revision, .status, .requiresAttributes,
            .compatibilities, .registeredAt, .registeredBy)' > "$new_td"
target=$(aws ecs register-task-definition --cli-input-json "file://$new_td" \
  --query taskDefinition.taskDefinitionArn --output text)
aws ecs update-service --cluster "$ECS_CLUSTER" --service "$ECS_SERVICE" \
  --task-definition "$target" --desired-count 1 > /dev/null
echo "deploying $target"

# services-stable also returns after a rollback has settled, so check what actually runs
aws ecs wait services-stable --cluster "$ECS_CLUSTER" --services "$ECS_SERVICE" || true
# shellcheck disable=SC2016  # backticks are JMESPath, not shell
read -r state running < <(aws ecs describe-services --cluster "$ECS_CLUSTER" --services "$ECS_SERVICE" \
  --query 'services[0].deployments[?status==`PRIMARY`] | [0].[rolloutState, taskDefinition]' --output text)
echo "primary deployment: $running ($state)"
if [ "$state" != COMPLETED ] || [ "$running" != "$target" ]; then
  echo "deploy failed: new tasks never turned healthy, ECS rolled back" >&2
  exit 1
fi
echo "deployed $target"
