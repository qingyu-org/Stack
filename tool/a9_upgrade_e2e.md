# A9 disposable-Docker acceptance run

`a9_upgrade_e2e_test.dart` drives the app's real `ContainerApi` /
`LogApi` (same `DioClient`, auth interceptor and envelope parsing as the app)
against a disposable 1Panel v2 node whose Docker daemon holds a live
container. It verifies the mandatory A9 behaviour that mocks cannot:

1. a mutable tag is force-pulled and the container is recreated on the new
   image ID;
2. bind mounts, named volumes and probe files survive the upgrade;
3. a pull of a missing tag fails the task, records the daemon error, and
   leaves the running container untouched.

## Environment

- Debian 12 genericcloud VM under QEMU/WHPX, Docker 20.10.24, SSH on
  `127.0.0.1:2222` (user `e2e`, passwordless sudo).
- 1Panel v2.5.1 in Docker (host network, panel port 10086, entrance `e2e`):
  `moelin/1panel:v2` with `/var/run/docker.sock:/var/run/docker.sock` and a
  persistent `/opt:/opt`, env `PORT=10086`, `ENTRANCE=e2e`,
  `USERNAME=admin`, `PASSWORD=<disposable>`.
- `registry:2` container on `127.0.0.1:5000` as the mutable-tag source.
- An API key created at Settings -> API Key with "Any IP" and no expiry.

## Fixture

```sh
# v1, pushed under a mutable tag, then run with a bind mount and a volume
printf 'FROM alpine:3.19\nRUN echo v1 > /version.txt\nCMD ["sleep","infinity"]\n' > /srv/a9/Dockerfile
docker build -t 127.0.0.1:5000/demo:latest /srv/a9
docker push 127.0.0.1:5000/demo:latest
docker run -d --name a9-demo --restart unless-stopped \
  -v /srv/e2e-data:/data -v e2e-vol:/vol 127.0.0.1:5000/demo:latest
echo probe-bind-1 > /srv/e2e-data/probe.txt
docker exec a9-demo sh -c 'echo probe-vol-1 > /vol/probe.txt'

# v2 overwrites the same tag; the running container stays on v1
printf 'FROM alpine:3.19\nRUN echo v2 > /version.txt\nCMD ["sleep","infinity"]\n' > /srv/a9/Dockerfile
docker build -t 127.0.0.1:5000/demo:latest /srv/a9
docker push 127.0.0.1:5000/demo:latest
```

## Run

```sh
A9_BASE_URL=http://127.0.0.1:10086 \
A9_API_KEY=<disposable api key> \
flutter test tool/a9_upgrade_e2e_test.dart -r expanded
```

The test prints the 1Panel info payload before and after each task, every
task-log poll, and asserts `Success` for the real upgrade and a non-`Success`
status with a non-empty `errorMsg` for the missing-tag upgrade.

## Expected evidence

- upgrade task: `Success`, log lines `开始拉取容器镜像 ... 成功`,
  `创建替换容器 ... 成功`, `删除原容器 ... 成功`;
- `docker inspect a9-demo`: new container id, `.Image` equals the freshly
  pushed image id, both mounts and `unless-stopped` unchanged,
  label `io.1panel.upgrade.original-id` = old container id,
  `/version.txt` = `v2`, both probe files still readable;
- failed pull: `status: Failed`, `errorMsg: pull image ... manifest unknown`,
  container still `running` on the v2 image.
