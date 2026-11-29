#!/usr/bin/env bash
# Fixture for the A9 disposable-Docker acceptance run (see a9_upgrade_e2e.md).
# Run on the Docker host, as root:  sudo bash a9_prepare_fixture.sh v1|v2
#
# v1 resets the container, the named volume and the bind directory, builds and
# pushes the v1 image under the mutable tag, starts the container with both
# mounts, and writes the probe files.
# v2 rebuilds and pushes the same mutable tag; the running container is left on
# v1 so the upgrade has a real image change to observe.
set -euo pipefail

phase="${1:?usage: a9_prepare_fixture.sh v1|v2}"
case "$phase" in v1|v2) ;; *) echo "unknown phase: $phase" >&2; exit 2 ;; esac

build_dir=/srv/a9
data_dir=/srv/e2e-data
volume=e2e-vol
container=a9-demo
image=127.0.0.1:5000/demo:latest

mkdir -p "$build_dir"

if [ "$phase" = v1 ]; then
  docker rm -f "$container" >/dev/null 2>&1 || true
  docker volume rm "$volume" >/dev/null 2>&1 || true
  rm -rf "$data_dir"
  mkdir -p "$data_dir"
fi

printf 'FROM alpine:3.19\nRUN echo %s > /version.txt\nCMD ["sleep","infinity"]\n' "$phase" \
  > "$build_dir/Dockerfile"
docker build -t "$image" "$build_dir" >/dev/null
docker push "$image" >/dev/null

if [ "$phase" = v1 ]; then
  docker run -d --name "$container" --restart unless-stopped \
    -v "$data_dir":/data -v "$volume":/vol "$image" >/dev/null
  printf 'probe-bind-1\n' > "$data_dir/probe.txt"
  docker exec "$container" sh -c 'printf "probe-vol-1\n" > /vol/probe.txt'
fi

echo "fixture: $phase ready"
