// A9 acceptance run: drives the app's ContainerApi / LogApi against a
// disposable 1Panel + Docker host, and asserts the host-side outcome instead
// of only printing it. Not part of the normal suite; run explicitly, see
// tool/a9_upgrade_e2e.md.
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:featherstack/core/network/dio_client.dart';
import 'package:featherstack/data/api/container_api.dart';
import 'package:featherstack/data/api/log_api.dart';
import 'package:featherstack/data/dto/container/container_info_dto.dart';

import 'a9_safety.dart';

const _tag = '127.0.0.1:5000/demo:latest';
const _missingTag = '127.0.0.1:5000/demo:missing-a9-tag';
const _container = 'a9-demo';
const _panelContainer = '1panel-v2';

/// Runs commands on the Docker host over SSH. The fixture script is piped to
/// `bash -s`, so no quoting of multi-line shell is needed.
class _Host {
  _Host({
    required this.executable,
    required this.target,
    required this.port,
    required this.script,
    required this.markerPath,
    required this.fixtureRun,
  });

  final String executable;
  final String target;
  final String port;
  final String script;
  final String markerPath;
  final String fixtureRun;

  Future<ProcessResult> _ssh(List<String> command, {String? stdinText}) async {
    final process = await Process.start(executable, [
      '-o',
      'BatchMode=yes',
      '-o',
      'StrictHostKeyChecking=no',
      '-o',
      'LogLevel=ERROR',
      '-p',
      port,
      target,
      ...command,
    ]);
    if (stdinText != null) process.stdin.write(stdinText);
    await process.stdin.close();
    final out = await process.stdout.transform(utf8.decoder).join();
    final err = await process.stderr.transform(utf8.decoder).join();
    final code = await process.exitCode;
    if (code != 0) {
      throw StateError('ssh ${command.join(' ')} failed ($code): $err\n$out');
    }
    return ProcessResult(process.pid, code, out, err);
  }

  Future<String> fixture(List<String> phases) async {
    final result = await _ssh([
      'sudo',
      'env',
      '$a9DisposableOptInKey=$a9DisposableOptInValue',
      'A9_HOST_MARKER_FILE=$markerPath',
      'A9_FIXTURE_RUN=$fixtureRun',
      'bash',
      '-s',
      '--',
      ...phases,
    ], stdinText: script);
    return result.stdout.toString().trim();
  }

  Future<String> docker(List<String> args) async {
    final result = await _ssh(['sudo', 'docker', ...args]);
    return result.stdout.toString();
  }

  Future<Map<String, dynamic>> inspect(String name) async {
    final raw = await docker(['inspect', name]);
    final list = jsonDecode(raw) as List<dynamic>;
    return (list.first as Map).cast<String, dynamic>();
  }

  Future<Map<String, dynamic>> volumeInspect(String name) async {
    final raw = await docker(['volume', 'inspect', name]);
    final list = jsonDecode(raw) as List<dynamic>;
    return (list.first as Map).cast<String, dynamic>();
  }

  Future<String> imageId(String image) async =>
      (await docker(['image', 'inspect', image, '--format', '{{.Id}}'])).trim();

  Future<String> exec(String container, List<String> args) async =>
      (await docker(['exec', container, ...args])).trim();

  Future<String> readFile(String path) async =>
      (await _ssh(['sudo', 'cat', path])).stdout.toString().trim();
}

String _id(Map<String, dynamic> inspect) => (inspect['Id'] ?? '').toString();
String _image(Map<String, dynamic> inspect) =>
    (inspect['Image'] ?? '').toString();
String _state(Map<String, dynamic> inspect) =>
    ((inspect['State'] as Map?)?['Status'] ?? '').toString();
bool _running(Map<String, dynamic> inspect) =>
    (inspect['State'] as Map?)?['Running'] == true;
String _restart(Map<String, dynamic> inspect) =>
    (((inspect['HostConfig'] as Map?)?['RestartPolicy'] as Map?)?['Name'] ?? '')
        .toString();
