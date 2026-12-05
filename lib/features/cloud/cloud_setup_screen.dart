import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/formatters.dart';
import 'cloud_config.dart';
import 'cloud_controller.dart';
import 'sync_providers.dart';

class CloudSetupScreen extends ConsumerStatefulWidget {
  const CloudSetupScreen({super.key});

  @override
  ConsumerState<CloudSetupScreen> createState() => _CloudSetupScreenState();
}

class _CloudSetupScreenState extends ConsumerState<CloudSetupScreen> {
  final _configFormKey = GlobalKey<FormState>();
  final _authFormKey = GlobalKey<FormState>();
  final _urlController = TextEditingController();
  final _keyController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _obscureKey = true;
  bool _obscurePassword = true;
  bool _probing = false;
  bool _fieldsLoaded = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _loadFields(ref.read(cloudControllerProvider));
    });
  }

  @override
  void dispose() {
    _urlController.dispose();
    _keyController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _loadFields(CloudState state) {
    if (_fieldsLoaded || state.config == null) return;
    _urlController.text = state.config!.projectUrl;
    _keyController.text = state.config!.publishableKey;
    _fieldsLoaded = true;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final state = ref.watch(cloudControllerProvider);
    ref.watch(syncCoordinatorProvider);
    ref.listen<CloudState>(cloudControllerProvider, (_, next) {
      _loadFields(next);
    });

    return Scaffold(
      appBar: AppBar(title: Text(l10n.cloudSetupTitle)),
      body: SafeArea(
        child: state.ready
            ? ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                children: [
                  Text(l10n.cloudIntro,
                      style: Theme.of(context).textTheme.bodyMedium),
                  const SizedBox(height: 12),
                  _FeedbackBanner(state: state),
                  Card(
                    margin: const EdgeInsets.only(top: 8, bottom: 12),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Form(
                        key: _configFormKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(l10n.cloudSectionTitle,
                                style: Theme.of(context).textTheme.titleMedium),
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: _urlController,
                              keyboardType: TextInputType.url,
                              autocorrect: false,
                              textInputAction: TextInputAction.next,
                              decoration: InputDecoration(
                                labelText: l10n.cloudProjectUrlLabel,
                                hintText: l10n.cloudProjectUrlHint,
                                prefixIcon: const Icon(Icons.link),
                              ),
                              validator: (value) {
                                if (value == null || value.trim().isEmpty) {
                                  return l10n.cloudConfigInvalidUrl;
                                }
                                try {
                                  CloudConfig.parse(
                                      value, _keyController.text.trim());
                                } on CloudConfigException catch (e) {
                                  if (e.error == CloudConfigError.invalidUrl) {
                                    return l10n.cloudConfigInvalidUrl;
                                  }
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: _keyController,
                              obscureText: _obscureKey,
                              autocorrect: false,
                              enableSuggestions: false,
                              decoration: InputDecoration(
                                labelText: l10n.cloudPublishableKeyLabel,
                                prefixIcon: const Icon(Icons.key_outlined),
                                suffixIcon: IconButton(
                                  tooltip: _obscureKey
                                      ? l10n.cloudKeyShow
                                      : l10n.cloudKeyHide,
                                  icon: Icon(_obscureKey
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined),
                                  onPressed: () => setState(
                                      () => _obscureKey = !_obscureKey),
                                ),
                              ),
                              validator: (value) {
                                if (value == null || value.trim().isEmpty) {
                                  return l10n.cloudConfigInvalidKey;
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 6),
                            Text(
                              l10n.cloudKeyHelp,
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                                  ),
                            ),
                            const SizedBox(height: 14),
                            FilledButton.icon(
                              onPressed: state.busy ? null : _save,
                              icon: const Icon(Icons.cloud_done_outlined),
                              label: Text(l10n.cloudSaveConnect),
                            ),
                            const SizedBox(height: 8),
                            OutlinedButton.icon(
                              onPressed: state.busy || _probing ? null : _test,
                              icon: _probing
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                          strokeWidth: 2),
                                    )
                                  : const Icon(Icons.wifi_tethering),
                              label: Text(_probing
                                  ? l10n.cloudTesting
                                  : l10n.cloudTestConnection),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Card(
                    margin: const EdgeInsets.only(bottom: 12),
                    child: Column(
                      children: [
                        ListTile(
                          leading: const Icon(Icons.description_outlined),
                          title: Text(l10n.cloudCopySql),
                          trailing: const Icon(Icons.copy_outlined),
                          onTap: _copySql,
                        ),
                        const Divider(height: 1),
                        ExpansionTile(
                          leading: const Icon(Icons.help_outline),
                          title: Text(l10n.cloudSetupGuide),
                          childrenPadding:
                              const EdgeInsets.fromLTRB(16, 0, 16, 12),
                          children: [
                            _GuideStep(number: 1, text: l10n.cloudGuideStep1),
                            _GuideStep(number: 2, text: l10n.cloudGuideStep2),
                            _GuideStep(number: 3, text: l10n.cloudGuideStep3),
                            _GuideStep(number: 4, text: l10n.cloudGuideStep4),
                            _GuideStep(number: 5, text: l10n.cloudGuideStep5),
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (state.isConfigured) ...[
                    Card(
                      margin: const EdgeInsets.only(bottom: 12),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: state.isSignedIn
                            ? _signedIn(context, l10n, state)
                            : _signInForm(context, l10n, state),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: state.busy ? null : () => _confirmRemove(l10n),
                      icon: const Icon(Icons.delete_outline),
                      style: TextButton.styleFrom(
                        foregroundColor: Theme.of(context).colorScheme.error,
                      ),
                      label: Text(l10n.cloudRemoveConfig),
                    ),
                  ],
                ],
              )
            : const Center(child: CircularProgressIndicator()),
      ),
    );
  }

  Widget _signedIn(
      BuildContext context, AppLocalizations l10n, CloudState state) {
    final sync = ref.watch(syncStateProvider);
    final lastSyncedAt = sync.push.lastSyncedAt;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.cloudAccountTitle,
            style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        Row(
          children: [
            const Icon(Icons.verified_user_outlined),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                l10n.cloudSignedInAs(state.email ?? ''),
                style: Theme.of(context).textTheme.bodyLarge,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(l10n.cloudAccountHint,
            style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 8),
        Row(
          children: [
            Icon(
              lastSyncedAt == null
                  ? Icons.cloud_off_outlined
                  : Icons.cloud_done_outlined,
              size: 18,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                lastSyncedAt == null
                    ? l10n.syncNeverSynced
                    : l10n.syncLastSyncedAt(
                        formatDateTime(lastSyncedAt, context: context),
                      ),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: FilledButton.tonalIcon(
            onPressed: () => context.push('/settings/cloud/backups'),
            icon: const Icon(Icons.cloud_sync_outlined),
            label: Text(l10n.cloudBackupsOpen),
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: state.busy || sync.isSyncing
                ? null
                : () => ref.read(syncCoordinatorProvider.notifier).syncNow(),
            icon: sync.isSyncing
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.sync),
            label: Text(l10n.syncNowButton),
          ),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerRight,
          child: OutlinedButton.icon(
            onPressed: state.busy
                ? null
                : ref.read(cloudControllerProvider.notifier).signOut,
            icon: const Icon(Icons.logout),
            label: Text(l10n.cloudSignOut),
          ),
        ),
      ],
    );
  }

  Widget _signInForm(
      BuildContext context, AppLocalizations l10n, CloudState state) {
    return Form(
      key: _authFormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.cloudSignInTitle,
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(l10n.cloudAccountHint,
              style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 12),
          TextFormField(
            controller: _emailController,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            autofillHints: const [AutofillHints.email],
            decoration: InputDecoration(
              labelText: l10n.cloudEmailLabel,
              prefixIcon: const Icon(Icons.email_outlined),
            ),
            validator: (value) {
              final email = value?.trim() ?? '';
              if (!email.contains('@') || email.length < 3) {
                return l10n.cloudErrorInvalidEmail;
              }
              return null;
            },
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _passwordController,
            obscureText: _obscurePassword,
            autofillHints: const [AutofillHints.password],
            decoration: InputDecoration(
              labelText: l10n.cloudPasswordLabel,
              helperText: l10n.cloudPasswordMin,
              prefixIcon: const Icon(Icons.lock_outline),
              suffixIcon: IconButton(
                tooltip:
                    _obscurePassword ? l10n.cloudKeyShow : l10n.cloudKeyHide,
                icon: Icon(_obscurePassword
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined),
                onPressed: () =>
                    setState(() => _obscurePassword = !_obscurePassword),
              ),
            ),
            validator: (value) => (value == null || value.isEmpty)
                ? l10n.cloudErrorPasswordRequired
                : null,
          ),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: state.busy ? null : _signIn,
            child: Text(l10n.cloudSignIn),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: state.busy ? null : _signUp,
            child: Text(l10n.cloudCreateAccount),
          ),
        ],
      ),
    );
  }

  void _save() {
    if (!_configFormKey.currentState!.validate()) return;
    ref.read(cloudControllerProvider.notifier).saveConfig(
          _urlController.text,
          _keyController.text,
        );
  }

  Future<void> _test() async {
    if (!_configFormKey.currentState!.validate()) return;
    setState(() => _probing = true);
    await ref.read(cloudControllerProvider.notifier).testConnection(
          _urlController.text,
          _keyController.text,
        );
    if (mounted) setState(() => _probing = false);
  }

  Future<void> _copySql() async {
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final sql = await rootBundle.loadString('supabase/schema.sql');
      await Clipboard.setData(ClipboardData(text: sql));
      messenger.showSnackBar(SnackBar(content: Text(l10n.cloudSqlCopied)));
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.cloudSqlCopyFailed)));
    }
  }

  void _signIn() {
    if (!_authFormKey.currentState!.validate()) return;
    ref.read(cloudControllerProvider.notifier).signIn(
          _emailController.text,
          _passwordController.text,
        );
  }

  void _signUp() {
    if (!_authFormKey.currentState!.validate()) return;
    ref.read(cloudControllerProvider.notifier).signUp(
          _emailController.text,
          _passwordController.text,
        );
  }

  Future<void> _confirmRemove(AppLocalizations l10n) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.cloudRemoveTitle),
        content: Text(l10n.cloudRemoveBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.cloudRemoveConfirm),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await ref.read(cloudControllerProvider.notifier).removeConfig();
    if (!mounted) return;
    setState(() {
      _urlController.clear();
      _keyController.clear();
      _emailController.clear();
      _passwordController.clear();
      _fieldsLoaded = false;
    });
  }
}

