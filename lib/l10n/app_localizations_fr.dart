// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for French (`fr`).
class AppLocalizationsFr extends AppLocalizations {
  AppLocalizationsFr([String locale = 'fr']) : super(locale);

  @override
  String get appTitle => 'Notium';

  @override
  String get onboardingPage1Title => 'Concentrez-vous sur l\'essentiel';

  @override
  String get onboardingPage1Body =>
      'Notium est un carnet de notes simple et privé : vos idées, rien d\'autre.';

  @override
  String get onboardingPage2Title => 'Sans distraction';

  @override
  String get onboardingPage2Body =>
      'L\'application s\'ouvre sur une page blanche. Écrivez, c\'est tout.';

  @override
  String get onboardingPage3Title => 'Vos notes vous appartiennent';

  @override
  String get onboardingPage3Body =>
      'Vos notes sont stockées en texte. Synchronisez-les avec le service de votre choix.';

  @override
  String get onboardingSkip => 'Passer';

  @override
  String get onboardingNext => 'Suivant';

  @override
  String get onboardingStart => 'Commencer';

  @override
  String get editorHint =>
      'Écrivez ici. Double-tapez pour afficher les outils.';

  @override
  String get editorSave => 'Valider';

  @override
  String get editorDelete => 'Supprimer';

  @override
  String get editorDeleteConfirmTitle => 'Supprimer cette note ?';

  @override
  String get editorAddImage => 'Ajouter une image';

  @override
  String get editorMoveNote => 'Déplacer vers un dossier';

  @override
  String get editorMoreActions => 'Plus d\'actions';

  @override
  String get editorUndoChanges => 'Annuler les modifications';

  @override
  String get editorShare => 'Partager';

  @override
  String get shareChooserTitle => 'Partager la note';

  @override
  String shareExported(String folder) {
    return 'PDF enregistré dans $folder';
  }

  @override
  String get shareNotificationTitle => 'Note exportée en PDF';

  @override
  String get shareNotificationBody => 'Le PDF est dans votre dossier notium :';

  @override
  String get shareOpenFolder => 'Ouvrir le dossier';

  @override
  String get shareFailed => 'Impossible de partager la note.';

  @override
  String get shareVoiceNote => 'Message vocal';

  @override
  String get shareVoiceMissing => 'Message vocal introuvable';

  @override
  String get editorToggleBars => 'Afficher ou masquer les outils';

  @override
  String get notesTitle => 'Toutes les notes';

  @override
  String get notesEmpty =>
      'Aucune note pour l\'instant.\nTouchez + pour écrire la première.';

  @override
  String get notesNew => 'Nouvelle note';

  @override
  String get notesNewChecklist => 'Nouvelle liste de tâches';

  @override
  String get search => 'Rechercher';

  @override
  String get searchHint => 'Rechercher dans les notes';

  @override
  String get foldersTitle => 'Dossiers';

  @override
  String get foldersEmpty => 'Aucun dossier.';

  @override
  String get foldersSearchHint => 'Rechercher dans les dossiers';

  @override
  String get foldersSearchNoResult => 'Aucun dossier trouvé.';

  @override
  String get tagsTitle => 'Tags';

  @override
  String get tagsEmpty =>
      'Aucun tag. Écrivez #motclé dans une note pour en créer un.';

  @override
  String get tagsSearchHint => 'Rechercher dans les tags';

  @override
  String get tagsSearchNoResult => 'Aucun tag trouvé.';

  @override
  String get trashTitle => 'Corbeille';

  @override
  String get trashEmpty =>
      'La corbeille est vide.\nLes notes supprimées y restent 30 jours.';