List<String> _command(Map<String, dynamic> inspect) =>
    (((inspect['Config'] as Map?)?['Cmd'] as List?) ?? const [])
        .map((e) => e.toString())
        .toList();

String? _label(Map<String, dynamic> inspect, String key) {
  final labels = (inspect['Config'] as Map?)?['Labels'];
  return labels is Map ? labels[key]?.toString() : null;
}

String? _volumeLabel(Map<String, dynamic> inspect, String key) {
  final labels = inspect['Labels'];
  return labels is Map ? labels[key]?.toString() : null;
}

String _name(Map<String, dynamic> inspect) {
  final name = (inspect['Name'] ?? '').toString();
  return name.startsWith('/') ? name.substring(1) : name;
}

String _hostname(Map<String, dynamic> inspect) =>
    ((inspect['Config'] as Map?)?['Hostname'] ?? '').toString();

String _configImage(Map<String, dynamic> inspect) =>
    ((inspect['Config'] as Map?)?['Image'] ?? '').toString();

List<String> _labels(Map<String, dynamic> inspect) {
  final labels = (inspect['Config'] as Map?)?['Labels'];
  if (labels is! Map) return const [];
  return labels.entries.map((entry) => '${entry.key}=${entry.value}').toList();
}

A9ContainerIdentity _fixtureIdentity(Map<String, dynamic> inspect) {
  return A9ContainerIdentity(
    name: _name(inspect),
    hostname: _hostname(inspect),
    image: _configImage(inspect),
    restartPolicy: _restart(inspect),
    labels: _labels(inspect),
    mounts: _mounts(inspect)
        .map(
          (mount) => A9MountIdentity(
            type: mount['Type']!,
            name: mount['Name']!,
            source: mount['Source']!,
            destination: mount['Destination']!,
          ),
        )
        .toList(),
  );
}

A9ContainerIdentity _apiIdentity(ContainerInfoDto info) {
  return A9ContainerIdentity(
    name: info.name,
    hostname: info.hostname,
    image: info.image,
    restartPolicy: info.restartPolicy,
    labels: info.labels,
    mounts: info.volumes
        .map(
          (volume) => A9MountIdentity(
            type: volume.type,
            source: volume.sourceDir,
            destination: volume.containerDir,
          ),
        )
        .toList(),
  );
}

/// Mounts with the full set of fields that decide what the container sees and
/// how it may write, sorted by destination so lists compare directly.
List<Map<String, String>> _mounts(Map<String, dynamic> inspect) {
  final list = (inspect['Mounts'] as List?) ?? const [];
  final mounts = list.whereType<Map>().map((m) {
    return <String, String>{
      'Type': (m['Type'] ?? '').toString(),
      'Name': (m['Name'] ?? '').toString(),
      'Source': (m['Source'] ?? '').toString(),
      'Destination': (m['Destination'] ?? '').toString(),
      'Driver': (m['Driver'] ?? '').toString(),
      'Mode': (m['Mode'] ?? '').toString(),
      'RW': (m['RW'] == true).toString(),
      'Propagation': (m['Propagation'] ?? '').toString(),
    };
  }).toList();
  mounts.sort((a, b) => a['Destination']!.compareTo(b['Destination']!));
  return mounts;
}

/// The fixture must come up with exactly one bind mount and one named volume,
/// with the expected write mode and propagation.
List<Map<String, String>> _expectedFixtureMounts(String dockerRoot) => [
  {
    'Type': 'bind',
    'Name': '',
    'Source': '/srv/e2e-data',
    'Destination': '/data',
    'Driver': '',
    'Mode': '',
    'RW': 'true',
    'Propagation': 'rprivate',
  },
  {
    'Type': 'volume',
    'Name': 'e2e-vol',
    'Source': '$dockerRoot/volumes/e2e-vol/_data',
    'Destination': '/vol',
    'Driver': 'local',
    'Mode': 'z',
    'RW': 'true',
    'Propagation': '',
  },
];

