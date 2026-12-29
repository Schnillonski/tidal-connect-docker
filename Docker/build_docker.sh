#!/bin/bash

cd "$(dirname "$(readlink -f "$0")")/.." || exit 1
DOCKER_IMAGE=${DOCKER_IMAGE:-edgecrush3r/tidal-connect}

echo "Building Docker image: ${DOCKER_IMAGE}"
docker build -f Docker/Dockerfile -t "${DOCKER_IMAGE}" . || exit 1
echo "Done..."
