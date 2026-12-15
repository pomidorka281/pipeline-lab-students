#!/usr/bin/env bash
set -euo pipefail
base=http://localhost:8081
curl -fsS -u admin:password -X POST "$base/artifactory/ui/jcr/eula/accept"
curl --fail-with-body -sS -u admin:password -X PATCH -H 'Content-Type: application/yaml' --data-binary @- \
  "$base/artifactory/api/system/configuration" <<'YAML'
urlBase: http://localhost:8081/artifactory
localRepositories:
  docker-staging-local:
    type: docker
    dockerApiVersion: V2
  docker-release-local:
    type: docker
    dockerApiVersion: V2
remoteRepositories:
  docker-ghcr:
    type: docker
    dockerApiVersion: V2
    url: https://ghcr.io
    enableTokenAuthentication: true
virtualRepositories:
  docker:
    type: docker
    dockerApiVersion: V2
    repositories:
      - docker-ghcr
YAML
export CI=true
jf c add pipeline-lab --url="$base" --user=admin --password=password --interactive=false
jf rt ping --server-id=pipeline-lab
printf '%s\n' password | docker login --username admin --password-stdin localhost:8081