Future<Map<String, dynamic>> _task(DioClient client, String taskID) async {
  final resp = await client.post<Map<String, dynamic>>(
    '/api/v2/logs/tasks/search',
    data: {'page': 1, 'pageSize': 10, 'taskID': taskID},
  );
  final data = resp.data?['data'];
  final items = (data is Map ? data['items'] : null) as List? ?? const [];
  return items.isEmpty
      ? <String, dynamic>{}
      : items.first as Map<String, dynamic>;
}

String _terminal(Map<String, dynamic> task) =>
    (task['status'] ?? '').toString();

Future<Map<String, dynamic>> _waitForTask(
  DioClient client,
  String label,
  String taskID,
) async {
  var task = <String, dynamic>{};
  for (var i = 0; i < 90; i++) {
    await Future<void>.delayed(const Duration(seconds: 2));
    task = await _task(client, taskID);
    stdout.writeln('A9 $label poll $i: ${jsonEncode(task)}');
    if (task.isNotEmpty && _terminal(task) != 'Executing') break;
  }
  return task;
}

String _sshExecutable(String? override) {
  if (override != null && override.isNotEmpty) return override;
  // Git's ssh deadlocks on larger stdout in flutter_tester on Windows;
  // Windows OpenSSH does not. Everywhere else 'ssh' from PATH is fine.
  const windowsOpenSsh = r'C:\Windows\System32\OpenSSH\ssh.exe';
  if (Platform.isWindows && File(windowsOpenSsh).existsSync()) {
    return windowsOpenSsh;
  }
  return 'ssh';
}

/// Refuses to touch a host whose disposable marker is absent or wrong.
Future<void> _requireA9HostMarker(_Host host) async {
  String content;
  try {
    content = await host.readFile(host.markerPath);
  } catch (e) {
    throw A9SafetyRefusal(
      'refusing to modify A9 host: marker ${host.markerPath} is missing or '
      'unreadable ($e)',
    );
  }
  requireA9Marker(content, what: 'A9 host marker ${host.markerPath}');
}

/// The registry is stopped for the outage scenario, so it must be ours.
Future<void> _requireA9RegistryOwnership(_Host host) async {
  Map<String, dynamic> registry;
  try {
    registry = await host.inspect('registry');
  } catch (e) {
    throw A9SafetyRefusal(
      'refusing to stop the registry container: it is missing or unreadable '
      '($e)',
    );
  }
  requireA9RegistryOwnership(_label(registry, a9FixtureLabelKey));
}

