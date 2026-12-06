import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// Installed application version metadata.
class AppVersion {
  const AppVersion({
    required this.version,
    required this.buildNumber,
  });

  final String version;
  final String buildNumber;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AppVersion &&
          runtimeType == other.runtimeType &&
          version == other.version &&
          buildNumber == other.buildNumber;

  @override
  int get hashCode => Object.hash(version, buildNumber);

  @override
  String toString() => 'AppVersion($version+$buildNumber)';
}

/// Reads the version and build number from the installed package.
///
/// Never hardcode a version in the UI: the built package is the source of
/// truth. Tests override this provider instead of touching platform channels.
final appVersionProvider = FutureProvider<AppVersion>((ref) async {
  final info = await PackageInfo.fromPlatform();
  return AppVersion(
    version: info.version,
    buildNumber: info.buildNumber,
  );
});
