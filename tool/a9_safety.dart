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
