import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../tool/a9_safety.dart';

String _posix(String path) => path.replaceAll(r'\', '/');

Future<ProcessResult> _runFixture(Directory temp, {required bool optIn}) {
  final env = <String, String>{
    a9DisposableOptInKey: optIn ? a9DisposableOptInValue : '',
    'A9_HOST_MARKER_FILE': _posix('${temp.path}/host-marker'),
    'A9_BUILD_DIR': _posix('${temp.path}/build'),
    'A9_DATA_DIR': _posix('${temp.path}/data'),
  };
  final script = _posix(File('tool/a9_prepare_fixture.sh').absolute.path);
  return Process.run('bash', [script, 'v1'], environment: env);
}

void _writeMarker(String path, [String content = a9HostMarkerToken]) {
  File(path).writeAsStringSync('$content\n');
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
  });
}
