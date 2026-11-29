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
   unchanged, with no half-created container left behind.

Every check is recorded in `tool/a9_evidence/a9_run.json`; the test fails if
any check fails (`expect(failures, isEmpty)`).

## Environment

- Debian 12 genericcloud VM under QEMU/WHPX, Docker 20.10.24, SSH on
  `127.0.0.1:2222` (user `e2e`, passwordless sudo).
- 1Panel v2.5.1 in Docker (host network, panel port 10086, entrance `e2e`):
  `moelin/1panel:v2` with `/var/run/docker.sock:/var/run/docker.sock` and a
  persistent `/opt:/opt`, env `PORT=10086`, `ENTRANCE=e2e`,
  `USERNAME=admin`, `PASSWORD=<disposable>`.
- `registry:2` container on `127.0.0.1:5000` as the mutable-tag source.
- An API key created at Settings -> API Key with "Any IP" and no expiry.
- The API base URL is the panel address **without** the entrance:
  `http://127.0.0.1:10086`.

## Run

The test resets the fixture itself through `a9_prepare_fixture.sh`, so a fresh
disposable host needs no manual preparation:

```sh
A9_BASE_URL=http://127.0.0.1:10086 \
A9_SSH_TARGET=e2e@127.0.0.1 \
A9_SSH_PORT=2222 \
A9_API_KEY=<disposable api key> \
flutter test tool/a9_upgrade_e2e_test.dart -r expanded
```

Optional: `A9_SSH_BIN` overrides the ssh executable (Windows defaults to
`C:\Windows\System32\OpenSSH\ssh.exe`, because Git's ssh deadlocks on larger
stdout under `flutter_tester`), and `A9_EVIDENCE` overrides the evidence path.

`a9_prepare_fixture.sh v1` removes the container, named volume and bind
directory, then builds and pushes the v1 image under the mutable tag and
starts the container with both mounts and the probe files. `v2` rebuilds and
pushes the same tag while the container keeps running v1, so the upgrade has a
real image change to observe.

## Asserted evidence

- **upgrade task**: status exactly `Success`, empty `errorMsg`, typed
  `TaskLogDto` status `Success`; log contains `拉取容器镜像 <tag> 成功`,
  `创建替换容器 a9-demo 成功`, `升级容器 a9-demo 成功`, `[TASK-END]`.
- **host after upgrade**: container ID changed; `.State.Running` true and
  `.State.Status` `running`; `.Image` equals the image ID the mutable tag
  points at after the v2 push (and differs from the pre-upgrade ID);
  `/version.txt` is `v2`; mounts (bind `/srv/e2e-data -> /data`, volume
  `e2e-vol -> /vol`), command `["sleep","infinity"]` and `unless-stopped`
  unchanged; label `io.1panel.upgrade.original-id` equals the old container
  ID; bind and volume probe files still read `probe-bind-1` / `probe-vol-1`.
- **failed pull**: status exactly `Failed`; `errorMsg` names the requested
  image and contains `manifest unknown`; typed status `Failed` with the same
  error; failed log records the pull failure and `[TASK-END]`; container ID,
  running state, image, mounts, restart policy, `/version.txt` and both probes
  unchanged; `docker ps -a --filter name=a9-` lists exactly one container.

## Evidence artifact

The run writes `tool/a9_evidence/a9_run.json` with the host info, full
`docker inspect` before/after, both task records (raw + typed), both task logs,
every check with expected/actual, and the failure list. The committed copy is
from a run on the disposable VM; rerunning overwrites it.
