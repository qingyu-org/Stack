#!/usr/bin/env bash
# Fixture for the A9 disposable-Docker acceptance run (see a9_upgrade_e2e.md).
# Run on the Docker host, as root:  sudo bash a9_prepare_fixture.sh v1|v2
#
# Safety: this script creates and deletes a container, a named volume and a
# bind directory, and builds/pushes a mutable tag. It therefore refuses to do
# anything unless all of these hold:
#   1. A9_DISPOSABLE_HOST_CONFIRM is DELETE-ONLY-a9-fixture;
#   2. the host carries /etc/featherstack-a9-disposable with the marker token;
#   3. each existing directory it touches carries .featherstack-a9-fixture;
#   4. any existing a9-demo container / e2e-vol volume carries the fixture
#      Docker label (so it is ours, not an unrelated same-named resource);
#   5. v1 stamps a caller-supplied A9_FIXTURE_RUN label on the container, so
#      the Dart test can prove the panel API sees this exact fixture.
# An unmarked host, directory, container or volume is left untouched and the
# script exits 3. The Dart acceptance test applies the same checks before it
# calls this script.
#
# v1 resets the container, the named volume and the bind directory, builds and
# pushes the v1 image under the mutable tag, starts the container with both
# mounts, and writes the probe files.
# v2 rebuilds and pushes the same mutable tag; the running container is left on
# v1 so the upgrade has a real image change to observe.
set -euo pipefail

phase="${1:?usage: a9_prepare_fixture.sh v1|v2}"
case "$phase" in v1|v2) ;; *) echo "unknown phase: $phase" >&2; exit 2 ;; esac

host_marker="${A9_HOST_MARKER_FILE:-/etc/featherstack-a9-disposable}"
build_dir="${A9_BUILD_DIR:-/srv/a9}"
data_dir="${A9_DATA_DIR:-/srv/e2e-data}"
volume="${A9_VOLUME:-e2e-vol}"
container="${A9_CONTAINER:-a9-demo}"
image="${A9_IMAGE:-127.0.0.1:5000/demo:latest}"

marker_token='featherstack-a9-disposable-v1'
marker_name='.featherstack-a9-fixture'
label_key='com.featherstack.a9.fixture'
run_label_key='com.featherstack.a9.fixture.run'
container_label='container'
volume_label='volume'
fixture_run="${A9_FIXTURE_RUN:-}"

refuse() {
  printf 'a9 fixture refusing: %s\n' "$*" >&2
  exit 3
}

read_marker() {
  local file="$1" what="$2" got
  [ -f "$file" ] || refuse "$what marker is missing at $file"
  got="$(tr -d '[:space:]' < "$file")"
  [ "$got" = "$marker_token" ] || refuse "$what marker at $file does not match"
}

ensure_fixture_dir() {
  local dir="$1" what="$2"
  [ -n "$dir" ] && [ "$dir" != "/" ] || refuse "$what path is not a dedicated directory: $dir"
  if [ -e "$dir" ]; then
    [ -d "$dir" ] || refuse "$what $dir is not a directory"
    read_marker "$dir/$marker_name" "$what"
  else
    mkdir -p "$dir"
    printf '%s\n' "$marker_token" > "$dir/$marker_name"
  fi
}

# 1. Explicit destructive opt-in, not a boolean that can be set by accident.
[ "${A9_DISPOSABLE_HOST_CONFIRM:-}" = 'DELETE-ONLY-a9-fixture' ] \
  || refuse "set A9_DISPOSABLE_HOST_CONFIRM=DELETE-ONLY-a9-fixture"

# 2. Host identity. No mkdir, rm or docker command runs before this passes.
read_marker "$host_marker" "disposable host"

# v1 creates the container, so it needs a per-run identity that the Dart test
# can match against the panel API before it sends an upgrade.
if [ "$phase" = v1 ]; then
  [ -n "$fixture_run" ] \
    || refuse "A9_FIXTURE_RUN is required for v1"
  case "$fixture_run" in
    *[!A-Za-z0-9._-]*) refuse "A9_FIXTURE_RUN contains unsafe characters: $fixture_run" ;;
  esac
  [ "${#fixture_run}" -le 64 ] \
    || refuse "A9_FIXTURE_RUN is longer than 64 characters"
fi

# 3. Directories must be ours before anything is written or removed.
ensure_fixture_dir "$build_dir" "fixture build directory"

if [ "$phase" = v1 ]; then
  ensure_fixture_dir "$data_dir" "fixture data directory"

  # 4. Never replace a same-named container or volume that is not ours. If the
  #    daemon cannot be queried, "absent" is unknown, so refuse rather than
  #    delete bind data on an unverified host.
  docker info >/dev/null 2>&1 \
    || refuse "docker daemon is unavailable; cannot verify fixture resource ownership"
  if docker inspect "$container" >/dev/null 2>&1; then
    owner="$(docker inspect -f "{{ index .Config.Labels \"$label_key\" }}" "$container" 2>/dev/null || true)"
    [ "$owner" = "$container_label" ] \
      || refuse "container $container exists without $label_key=$container_label"
  fi
  if docker volume inspect "$volume" >/dev/null 2>&1; then
    owner="$(docker volume inspect -f "{{ index .Labels \"$label_key\" }}" "$volume" 2>/dev/null || true)"
    [ "$owner" = "$volume_label" ] \
      || refuse "volume $volume exists without $label_key=$volume_label"
  fi

  docker rm -f "$container" >/dev/null 2>&1 || true
  docker volume rm "$volume" >/dev/null 2>&1 || true
  rm -rf "$data_dir"
  mkdir -p "$data_dir"
  printf '%s\n' "$marker_token" > "$data_dir/$marker_name"
fi

printf 'FROM alpine:3.19\nRUN echo %s > /version.txt\nCMD ["sleep","infinity"]\n' "$phase" \
  > "$build_dir/Dockerfile"
docker build -t "$image" "$build_dir" >/dev/null
docker push "$image" >/dev/null

if [ "$phase" = v1 ]; then
  docker volume create --label "$label_key=$volume_label" "$volume" >/dev/null
  docker run -d --name "$container" --restart unless-stopped \
    --label "$label_key=$container_label" \
    --label "$run_label_key=$fixture_run" \
    -v "$data_dir":/data -v "$volume":/vol "$image" >/dev/null
  printf 'probe-bind-1\n' > "$data_dir/probe.txt"
  docker exec "$container" sh -c 'printf "probe-vol-1\n" > /vol/probe.txt'
fi

echo "fixture: $phase ready"