  @override
  String notesSelected(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count notes sélectionnées',
      one: '1 note sélectionnée',
    );
    return '$_temp0';
  }

  @override
  String get notesDeleteSelected => 'Supprimer';

  @override
  String notesDeleteConfirm(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Supprimer ces $count notes ?',
      one: 'Supprimer cette note ?',
    );
    return '$_temp0';
  }

  @override
  String get notesDeleteDetail => 'Elles restent 30 jours dans la corbeille.';

  @override
  String notesMovedToTrash(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count notes déplacées dans la corbeille.',
      one: 'Note déplacée dans la corbeille.',
    );
    return '$_temp0';
  }

  @override
  String get notesDeleteFailed =>
      'La suppression a échoué. Rien n\'a été perdu.';

  @override
  String notesMoved(int count, String folder) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count notes déplacées dans « $folder ».',
      one: 'Note déplacée dans « $folder ».',
    );
    return '$_temp0';
  }

  @override
  String get notesMoveFailed => 'Le déplacement a échoué. Rien n\'a été perdu.';

  @override
  String get trashRestore => 'Restaurer';

  @override
  String get trashDeleteForever => 'Supprimer définitivement';

  @override
  String trashDeleteForeverConfirm(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Supprimer définitivement ces $count notes ?',
      one: 'Supprimer définitivement cette note ?',
    );
    return '$_temp0';
  }

  @override
  String get trashDeleteForeverDetail =>
      'Elle ne pourra plus être restaurée depuis la corbeille.';

  @override
  String trashSelected(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count notes sélectionnées',
      one: '1 note sélectionnée',
    );
    return '$_temp0';
  }

  @override
  String trashRestored(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count notes restaurées.',
      one: 'Note restaurée.',
    );
    return '$_temp0';
  }

  @override
  String trashDeleted(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count notes supprimées définitivement.',
      one: 'Note supprimée définitivement.',
    );
    return '$_temp0';
  }

  @override
  String get trashActionFailed => 'L\'opération a échoué. Rien n\'a été perdu.';

  @override
  String get trashCancelSelection => 'Annuler la sélection';

  @override
  String get trashSelect => 'Sélectionner';

  @override
  String get drawerSetupSync =>
      'Configurer la sauvegarde et la synchronisation';

  @override
  String drawerUpdateAvailable(String version) {
    return 'Version $version disponible';
  }

  @override
  String get drawerUpdateCheckFailed =>
      'Vérification des mises à jour impossible';

  @override
  String get settingsTitle => 'Réglages';

  @override
  String get settingsDisplay => 'Affichage';

  @override
  String get settingsHomeScreen => 'Écran d\'accueil';

  @override
  String get homeScreenNewNote => 'Nouvelle note';

  @override
  String get homeScreenNotes => 'Liste des notes';

  @override
  String get homeScreenFolders => 'Liste des dossiers';

  @override
  String get settingsNotes => 'Notes';

  @override
  String get settingsDefaultFolder => 'Dossier des nouvelles notes';

  @override
  String get settingsRootFolder => 'Dossier principal';

  @override
  String get settingsAuthor => 'Auteur';

  @override
  String get settingsAuthorName => 'Nom';

  @override
  String get settingsAuthorEmail => 'Adresse e-mail';

  @override
  String get settingsSync => 'Sauvegarde et synchronisation';

  @override
  String get settingsSyncNotConfigured => 'Non configurée';

  @override
  String get settingsVersion => 'Version';

  @override
  String get settingsCheckUpdates => 'Vérifier les nouvelles versions';

  @override
  String get settingsCheckUpdatesHelp =>
      'Une fois par jour, Notium consulte notium.org. Aucune donnée sur vous ou vos notes n\'est envoyée.';

  @override
  String get settingsLicenses => 'Licences';

  @override
  String get settingsLogs => 'Journaux';

  @override
  String get syncSetupTitle => 'Sauvegarde et synchronisation';

  @override
  String get comingSoon => 'Bientôt disponible.';

  @override
  String get editorSaveFailed =>
      'Échec de l\'enregistrement. Le texte a été copié dans le presse-papiers.';

  @override
  String get searchNoResult => 'Aucune note trouvée.';

  @override
  String get syncNow => 'Synchroniser';

  @override
  String get syncFailed => 'Échec de la synchronisation. Réessayer';

  @override
  String get syncConflict =>
      'La même note a changé sur deux appareils. Choisir la version à garder';

  @override
  String syncStepOf(int step) {
    return 'Étape $step sur 3';
  }

  @override
  String get syncIntroTitle => 'Retrouvez vos notes sur tous vos appareils';

  @override
  String get syncIntroBody =>
      'Notium garde une copie de vos notes en ligne, dans un espace privé. Si vous perdez votre téléphone, vos notes seront sauvegardées.';

  @override
  String get syncIntroGit =>
      'La synchronisation repose sur Git, l\'outil auquel les développeurs du monde entier confient leur code.';

  @override
  String get syncContinue => 'Continuer';

  @override
  String get syncServiceTitle => 'Choisissez un service';

  @override
  String get syncServiceRecommended => 'Conseillé';

  @override
  String get syncServiceGitHub =>
      'Le service le plus connu, qui appartient à Microsoft. Notium s\'occupe de tout.';

  @override
  String get syncServiceManual => 'Configuration manuelle';

  @override
  String get syncServiceManualBody =>
      'Pour un autre service, un serveur personnel, ou un espace que vous gérez vous-même.';

  @override
  String get syncAccountTitle => 'Avez-vous un compte GitHub ?';

  @override
  String get syncAccountYes => 'J\'ai un compte GitHub';

  @override
  String get syncAccountCreate => 'Créer un compte';

  @override
  String get syncAccountCreated => 'Votre compte est créé ? Continuons.';

  @override
  String get syncRefused =>
      'L\'autorisation a été refusée sur GitHub. Rien n\'a été créé.';

  @override
  String get syncCodeTitle =>
      'Saisissez ce code sur la page de GitHub, puis acceptez.';

  @override
  String get syncCodeOpen => 'Copier le code et ouvrir GitHub';

  @override
  String get syncCodeRenewed => 'Le code a expiré, en voici un nouveau.';

  @override
  String get syncWaiting => 'En attente de votre accord sur GitHub';

  @override
  String get syncInstallTitle =>
      'Dernière autorisation : permettez à Notium de créer votre espace de notes.';

  @override
  String get syncInstallHelp =>
      'Sur la page de GitHub, choisissez « All repositories », puis « Install ».';

  @override
  String get syncOpenGitHub => 'Ouvrir GitHub';

  @override
  String syncOpenFailed(String url) {
    return 'Impossible d\'ouvrir le navigateur. Adresse : $url';
  }

  @override
  String get syncWorking => 'Notium prépare votre espace de notes…';

  @override
  String get syncRetry => 'Réessayer';

  @override
  String syncSpacePublic(String name) {
    return 'Votre espace $name est public : tout le monde pourrait lire vos notes. Rendez-le privé sur GitHub, puis réessayez.';
  }

  @override
  String syncSpaceForeign(String name) {
    return 'Votre espace $name existe toujours, mais Notium ne peut pas l\'utiliser.';
  }

  @override
  String syncSpaceUnreachable(String name) {
    return 'Votre espace $name existe, mais Notium n\'y a pas accès. Sur GitHub, ajoutez-le aux espaces autorisés pour Notium, puis réessayez.';
  }

  @override
  String syncSpaceGone(String name) {
    return 'Votre espace $name n\'existe plus sur GitHub. Le recréer avec les notes de cet appareil ?';
  }

  @override
  String syncOtherAccount(String account) {
    return 'Cet appareil est relié à un espace du compte $account. Connectez-vous avec ce compte.';
  }

  @override
  String get syncChooseTitle => 'Où garder vos notes ?';

  @override
  String get syncChooseAccount => 'Compte GitHub :';

  @override
  String get syncChooseHelp =>
      'Vous utilisez déjà Notium sur un autre appareil ? Choisissez le même espace.';

  @override
  String get syncChooseNew => 'Créer un nouvel espace';

  @override
  String syncChooseNewDetail(String name) {
    return 'Crée un espace privé nommé $name';
  }

  @override
  String get syncChooseName => 'Nom du nouvel espace';

  @override
  String syncChooseOthers(int count) {
    return 'Voir mes autres espaces ($count)';
  }

  @override
  String get syncChooseExisting => 'Choisir un espace existant';

  @override
  String get syncChooseMissing => 'Autoriser d\'autres espaces sur GitHub';

  @override
  String get syncChooseCreate => 'Créer cet espace';

  @override
  String get syncChooseUse => 'Utiliser cet espace';

  @override
  String get syncChoosePublic =>
      'Public : tout le monde pourrait lire vos notes';

  @override
  String get syncChooseArchived => 'Archivé';

  @override
  String get syncChooseForeign => 'Contient autre chose que des notes Notium';

  @override
  String get syncChooseForeignPicked =>
      'Cet espace contient autre chose que des notes Notium. Choisissez-en un autre.';

  @override
  String get syncChooseUnavailable =>
      'Cet espace ne peut plus être utilisé. Choisissez-en un autre.';

  @override
  String get syncChooseNameInvalid =>
      'Utilisez seulement des lettres sans accent, des chiffres et des tirets.';

  @override
  String get syncChooseNameTaken => 'Vous avez déjà un espace de ce nom.';

  @override
  String syncChooseHidden(String name) {
    return 'Un espace $name existe déjà, mais Notium n\'y a pas accès. Autorisez-le sur GitHub pour l\'utiliser, ou donnez un autre nom au nouvel espace.';
  }

  @override
  String syncMergeConfirm(int count, String name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Les $count notes de cet appareil seront ajoutées à « $name », qui contient déjà des notes. Rien ne sera supprimé.',
      one:
          'La note de cet appareil sera ajoutée à « $name », qui contient déjà des notes. Rien ne sera supprimé.',
    );
    return '$_temp0';
  }

  @override
  String get syncMerge => 'Réunir les notes';

  @override
  String get syncSpaceRecreate => 'Recréer';

  @override
  String get syncGitHubFailed =>
      'La mise en place n\'a pas abouti. Vérifiez votre connexion, puis réessayez. Vos notes sont toujours sur cet appareil.';

  @override
  String get syncManualCreate =>
      '1. Chez votre hébergeur, créez un dépôt privé et vide, ou reprenez celui de vos autres appareils.';

  @override
  String get syncManualAddress => '2. Copiez son adresse SSH et collez-la ici.';

  @override
  String get syncManualKey =>
      '3. Dans les réglages du dépôt, ajoutez cette clé de déploiement, avec le droit d\'écriture. Sans ce droit, vos notes ne seront pas synchronisées.';

  @override
  String get syncManualConnect => '4. Lancez la première synchronisation.';

  @override
  String get syncAccessLost =>
      'Notium n\'a plus accès à vos notes en ligne. Elles sont toujours sur cet appareil.';

  @override
  String get syncAccessLostManual =>
      'Vérifiez que la clé ci-dessous est toujours autorisée chez votre hébergeur.';

  @override
  String get syncReconnect => 'Reconnecter';

  @override
  String get syncChangeService => 'Changer de service';

  @override
  String get syncRemoveKeyTitle => 'Retirer la clé de cet appareil';

  @override
  String syncRemoveKeyUnnamed(String fingerprint) {
    return 'Synchronisation dissociée. Vos notes sont toujours là. Pour que cet appareil n\'ait plus aucun accès, supprimez sa clé sur GitHub. C\'est celle qui affiche : $fingerprint';
  }

  @override
  String syncRemoveKeyBody(String name) {
    return 'Synchronisation dissociée. Vos notes sont toujours là. Pour que cet appareil n\'ait plus aucun accès, supprimez sa clé sur GitHub : « $name ».';
  }

  @override
  String get syncLater => 'Plus tard';

  @override
  String get syncAddressLabel => 'Adresse SSH';

  @override
  String get syncAddressExample => 'git@example.org:moi/notes.git';

  @override
  String get syncAddressInvalid =>
      'Cette adresse n\'est pas une adresse SSH. Exemple : git@example.org:moi/notes.git';

  @override
  String get syncCopyKey => 'Copier la clé';

  @override
  String get syncKeyUnavailable =>
      'Le coffre sécurisé du système est inaccessible. La clé ne peut pas être créée.';

  @override
  String get syncConnect => 'Synchroniser mes notes';

  @override
  String get syncConnected => 'Vos notes sont synchronisées.';

  @override
  String get syncConnectFailed =>
      'La connexion a échoué. Vérifiez l\'adresse, la clé et son droit d\'écriture.';

  @override
  String get syncUnsupportedFormat =>
      'Ce dépôt utilise le format SHA-256, que Notium ne sait pas encore synchroniser. Créez un dépôt au format SHA-1.';

  @override
  String trashDeletedOn(String date, int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'encore $days jours',
      one: 'encore 1 jour',
      zero: 'supprimée définitivement au prochain démarrage',
    );
    return 'Supprimée le $date · $_temp0';
  }

  @override
  String get checklistTitleHint => 'Titre';

  @override
  String get checklistTaskHint => 'Tâche';

  @override
  String get checklistAddTask => 'Ajouter';

  @override
  String get checklistRemoveTask => 'Retirer la tâche';

  @override
  String get checklistMoveTask => 'Déplacer la tâche';

  @override
  String get checklistDeleteConfirmTitle => 'Supprimer cette liste ?';

  @override
  String get editorImageCamera => 'Prendre une photo';

  @override
  String get editorImageGallery => 'Choisir une image';

  @override
  String get editorImageFailed => 'Impossible d\'ajouter l\'image.';

  @override
  String get imageNotFound => 'Image introuvable';

  @override
  String get foldersNew => 'Nouveau dossier';

  @override
  String get foldersNewSubfolder => 'Nouveau sous-dossier';

  @override
  String get foldersRename => 'Renommer';

  @override
  String get foldersDelete => 'Supprimer';

  @override
  String get foldersActions => 'Actions du dossier';

  @override
  String get foldersExpand => 'Déplier';

  @override
  String get foldersCollapse => 'Replier';

  @override
  String get foldersNameLabel => 'Nom du dossier';

  @override
  String get foldersNameInvalid =>
      'Ce nom n\'est pas possible : pas de point au début, ni de / \\ : * ? \" < > |.';

  @override
  String get foldersNameTaken => 'Un dossier porte déjà ce nom ici.';

  @override
  String get foldersCreate => 'Créer';

  @override
  String foldersSelected(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count dossiers sélectionnés',
      one: '1 dossier sélectionné',
    );
    return '$_temp0';
  }

  @override
  String foldersDeleteConfirm(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Supprimer ces $count dossiers ?',
      one: 'Supprimer ce dossier ?',
    );
    return '$_temp0';
  }

  @override
  String get foldersDeleteDetail =>
      'Leurs notes, sous-dossiers compris, partent dans la corbeille.';

  @override
  String foldersDeleted(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count dossiers supprimés. Leurs notes sont dans la corbeille.',
      one: 'Dossier supprimé. Ses notes sont dans la corbeille.',
    );
    return '$_temp0';
  }

  @override
  String get foldersCreateFailed => 'Impossible de créer le dossier.';

  @override
  String get foldersRenameFailed => 'Impossible de renommer le dossier.';

  @override
  String get foldersDeleteFailed => 'Impossible de supprimer le dossier.';

  @override
  String get folderNotesEmpty => 'Aucune note dans ce dossier.';

  @override
  String get foldersRoot => 'Notes (racine)';

  @override
  String get editorMoveTitle => 'Déplacer vers';

  @override
  String editorMoved(String folder) {
    return 'Note déplacée dans « $folder ».';
  }

  @override
  String get editorMoveFailed => 'Impossible de déplacer la note.';

  @override
  String settingsSyncAddress(String address) {
    return 'Adresse : $address';
  }

  @override
  String get settingsAuthorHelp =>
      'Utilisé seulement dans l\'historique des notes. Laissez vide pour la valeur par défaut.';

  @override
  String get settingsAuthorEmailInvalid =>
      'Cette adresse e-mail n\'est pas valable.';

  @override
  String get settingsSave => 'Enregistrer';

  @override
  String get syncSettingsAddress => 'Adresse SSH';

  @override
  String get syncSettingsStatus => 'État';

  @override
  String get syncStatusIdle => 'À jour';

  @override
  String get syncStatusRunning => 'Synchronisation en cours';

  @override
  String get syncStatusFailed => 'Échec de la dernière synchronisation';

  @override
  String get syncStatusConflict =>
      'Conflit : une note a changé sur deux appareils';

  @override
  String get syncSettingsPublicKey => 'Clé publique';

  @override
  String get syncKeyCopied => 'Clé copiée.';

  @override
  String get syncChangeAddress => 'Changer d\'adresse';

  @override
  String get syncDisconnect => 'Dissocier';

  @override
  String get syncDisconnectTitle => 'Dissocier le service de synchronisation ?';

  @override
  String get syncDisconnectDetail =>
      'Vos notes restent sur cet appareil, avec leur historique. Elles ne seront plus sauvegardées ni synchronisées tant qu\'aucun service n\'est relié. Rien n\'est supprimé chez l\'hébergeur.';

  @override
  String get syncDisconnected =>
      'Synchronisation dissociée. Vos notes sont toujours là.';

  @override
  String get syncDisconnectFailed => 'Impossible de dissocier le service.';

  @override
  String get logsTitle => 'Journaux';

  @override
  String get logsEmpty => 'Aucune ligne de journal ce jour-là.';

  @override
  String get logsNone => 'Le journal est vide.';

  @override
  String get logsCopy => 'Copier';

  @override
  String get logsCopied => 'Journal du jour copié.';

  @override
  String get logsDay => 'Jour';

  @override
  String get logsPrivacy =>
      'Le journal reste sur cet appareil. Il ne contient ni le nom ni le texte de vos notes.';

  @override
  String get syncOffline =>
      'Pas de connexion. La synchronisation reprendra d\'elle-même.';

  @override
  String get syncStatusOffline => 'Pas de connexion';

  @override
  String get conflictTitle => 'Notes en conflit';

  @override
  String get conflictIntro =>
      'Ces notes ont été modifiées sur cet appareil et sur un autre. Ouvrez chacune pour comparer les deux versions, choisissez, puis appliquez.';

  @override
  String get conflictPending => 'À choisir';

  @override
  String get conflictShowLocal => 'Cet appareil';

  @override
  String get conflictShowRemote => 'Autre appareil';

  @override
  String get conflictKeepLocal => 'Garder la version de cet appareil';

  @override
  String get conflictKeepRemote => 'Garder la version de l\'autre appareil';

  @override
  String get conflictKeepBoth => 'Garder les deux';

  @override
  String get conflictKeepDeletion => 'Garder la suppression';

  @override
  String get conflictKeepNote => 'Garder la note';

  @override
  String get conflictDeletedHere =>
      'Cette note a été supprimée sur cet appareil.';

  @override
  String get conflictDeletedThere =>
      'Cette note a été supprimée sur l\'autre appareil.';

  @override
  String get conflictDiffHint =>
      'Les lignes surlignées diffèrent de l\'autre version.';

  @override
  String get conflictBothHint =>
      'La version de l\'autre appareil devient une nouvelle note.';

  @override
  String get conflictApply => 'Appliquer';

  @override
  String get conflictChanged =>
      'Les notes ont encore changé entre-temps. Choisissez à nouveau.';

  @override
  String get conflictNone => 'Plus aucune note en conflit.';

  @override
  String get conflictFailed =>
      'La résolution a échoué. Vos choix sont conservés : réessayez.';

  @override
  String get editorAddVoice => 'Enregistrer un message vocal';

  @override
  String get voiceRecording => 'Enregistrement en cours';

  @override
  String get voicePaused => 'En pause';

  @override
  String get voicePause => 'Pause';

  @override
  String get voiceResume => 'Reprendre';

  @override
  String get voiceDelete => 'Supprimer l\'enregistrement';

  @override
  String get voiceStop => 'Arrêter et ajouter à la note';

  @override
  String get voicePlay => 'Écouter';

  @override
  String get voiceNotFound => 'Enregistrement introuvable';

  @override
  String get voicePermissionDenied => 'Notium n\'a pas accès au micro.';

  @override
  String get voiceFailed => 'L\'enregistrement a échoué.';

  @override
  String get voiceBack => 'Reculer de 10 secondes';

  @override
  String get voiceForward => 'Avancer de 10 secondes';
}
