import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../tool/a9_safety.dart';

String _posix(String path) => path.replaceAll(r'\', '/');

Future<ProcessResult> _runFixture(
  Directory temp, {
  required bool optIn,
  String runToken = 'test-run',
}) {
  final env = <String, String>{
    a9DisposableOptInKey: optIn ? a9DisposableOptInValue : '',
    'A9_HOST_MARKER_FILE': _posix('${temp.path}/host-marker'),
    'A9_BUILD_DIR': _posix('${temp.path}/build'),
    'A9_DATA_DIR': _posix('${temp.path}/data'),
    'A9_FIXTURE_RUN': runToken,
  };
  final script = _posix(File('tool/a9_prepare_fixture.sh').absolute.path);
  return Process.run('bash', [script, 'v1'], environment: env);
}

void _writeMarker(String path, [String content = a9HostMarkerToken]) {
  File(path).writeAsStringSync('$content\n');
}

const _runToken = 'run-123';

A9ContainerIdentity _identity({
  String name = 'a9-demo',
  String hostname = 'abc123',
  String image = '127.0.0.1:5000/demo:latest',
  String restartPolicy = 'unless-stopped',
  List<String> labels = const [
    'com.featherstack.a9.fixture=container',
    'com.featherstack.a9.fixture.run=run-123',
  ],
  List<A9MountIdentity> mounts = const [
    A9MountIdentity(
      type: 'bind',
      source: '/srv/e2e-data',
      destination: '/data',
    ),
    A9MountIdentity(
      type: 'volume',
      name: 'e2e-vol',
      source: '/var/lib/docker/volumes/e2e-vol/_data',
      destination: '/vol',
    ),
  ],
}) {
  return A9ContainerIdentity(
    name: name,
    hostname: hostname,
    image: image,
    restartPolicy: restartPolicy,
    labels: labels,
    mounts: mounts,
  );
}

void _matches(A9ContainerIdentity api) {
  requireA9ApiMatchesFixture(
    api: api,
    fixture: _identity(),
    fixtureRun: _runToken,
  );
}

void main() {
  group('A9 safety rules', () {
    test('requires the exact disposable-host opt-in', () {
      expect(
        () => requireA9DisposableOptIn(const {}),
        throwsA(isA<A9SafetyRefusal>()),
      );
      expect(
        () => requireA9DisposableOptIn(const {a9DisposableOptInKey: '1'}),
        throwsA(isA<A9SafetyRefusal>()),
      );
      expect(
        () => requireA9DisposableOptIn(const {
          a9DisposableOptInKey: 'DELETE-ONLY',
        }),
        throwsA(isA<A9SafetyRefusal>()),
      );
      expect(
        () => requireA9DisposableOptIn(const {
          a9DisposableOptInKey: a9DisposableOptInValue,
        }),
        returnsNormally,
      );
    });

    test('requires the host marker token', () {
      expect(
        () => requireA9Marker('', what: 'host'),
        throwsA(isA<A9SafetyRefusal>()),
      );
      expect(
        () => requireA9Marker('wrong', what: 'host'),
        throwsA(isA<A9SafetyRefusal>()),
      );
      expect(
        () => requireA9Marker(' $a9HostMarkerToken\n', what: 'host'),
        returnsNormally,
      );
    });

    test('only replaces an existing container or volume that carries its '
        'ownership label', () {
      expect(
        () => requireA9Replaceable(
          resource: 'container a9-demo',
          exists: true,
          label: null,
          expectedLabel: a9ContainerLabelValue,
        ),
        throwsA(isA<A9SafetyRefusal>()),
      );
      expect(
        () => requireA9Replaceable(
          resource: 'volume e2e-vol',
          exists: true,
          label: 'someone-else',
          expectedLabel: a9VolumeLabelValue,
        ),
        throwsA(isA<A9SafetyRefusal>()),
      );
      expect(
        () => requireA9Replaceable(
          resource: 'container a9-demo',
          exists: true,
          label: a9ContainerLabelValue,
          expectedLabel: a9ContainerLabelValue,
        ),
        returnsNormally,
      );
      expect(
        () => requireA9Replaceable(
          resource: 'container a9-demo',
          exists: false,
          label: null,
          expectedLabel: a9ContainerLabelValue,
        ),
        returnsNormally,
      );
    });

    test('refuses to stop a registry that is not owned by the fixture', () {
      expect(
        () => requireA9RegistryOwnership(null),
        throwsA(isA<A9SafetyRefusal>()),
      );
      expect(
        () => requireA9RegistryOwnership('other'),
        throwsA(isA<A9SafetyRefusal>()),
      );
      expect(
        () => requireA9RegistryOwnership(a9RegistryLabelValue),
        returnsNormally,
      );
    });
  });

  group('A9 API target must be the SSH fixture', () {
    test('accepts the container just created over SSH', () {
      expect(() => _matches(_identity()), returnsNormally);
    });

    test('rejects a different container name', () {
      expect(
        () => _matches(_identity(name: 'not-a9-demo')),
        throwsA(isA<A9SafetyRefusal>()),
      );
    });

    test('rejects a different image or restart policy', () {
      expect(
        () => _matches(_identity(image: 'other/demo:latest')),
        throwsA(isA<A9SafetyRefusal>()),
      );
      expect(
        () => _matches(_identity(restartPolicy: 'always')),
        throwsA(isA<A9SafetyRefusal>()),
      );
    });

    test('rejects a different hostname when the API reports one', () {
      expect(
        () => _matches(_identity(hostname: 'different')),
        throwsA(isA<A9SafetyRefusal>()),
      );
    });

    test('requires both the fixture label and this run label', () {
      expect(
        () => _matches(
          _identity(
            labels: const [
              'com.featherstack.a9.fixture=container',
              'com.featherstack.a9.fixture.run=another-run',
            ],
          ),
        ),
        throwsA(isA<A9SafetyRefusal>()),
      );
      expect(
        () => _matches(
          _identity(labels: const ['com.featherstack.a9.fixture.run=run-123']),
        ),
        throwsA(isA<A9SafetyRefusal>()),
      );
      expect(
        () => requireA9ApiMatchesFixture(
          api: _identity(),
          fixture: _identity(
            labels: const ['com.featherstack.a9.fixture=container'],
          ),
          fixtureRun: _runToken,
        ),
        throwsA(isA<A9SafetyRefusal>()),
      );
    });

    test('rejects a different mount set or bind source', () {
      expect(
        () => _matches(
          _identity(
            mounts: const [
              A9MountIdentity(
                type: 'bind',
                source: '/srv/e2e-data',
                destination: '/data',
              ),
            ],
          ),
        ),
        throwsA(isA<A9SafetyRefusal>()),
      );
      expect(
        () => _matches(
          _identity(
            mounts: const [
              A9MountIdentity(
                type: 'bind',
                source: '/srv/other-data',
                destination: '/data',
              ),
              A9MountIdentity(
                type: 'volume',
                name: 'e2e-vol',
                source: '/var/lib/docker/volumes/e2e-vol/_data',
                destination: '/vol',
              ),
            ],
          ),
        ),
        throwsA(isA<A9SafetyRefusal>()),
      );
    });

    test('rejects bind/volume type swaps even when the source matches', () {
      // /data must be a bind mount, but the API reports a volume with the
      // same host source.
      expect(
        () => _matches(
          _identity(
            mounts: const [
              A9MountIdentity(
                type: 'volume',
                source: '/srv/e2e-data',
                destination: '/data',
              ),
              A9MountIdentity(
                type: 'volume',
                source: 'e2e-vol',
                destination: '/vol',
              ),
            ],
          ),
        ),
        throwsA(isA<A9SafetyRefusal>()),
      );
      // /vol must be a named volume, but the API reports a bind mount with
      // the same source path.
      expect(
        () => _matches(
          _identity(
            mounts: const [
              A9MountIdentity(
                type: 'bind',
                source: '/srv/e2e-data',
                destination: '/data',
              ),
              A9MountIdentity(
                type: 'bind',
                source: '/var/lib/docker/volumes/e2e-vol/_data',
                destination: '/vol',
              ),
            ],
          ),
        ),
        throwsA(isA<A9SafetyRefusal>()),
      );
    });

    test('accepts a named volume reported by name or host path', () {
      expect(
        () => _matches(
          _identity(
            mounts: const [
              A9MountIdentity(
                type: 'bind',
                source: '/srv/e2e-data',
                destination: '/data',
              ),
              A9MountIdentity(
                type: 'volume',
                source: 'e2e-vol',
                destination: '/vol',
              ),
            ],
          ),
        ),
        returnsNormally,
      );
    });

    test('a refused API target never reaches the upgrade call', () async {
      var upgrades = 0;

      Future<void> flow(A9ContainerIdentity api) async {
        requireA9ApiMatchesFixture(
          api: api,
          fixture: _identity(),
          fixtureRun: _runToken,
        );
        upgrades++;
      }

      await expectLater(
        flow(_identity(name: 'another-panel-demo')),
        throwsA(isA<A9SafetyRefusal>()),
      );
      expect(upgrades, 0);
    });

    test('a mount type mismatch never reaches the upgrade call', () async {
      var upgrades = 0;

      Future<void> flow(A9ContainerIdentity api) async {
        requireA9ApiMatchesFixture(
          api: api,
          fixture: _identity(),
          fixtureRun: _runToken,
        );
        upgrades++;
      }

      await expectLater(
        flow(
          _identity(
            mounts: const [
              A9MountIdentity(
                type: 'volume',
                source: '/srv/e2e-data',
                destination: '/data',
              ),
              A9MountIdentity(
                type: 'volume',
                source: 'e2e-vol',
                destination: '/vol',
              ),
            ],
          ),
        ),
        throwsA(isA<A9SafetyRefusal>()),
      );
      expect(upgrades, 0);
    });
  });

  group('a9_prepare_fixture.sh refusal path', () {
    late Directory temp;

    setUp(() {
      temp = Directory.systemTemp.createTempSync('a9-safety-shell-');
    });

    tearDown(() {
      if (temp.existsSync()) temp.deleteSync(recursive: true);
    });

    test(
      'refuses without the explicit opt-in before touching anything',
      () async {
        final result = await _runFixture(temp, optIn: false);

        expect(result.exitCode, 3);
        expect(result.stderr, contains(a9DisposableOptInKey));
        expect(Directory('${temp.path}/build').existsSync(), isFalse);
        expect(Directory('${temp.path}/data').existsSync(), isFalse);
      },
    );

    test('refuses when the host marker is missing', () async {
      final result = await _runFixture(temp, optIn: true);

      expect(result.exitCode, 3);
      expect(result.stderr, contains('disposable host marker is missing'));
      expect(Directory('${temp.path}/build').existsSync(), isFalse);
    });

    test('refuses when the host marker content is wrong', () async {
      _writeMarker('${temp.path}/host-marker', 'some-other-host');

      final result = await _runFixture(temp, optIn: true);

      expect(result.exitCode, 3);
      expect(result.stderr, contains('disposable host marker'));
      expect(result.stderr, contains('does not match'));
      expect(Directory('${temp.path}/build').existsSync(), isFalse);
    });

    test('refuses an existing unmarked build directory', () async {
      _writeMarker('${temp.path}/host-marker');
      Directory('${temp.path}/build').createSync();

      final result = await _runFixture(temp, optIn: true);

      expect(result.exitCode, 3);
      expect(result.stderr, contains('fixture build directory marker'));
      expect(Directory('${temp.path}/data').existsSync(), isFalse);
    });

    test('refuses an existing unmarked data directory', () async {
      _writeMarker('${temp.path}/host-marker');
      final build = Directory('${temp.path}/build')..createSync();
      _writeMarker('${build.path}/$a9FixtureDirectoryMarker');
      Directory('${temp.path}/data').createSync();

      final result = await _runFixture(temp, optIn: true);

      expect(result.exitCode, 3);
      expect(result.stderr, contains('fixture data directory marker'));
    });

    test('requires a per-run fixture token for v1', () async {
      _writeMarker('${temp.path}/host-marker');

      final result = await _runFixture(temp, optIn: true, runToken: '');

      expect(result.exitCode, 3);
      expect(result.stderr, contains('A9_FIXTURE_RUN'));
      expect(Directory('${temp.path}/build').existsSync(), isFalse);
      expect(Directory('${temp.path}/data').existsSync(), isFalse);
    });

    test('refuses an unsafe per-run fixture token', () async {
      _writeMarker('${temp.path}/host-marker');

      final result = await _runFixture(
        temp,
        optIn: true,
        runToken: 'bad run label',
      );

      expect(result.exitCode, 3);
      expect(result.stderr, contains('A9_FIXTURE_RUN'));
      expect(Directory('${temp.path}/build').existsSync(), isFalse);
    });
  });
}
