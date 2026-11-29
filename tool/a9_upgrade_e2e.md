# A9 disposable-Docker acceptance run

`a9_upgrade_e2e_test.dart` drives the app's real `ContainerApi` / `LogApi`
(same `DioClient`, auth interceptor and envelope parsing as the app) against a
disposable 1Panel v2 node whose Docker daemon holds a live container. It
prepares its own fixture, then asserts the host-side outcome with fail-able
checks instead of only printing it:

1. a mutable tag is force-pulled and the running image / container ID change to
   the freshly pushed image;
2. bind mount, named volume, command, restart policy and probe data survive the
   upgrade, and the task log records the pull, replacement, completion and
   `[TASK-END]`;
3. a missing tag makes the task `Failed` with the daemon reason, and leaves the
   upgraded container's ID, state, image, mounts, restart policy and probe data
   unchanged, with no half-created container left behind;
4. a real registry outage (the registry container is stopped, so the pull gets
   `connection refused`) fails the task the same way, with the error and task
   log recorded, and the running container and its data untouched; the
   registry is restarted before the run ends.

Every check is recorded in `tool/a9_evidence/a9_run.json`; the test fails if
any check fails (`expect(failures, isEmpty)`).

## Environment

- Debian 12 genericcloud VM under QEMU/WHPX, Docker 20.10.24, SSH on
  `127.0.0.1:2222` (user `e2e`, passwordless sudo).
- 1Panel v2.5.1 in Docker (host network, panel port 10086, entrance `e2e`):
  `moelin/1panel:v2` with `/var/run/docker.sock:/var/run/docker.sock` and a
  persistent `/opt:/opt`, env `PORT=10086`, `ENTRANCE=e2e`,
  `USERNAME=admin`, `PASSWORD=<disposable>`.
- `registry:2` container on `127.0.0.1:5000` as the mutable-tag source. It must
  carry the fixture ownership label, because the outage scenario stops it:
  `docker run -d --name registry --restart unless-stopped
  --label com.featherstack.a9.fixture=registry
  -p 127.0.0.1:5000:5000 registry:2`.
- An API key created at Settings -> API Key with "Any IP" and no expiry.
- The API base URL is the panel address **without** the entrance:
  `http://127.0.0.1:10086`.

### Disposable-host marker

The run deletes a container, a named volume and bind data, so the host must be
marked explicitly. Create this file once on the disposable VM, with exactly the
token below and no other content:

```sh
printf '%s\n' 'featherstack-a9-disposable-v1' | sudo tee /etc/featherstack-a9-disposable >/dev/null
sudo chmod 600 /etc/featherstack-a9-disposable
```

Do not create this file on a host that holds anything you want to keep. The
Dart test and `a9_prepare_fixture.sh` both refuse to modify a host whose marker
is missing or has different content. `A9_HOST_MARKER_FILE` overrides the path
for a test environment; the default is the fixed path above.

## Run

The test creates the fixture through `a9_prepare_fixture.sh`, but every run
requires the explicit destructive opt-in. Without it the test exits before any
SSH write or Docker command:

```sh
A9_DISPOSABLE_HOST_CONFIRM=DELETE-ONLY-a9-fixture \
A9_BASE_URL=http://127.0.0.1:10086 \
A9_SSH_TARGET=e2e@127.0.0.1 \
A9_SSH_PORT=2222 \
A9_API_KEY=<disposable api key> \
flutter test tool/a9_upgrade_e2e_test.dart -r expanded
```

Optional: `A9_SSH_BIN` overrides the ssh executable (Windows defaults to
`C:\Windows\System32\OpenSSH\ssh.exe`, because Git's ssh deadlocks on larger
stdout under `flutter_tester`), and `A9_EVIDENCE` overrides the evidence path.

`a9_prepare_fixture.sh v1` removes the fixture container, named volume and bind
directory, then builds and pushes the v1 image under the mutable tag and starts
the container with both mounts and the probe files. `v2` rebuilds and pushes
the same tag while the container keeps running v1, so the upgrade has a real
image change to observe.

### Ownership checks before any modification

The fixture only deletes what it can prove it owns:

- the host marker above must exist with the exact token;
- `/srv/a9` and `/srv/e2e-data` must either not exist or contain
  `.featherstack-a9-fixture` with the same token;
- an existing `a9-demo` container or `e2e-vol` volume must carry
  `com.featherstack.a9.fixture=container` / `=volume`;
- v1 requires `A9_FIXTURE_RUN` and stamps it as
  `com.featherstack.a9.fixture.run=<run>` on the container;