class _GuideStep extends StatelessWidget {
  final int number;
  final String text;

  const _GuideStep({required this.number, required this.text});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 20,
            height: 20,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.secondaryContainer,
              shape: BoxShape.circle,
            ),
            child: Text('$number', // i18n-ignore
                style: Theme.of(context).textTheme.labelSmall),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text, style: Theme.of(context).textTheme.bodySmall),
          ),
        ],
      ),
    );
  }
}

class _FeedbackBanner extends ConsumerWidget {
  final CloudState state;

  const _FeedbackBanner({required this.state});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (state.error == null && state.notice == null) {
      return const SizedBox.shrink();
    }
    final l10n = AppLocalizations.of(context)!;
    final isError = state.error != null;
    final scheme = Theme.of(context).colorScheme;
    final message = isError
        ? _errorMessage(l10n, state.error!)
        : _noticeMessage(l10n, state.notice!);

    return Container(
      margin: const EdgeInsets.only(bottom: 4),
      padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
      decoration: BoxDecoration(
        color: isError ? scheme.errorContainer : scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(
            isError ? Icons.error_outline : Icons.check_circle_outline,
            color:
                isError ? scheme.onErrorContainer : scheme.onSecondaryContainer,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: isError
                    ? scheme.onErrorContainer
                    : scheme.onSecondaryContainer,
              ),
            ),
          ),
          IconButton(
            tooltip: l10n.cancel,
            icon: const Icon(Icons.close, size: 18),
            onPressed: ref.read(cloudControllerProvider.notifier).clearFeedback,
          ),
        ],
      ),
    );
  }

  String _errorMessage(AppLocalizations l10n, CloudError error) {
    return switch (error) {
      CloudError.invalidUrl => l10n.cloudConfigInvalidUrl,
      CloudError.invalidKey => l10n.cloudConfigInvalidKey,
      CloudError.secretKey => l10n.cloudConfigSecretKey,
      CloudError.invalidCredentials => l10n.cloudErrorInvalidCredentials,
      CloudError.emailNotConfirmed => l10n.cloudErrorEmailNotConfirmed,
      CloudError.userExists => l10n.cloudErrorUserExists,
      CloudError.weakPassword => l10n.cloudErrorWeakPassword,
      CloudError.rateLimited => l10n.cloudErrorRateLimited,
      CloudError.notFound => l10n.cloudErrorNotFound,
      CloudError.network => l10n.cloudErrorNetwork,
      CloudError.server => l10n.cloudErrorServer,
      CloudError.unknown => l10n.cloudErrorUnknown,
    };
  }

  String _noticeMessage(AppLocalizations l10n, CloudNotice notice) {
    return switch (notice) {
      CloudNotice.saved => l10n.cloudSaved,
      CloudNotice.signedIn => l10n.cloudSignedInAs(state.email ?? ''),
      CloudNotice.signedUp => l10n.cloudSignedUp,
      CloudNotice.confirmEmail => l10n.cloudConfirmEmail,
      CloudNotice.signedOut => l10n.cloudSignedOut,
      CloudNotice.connectionOk => l10n.cloudConnectionOk,
    };
  }
}
