// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Notium';

  @override
  String get onboardingPage1Title => 'Focus on what matters';

  @override
  String get onboardingPage1Body =>
      'Notium is a simple, private notebook: your ideas, nothing else.';

  @override
  String get onboardingPage2Title => 'Free of distractions';

  @override
  String get onboardingPage2Body =>
      'The app opens on a blank page. Just write.';

  @override
  String get onboardingPage3Title => 'Your notes are yours';

  @override
  String get onboardingPage3Body =>
      'Your notes are stored as text. Sync them with the service of your choice.';

  @override
  String get onboardingSkip => 'Skip';

  @override
  String get onboardingNext => 'Next';

  @override
  String get onboardingStart => 'Get started';

  @override
  String get editorHint => 'Write here. Double-tap to show the tools.';

  @override
  String get editorSave => 'Done';

  @override
  String get editorDelete => 'Delete';

  @override
  String get editorDeleteConfirmTitle => 'Delete this note?';

  @override
  String get editorAddImage => 'Add an image';

  @override
  String get editorMoveNote => 'Move to a folder';

  @override
  String get editorMoreActions => 'More actions';

  @override
  String get editorUndoChanges => 'Discard changes';

  @override
  String get editorShare => 'Share';

  @override
  String get shareChooserTitle => 'Share note';

  @override
  String shareExported(String folder) {
    return 'PDF saved to $folder';
  }

  @override
  String get shareNotificationTitle => 'Note exported as PDF';

  @override
  String get shareNotificationBody => 'The PDF is in your notium folder:';

  @override
  String get shareOpenFolder => 'Open folder';

  @override
  String get shareFailed => 'Could not share the note.';

  @override
  String get shareVoiceNote => 'Voice message';

  @override
  String get shareVoiceMissing => 'Voice message not found';

  @override
  String get editorToggleBars => 'Show or hide the tools';

  @override
  String get notesTitle => 'All notes';

  @override
  String get notesEmpty => 'No notes yet.\nTap + to write your first one.';

  @override
  String get notesNew => 'New note';

  @override
  String get notesNewChecklist => 'New checklist';

  @override
  String get search => 'Search';

  @override
  String get searchHint => 'Search notes';

  @override
  String get foldersTitle => 'Folders';

  @override
  String get foldersEmpty => 'No folders.';

  @override
  String get foldersSearchHint => 'Search folders';

  @override
  String get foldersSearchNoResult => 'No folders found.';

  @override
  String get tagsTitle => 'Tags';

  @override
  String get tagsEmpty => 'No tags. Write #keyword in a note to create one.';

  @override
  String get tagsSearchHint => 'Search tags';

  @override
  String get tagsSearchNoResult => 'No tags found.';

  @override
  String get trashTitle => 'Trash';

  @override
  String get trashEmpty =>
      'The trash is empty.\nDeleted notes stay here for 30 days.';

  @override
  String notesSelected(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count notes selected',
      one: '1 note selected',
    );
    return '$_temp0';
  }

  @override
  String get notesDeleteSelected => 'Delete';

  @override
  String notesDeleteConfirm(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Delete these $count notes?',
      one: 'Delete this note?',
    );
    return '$_temp0';
  }

  @override
  String get notesDeleteDetail => 'They stay in the trash for 30 days.';

  @override
  String notesMovedToTrash(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count notes moved to the trash.',
      one: 'Note moved to the trash.',
    );
    return '$_temp0';
  }

  @override
  String get notesDeleteFailed => 'Deleting failed. Nothing was lost.';

  @override
  String notesMoved(int count, String folder) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count notes moved to “$folder”.',
      one: 'Note moved to “$folder”.',
    );
    return '$_temp0';
  }

  @override
  String get notesMoveFailed => 'Moving failed. Nothing was lost.';

  @override
  String get trashRestore => 'Restore';

  @override
  String get trashDeleteForever => 'Delete permanently';

  @override
  String trashDeleteForeverConfirm(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Delete these $count notes permanently?',
      one: 'Delete this note permanently?',
    );
    return '$_temp0';
  }

  @override
  String get trashDeleteForeverDetail =>
      'It can no longer be restored from the trash.';

  @override
  String trashSelected(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count notes selected',
      one: '1 note selected',
    );
    return '$_temp0';
  }

  @override
  String trashRestored(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count notes restored.',
      one: 'Note restored.',
    );
    return '$_temp0';
  }

  @override
  String trashDeleted(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count notes deleted permanently.',
      one: 'Note deleted permanently.',
    );
    return '$_temp0';
  }

  @override
  String get trashActionFailed => 'The operation failed. Nothing was lost.';

  @override
  String get trashCancelSelection => 'Cancel selection';

  @override
  String get trashSelect => 'Select';

  @override
  String get drawerSetupSync => 'Set up backup and sync';

  @override
  String drawerUpdateAvailable(String version) {
    return 'Version $version available';
  }

  @override
  String get drawerUpdateCheckFailed => 'Unable to check for updates';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get settingsDisplay => 'Display';

  @override
  String get settingsHomeScreen => 'Home screen';

  @override
  String get homeScreenNewNote => 'New note';

  @override
  String get homeScreenNotes => 'Notes list';

  @override
  String get homeScreenFolders => 'Folders list';

  @override
  String get settingsNotes => 'Notes';

  @override
  String get settingsDefaultFolder => 'Folder for new notes';

  @override
  String get settingsRootFolder => 'Main folder';

  @override
  String get settingsAuthor => 'Author';

  @override
  String get settingsAuthorName => 'Name';

  @override
  String get settingsAuthorEmail => 'Email address';

  @override
  String get settingsSync => 'Backup and sync';

  @override
  String get settingsSyncNotConfigured => 'Not set up';

  @override
  String get settingsVersion => 'Version';

  @override
  String get settingsCheckUpdates => 'Check for new versions';

  @override
  String get settingsCheckUpdatesHelp =>
      'Once a day, Notium checks notium.org. No data about you or your notes is sent.';

  @override
  String get settingsLicenses => 'Licenses';

  @override
  String get settingsLogs => 'Logs';

  @override
  String get syncSetupTitle => 'Backup and sync';

  @override
  String get comingSoon => 'Coming soon.';

  @override
  String get editorSaveFailed =>
      'Saving failed. The text was copied to the clipboard.';

  @override
  String get searchNoResult => 'No notes found.';

  @override
  String get syncNow => 'Sync';

  @override
  String get syncFailed => 'Sync failed. Try again';

  @override
  String get syncConflict =>
      'The same note changed on two devices. Choose the version to keep';

  @override
  String syncStepOf(int step) {
    return 'Step $step of 3';
  }

  @override
  String get syncIntroTitle => 'Find your notes on all your devices';

  @override
  String get syncIntroBody =>
      'Notium keeps a copy of your notes online, in a private space. If you lose your phone, your notes will be backed up.';

  @override
  String get syncIntroGit =>
      'Sync is built on Git, the tool developers around the world trust with their code.';

  @override
  String get syncContinue => 'Continue';

  @override
  String get syncServiceTitle => 'Choose a service';

  @override
  String get syncServiceRecommended => 'Recommended';

  @override
  String get syncServiceGitHub =>
      'The best-known service, owned by Microsoft. Notium takes care of everything.';

  @override
  String get syncServiceManual => 'Manual setup';

  @override
  String get syncServiceManualBody =>
      'For another service, a personal server, or a space you manage yourself.';

  @override
  String get syncAccountTitle => 'Do you have a GitHub account?';

  @override
  String get syncAccountYes => 'I have a GitHub account';

  @override
  String get syncAccountCreate => 'Create an account';

  @override
  String get syncAccountCreated => 'Is your account ready? Let\'s continue.';

  @override
  String get syncRefused =>
      'The authorization was refused on GitHub. Nothing was created.';

  @override
  String get syncCodeTitle =>
      'Enter this code on the GitHub page, then accept.';

  @override
  String get syncCodeOpen => 'Copy the code and open GitHub';

  @override
  String get syncCodeRenewed => 'The code has expired, here is a new one.';

  @override
  String get syncWaiting => 'Waiting for your approval on GitHub';

  @override
  String get syncInstallTitle =>
      'Last authorization: allow Notium to create your notes space.';

  @override
  String get syncInstallHelp =>
      'On the GitHub page, choose “All repositories”, then “Install”.';

  @override
  String get syncOpenGitHub => 'Open GitHub';

  @override
  String syncOpenFailed(String url) {
    return 'The browser could not be opened. Address: $url';
  }

  @override
  String get syncWorking => 'Notium is preparing your notes space…';

  @override
  String get syncRetry => 'Try again';

  @override
  String syncSpacePublic(String name) {
    return 'Your $name space is public: anyone could read your notes. Make it private on GitHub, then try again.';
  }

  @override
  String syncSpaceForeign(String name) {
    return 'Your $name space still exists, but Notium cannot use it.';
  }

  @override
  String syncSpaceUnreachable(String name) {
    return 'Your $name space exists, but Notium has no access to it. On GitHub, add it to the spaces allowed for Notium, then try again.';
  }

  @override
  String syncSpaceGone(String name) {
    return 'Your $name space no longer exists on GitHub. Create it again with the notes on this device?';
  }

  @override
  String syncOtherAccount(String account) {
    return 'This device is linked to a space of the $account account. Sign in with that account.';
  }

  @override
  String get syncChooseTitle => 'Where should your notes be kept?';

  @override
  String get syncChooseAccount => 'GitHub account:';

  @override
  String get syncChooseHelp =>
      'Already using Notium on another device? Choose the same space.';

  @override
  String get syncChooseNew => 'Create a new space';

  @override
  String syncChooseNewDetail(String name) {
    return 'Creates a private space named $name';
  }

  @override
  String get syncChooseName => 'Name of the new space';

  @override
  String syncChooseOthers(int count) {
    return 'Show my other spaces ($count)';
  }

  @override
  String get syncChooseExisting => 'Choose an existing space';

  @override
  String get syncChooseMissing => 'Allow more spaces on GitHub';

  @override
  String get syncChooseCreate => 'Create this space';

  @override
  String get syncChooseUse => 'Use this space';

  @override
  String get syncChoosePublic => 'Public: anyone could read your notes';

  @override
  String get syncChooseArchived => 'Archived';

  @override
  String get syncChooseForeign => 'Holds something other than Notium notes';

  @override
  String get syncChooseForeignPicked =>
      'This space holds something other than Notium notes. Choose another one.';

  @override
  String get syncChooseUnavailable =>
      'This space can no longer be used. Choose another one.';

  @override
  String get syncChooseNameInvalid =>
      'Use only unaccented letters, digits and hyphens.';

  @override
  String get syncChooseNameTaken => 'You already have a space with this name.';

  @override
  String syncChooseHidden(String name) {
    return 'A $name space already exists, but Notium has no access to it. Allow it on GitHub to use it, or give the new space another name.';
  }

  @override
  String syncMergeConfirm(int count, String name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'The $count notes on this device will be added to “$name”, which already holds notes. Nothing will be deleted.',
      one:
          'The note on this device will be added to “$name”, which already holds notes. Nothing will be deleted.',
    );
    return '$_temp0';
  }

  @override
  String get syncMerge => 'Combine the notes';

  @override
  String get syncSpaceRecreate => 'Create again';

  @override
  String get syncGitHubFailed =>
      'The setup did not complete. Check your connection, then try again. Your notes are still on this device.';

  @override
  String get syncManualCreate =>
      '1. At your Git host, create a private, empty repository, or use the one from your other devices.';

  @override
  String get syncManualAddress => '2. Copy its SSH address and paste it here.';

  @override
  String get syncManualKey =>
      '3. In the repository settings, add this deploy key, with write access. Without it, your notes will not be synced.';

  @override
  String get syncManualConnect => '4. Start the first sync.';

  @override
  String get syncAccessLost =>
      'Notium no longer has access to your notes online. They are still on this device.';

  @override
  String get syncAccessLostManual =>
      'Check that the key below is still authorized on your host.';

  @override
  String get syncReconnect => 'Reconnect';

  @override
  String get syncChangeService => 'Change service';

  @override
  String get syncRemoveKeyTitle => 'Remove this device\'s key';

  @override
  String syncRemoveKeyUnnamed(String fingerprint) {
    return 'Sync disconnected. Your notes are still here. To remove all access from this device, delete its key on GitHub. It is the one showing: $fingerprint';
  }

  @override
  String syncRemoveKeyBody(String name) {
    return 'Sync disconnected. Your notes are still here. To remove all access from this device, delete its key on GitHub: “$name”.';
  }

  @override
  String get syncLater => 'Later';

  @override
  String get syncAddressLabel => 'SSH address';

  @override
  String get syncAddressExample => 'git@example.org:me/notes.git';

  @override
  String get syncAddressInvalid =>
      'This is not an SSH address. Example: git@example.org:me/notes.git';

  @override
  String get syncCopyKey => 'Copy key';

  @override
  String get syncKeyUnavailable =>
      'The system\'s secure storage is not available. The key cannot be created.';

  @override
  String get syncConnect => 'Sync my notes';

  @override
  String get syncConnected => 'Your notes are synced.';

  @override
  String get syncConnectFailed =>
      'The connection failed. Check the address, the key and its write access.';

  @override
  String get syncUnsupportedFormat =>
      'This repository uses the SHA-256 format, which Notium cannot sync yet. Create a repository in the SHA-1 format.';

  @override
  String trashDeletedOn(String date, int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days days left',
      one: '1 day left',
      zero: 'permanently deleted at next start',
    );
    return 'Deleted on $date · $_temp0';
  }

  @override
  String get checklistTitleHint => 'Title';

  @override
  String get checklistTaskHint => 'Task';

  @override
  String get checklistAddTask => 'Add';

  @override
  String get checklistRemoveTask => 'Remove task';

  @override
  String get checklistMoveTask => 'Move task';

  @override
  String get checklistDeleteConfirmTitle => 'Delete this list?';

  @override
  String get editorImageCamera => 'Take a photo';

  @override
  String get editorImageGallery => 'Choose an image';

  @override
  String get editorImageFailed => 'Could not add the image.';

  @override
  String get imageNotFound => 'Image not found';

  @override
  String get foldersNew => 'New folder';

  @override
  String get foldersNewSubfolder => 'New subfolder';

  @override
  String get foldersRename => 'Rename';

  @override
  String get foldersDelete => 'Delete';

  @override
  String get foldersActions => 'Folder actions';

  @override
  String get foldersExpand => 'Expand';

  @override
  String get foldersCollapse => 'Collapse';

  @override
  String get foldersNameLabel => 'Folder name';

  @override
  String get foldersNameInvalid =>
      'This name is not allowed: no leading dot, and none of / \\ : * ? \" < > |.';

  @override
  String get foldersNameTaken => 'A folder with this name already exists here.';

  @override
  String get foldersCreate => 'Create';

  @override
  String foldersSelected(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count folders selected',
      one: '1 folder selected',
    );
    return '$_temp0';
  }

  @override
  String foldersDeleteConfirm(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Delete these $count folders?',
      one: 'Delete this folder?',
    );
    return '$_temp0';
  }

  @override
  String get foldersDeleteDetail =>
      'Their notes, subfolders included, go to the trash.';

  @override
  String foldersDeleted(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count folders deleted. Their notes are in the trash.',
      one: 'Folder deleted. Its notes are in the trash.',
    );
    return '$_temp0';
  }

  @override
  String get foldersCreateFailed => 'Could not create the folder.';

  @override
  String get foldersRenameFailed => 'Could not rename the folder.';

  @override
  String get foldersDeleteFailed => 'Could not delete the folder.';

  @override
  String get folderNotesEmpty => 'No notes in this folder.';

  @override
  String get foldersRoot => 'Notes (root)';

  @override
  String get editorMoveTitle => 'Move to';

  @override
  String editorMoved(String folder) {
    return 'Note moved to “$folder”.';
  }

  @override
  String get editorMoveFailed => 'Could not move the note.';

  @override
  String settingsSyncAddress(String address) {
    return 'Address: $address';
  }

  @override
  String get settingsAuthorHelp =>
      'Only used in the notes history. Leave empty for the default value.';

  @override
  String get settingsAuthorEmailInvalid => 'This e-mail address is not valid.';

  @override
  String get settingsSave => 'Save';

  @override
  String get syncSettingsAddress => 'SSH address';

  @override
  String get syncSettingsStatus => 'Status';

  @override
  String get syncStatusIdle => 'Up to date';

  @override
  String get syncStatusRunning => 'Syncing';

  @override
  String get syncStatusFailed => 'Last sync failed';

  @override
  String get syncStatusConflict => 'Conflict: a note changed on two devices';

  @override
  String get syncSettingsPublicKey => 'Public key';

  @override
  String get syncKeyCopied => 'Key copied.';

  @override
  String get syncChangeAddress => 'Change address';

  @override
  String get syncDisconnect => 'Disconnect';

  @override
  String get syncDisconnectTitle => 'Disconnect the sync service?';

  @override
  String get syncDisconnectDetail =>
      'Your notes stay on this device, with their history. They will no longer be backed up or synced until a service is connected. Nothing is deleted at the host.';

  @override
  String get syncDisconnected =>
      'Sync disconnected. Your notes are still here.';

  @override
  String get syncDisconnectFailed => 'Could not disconnect the service.';

  @override
  String get logsTitle => 'Logs';

  @override
  String get logsEmpty => 'No log lines that day.';

  @override
  String get logsNone => 'The log is empty.';

  @override
  String get logsCopy => 'Copy';

  @override
  String get logsCopied => 'Day\'s log copied.';

  @override
  String get logsDay => 'Day';

  @override
  String get logsPrivacy =>
      'The log stays on this device. It contains neither the names nor the text of your notes.';

  @override
  String get syncOffline => 'No connection. Sync will resume on its own.';

  @override
  String get syncStatusOffline => 'No connection';

  @override
  String get conflictTitle => 'Conflicting notes';

  @override
  String get conflictIntro =>
      'These notes were changed on this device and on another one. Open each of them to compare both versions, choose, then apply.';

  @override
  String get conflictPending => 'To choose';

  @override
  String get conflictShowLocal => 'This device';

  @override
  String get conflictShowRemote => 'Other device';

  @override
  String get conflictKeepLocal => 'Keep this device\'s version';

  @override
  String get conflictKeepRemote => 'Keep the other device\'s version';

  @override
  String get conflictKeepBoth => 'Keep both';

  @override
  String get conflictKeepDeletion => 'Keep it deleted';

  @override
  String get conflictKeepNote => 'Keep the note';

  @override
  String get conflictDeletedHere => 'This note was deleted on this device.';

  @override
  String get conflictDeletedThere =>
      'This note was deleted on the other device.';

  @override
  String get conflictDiffHint =>
      'Highlighted lines differ from the other version.';

  @override
  String get conflictBothHint =>
      'The other device\'s version becomes a new note.';

  @override
  String get conflictApply => 'Apply';

  @override
  String get conflictChanged =>
      'The notes changed again in the meantime. Choose again.';

  @override
  String get conflictNone => 'No more conflicting notes.';

  @override
  String get conflictFailed =>
      'Applying the choices failed. They are kept: try again.';

  @override
  String get editorAddVoice => 'Record a voice message';

  @override
  String get voiceRecording => 'Recording';

  @override
  String get voicePaused => 'Paused';

  @override
  String get voicePause => 'Pause';

  @override
  String get voiceResume => 'Resume';

  @override
  String get voiceDelete => 'Delete the recording';

  @override
  String get voiceStop => 'Stop and add to the note';

  @override
  String get voicePlay => 'Play';

  @override
  String get voiceNotFound => 'Recording not found';

  @override
  String get voicePermissionDenied => 'Notium has no access to the microphone.';

  @override
  String get voiceFailed => 'The recording failed.';

  @override
  String get voiceBack => 'Back 10 seconds';

  @override
  String get voiceForward => 'Forward 10 seconds';
}
