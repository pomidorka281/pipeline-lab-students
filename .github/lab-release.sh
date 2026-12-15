#!/usr/bin/env bash
set -euo pipefail
cache=localhost:8081/docker/pomidorka281/pipeline-lab-students
staging=localhost:8081/docker-staging-local/pipeline-lab-students

show() {
  local version="$1"
  shift
  printf '$ curl http://localhost:8080/health\n'
  curl -fsS --retry 8 --retry-all-errors --retry-delay 1 http://localhost:8080/health | tee health.json
  jq -e '.status == "ok"' health.json
  printf '$ curl http://localhost:8080/\n'
  curl -fsS http://localhost:8080/ | tee index.json
  jq -e --arg version "$version" '.version == $version' index.json
  printf '$ docker compose %s ps\n' "$*"
  docker compose "$@" ps
}

promote() {
  local version="$1"
  echo "$ docker pull $cache:$version"
  docker pull "$cache:$version"
  echo "$ docker tag $cache:$version $staging:$version"
  docker tag "$cache:$version" "$staging:$version"
  echo "$ docker push $staging:$version"
  docker push "$staging:$version"
  echo "$ jf rt docker-promote pipeline-lab-students docker-staging-local docker-release-local --source-tag=$version --copy"
  jf rt docker-promote pipeline-lab-students docker-staging-local docker-release-local \
    --source-tag="$version" --copy --server-id=pipeline-lab
  echo '$ jf rt s docker-release-local/'
  jf rt s 'docker-release-local/' --server-id=pipeline-lab | jq -r '.[].path'
}

deploy() {
  local version="$1"
  echo "$ DEPLOY_VERSION=$version docker compose -f docker-compose.deploy.yml pull"
  DEPLOY_VERSION="$version" docker compose -f docker-compose.deploy.yml pull
  echo "$ DEPLOY_VERSION=$version docker compose -f docker-compose.deploy.yml up -d"
  DEPLOY_VERSION="$version" docker compose -f docker-compose.deploy.yml up -d
  DEPLOY_VERSION="$version" show "$version" -f docker-compose.deploy.yml
}

case "$1" in
  verify-cache)
    docker pull "$cache:latest"
    sha_version=$(docker image inspect --format '{{range .Config.Env}}{{println .}}{{end}}' "$cache:latest" | sed -n 's/^APP_VERSION=//p')
    [[ "$sha_version" =~ ^[a-f0-9]{40}$ ]]
    for version in latest 0.1.0; do
      echo "$ docker pull $cache:$version"
      docker pull "$cache:$version"
      sed "s#image: .*#image: $cache:$version#" docker-compose.deploy.yml > compose.cache.yml
      docker compose -p lab-cache -f compose.cache.yml up -d
      expected="$version"
      if [[ "$version" == latest ]]; then expected="$sha_version"; fi
      show "$expected" -p lab-cache -f compose.cache.yml
      docker compose -p lab-cache -f compose.cache.yml down
    done
    echo '$ jf rt s docker-ghcr-cache/'
    jf rt s 'docker-ghcr-cache/' --server-id=pipeline-lab | jq -r '.[].path'
    ;;
  promotion)
    promote 0.1.0
    deploy 0.1.0
    ;;
  rollback)
    begin=$(date +%s)
    promote 0.2.0
    deploy 0.2.0
    echo "Promotion и деплой 0.2.0: $(($(date +%s) - begin)) сек."
    begin=$(date +%s)
    deploy 0.1.0
    echo "Откат к 0.1.0: $(($(date +%s) - begin)) сек."
    ;;
  full-cycle)
    promote 1.0.0
    deploy 1.0.0
    promote 1.0.1
    deploy 1.0.1
    begin=$(date +%s)
    deploy 1.0.0
    elapsed=$(($(date +%s) - begin))
    echo "Откат к 1.0.0: $elapsed сек."
    [[ "$elapsed" -lt 60 ]]
    ;;
esac