- the `registry` container must carry `com.featherstack.a9.fixture=registry`
  before the outage scenario stops it.

An existing unmarked directory, container or volume causes exit code 3 and is
left untouched. The fixture never falls back to deleting a same-named resource.
The Dart run checks the host marker and registry label before its first fixture
call, checks the registry label again before stopping it, and its `finally`
only restarts the registry when that ownership check passed.

### Panel API must be the SSH host

`A9_BASE_URL`/`A9_API_KEY` and `A9_SSH_TARGET` are independent settings. A
valid SSH host marker says nothing about which panel the API points at, so a
same-named `a9-demo` on another host must not be upgraded.

After creating the fixture over SSH and before any `upgradeContainer` call, the
run reads `getContainerInfo('a9-demo')` and requires all of these to match the
SSH `docker inspect` result:

- the static fixture label and the per-run
  `com.featherstack.a9.fixture.run=<run>` label;
- the container name, image reference and restart policy;
- the container hostname (when the API reports one);
- every mount type, destination and source, including the bind source
  `/srv/e2e-data` and the named volume `e2e-vol`.

On any mismatch the run throws `A9SafetyRefusal` before `host.fixture(['v2'])`
or `upgradeContainer`, so no upgrade request reaches the API target. The test
currently cannot verify this against a second panel because no A9 host is
available; `requireA9ApiMatchesFixture` has unit tests for the refusal paths.

The acceptance run cannot be performed in this repository's normal test
environment (no Docker/Podman/WSL or A9 host). `test/a9_safety_test.dart` covers
the refusal path in unit tests and by invoking the real shell script with a
temporary unmarked/missing host marker; those tests do not need Docker.

## Asserted evidence

- **API target identity**: before the v2 push or any upgrade, the panel's
  `ContainerInfoDto` must match the SSH fixture on name, labels (including the
  per-run label), image, restart policy, hostname when present, mount count,
  mount types, destinations and sources. A mismatch aborts the run.
- **upgrade task**: status exactly `Success`, empty `errorMsg`, typed
  `TaskLogDto` status `Success`; log contains `拉取容器镜像 <tag> 成功`,
  `创建替换容器 a9-demo 成功`, `升级容器 a9-demo 成功`, `[TASK-END]`.
- **host after upgrade**: container ID changed; `.State.Running` true and
  `.State.Status` `running`; `.Image` equals the image ID the mutable tag
  points at after the v2 push (and differs from the pre-upgrade ID);
  `/version.txt` is `v2`; command `["sleep","infinity"]` and `unless-stopped`
  unchanged; label `io.1panel.upgrade.original-id` equals the old container
  ID; bind and volume probe files still read `probe-bind-1` / `probe-vol-1`.
- **mount semantics**: the fixture must inspect as exactly one bind mount
  (`/srv/e2e-data -> /data`, `RW=true`, `Propagation=rprivate`, empty mode) and
  one named volume (`e2e-vol -> /vol`, `Driver=local`, `RW=true`), compared
  field by field including `Type/Name/Source/Destination/Driver/Mode/RW/
  Propagation`; the same full comparison is repeated after the upgrade and
  after each failed pull. After the upgrade both mounts must accept a fresh
  write from inside the container (`/data/write-probe.txt` =
  `writable-bind`, `/vol/write-probe.txt` = `writable-vol`).
- **missing tag**: status exactly `Failed`; `errorMsg` names the requested
  image and contains `manifest unknown`; typed status `Failed` with the same
  error; failed log records the pull failure and `[TASK-END]`; container ID,
  running state, image, mounts, restart policy, `/version.txt` and all four
  probe files unchanged.
- **registry outage**: the registry container is stopped, then the same
  upgrade is submitted for the existing tag with `forcePull: true`. Status is
  exactly `Failed`; `errorMsg` names the image and contains
  `connection refused`; the raw and typed task logs record the failure and
  `[TASK-END]`; container ID, running state, image, mounts, restart policy,
  version and all probe files stay unchanged. The registry is restarted and
  asserted running before the run ends. `docker ps -a --filter name=a9-` lists
  exactly one container.

## Evidence artifact

The run writes `tool/a9_evidence/a9_run.json` with the host info and Docker
root, full `docker inspect` before/after/both failures, all three task records
(raw + typed), all three task logs, the registry restart state, every check
with expected/actual, and the failure list. The committed copy is from the
safety-guarded rerun before the cross-endpoint target guard (70 checks); it is
kept as historical evidence and a rerun overwrites it with the current checks.
