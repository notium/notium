import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/device_info.dart';
import '../../app/github_setup.dart';
import '../../app/notes_controller.dart';
import '../../core/github/github_api.dart';
import '../../core/github/github_client.dart';
import '../../l10n/app_localizations.dart';
import '../widgets/open_page.dart';
import '../widgets/sync_step.dart';
import 'sync_manual_screen.dart';

/// Mise en place automatisée chez GitHub (S13, étape 3). Aucun terme de Git
/// n'y apparaît (CA-S13-13), sauf les choix à lire sur la page de GitHub.
class SyncGitHubScreen extends StatefulWidget {
  const SyncGitHubScreen({
    super.key,
    this.reconnecting = false,
    this.api = GitHubClient.new,
    this.device = currentDeviceInfo,
  });

  /// Répare un accès perdu (D-60).
  final bool reconnecting;
  final GitHubApi Function() api;
  final DeviceInfo Function() device;

  @override
  State<SyncGitHubScreen> createState() => _SyncGitHubScreenState();
}

class _SyncGitHubScreenState extends State<SyncGitHubScreen> {
  late final DeviceInfo _device = widget.device();
  late final GitHubSetup _setup;
  late final AppLifecycleListener _lifecycle;

  /// La page d'inscription de GitHub a été ouverte.
  bool _creatingAccount = false;

  @override
  void initState() {
    super.initState();
    _setup = GitHubSetup(
      api: widget.api(),
      notes: NotesScope.read(context),
      device: _device,
      reconnecting: widget.reconnecting,
    )..addListener(_changed);
    _lifecycle = AppLifecycleListener(onResume: _setup.resumed);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _setup.dispose();
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    if (_setup.step == GitHubStep.done) return showSynced(context);
    setState(() {});
  }

  Future<void> _open(String url) => openPage(context, _device, url);

  void _createAccount() {
    setState(() => _creatingAccount = true);
    unawaited(_open(githubSignUpUrl));
  }

  Future<void> _copyAndOpen(GitHubCode code) async {
    await Clipboard.setData(ClipboardData(text: code.userCode));
    if (mounted) await _open(code.page);
  }

  void _manual() => Navigator.of(context).pushReplacement(
    MaterialPageRoute<void>(builder: (_) => const SyncManualScreen()),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final texts = Theme.of(context).textTheme;
    Widget message(String text) =>
        Text(text, key: const Key('sync-message'), style: texts.bodyLarge);
    Widget retry() => OutlinedButton(
      key: const Key('sync-retry'),
      onPressed: _setup.prepare,
      child: Text(l10n.syncRetry),
    );
    Widget openGitHub(String url) => FilledButton(
      key: const Key('sync-open-github'),
      onPressed: () => _open(url),
      child: Text(l10n.syncOpenGitHub),
    );
    // Le bouton principal est à droite, comme dans le reste de Notium.
    Widget buttons(List<Widget> children) => Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Wrap(spacing: 12, runSpacing: 12, children: children),
    );
    final waiting = Padding(
      padding: const EdgeInsets.only(top: 32),
      child: Row(
        children: [
          const SizedBox.square(
            dimension: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(l10n.syncWaiting)),
        ],
      ),
    );

    return SyncStep(
      number: 3,
      title: 'GitHub',
      children: switch (_setup.step) {
        GitHubStep.account when _creatingAccount && !_setup.refused => [
          message(l10n.syncAccountCreated),
          buttons([
            FilledButton(
              key: const Key('sync-account-continue'),
              onPressed: _setup.askCode,
              child: Text(l10n.syncContinue),
            ),
          ]),
        ],
        GitHubStep.account => [
          if (_setup.refused) ...[
            Text(l10n.syncRefused, key: const Key('sync-refused')),
            const SizedBox(height: 24),
          ],
          message(l10n.syncAccountTitle),
          buttons([
            OutlinedButton(
              key: const Key('sync-account-create'),
              onPressed: _createAccount,
              child: Text(l10n.syncAccountCreate),
            ),
            FilledButton(
              key: const Key('sync-account-yes'),
              onPressed: _setup.askCode,
              child: Text(l10n.syncAccountYes),
            ),
          ]),
        ],
        GitHubStep.code => [
          if (_setup.codeRenewed) ...[
            Text(l10n.syncCodeRenewed, key: const Key('sync-code-renewed')),
            const SizedBox(height: 24),
          ],
          message(l10n.syncCodeTitle),
          const SizedBox(height: 24),
          Center(
            child: SelectableText(
              _setup.code!.userCode,
              key: const Key('sync-code'),
              style: texts.headlineMedium?.copyWith(
                fontFamily: 'AppCode',
                letterSpacing: 4,
              ),
            ),
          ),
          const SizedBox(height: 24),
          FilledButton(
            key: const Key('sync-code-open'),
            onPressed: () => _copyAndOpen(_setup.code!),
            child: Text(l10n.syncCodeOpen),
          ),
          waiting,
        ],
        GitHubStep.install => [
          message(l10n.syncInstallTitle),
          const SizedBox(height: 16),
          Text(l10n.syncInstallHelp, style: texts.bodyLarge),
          buttons([openGitHub(githubInstallUrl)]),
          waiting,
        ],
        GitHubStep.working || GitHubStep.done => [
          message(l10n.syncWorking),
          const SizedBox(height: 24),
          const LinearProgressIndicator(),
        ],
        GitHubStep.confirmCreate => [
          message(l10n.syncSpaceGone),
          buttons([
            OutlinedButton(
              key: const Key('sync-cancel'),
              onPressed: () => Navigator.of(context).pop(),
              child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
            ),
            FilledButton(
              key: const Key('sync-recreate'),
              onPressed: _setup.createSpace,
              child: Text(l10n.syncSpaceRecreate),
            ),
          ]),
        ],
        GitHubStep.publicSpace => [
          message(l10n.syncSpacePublic),
          buttons([retry(), openGitHub(_setup.spaceSettingsPage)]),
        ],
        GitHubStep.unreachableSpace => [
          message(l10n.syncSpaceUnreachable),
          buttons([retry(), openGitHub(githubInstallUrl)]),
        ],
        GitHubStep.foreignSpace => [
          message(l10n.syncSpaceForeign),
          buttons([
            retry(),
            FilledButton(
              key: const Key('sync-manual'),
              onPressed: _manual,
              child: Text(l10n.syncServiceManual),
            ),
          ]),
        ],
        GitHubStep.failed => [
          message(
            _setup.failure is PlatformException
                ? l10n.syncKeyUnavailable
                : l10n.syncGitHubFailed,
          ),
          buttons([retry()]),
        ],
      },
    );
  }
}
