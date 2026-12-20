
#!/bin/bash

set -euo pipefail

IMAGE_URI="$1"
AWS_REGION="$2"

CONTAINER_NAME="devops-app"
REGISTRY="${IMAGE_URI%%/*}"

echo "Starting application deployment"

echo "Logging into ECR"

aws ecr get-login-password --region "$AWS_REGION" |
  docker login --username AWS --password-stdin "$REGISTRY"

echo "Pulling new Docker image"

docker pull "$IMAGE_URI"

PREVIOUS_IMAGE=$(docker inspect \
  --format='{{.Config.Image}}' \
  "$CONTAINER_NAME" 2>/dev/null || true)

echo "Previous image: $PREVIOUS_IMAGE"

health_check() {
  for attempt in $(seq 1 15); do
    if curl -fsS http://localhost:5000/health; then
      echo "Health check passed"
      return 0
    fi

    echo "Waiting for application: $attempt"
    sleep 5
  done

  return 1
}

start_container() {
  docker run -d \
    --name "$CONTAINER_NAME" \
    --restart unless-stopped \
    -p 5000:5000 \
    "$1"
}

docker rm -f "$CONTAINER_NAME" 2>/dev/null || true

echo "Deploying new container"

if start_container "$IMAGE_URI" && health_check; then
  echo "Deployment successful"
  exit 0
fi

echo "Deployment failed. Starting rollback"

docker logs "$CONTAINER_NAME" 2>/dev/null || true
docker rm -f "$CONTAINER_NAME" 2>/dev/null || true

if [ -n "$PREVIOUS_IMAGE" ]; then
  if start_container "$PREVIOUS_IMAGE" && health_check; then
    echo "Rollback successful"
  else
    echo "Rollback failed"
  fi
else
  echo "No previous image available for rollback"
fi

exit 1
