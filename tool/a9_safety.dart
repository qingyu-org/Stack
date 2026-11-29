/// Safety rules shared by the A9 disposable-host acceptance run and its tests.
///
/// The A9 run creates and deletes a container, a named volume and a bind
/// directory, and briefly stops a registry container. These names are
/// predictable, so the run must refuse any host, container, volume or
/// directory that does not carry an explicit disposable-fixture marker.
library;

/// Must be set to [a9DisposableOptInValue] in the environment. The value is
/// intentionally not a boolean; it spells out the destructive scope.
const a9DisposableOptInKey = 'A9_DISPOSABLE_HOST_CONFIRM';
const a9DisposableOptInValue = 'DELETE-ONLY-a9-fixture';

/// Marker file on the disposable host. Provision it manually with this exact
/// single-line content before running the acceptance test.
const a9HostMarkerDefaultPath = '/etc/featherstack-a9-disposable';
const a9HostMarkerToken = 'featherstack-a9-disposable-v1';

/// Docker label stamped on every fixture resource.
const a9FixtureLabelKey = 'com.featherstack.a9.fixture';
const a9ContainerLabelValue = 'container';
const a9VolumeLabelValue = 'volume';
const a9RegistryLabelValue = 'registry';

/// Per-run label stamped on the fixture container. It ties the container seen
/// through the panel API to the one just created over SSH.
const a9FixtureRunLabelKey = 'com.featherstack.a9.fixture.run';

/// Per-directory marker file; unmarked directories are never deleted.
const a9FixtureDirectoryMarker = '.featherstack-a9-fixture';

class A9SafetyRefusal implements Exception {
  const A9SafetyRefusal(this.message);

  final String message;

  @override
  String toString() => 'A9SafetyRefusal: $message';
}

/// Requires the explicit, non-boolean disposable-host opt-in.
void requireA9DisposableOptIn(Map<String, String> environment) {
  final value = environment[a9DisposableOptInKey]?.trim() ?? '';
  if (value != a9DisposableOptInValue) {
    throw const A9SafetyRefusal(
      'refusing to modify a host without '
      '$a9DisposableOptInKey=$a9DisposableOptInValue',
    );
  }
}

/// Requires a marker file's content to match [a9HostMarkerToken].
void requireA9Marker(
  String content, {
  required String what,
  String expected = a9HostMarkerToken,
}) {
  if (content.trim() != expected) {
    throw A9SafetyRefusal(
      'refusing to modify $what: marker content does not match '
      '"$expected"',
    );
  }
}

/// A pre-existing resource may only be replaced when it carries our label.
///
/// A missing resource is fine: the fixture will create it.
void requireA9Replaceable({
  required String resource,
  required bool exists,
  required String? label,
  required String expectedLabel,
}) {
  if (exists && label != expectedLabel) {
    throw A9SafetyRefusal(
      'refusing to replace existing $resource without label '
      '$a9FixtureLabelKey=$expectedLabel',
    );
  }
}

/// The registry container is stopped during the outage scenario.
void requireA9RegistryOwnership(String? label) {
  if (label != a9RegistryLabelValue) {
    throw const A9SafetyRefusal(
      'refusing to stop the registry container without label '
      '$a9FixtureLabelKey=$a9RegistryLabelValue',
    );
  }
}

/// A single mount as seen through either the panel API or `docker inspect`.
class A9MountIdentity {
  const A9MountIdentity({
    required this.type,
    required this.source,
    required this.destination,
    this.name = '',
  });

  final String type;
  final String source;
  final String destination;

  /// Named-volume name; empty when the API only reports a source path.
  final String name;
}

/// The parts of a container that identify which Docker container it is.
class A9ContainerIdentity {
  const A9ContainerIdentity({
    required this.name,
    required this.hostname,
    required this.image,
    required this.restartPolicy,
    required this.labels,
    required this.mounts,
  });

  final String name;
  final String hostname;
  final String image;
  final String restartPolicy;

  /// Labels as `key=value`, the shape the 1Panel DTO exposes.
  final List<String> labels;
  final List<A9MountIdentity> mounts;

  bool hasLabel(String key, String value) => labels.contains('$key=$value');
}

/// Before any upgrade write, proves that the container returned by the panel
/// API is the container just created over SSH.
///
/// `A9_BASE_URL`/`A9_API_KEY` and `A9_SSH_TARGET` are independent settings. A
/// valid host marker on the SSH side says nothing about which panel the API
/// points at, so a same-named container on another panel could otherwise be
/// upgraded. The per-run label is unique to this invocation; image, hostname,
/// restart policy and mounts narrow it further.
void requireA9ApiMatchesFixture({
  required A9ContainerIdentity api,
  required A9ContainerIdentity fixture,
  required String fixtureRun,
}) {
  void same(String field, String actual, String expected) {
    if (actual != expected) {
      throw A9SafetyRefusal(
        'refusing to use A9 API target: $field is '
        '"$actual", SSH fixture has "$expected"',
      );
    }
  }

  void label(A9ContainerIdentity target, String side) {
    if (!target.hasLabel(a9FixtureLabelKey, a9ContainerLabelValue)) {
      throw A9SafetyRefusal(
        'refusing to use A9 API target: $side container is missing label '
        '$a9FixtureLabelKey=$a9ContainerLabelValue',
      );
    }
    if (fixtureRun.isEmpty ||
        !target.hasLabel(a9FixtureRunLabelKey, fixtureRun)) {
      throw A9SafetyRefusal(
        'refusing to use A9 API target: $side container is missing this '
        'run\'s label $a9FixtureRunLabelKey=$fixtureRun',
      );
    }
  }

  same('name', api.name, fixture.name);
  if (fixture.hostname.isEmpty) {
    throw const A9SafetyRefusal(
      'refusing to use A9 API target: SSH fixture has no hostname',
    );
  }
  // Some panel versions omit hostname; when present it must agree. The
  // per-run label remains mandatory either way.
  if (api.hostname.isNotEmpty) {
    same('hostname', api.hostname, fixture.hostname);
  }
  same('image', api.image, fixture.image);
  same('restart policy', api.restartPolicy, fixture.restartPolicy);
  label(api, 'API');
  label(fixture, 'SSH fixture');

  if (api.mounts.length != fixture.mounts.length) {
    throw A9SafetyRefusal(
      'refusing to use A9 API target: API reports ${api.mounts.length} '
      'mounts, SSH fixture has ${fixture.mounts.length}',
    );
  }
  for (final expected in fixture.mounts) {
    final matches = api.mounts
        .where((mount) => mount.destination == expected.destination)
        .toList();
    if (matches.length != 1) {
      throw A9SafetyRefusal(
        'refusing to use A9 API target: expected one API mount at '
        '${expected.destination}, found ${matches.length}',
      );
    }
    final actual = matches.single;
    if (actual.type != expected.type) {
      throw A9SafetyRefusal(
        'refusing to use A9 API target: mount ${expected.destination} is '
        'type "${actual.type}", SSH fixture has "${expected.type}"',
      );
    }
    final bool sourceMatches;
    if (expected.type == 'volume') {
      // Panels may report a named volume as its name or its host path.
      sourceMatches =
          actual.source == expected.name || actual.source == expected.source;
    } else {
      sourceMatches = actual.source == expected.source;
    }
    if (!sourceMatches) {
      throw A9SafetyRefusal(
        'refusing to use A9 API target: mount ${expected.destination} has '
        'source "${actual.source}", SSH fixture has "${expected.source}"',
      );
    }
  }
}
