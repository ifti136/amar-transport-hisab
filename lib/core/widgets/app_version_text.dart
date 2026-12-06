import 'package:flutter/material.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:transport_hisab/core/formatters.dart';
import 'package:transport_hisab/core/services/app_info_provider.dart';

/// Builds the text shown for the installed version.
///
/// [version] and [buildNumber] are already localized for the active language.
typedef AppVersionTextBuilder = String Function(
  BuildContext context,
  AppLocalizations l10n,
  String version,
  String buildNumber,
);

/// Provider-fed version text shared by About and Settings.
///
/// Uses Bengali digits in the Bengali UI, shows localized loading/error
/// fallbacks, and never reads a hardcoded version literal.
class AppVersionText extends ConsumerWidget {
  const AppVersionText({
    super.key,
    this.builder,
    this.style,
    this.textAlign,
    this.maxLines,
  });

  /// Custom formatter; defaults to "Version 1.6.0 (Build 31)".
  final AppVersionTextBuilder? builder;
  final TextStyle? style;
  final TextAlign? textAlign;
  final int? maxLines;

  static String defaultText(
    BuildContext context,
    AppLocalizations l10n,
    String version,
    String buildNumber,
  ) {
    return l10n.appVersionDisplay(version, buildNumber);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final isBengali = Localizations.localeOf(context).languageCode == 'bn';

    final text = ref.watch(appVersionProvider).when(
          data: (appVersion) {
            final version =
                isBengali ? toBnDigits(appVersion.version) : appVersion.version;
            final buildNumber = isBengali
                ? toBnDigits(appVersion.buildNumber)
                : appVersion.buildNumber;
            return (builder ?? defaultText)(
              context,
              l10n,
              version,
              buildNumber,
            );
          },
          loading: () => l10n.appVersionLoading,
          error: (_, __) => l10n.appVersionUnavailable,
        );

    return Text(
      text,
      style: style,
      textAlign: textAlign,
      maxLines: maxLines,
    );
  }
}