void main() {
  setUpAll(() => HttpOverrides.global = null);

  test('A9 force-pull upgrades the image and keeps data; missing tag and '
      'unreachable registry change nothing', () async {
    final env = Platform.environment;
    requireA9DisposableOptIn(env);
    final apiKey = env['A9_API_KEY'];
    if (apiKey == null || apiKey.isEmpty) {
      fail('A9_API_KEY is required');
    }
    final markerPath = env['A9_HOST_MARKER_FILE'] ?? a9HostMarkerDefaultPath;
    final fixtureRun =
        'a9-${DateTime.now().microsecondsSinceEpoch}-'
        '${Random.secure().nextInt(0x100000000).toRadixString(16)}';
    final scriptFile = File('tool/a9_prepare_fixture.sh');
    if (!scriptFile.existsSync()) {
      fail('run from the repository root: ${scriptFile.path} is missing');
    }
    final host = _Host(
      executable: _sshExecutable(env['A9_SSH_BIN']),
      target: env['A9_SSH_TARGET'] ?? 'e2e@127.0.0.1',
      port: env['A9_SSH_PORT'] ?? '2222',
      script: scriptFile.readAsStringSync(),
      markerPath: markerPath,
      fixtureRun: fixtureRun,
    );
    final client = DioClient(
      baseUrl: env['A9_BASE_URL'] ?? 'http://127.0.0.1:10086',
      apiKey: apiKey,
      userAgent: 'FeatherStack/1.3.0-a9-e2e',
      requestTimeout: const Duration(seconds: 120),
    );
    final api = ContainerApi(client);
    final logApi = LogApi(client);

    final checks = <Map<String, dynamic>>[];
    final failures = <String>[];
    void check(String name, Object? actual, Object? expected) {
      final ok = jsonEncode(actual) == jsonEncode(expected);
      checks.add({
        'name': name,
        'ok': ok,
        'expected': expected,
        'actual': actual,
      });
      if (!ok) {
        failures.add(
          '$name: expected ${jsonEncode(expected)}, '
          'got ${jsonEncode(actual)}',
        );
      }
      stdout.writeln(
        'A9 check ${ok ? 'PASS' : 'FAIL'} $name '
        '(expected ${jsonEncode(expected)}, got ${jsonEncode(actual)})',
      );
    }

    final evidence = <String, dynamic>{
      'startedAt': DateTime.now().toUtc().toIso8601String(),
      'endpoint': client.raw.options.baseUrl,
      'ssh': '${host.target}:${host.port}',
      'tag': _tag,
      'failedTag': _missingTag,
      'fixtureRun': fixtureRun,
      'checks': checks,
      'failures': failures,
    };

    Future<void> checkContainerUnchanged(
      String scenario,
      Map<String, dynamic> reference,
      String evidenceKey,
    ) async {
      final current = await host.inspect(_container);
      evidence[evidenceKey] = current;
      check(
        '$scenario left the container id unchanged',
        _id(current),
        _id(reference),
      );
      check('$scenario left the container running', _running(current), true);
      check(
        '$scenario left the image unchanged',
        _image(current),
        _image(reference),
      );
      check(
        '$scenario left the mounts unchanged',
        _mounts(current),
        _mounts(reference),
      );
      check(
        '$scenario left the restart policy unchanged',
        _restart(current),
        _restart(reference),
      );
      check(
        '$scenario left the version unchanged',
        await host.exec(_container, ['cat', '/version.txt']),
        'v2',
      );
      check(
        '$scenario left the bind probe unchanged',
        await host.readFile('/srv/e2e-data/probe.txt'),
        'probe-bind-1',
      );
      check(
        '$scenario left the volume probe unchanged',
        await host.exec(_container, ['cat', '/vol/probe.txt']),
        'probe-vol-1',
      );
      check(
        '$scenario left the bind write probe unchanged',
        await host.readFile('/srv/e2e-data/write-probe.txt'),
        'writable-bind',
      );
      check(
        '$scenario left the volume write probe unchanged',
        await host.exec(_container, ['cat', '/vol/write-probe.txt']),
        'writable-vol',
      );
    }

    Object? error;
    var registryVerified = false;
    try {
      await _requireA9HostMarker(host);
      // Read-only, and early: a run against an unmarked registry must refuse
      // before it creates or replaces any fixture resource.
      await _requireA9RegistryOwnership(host);
      evidence['host'] = {
        'hostname': await host.readFile('/etc/hostname'),
        'kernel': (await host.readFile('/proc/sys/kernel/osrelease')),
        'docker': (await host.docker([
          'version',
          '--format',
          '{{.Server.Version}}',
        ])).trim(),
      };
      stdout.writeln('A9 host: ${jsonEncode(evidence['host'])}');
      final dockerRoot = (await host.docker([
        'info',
        '--format',
        '{{.DockerRootDir}}',
      ])).trim();
      evidence['dockerRoot'] = dockerRoot;

      stdout.writeln('A9 fixture v1');
      await host.fixture(['v1']);
      final before = await host.inspect(_container);
      final beforeTagImage = await host.imageId(_tag);
      evidence['before'] = before;
      evidence['beforeTagImage'] = beforeTagImage;

      final infoBefore = await api.getContainerInfo(_container);
      evidence['apiBefore'] = {
        'name': infoBefore.name,
        'hostname': infoBefore.hostname,
        'image': infoBefore.image,
        'labels': infoBefore.labels,
        'restartPolicy': infoBefore.restartPolicy,
        'volumes': infoBefore.volumes
            .map(
              (volume) => {
                'type': volume.type,
                'sourceDir': volume.sourceDir,
                'containerDir': volume.containerDir,
              },
            )
            .toList(),
      };
      stdout.writeln('A9 typed before: ${evidence['apiBefore']}');

      // A9_BASE_URL/API key and A9_SSH_TARGET are independent settings. If the
      // panel points at another Docker host, this must fail before any upgrade
      // write. The per-run label is unique to this invocation.
      requireA9ApiMatchesFixture(
        api: _apiIdentity(infoBefore),
        fixture: _fixtureIdentity(before),
        fixtureRun: fixtureRun,
      );
      check('panel API sees this SSH fixture', true, true);

      check('fixture container is running', _running(before), true);
      check(
        'fixture container carries the ownership label',
        _label(before, a9FixtureLabelKey),
        a9ContainerLabelValue,
      );
      check(
        'fixture container carries the run label',
        _label(before, a9FixtureRunLabelKey),
        fixtureRun,
      );
      final fixtureVolume = await host.volumeInspect('e2e-vol');
      check(
        'fixture volume carries the ownership label',
        _volumeLabel(fixtureVolume, a9FixtureLabelKey),
        a9VolumeLabelValue,
      );
      check('fixture runs v1', _image(before), beforeTagImage);
      check(
        'fixture version file',
        await host.exec(_container, ['cat', '/version.txt']),
        'v1',
      );
      check(
        'fixture bind probe',
        await host.readFile('/srv/e2e-data/probe.txt'),
        'probe-bind-1',
      );
      check(
        'fixture volume probe',
        await host.exec(_container, ['cat', '/vol/probe.txt']),
        'probe-vol-1',
      );
      check('fixture restart policy', _restart(before), 'unless-stopped');
      check('fixture command', _command(before), ['sleep', 'infinity']);
      check(
        'fixture mounts are exactly the expected bind and named volume',
        _mounts(before),
        _expectedFixtureMounts(dockerRoot),
      );

      // Move the mutable tag to v2; the running container stays on v1.
      stdout.writeln('A9 fixture v2');
      await host.fixture(['v2']);
      final driftedTagImage = await host.imageId(_tag);
      evidence['driftedTagImage'] = driftedTagImage;
      check(
        'mutable tag now points at a new image',
        driftedTagImage != beforeTagImage,
        true,
      );

      final upgradeID = 'a9-upgrade-${DateTime.now().millisecondsSinceEpoch}';
      await api.upgradeContainer(
        taskID: upgradeID,
        names: [_container],
        image: _tag,
        forcePull: true,
      );
      stdout.writeln('A9 upgrade submitted: $upgradeID');
      final upgradeTask = await _waitForTask(client, 'upgrade', upgradeID);
      evidence['upgradeTaskId'] = upgradeID;
      evidence['upgradeTask'] = upgradeTask;

      final typedUpgrade = await logApi.searchTaskLogs(taskID: upgradeID);
      evidence['typedUpgrade'] = {
        'name': typedUpgrade.items.first.name,
        'status': typedUpgrade.items.first.status,
        'error': typedUpgrade.items.first.errorMsg,
      };

      check('upgrade task terminal status', _terminal(upgradeTask), 'Success');
      check(
        'upgrade task error is empty',
        (upgradeTask['errorMsg'] ?? '').toString(),
        '',
      );
      check('typed task status', typedUpgrade.items.first.status, 'Success');

      final after = await host.inspect(_container);
      evidence['after'] = after;
      check('container was recreated', _id(after) != _id(before), true);
      check('container is running', _running(after), true);
      check('container state is running', _state(after), 'running');
      check(
        'running image is the newly pulled tag',
        _image(after),
        driftedTagImage,
      );
      check('running image changed', _image(after) != _image(before), true);
      check(
        'version file is v2',
        await host.exec(_container, ['cat', '/version.txt']),
        'v2',
      );
      check('bind mount preserved', _mounts(after), _mounts(before));
      check('restart policy preserved', _restart(after), _restart(before));
      check(
        'restart policy is unless-stopped',
        _restart(after),
        'unless-stopped',
      );
      check('command preserved', _command(after), _command(before));
      check(
        'upgrade preserves the fixture ownership label',
        _label(after, a9FixtureLabelKey),
        a9ContainerLabelValue,
      );
      check(
        'upgrade preserves this run label',
        _label(after, a9FixtureRunLabelKey),
        fixtureRun,
      );
      check(
        'upgrade label points at the old container',
        _label(after, 'io.1panel.upgrade.original-id'),
        _id(before),
      );
      check(
        'bind probe preserved after upgrade',
        await host.readFile('/srv/e2e-data/probe.txt'),
        'probe-bind-1',
      );
      check(
        'volume probe preserved after upgrade',
        await host.exec(_container, ['cat', '/vol/probe.txt']),
        'probe-vol-1',
      );
      // Both mounts must still be writable (RW), not just present.
      await host.exec(_container, [
        'sh',
        '-c',
        r"'echo writable-bind > /data/write-probe.txt'",
      ]);
      check(
        'bind mount is writable after upgrade',
        await host.readFile('/srv/e2e-data/write-probe.txt'),
        'writable-bind',
      );
      await host.exec(_container, [
        'sh',
        '-c',
        r"'echo writable-vol > /vol/write-probe.txt'",
      ]);
      check(
        'named volume is writable after upgrade',
        await host.exec(_container, ['cat', '/vol/write-probe.txt']),
        'writable-vol',
      );

      final logFile = (upgradeTask['logFile'] ?? '').toString();
      check('upgrade task recorded a log file', logFile.isNotEmpty, true);
      final successLog = logFile.isEmpty
          ? ''
          : await host.exec(_panelContainer, ['cat', logFile]);
      evidence['successLog'] = successLog;
      check(
        'success log pulls the image',
        successLog.contains('拉取容器镜像 $_tag 成功'),
        true,
      );
      check(
        'success log creates the replacement container',
        successLog.contains('创建替换容器 $_container 成功'),
        true,
      );
      check(
        'success log completes the upgrade',
        successLog.contains('升级容器 $_container 成功'),
        true,
      );
      check('success log ends', successLog.contains('[TASK-END]'), true);

      // A missing tag must fail the task and leave the upgraded container
      // and its data exactly as they were.
      final failID = 'a9-failpull-${DateTime.now().millisecondsSinceEpoch}';
      await api.upgradeContainer(
        taskID: failID,
        names: [_container],
        image: _missingTag,
        forcePull: true,
      );
      stdout.writeln('A9 fail-pull submitted: $failID');
      final failTask = await _waitForTask(client, 'fail-pull', failID);
      evidence['failTaskId'] = failID;
      evidence['failTask'] = failTask;

      final typedFail = await logApi.searchTaskLogs(taskID: failID);
      evidence['typedFail'] = {
        'status': typedFail.items.first.status,
        'error': typedFail.items.first.errorMsg,
      };
      final failError = (failTask['errorMsg'] ?? '').toString();

      check('failed task terminal status', _terminal(failTask), 'Failed');
      check(
        'failed task names the requested image',
        failError.contains(_missingTag),
        true,
      );
      check(
        'failed task reports the daemon reason',
        failError.contains('manifest unknown'),
        true,
      );
      check('typed failed task status', typedFail.items.first.status, 'Failed');
      check(
        'typed failed task carries the error',
        typedFail.items.first.errorMsg.contains('manifest unknown'),
        true,
      );

      final failLogFile = (failTask['logFile'] ?? '').toString();
      final failLog = failLogFile.isEmpty
          ? ''
          : await host.exec(_panelContainer, ['cat', failLogFile]);
      evidence['failLog'] = failLog;
      check(
        'failed log records the pull failure',
        failLog.contains('拉取容器镜像 $_missingTag 失败'),
        true,
      );
      check('failed log ends', failLog.contains('[TASK-END]'), true);

      await checkContainerUnchanged('missing-tag', after, 'afterFail');

      // The registry is unreachable: a real outage, not a missing tag. The
      // task must fail the same way and the running container must keep its
      // id, image, mounts and data.
      await _requireA9RegistryOwnership(host);
      registryVerified = true;
      stdout.writeln('A9 stopping registry');
      await host.docker(['stop', 'registry']);
      final downID = 'a9-registrydown-${DateTime.now().millisecondsSinceEpoch}';
      await api.upgradeContainer(
        taskID: downID,
        names: [_container],
        image: _tag,
        forcePull: true,
      );
      stdout.writeln('A9 registry-down upgrade submitted: $downID');
      final downTask = await _waitForTask(client, 'registry-down', downID);
      evidence['registryDownTaskId'] = downID;
      evidence['registryDownTask'] = downTask;

      final typedDown = await logApi.searchTaskLogs(taskID: downID);
      evidence['typedRegistryDown'] = {
        'status': typedDown.items.first.status,
        'error': typedDown.items.first.errorMsg,
      };
      final downError = (downTask['errorMsg'] ?? '').toString();

      check(
        'registry-down task terminal status',
        _terminal(downTask),
        'Failed',
      );
      check(
        'registry-down error names the requested image',
        downError.contains(_tag),
        true,
      );
      check(
        'registry-down error reports connection refused',
        downError.contains('connection refused'),
        true,
      );
      check(
        'typed registry-down status',
        typedDown.items.first.status,
        'Failed',
      );
      check(
        'typed registry-down error reports connection refused',
        typedDown.items.first.errorMsg.contains('connection refused'),
        true,
      );

      final downLogFile = (downTask['logFile'] ?? '').toString();
      final downLog = downLogFile.isEmpty
          ? ''
          : await host.exec(_panelContainer, ['cat', downLogFile]);
      evidence['registryDownLog'] = downLog;
      check(
        'registry-down log records the pull failure',
        downLog.contains('拉取容器镜像 $_tag 失败'),
        true,
      );
      check('registry-down log ends', downLog.contains('[TASK-END]'), true);

      await checkContainerUnchanged(
        'registry-down',
        after,
        'registryDownAfter',
      );

      // Restore the registry so the host is left usable and reruns work.
      await host.docker(['start', 'registry']);
      await Future<void>.delayed(const Duration(seconds: 3));
      final registry = await host.inspect('registry');
      evidence['registryAfterRestart'] = {
        'id': _id(registry),
        'running': _running(registry),
        'state': _state(registry),
      };
      check('registry restarted after the outage', _running(registry), true);

      // No replacement container may be left behind by the failed tasks.
      final names = (await host.docker([
        'ps',
        '-a',
        '--filter',
        'name=a9-',
        '--format',
        r"'{{.Names}} {{.Status}}'",
      ])).trim().split('\n').where((line) => line.isNotEmpty).toList();
      evidence['containersAfterFail'] = names;
      check('no half-created container after failed pulls', names.length, 1);
    } catch (e, st) {
      error = '$e\n$st';
      evidence['error'] = error;
    } finally {
      // Never leave the disposable host with its registry stopped, even if
      // the outage scenario threw before restoring it. Only touch it when the
      // ownership check above proved it belongs to this fixture.
      if (registryVerified) {
        try {
          await host.docker(['start', 'registry']);
        } catch (_) {}
      }
      evidence['finishedAt'] = DateTime.now().toUtc().toIso8601String();
      evidence['checks'] = checks;
      evidence['failures'] = failures;
      final evidenceFile = File(
        env['A9_EVIDENCE'] ?? 'tool/a9_evidence/a9_run.json',
      );
      evidenceFile.parent.createSync(recursive: true);
      evidenceFile.writeAsStringSync(
        const JsonEncoder.withIndent('  ').convert(evidence),
      );
      stdout.writeln('A9 evidence written to ${evidenceFile.path}');
    }

    if (error != null) fail('A9 run threw: $error');
    expect(failures, isEmpty, reason: failures.join('\n'));
    client.dispose();
  }, timeout: const Timeout(Duration(minutes: 12)));
}
