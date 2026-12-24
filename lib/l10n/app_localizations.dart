import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_fr.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('fr'),
  ];

  /// Nom de l'application
  ///
  /// In fr, this message translates to:
  /// **'Notium'**
  String get appTitle;

  /// Présentation, page 1
  ///
  /// In fr, this message translates to:
  /// **'Concentrez-vous sur l\'essentiel'**
  String get onboardingPage1Title;

  /// Présentation, page 1
  ///
  /// In fr, this message translates to:
  /// **'Notium est un carnet de notes simple et privé : vos idées, rien d\'autre.'**
  String get onboardingPage1Body;

  /// Présentation, page 2
  ///
  /// In fr, this message translates to:
  /// **'Sans distraction'**
  String get onboardingPage2Title;

  /// Présentation, page 2
  ///
  /// In fr, this message translates to:
  /// **'L\'application s\'ouvre sur une page blanche. Écrivez, c\'est tout.'**
  String get onboardingPage2Body;

  /// Présentation, page 3 (ne doit pas contenir le mot Git, CA-S02-2)
  ///
  /// In fr, this message translates to:
  /// **'Vos notes vous appartiennent'**
  String get onboardingPage3Title;

  /// Présentation, page 3 (D-24 ; ne doit pas contenir le mot Git)
  ///
  /// In fr, this message translates to:
  /// **'Vos notes sont stockées en texte. Synchronisez-les avec le service de votre choix.'**
  String get onboardingPage3Body;

  /// Bouton de la présentation
  ///
  /// In fr, this message translates to:
  /// **'Passer'**
  String get onboardingSkip;

  /// Bouton de la présentation
  ///
  /// In fr, this message translates to:
  /// **'Suivant'**
  String get onboardingNext;

  /// Bouton de la dernière page
  ///
  /// In fr, this message translates to:
  /// **'Commencer'**
  String get onboardingStart;

  /// Invite de la zone de saisie (formulation provisoire, S03)
  ///
  /// In fr, this message translates to:
  /// **'Écrivez ici. Double-tapez pour afficher les outils.'**
  String get editorHint;

  /// Bouton ✓ de l'éditeur : enregistre et ferme
  ///
  /// In fr, this message translates to:
  /// **'Valider'**
  String get editorSave;

  /// Supprimer la note
  ///
  /// In fr, this message translates to:
  /// **'Supprimer'**
  String get editorDelete;

  /// Confirmation de suppression
  ///
  /// In fr, this message translates to:
  /// **'Supprimer cette note ?'**
  String get editorDeleteConfirmTitle;

  /// Barre du bas
  ///
  /// In fr, this message translates to:
  /// **'Ajouter une image'**
  String get editorAddImage;

  /// Barre du bas
  ///
  /// In fr, this message translates to:
  /// **'Déplacer vers un dossier'**
  String get editorMoveNote;

  /// Menu ⋮
  ///
  /// In fr, this message translates to:
  /// **'Plus d\'actions'**
  String get editorMoreActions;

  /// Menu ⋮
  ///
  /// In fr, this message translates to:
  /// **'Annuler les modifications'**
  String get editorUndoChanges;

  /// Menu ⋮
  ///
  /// In fr, this message translates to:
  /// **'Partager'**
  String get editorShare;

  /// Titre de la feuille de partage d'Android
  ///
  /// In fr, this message translates to:
  /// **'Partager la note'**
  String get shareChooserTitle;

  /// PC : message après l'export du PDF
  ///
  /// In fr, this message translates to:
  /// **'PDF enregistré dans {folder}'**
  String shareExported(String folder);

  /// PC : titre de la notification du bureau
  ///
  /// In fr, this message translates to:
  /// **'Note exportée en PDF'**
  String get shareNotificationTitle;

  /// PC : texte de la notification, suivi du chemin du fichier
  ///
  /// In fr, this message translates to:
  /// **'Le PDF est dans votre dossier notium :'**
  String get shareNotificationBody;

  /// PC : bouton du message et de la notification
  ///
  /// In fr, this message translates to:
  /// **'Ouvrir le dossier'**
  String get shareOpenFolder;

  /// Échec de la création ou du partage du PDF
  ///
  /// In fr, this message translates to:
  /// **'Impossible de partager la note.'**
  String get shareFailed;

  /// PDF : devant le nom d'un enregistrement vocal joint au PDF
  ///
  /// In fr, this message translates to:
  /// **'Message vocal'**
  String get shareVoiceNote;

  /// PDF : enregistrement vocal dont le fichier manque
  ///
  /// In fr, this message translates to:
  /// **'Message vocal introuvable'**
  String get shareVoiceMissing;

  /// Libellé d'accessibilité du raccourci Ctrl + .
  ///
  /// In fr, this message translates to:
  /// **'Afficher ou masquer les outils'**
  String get editorToggleBars;

  /// Titre de la liste des notes
  ///
  /// In fr, this message translates to:
  /// **'Toutes les notes'**
  String get notesTitle;

  /// Liste vide
  ///
  /// In fr, this message translates to:
  /// **'Aucune note pour l\'instant.\nTouchez + pour écrire la première.'**
  String get notesEmpty;

  /// Bouton +
  ///
  /// In fr, this message translates to:
  /// **'Nouvelle note'**
  String get notesNew;

  /// Barre du bas de la liste
  ///
  /// In fr, this message translates to:
  /// **'Nouvelle liste de tâches'**
  String get notesNewChecklist;

  /// Recherche
  ///
  /// In fr, this message translates to:
  /// **'Rechercher'**
  String get search;

  /// Champ de recherche
  ///
  /// In fr, this message translates to:
  /// **'Rechercher dans les notes'**
  String get searchHint;

  /// Titre
  ///
  /// In fr, this message translates to:
  /// **'Dossiers'**
  String get foldersTitle;

  /// Liste vide
  ///
  /// In fr, this message translates to:
  /// **'Aucun dossier.'**
  String get foldersEmpty;

  /// Champ de recherche des dossiers (S07)
  ///
  /// In fr, this message translates to:
  /// **'Rechercher dans les dossiers'**
  String get foldersSearchHint;

  /// Recherche de dossiers sans résultat (S07)
  ///
  /// In fr, this message translates to:
  /// **'Aucun dossier trouvé.'**
  String get foldersSearchNoResult;

  /// Titre
  ///
  /// In fr, this message translates to:
  /// **'Tags'**
  String get tagsTitle;

  /// Liste vide
  ///
  /// In fr, this message translates to:
  /// **'Aucun tag. Écrivez #motclé dans une note pour en créer un.'**
  String get tagsEmpty;

  /// Champ de recherche des tags (S09)
  ///
  /// In fr, this message translates to:
  /// **'Rechercher dans les tags'**
  String get tagsSearchHint;

  /// Recherche de tags sans résultat (S09)
  ///
  /// In fr, this message translates to:
  /// **'Aucun tag trouvé.'**
  String get tagsSearchNoResult;

  /// Titre
  ///
  /// In fr, this message translates to:
  /// **'Corbeille'**
  String get trashTitle;

  /// Liste vide
  ///
  /// In fr, this message translates to:
  /// **'La corbeille est vide.\nLes notes supprimées y restent 30 jours.'**
  String get trashEmpty;

  /// Liste des notes (S05) : titre en mode sélection
  ///
  /// In fr, this message translates to:
  /// **'{count, plural, =1{1 note sélectionnée} other{{count} notes sélectionnées}}'**
  String notesSelected(int count);

  /// Liste des notes (S05) : supprimer la sélection
  ///
  /// In fr, this message translates to:
  /// **'Supprimer'**
  String get notesDeleteSelected;

  /// Liste des notes (S05) : titre de la confirmation
  ///
  /// In fr, this message translates to:
  /// **'{count, plural, =1{Supprimer cette note ?} other{Supprimer ces {count} notes ?}}'**
  String notesDeleteConfirm(int count);

  /// Liste des notes (S05) : texte de la confirmation
  ///
  /// In fr, this message translates to:
  /// **'Elles restent 30 jours dans la corbeille.'**
  String get notesDeleteDetail;

  /// Liste des notes (S05) : message après suppression
  ///
  /// In fr, this message translates to:
  /// **'{count, plural, =1{Note déplacée dans la corbeille.} other{{count} notes déplacées dans la corbeille.}}'**
  String notesMovedToTrash(int count);

  /// Liste des notes (S05) : échec de la suppression
  ///
  /// In fr, this message translates to:
  /// **'La suppression a échoué. Rien n\'a été perdu.'**
  String get notesDeleteFailed;

  /// Liste des notes (S05, S17) : message après déplacement de la sélection
  ///
  /// In fr, this message translates to:
  /// **'{count, plural, =1{Note déplacée dans « {folder} ».} other{{count} notes déplacées dans « {folder} ».}}'**
  String notesMoved(int count, String folder);

  /// Liste des notes (S05, S17) : échec du déplacement de la sélection
  ///
  /// In fr, this message translates to:
  /// **'Le déplacement a échoué. Rien n\'a été perdu.'**
  String get notesMoveFailed;

  /// Corbeille (S16) : action restaurer
  ///
  /// In fr, this message translates to:
  /// **'Restaurer'**
  String get trashRestore;

  /// Corbeille (S16) : action supprimer définitivement
  ///
  /// In fr, this message translates to:
  /// **'Supprimer définitivement'**
  String get trashDeleteForever;

  /// Corbeille (S16) : titre de la confirmation
  ///
  /// In fr, this message translates to:
  /// **'{count, plural, =1{Supprimer définitivement cette note ?} other{Supprimer définitivement ces {count} notes ?}}'**
  String trashDeleteForeverConfirm(int count);

  /// Corbeille (S16) : texte de la confirmation
  ///
  /// In fr, this message translates to:
  /// **'Elle ne pourra plus être restaurée depuis la corbeille.'**
  String get trashDeleteForeverDetail;

  /// Corbeille (S16) : titre en mode sélection
  ///
  /// In fr, this message translates to:
  /// **'{count, plural, =1{1 note sélectionnée} other{{count} notes sélectionnées}}'**
  String trashSelected(int count);

  /// Corbeille (S16) : message après restauration
  ///
  /// In fr, this message translates to:
  /// **'{count, plural, =1{Note restaurée.} other{{count} notes restaurées.}}'**
  String trashRestored(int count);

  /// Corbeille (S16) : message après suppression définitive
  ///
  /// In fr, this message translates to:
  /// **'{count, plural, =1{Note supprimée définitivement.} other{{count} notes supprimées définitivement.}}'**
  String trashDeleted(int count);

  /// Corbeille (S16) : échec de restauration ou de suppression
  ///
  /// In fr, this message translates to:
  /// **'L\'opération a échoué. Rien n\'a été perdu.'**
  String get trashActionFailed;

  /// Corbeille (S16) : quitter le mode sélection
  ///
  /// In fr, this message translates to:
  /// **'Annuler la sélection'**
  String get trashCancelSelection;

  /// Corbeille (S16) : case de sélection d'une note
  ///
  /// In fr, this message translates to:
  /// **'Sélectionner'**
  String get trashSelect;

  /// Menu latéral
  ///
  /// In fr, this message translates to:
  /// **'Configurer la sauvegarde et la synchronisation'**
  String get drawerSetupSync;

  /// Bas du menu latéral : une version plus récente existe (§8.5)
  ///
  /// In fr, this message translates to:
  /// **'Version {version} disponible'**
  String drawerUpdateAvailable(String version);

  /// Bas du menu latéral : échecs pendant 7 jours différents (§8.5)
  ///
  /// In fr, this message translates to:
  /// **'Vérification des mises à jour impossible'**
  String get drawerUpdateCheckFailed;

  /// Titre
  ///
  /// In fr, this message translates to:
  /// **'Réglages'**
  String get settingsTitle;

  /// Section
  ///
  /// In fr, this message translates to:
  /// **'Affichage'**
  String get settingsDisplay;

  /// Réglage
  ///
  /// In fr, this message translates to:
  /// **'Écran d\'accueil'**
  String get settingsHomeScreen;

  /// Valeur de l'écran d'accueil
  ///
  /// In fr, this message translates to:
  /// **'Nouvelle note'**
  String get homeScreenNewNote;

  /// Valeur de l'écran d'accueil
  ///
  /// In fr, this message translates to:
  /// **'Liste des notes'**
  String get homeScreenNotes;

  /// Valeur de l'écran d'accueil
  ///
  /// In fr, this message translates to:
  /// **'Liste des dossiers'**
  String get homeScreenFolders;

  /// Section
  ///
  /// In fr, this message translates to:
  /// **'Notes'**
  String get settingsNotes;

  /// Réglage
  ///
  /// In fr, this message translates to:
  /// **'Dossier des nouvelles notes'**
  String get settingsDefaultFolder;

  /// Valeur par défaut
  ///
  /// In fr, this message translates to:
  /// **'Dossier principal'**
  String get settingsRootFolder;

  /// Section
  ///
  /// In fr, this message translates to:
  /// **'Auteur'**
  String get settingsAuthor;

  /// Réglage
  ///
  /// In fr, this message translates to:
  /// **'Nom'**
  String get settingsAuthorName;

  /// Réglage
  ///
  /// In fr, this message translates to:
  /// **'Adresse e-mail'**
  String get settingsAuthorEmail;

  /// Section
  ///
  /// In fr, this message translates to:
  /// **'Sauvegarde et synchronisation'**
  String get settingsSync;

  /// État
  ///
  /// In fr, this message translates to:
  /// **'Non configurée'**
  String get settingsSyncNotConfigured;

  /// Réglage
  ///
  /// In fr, this message translates to:
  /// **'Version'**
  String get settingsVersion;

  /// Réglage (§8.5)
  ///
  /// In fr, this message translates to:
  /// **'Vérifier les nouvelles versions'**
  String get settingsCheckUpdates;

  /// Explication du réglage (§8.5), texte choisi par Bertrand le 24/12/2026
  ///
  /// In fr, this message translates to:
  /// **'Une fois par jour, Notium consulte notium.org. Aucune donnée sur vous ou vos notes n\'est envoyée.'**
  String get settingsCheckUpdatesHelp;

  /// Écran des licences
  ///
  /// In fr, this message translates to:
  /// **'Licences'**
  String get settingsLicenses;

  /// Réglage
  ///
  /// In fr, this message translates to:
  /// **'Journaux'**
  String get settingsLogs;

  /// Titre de l'assistant (S13)
  ///
  /// In fr, this message translates to:
  /// **'Sauvegarde et synchronisation'**
  String get syncSetupTitle;

  /// Fonction pas encore disponible
  ///
  /// In fr, this message translates to:
  /// **'Bientôt disponible.'**
  String get comingSoon;

  /// Filet de sécurité de l'éditeur (S03)
  ///
  /// In fr, this message translates to:
  /// **'Échec de l\'enregistrement. Le texte a été copié dans le presse-papiers.'**
  String get editorSaveFailed;

  /// Recherche sans résultat
  ///
  /// In fr, this message translates to:
  /// **'Aucune note trouvée.'**
  String get searchNoResult;

  /// Bouton de la liste
  ///
  /// In fr, this message translates to:
  /// **'Synchroniser'**
  String get syncNow;

  /// Bouton de la liste
  ///
  /// In fr, this message translates to:
  /// **'Échec de la synchronisation. Réessayer'**
  String get syncFailed;

  /// Bouton de la liste (S14)
  ///
  /// In fr, this message translates to:
  /// **'La même note a changé sur deux appareils. Choisir la version à garder'**
  String get syncConflict;

  /// Assistant S13 : numéro de l'étape
  ///
  /// In fr, this message translates to:
  /// **'Étape {step} sur 3'**
  String syncStepOf(int step);

  /// Assistant S13, étape 1 : titre
  ///
  /// In fr, this message translates to:
  /// **'Retrouvez vos notes sur tous vos appareils'**
  String get syncIntroTitle;

  /// Assistant S13, étape 1
  ///
  /// In fr, this message translates to:
  /// **'Notium garde une copie de vos notes en ligne, dans un espace privé. Si vous perdez votre téléphone, vos notes seront sauvegardées.'**
  String get syncIntroBody;

  /// Assistant S13, étape 1 : précision, plus discrète
  ///
  /// In fr, this message translates to:
  /// **'La synchronisation repose sur Git, l\'outil auquel les développeurs du monde entier confient leur code.'**
  String get syncIntroGit;

  /// Assistant S13 : bouton
  ///
  /// In fr, this message translates to:
  /// **'Continuer'**
  String get syncContinue;

  /// Assistant S13, étape 2 : titre
  ///
  /// In fr, this message translates to:
  /// **'Choisissez un service'**
  String get syncServiceTitle;

  /// Assistant S13, étape 2 : marque de GitHub (CA-S13-4)
  ///
  /// In fr, this message translates to:
  /// **'Conseillé'**
  String get syncServiceRecommended;

  /// Assistant S13, étape 2 : GitHub
  ///
  /// In fr, this message translates to:
  /// **'Le service le plus connu, qui appartient à Microsoft. Notium s\'occupe de tout.'**
  String get syncServiceGitHub;

  /// Assistant S13, étape 2 : mode manuel
  ///
  /// In fr, this message translates to:
  /// **'Configuration manuelle'**
  String get syncServiceManual;

  /// Assistant S13, étape 2 : mode manuel
  ///
  /// In fr, this message translates to:
  /// **'Pour un autre service, un serveur personnel, ou un espace que vous gérez vous-même.'**
  String get syncServiceManualBody;

  /// Assistant S13, étape 3
  ///
  /// In fr, this message translates to:
  /// **'Avez-vous un compte GitHub ?'**
  String get syncAccountTitle;

  /// Assistant S13, étape 3 : bouton
  ///
  /// In fr, this message translates to:
  /// **'J\'ai un compte GitHub'**
  String get syncAccountYes;

  /// Assistant S13, étape 3 : bouton
  ///
  /// In fr, this message translates to:
  /// **'Créer un compte'**
  String get syncAccountCreate;

  /// Assistant S13, étape 3 : au retour de l'inscription
  ///
  /// In fr, this message translates to:
  /// **'Votre compte est créé ? Continuons.'**
  String get syncAccountCreated;

  /// Assistant S13 (CA-S13-11)
  ///
  /// In fr, this message translates to:
  /// **'L\'autorisation a été refusée sur GitHub. Rien n\'a été créé.'**
  String get syncRefused;

  /// Assistant S13, étape 3 : code
  ///
  /// In fr, this message translates to:
  /// **'Saisissez ce code sur la page de GitHub, puis acceptez.'**
  String get syncCodeTitle;

  /// Assistant S13, étape 3 : bouton
  ///
  /// In fr, this message translates to:
  /// **'Copier le code et ouvrir GitHub'**
  String get syncCodeOpen;

  /// Assistant S13 (CA-S13-10)
  ///
  /// In fr, this message translates to:
  /// **'Le code a expiré, en voici un nouveau.'**
  String get syncCodeRenewed;

  /// Assistant S13, étape 3 : attente
  ///
  /// In fr, this message translates to:
  /// **'En attente de votre accord sur GitHub'**
  String get syncWaiting;

  /// Assistant S13, étape 3 : installation
  ///
  /// In fr, this message translates to:
  /// **'Dernière autorisation : permettez à Notium de créer votre espace de notes.'**
  String get syncInstallTitle;

  /// Assistant S13, étape 3 : aide de l'installation
  ///
  /// In fr, this message translates to:
  /// **'Sur la page de GitHub, choisissez « All repositories », puis « Install ».'**
  String get syncInstallHelp;

  /// Assistant S13 et réglages S12 : bouton
  ///
  /// In fr, this message translates to:
  /// **'Ouvrir GitHub'**
  String get syncOpenGitHub;

  /// Assistant S13 et réglages S12
  ///
  /// In fr, this message translates to:
  /// **'Impossible d\'ouvrir le navigateur. Adresse : {url}'**
  String syncOpenFailed(String url);

  /// Assistant S13, étape 3 : travail en cours
  ///
  /// In fr, this message translates to:
  /// **'Notium prépare votre espace de notes…'**
  String get syncWorking;

  /// Assistant S13 : bouton
  ///
  /// In fr, this message translates to:
  /// **'Réessayer'**
  String get syncRetry;

  /// Assistant S13 (CA-S13-7)
  ///
  /// In fr, this message translates to:
  /// **'Votre espace {name} est public : tout le monde pourrait lire vos notes. Rendez-le privé sur GitHub, puis réessayez.'**
  String syncSpacePublic(String name);

  /// Accès perdu (S12) : espace archivé, ou qui contient autre chose
  ///
  /// In fr, this message translates to:
  /// **'Votre espace {name} existe toujours, mais Notium ne peut pas l\'utiliser.'**
  String syncSpaceForeign(String name);

  /// Accès perdu (S12) : espace non autorisé à l'installation
  ///
  /// In fr, this message translates to:
  /// **'Votre espace {name} existe, mais Notium n\'y a pas accès. Sur GitHub, ajoutez-le aux espaces autorisés pour Notium, puis réessayez.'**
  String syncSpaceUnreachable(String name);

  /// Accès perdu (CA-S12-6)
  ///
  /// In fr, this message translates to:
  /// **'Votre espace {name} n\'existe plus sur GitHub. Le recréer avec les notes de cet appareil ?'**
  String syncSpaceGone(String name);

  /// Accès perdu (S12, D-65) : autre compte GitHub
  ///
  /// In fr, this message translates to:
  /// **'Cet appareil est relié à un espace du compte {account}. Connectez-vous avec ce compte.'**
  String syncOtherAccount(String account);

  /// Assistant S13, choix de l'espace (D-65) : titre
  ///
  /// In fr, this message translates to:
  /// **'Où garder vos notes ?'**
  String get syncChooseTitle;

  /// Choix de l'espace, suivi du nom du compte
  ///
  /// In fr, this message translates to:
  /// **'Compte GitHub :'**
  String get syncChooseAccount;

  /// Choix de l'espace : aide
  ///
  /// In fr, this message translates to:
  /// **'Vous utilisez déjà Notium sur un autre appareil ? Choisissez le même espace.'**
  String get syncChooseHelp;

  /// Choix de l'espace
  ///
  /// In fr, this message translates to:
  /// **'Créer un nouvel espace'**
  String get syncChooseNew;

  /// Choix de l'espace, sous « Créer un nouvel espace »
  ///
  /// In fr, this message translates to:
  /// **'Crée un espace privé nommé {name}'**
  String syncChooseNewDetail(String name);

  /// Choix de l'espace : champ (CA-S13-16)
  ///
  /// In fr, this message translates to:
  /// **'Nom du nouvel espace'**
  String get syncChooseName;

  /// Choix de l'espace : lien
  ///
  /// In fr, this message translates to:
  /// **'Voir mes autres espaces ({count})'**
  String syncChooseOthers(int count);

  /// Choix de l'espace : même lien vers GitHub, quand aucun espace n'est dans la liste
  ///
  /// In fr, this message translates to:
  /// **'Choisir un espace existant'**
  String get syncChooseExisting;

  /// Choix de l'espace : lien vers GitHub (CA-S13-19)
  ///
  /// In fr, this message translates to:
  /// **'Autoriser d\'autres espaces sur GitHub'**
  String get syncChooseMissing;

  /// Choix de l'espace : bouton
  ///
  /// In fr, this message translates to:
  /// **'Créer cet espace'**
  String get syncChooseCreate;

  /// Choix de l'espace : bouton
  ///
  /// In fr, this message translates to:
  /// **'Utiliser cet espace'**
  String get syncChooseUse;

  /// Choix de l'espace : raison (CA-S13-17)
  ///
  /// In fr, this message translates to:
  /// **'Public : tout le monde pourrait lire vos notes'**
  String get syncChoosePublic;

  /// Choix de l'espace : raison (CA-S13-17)
  ///
  /// In fr, this message translates to:
  /// **'Archivé'**
  String get syncChooseArchived;

  /// Choix de l'espace : raison, pour notium-notes (CA-S13-8)
  ///
  /// In fr, this message translates to:
  /// **'Contient autre chose que des notes Notium'**
  String get syncChooseForeign;

  /// Choix de l'espace (CA-S13-8)
  ///
  /// In fr, this message translates to:
  /// **'Cet espace contient autre chose que des notes Notium. Choisissez-en un autre.'**
  String get syncChooseForeignPicked;

  /// Choix de l'espace : supprimé, archivé ou rendu public entre-temps
  ///
  /// In fr, this message translates to:
  /// **'Cet espace ne peut plus être utilisé. Choisissez-en un autre.'**
  String get syncChooseUnavailable;

  /// Choix de l'espace : nom refusé (CA-S13-16)
  ///
  /// In fr, this message translates to:
  /// **'Utilisez seulement des lettres sans accent, des chiffres et des tirets.'**
  String get syncChooseNameInvalid;

  /// Choix de l'espace : nom déjà pris (CA-S13-16)
  ///
  /// In fr, this message translates to:
  /// **'Vous avez déjà un espace de ce nom.'**
  String get syncChooseNameTaken;

  /// Choix de l'espace : notium-notes non autorisé (CA-S13-16)
  ///
  /// In fr, this message translates to:
  /// **'Un espace {name} existe déjà, mais Notium n\'y a pas accès. Autorisez-le sur GitHub pour l\'utiliser, ou donnez un autre nom au nouvel espace.'**
  String syncChooseHidden(String name);

  /// Assistant S13 (CA-S13-20)
  ///
  /// In fr, this message translates to:
  /// **'{count, plural, =1{La note de cet appareil sera ajoutée à « {name} », qui contient déjà des notes. Rien ne sera supprimé.} other{Les {count} notes de cet appareil seront ajoutées à « {name} », qui contient déjà des notes. Rien ne sera supprimé.}}'**
  String syncMergeConfirm(int count, String name);

  /// Assistant S13 (CA-S13-20) : bouton
  ///
  /// In fr, this message translates to:
  /// **'Réunir les notes'**
  String get syncMerge;

  /// Accès perdu (CA-S12-6) : bouton
  ///
  /// In fr, this message translates to:
  /// **'Recréer'**
  String get syncSpaceRecreate;

  /// Assistant S13 (CA-S13-2)
  ///
  /// In fr, this message translates to:
  /// **'La mise en place n\'a pas abouti. Vérifiez votre connexion, puis réessayez. Vos notes sont toujours sur cet appareil.'**
  String get syncGitHubFailed;

  /// Configuration manuelle S13
  ///
  /// In fr, this message translates to:
  /// **'1. Chez votre hébergeur, créez un dépôt privé et vide, ou reprenez celui de vos autres appareils.'**
  String get syncManualCreate;

  /// Configuration manuelle S13
  ///
  /// In fr, this message translates to:
  /// **'2. Copiez son adresse SSH et collez-la ici.'**
  String get syncManualAddress;

  /// Configuration manuelle S13 (CA-S13-3)
  ///
  /// In fr, this message translates to:
  /// **'3. Dans les réglages du dépôt, ajoutez cette clé de déploiement, avec le droit d\'écriture. Sans ce droit, vos notes ne seront pas synchronisées.'**
  String get syncManualKey;

  /// Configuration manuelle S13
  ///
  /// In fr, this message translates to:
  /// **'4. Lancez la première synchronisation.'**
  String get syncManualConnect;

  /// Accès perdu (CA-S12-4)
  ///
  /// In fr, this message translates to:
  /// **'Notium n\'a plus accès à vos notes en ligne. Elles sont toujours sur cet appareil.'**
  String get syncAccessLost;

  /// Accès perdu en configuration manuelle (CA-S12-7)
  ///
  /// In fr, this message translates to:
  /// **'Vérifiez que la clé ci-dessous est toujours autorisée chez votre hébergeur.'**
  String get syncAccessLostManual;

  /// Accès perdu (CA-S12-4) : bouton
  ///
  /// In fr, this message translates to:
  /// **'Reconnecter'**
  String get syncReconnect;

  /// Réglages S12, quand GitHub est relié
  ///
  /// In fr, this message translates to:
  /// **'Changer de service'**
  String get syncChangeService;

  /// Après la dissociation (CA-S12-8)
  ///
  /// In fr, this message translates to:
  /// **'Retirer la clé de cet appareil'**
  String get syncRemoveKeyTitle;

  /// Après la dissociation (CA-S12-8), si le nom de la clé n'est pas connu
  ///
  /// In fr, this message translates to:
  /// **'Synchronisation dissociée. Vos notes sont toujours là. Pour que cet appareil n\'ait plus aucun accès, supprimez sa clé sur GitHub. C\'est celle qui affiche : {fingerprint}'**
  String syncRemoveKeyUnnamed(String fingerprint);

  /// Après la dissociation (CA-S12-8)
  ///
  /// In fr, this message translates to:
  /// **'Synchronisation dissociée. Vos notes sont toujours là. Pour que cet appareil n\'ait plus aucun accès, supprimez sa clé sur GitHub : « {name} ».'**
  String syncRemoveKeyBody(String name);

  /// Après la dissociation (CA-S12-8) : bouton
  ///
  /// In fr, this message translates to:
  /// **'Plus tard'**
  String get syncLater;

  /// Assistant S13
  ///
  /// In fr, this message translates to:
  /// **'Adresse SSH'**
  String get syncAddressLabel;

  /// Configuration manuelle (S13) : exemple dans le champ vide
  ///
  /// In fr, this message translates to:
  /// **'git@example.org:moi/notes.git'**
  String get syncAddressExample;

  /// Assistant S13 (CA-S13-1)
  ///
  /// In fr, this message translates to:
  /// **'Cette adresse n\'est pas une adresse SSH. Exemple : git@example.org:moi/notes.git'**
  String get syncAddressInvalid;

  /// Assistant S13
  ///
  /// In fr, this message translates to:
  /// **'Copier la clé'**
  String get syncCopyKey;

  /// Assistant S13 (essai S3)
  ///
  /// In fr, this message translates to:
  /// **'Le coffre sécurisé du système est inaccessible. La clé ne peut pas être créée.'**
  String get syncKeyUnavailable;

  /// Assistant S13
  ///
  /// In fr, this message translates to:
  /// **'Synchroniser mes notes'**
  String get syncConnect;

  /// Assistant S13
  ///
  /// In fr, this message translates to:
  /// **'Vos notes sont synchronisées.'**
  String get syncConnected;

  /// Assistant S13 (CA-S13-2)
  ///
  /// In fr, this message translates to:
  /// **'La connexion a échoué. Vérifiez l\'adresse, la clé et son droit d\'écriture.'**
  String get syncConnectFailed;

  /// Assistant S13 (essai S1)
  ///
  /// In fr, this message translates to:
  /// **'Ce dépôt utilise le format SHA-256, que Notium ne sait pas encore synchroniser. Créez un dépôt au format SHA-1.'**
  String get syncUnsupportedFormat;

  /// Corbeille : date de suppression et jours restants avant la purge (S16)
  ///
  /// In fr, this message translates to:
  /// **'Supprimée le {date} · {days, plural, =0{supprimée définitivement au prochain démarrage} =1{encore 1 jour} other{encore {days} jours}}'**
  String trashDeletedOn(String date, int days);

  /// Éditeur de liste (S04) : champ titre
  ///
  /// In fr, this message translates to:
  /// **'Titre'**
  String get checklistTitleHint;

  /// Éditeur de liste (S04) : champ d'une tâche vide
  ///
  /// In fr, this message translates to:
  /// **'Tâche'**
  String get checklistTaskHint;

  /// Éditeur de liste (S04) : bouton en bas de liste
  ///
  /// In fr, this message translates to:
  /// **'Ajouter'**
  String get checklistAddTask;

  /// Éditeur de liste (S04) : bouton ✕ de la tâche active
  ///
  /// In fr, this message translates to:
  /// **'Retirer la tâche'**
  String get checklistRemoveTask;

  /// Éditeur de liste (S04) : poignée de déplacement
  ///
  /// In fr, this message translates to:
  /// **'Déplacer la tâche'**
  String get checklistMoveTask;

  /// Éditeur de liste (S04) : confirmation de suppression
  ///
  /// In fr, this message translates to:
  /// **'Supprimer cette liste ?'**
  String get checklistDeleteConfirmTitle;

  /// Ajout d'image : appareil photo
  ///
  /// In fr, this message translates to:
  /// **'Prendre une photo'**
  String get editorImageCamera;

  /// Ajout d'image : galerie ou fichier
  ///
  /// In fr, this message translates to:
  /// **'Choisir une image'**
  String get editorImageGallery;

  /// Échec de la copie de l'image
  ///
  /// In fr, this message translates to:
  /// **'Impossible d\'ajouter l\'image.'**
  String get editorImageFailed;

  /// Note affichée : fichier image absent
  ///
  /// In fr, this message translates to:
  /// **'Image introuvable'**
  String get imageNotFound;

  /// Dossiers (S07) : bouton + et titre du dialogue
  ///
  /// In fr, this message translates to:
  /// **'Nouveau dossier'**
  String get foldersNew;

  /// Dossiers (S07) : menu d'un dossier
  ///
  /// In fr, this message translates to:
  /// **'Nouveau sous-dossier'**
  String get foldersNewSubfolder;

  /// Dossiers (S07) : menu d'un dossier
  ///
  /// In fr, this message translates to:
  /// **'Renommer'**
  String get foldersRename;

  /// Dossiers (S07) : menu d'un dossier et sélection
  ///
  /// In fr, this message translates to:
  /// **'Supprimer'**
  String get foldersDelete;

  /// Dossiers (S07) : infobulle du menu ⋮ d'un dossier
  ///
  /// In fr, this message translates to:
  /// **'Actions du dossier'**
  String get foldersActions;

  /// Dossiers (S07) : afficher les sous-dossiers
  ///
  /// In fr, this message translates to:
  /// **'Déplier'**
  String get foldersExpand;

  /// Dossiers (S07) : masquer les sous-dossiers
  ///
  /// In fr, this message translates to:
  /// **'Replier'**
  String get foldersCollapse;

  /// Dossiers (S07) : champ du dialogue de nom
  ///
  /// In fr, this message translates to:
  /// **'Nom du dossier'**
  String get foldersNameLabel;

  /// Dossiers (S07) : nom refusé
  ///
  /// In fr, this message translates to:
  /// **'Ce nom n\'est pas possible : pas de point au début, ni de / \\ : * ? \" < > |.'**
  String get foldersNameInvalid;

  /// Dossiers (S07) : nom déjà pris
  ///
  /// In fr, this message translates to:
  /// **'Un dossier porte déjà ce nom ici.'**
  String get foldersNameTaken;

  /// Dossiers (S07) : valider la création
  ///
  /// In fr, this message translates to:
  /// **'Créer'**
  String get foldersCreate;

  /// Dossiers (S07) : titre en mode sélection
  ///
  /// In fr, this message translates to:
  /// **'{count, plural, =1{1 dossier sélectionné} other{{count} dossiers sélectionnés}}'**
  String foldersSelected(int count);

  /// Dossiers (S07) : titre de la confirmation de suppression
  ///
  /// In fr, this message translates to:
  /// **'{count, plural, =1{Supprimer ce dossier ?} other{Supprimer ces {count} dossiers ?}}'**
  String foldersDeleteConfirm(int count);

  /// Dossiers (S07) : explication de la suppression (CA-S07-2)
  ///
  /// In fr, this message translates to:
  /// **'Leurs notes, sous-dossiers compris, partent dans la corbeille.'**
  String get foldersDeleteDetail;

  /// Dossiers (S07) : message après suppression
  ///
  /// In fr, this message translates to:
  /// **'{count, plural, =1{Dossier supprimé. Ses notes sont dans la corbeille.} other{{count} dossiers supprimés. Leurs notes sont dans la corbeille.}}'**
  String foldersDeleted(int count);

  /// Dossiers (S07) : dialogue d'erreur
  ///
  /// In fr, this message translates to:
  /// **'Impossible de créer le dossier.'**
  String get foldersCreateFailed;

  /// Dossiers (S07) : dialogue d'erreur
  ///
  /// In fr, this message translates to:
  /// **'Impossible de renommer le dossier.'**
  String get foldersRenameFailed;

  /// Dossiers (S07) : dialogue d'erreur
  ///
  /// In fr, this message translates to:
  /// **'Impossible de supprimer le dossier.'**
  String get foldersDeleteFailed;

  /// Liste des notes d'un dossier (S05) : vide
  ///
  /// In fr, this message translates to:
  /// **'Aucune note dans ce dossier.'**
  String get folderNotesEmpty;

  /// Choix d'un dossier : la racine du dossier des notes
  ///
  /// In fr, this message translates to:
  /// **'Notes (racine)'**
  String get foldersRoot;

  /// Éditeur (S03) : titre du choix du dossier
  ///
  /// In fr, this message translates to:
  /// **'Déplacer vers'**
  String get editorMoveTitle;

  /// Éditeur (S03) : message après déplacement
  ///
  /// In fr, this message translates to:
  /// **'Note déplacée dans « {folder} ».'**
  String editorMoved(String folder);

  /// Éditeur (S03) : échec du déplacement
  ///
  /// In fr, this message translates to:
  /// **'Impossible de déplacer la note.'**
  String get editorMoveFailed;

  /// Réglages (S11) : adresse SSH du service configuré
  ///
  /// In fr, this message translates to:
  /// **'Adresse : {address}'**
  String settingsSyncAddress(String address);

  /// Réglages (S11) : aide du dialogue de l'auteur (CA-S11-2)
  ///
  /// In fr, this message translates to:
  /// **'Utilisé seulement dans l\'historique des notes. Laissez vide pour la valeur par défaut.'**
  String get settingsAuthorHelp;

  /// Réglages (S11) : adresse e-mail refusée
  ///
  /// In fr, this message translates to:
  /// **'Cette adresse e-mail n\'est pas valable.'**
  String get settingsAuthorEmailInvalid;

  /// Réglages (S11) : valider un dialogue
  ///
  /// In fr, this message translates to:
  /// **'Enregistrer'**
  String get settingsSave;

  /// Réglages de la synchronisation (S12) : libellé de l'adresse
  ///
  /// In fr, this message translates to:
  /// **'Adresse SSH'**
  String get syncSettingsAddress;

  /// Réglages de la synchronisation (S12) : libellé de l'état
  ///
  /// In fr, this message translates to:
  /// **'État'**
  String get syncSettingsStatus;

  /// Réglages de la synchronisation (S12) : état
  ///
  /// In fr, this message translates to:
  /// **'À jour'**
  String get syncStatusIdle;

  /// Réglages de la synchronisation (S12) : état
  ///
  /// In fr, this message translates to:
  /// **'Synchronisation en cours'**
  String get syncStatusRunning;

  /// Réglages de la synchronisation (S12) : état
  ///
  /// In fr, this message translates to:
  /// **'Échec de la dernière synchronisation'**
  String get syncStatusFailed;

  /// Réglages de la synchronisation (S12) : état
  ///
  /// In fr, this message translates to:
  /// **'Conflit : une note a changé sur deux appareils'**
  String get syncStatusConflict;

  /// Réglages de la synchronisation (S12) : libellé de la clé publique (CA-S12-1)
  ///
  /// In fr, this message translates to:
  /// **'Clé publique'**
  String get syncSettingsPublicKey;

  /// Réglages de la synchronisation (S12) : après copie
  ///
  /// In fr, this message translates to:
  /// **'Clé copiée.'**
  String get syncKeyCopied;

  /// Réglages de la synchronisation (S12) : rouvrir l'assistant
  ///
  /// In fr, this message translates to:
  /// **'Changer d\'adresse'**
  String get syncChangeAddress;

  /// Réglages de la synchronisation (S12) : bouton
  ///
  /// In fr, this message translates to:
  /// **'Dissocier'**
  String get syncDisconnect;

  /// Réglages de la synchronisation (S12) : titre de la confirmation
  ///
  /// In fr, this message translates to:
  /// **'Dissocier le service de synchronisation ?'**
  String get syncDisconnectTitle;

  /// Réglages de la synchronisation (S12) : explication (CA-S12-3)
  ///
  /// In fr, this message translates to:
  /// **'Vos notes restent sur cet appareil, avec leur historique. Elles ne seront plus sauvegardées ni synchronisées tant qu\'aucun service n\'est relié. Rien n\'est supprimé chez l\'hébergeur.'**
  String get syncDisconnectDetail;

  /// Réglages de la synchronisation (S12) : après dissociation
  ///
  /// In fr, this message translates to:
  /// **'Synchronisation dissociée. Vos notes sont toujours là.'**
  String get syncDisconnected;

  /// Réglages de la synchronisation (S12) : échec
  ///
  /// In fr, this message translates to:
  /// **'Impossible de dissocier le service.'**
  String get syncDisconnectFailed;

  /// Journaux (S15) : titre
  ///
  /// In fr, this message translates to:
  /// **'Journaux'**
  String get logsTitle;

  /// Journaux (S15) : jour vide
  ///
  /// In fr, this message translates to:
  /// **'Aucune ligne de journal ce jour-là.'**
  String get logsEmpty;

  /// Journaux (S15) : aucun fichier
  ///
  /// In fr, this message translates to:
  /// **'Le journal est vide.'**
  String get logsNone;

  /// Journaux (S15) : copier les lignes du jour
  ///
  /// In fr, this message translates to:
  /// **'Copier'**
  String get logsCopy;

  /// Journaux (S15) : après copie
  ///
  /// In fr, this message translates to:
  /// **'Journal du jour copié.'**
  String get logsCopied;

  /// Journaux (S15) : choix du jour
  ///
  /// In fr, this message translates to:
  /// **'Jour'**
  String get logsDay;

  /// Journaux (S15) : rappel (D-20, CA-S15-1)
  ///
  /// In fr, this message translates to:
  /// **'Le journal reste sur cet appareil. Il ne contient ni le nom ni le texte de vos notes.'**
  String get logsPrivacy;

  /// Liste des notes (S05) : infobulle de l'icône hors connexion
  ///
  /// In fr, this message translates to:
  /// **'Pas de connexion. La synchronisation reprendra d\'elle-même.'**
  String get syncOffline;

  /// Réglages de la synchronisation (S12) : état
  ///
  /// In fr, this message translates to:
  /// **'Pas de connexion'**
  String get syncStatusOffline;

  /// Écran de conflit (S14)
  ///
  /// In fr, this message translates to:
  /// **'Notes en conflit'**
  String get conflictTitle;

  /// Écran de conflit (S14)
  ///
  /// In fr, this message translates to:
  /// **'Ces notes ont été modifiées sur cet appareil et sur un autre. Ouvrez chacune pour comparer les deux versions, choisissez, puis appliquez.'**
  String get conflictIntro;

  /// Écran de conflit (S14)
  ///
  /// In fr, this message translates to:
  /// **'À choisir'**
  String get conflictPending;

  /// Écran de conflit (S14)
  ///
  /// In fr, this message translates to:
  /// **'Cet appareil'**
  String get conflictShowLocal;

  /// Écran de conflit (S14)
  ///
  /// In fr, this message translates to:
  /// **'Autre appareil'**
  String get conflictShowRemote;

  /// Écran de conflit (S14)
  ///
  /// In fr, this message translates to:
  /// **'Garder la version de cet appareil'**
  String get conflictKeepLocal;

  /// Écran de conflit (S14)
  ///
  /// In fr, this message translates to:
  /// **'Garder la version de l\'autre appareil'**
  String get conflictKeepRemote;

  /// Écran de conflit (S14)
  ///
  /// In fr, this message translates to:
  /// **'Garder les deux'**
  String get conflictKeepBoth;

  /// Écran de conflit (S14)
  ///
  /// In fr, this message translates to:
  /// **'Garder la suppression'**
  String get conflictKeepDeletion;

  /// Écran de conflit (S14)
  ///
  /// In fr, this message translates to:
  /// **'Garder la note'**
  String get conflictKeepNote;

  /// Écran de conflit (S14)
  ///
  /// In fr, this message translates to:
  /// **'Cette note a été supprimée sur cet appareil.'**
  String get conflictDeletedHere;

  /// Écran de conflit (S14)
  ///
  /// In fr, this message translates to:
  /// **'Cette note a été supprimée sur l\'autre appareil.'**
  String get conflictDeletedThere;

  /// Écran de conflit (S14)
  ///
  /// In fr, this message translates to:
  /// **'Les lignes surlignées diffèrent de l\'autre version.'**
  String get conflictDiffHint;

  /// Écran de conflit (S14)
  ///
  /// In fr, this message translates to:
  /// **'La version de l\'autre appareil devient une nouvelle note.'**
  String get conflictBothHint;

  /// Écran de conflit (S14)
  ///
  /// In fr, this message translates to:
  /// **'Appliquer'**
  String get conflictApply;

  /// Écran de conflit (S14)
  ///
  /// In fr, this message translates to:
  /// **'Les notes ont encore changé entre-temps. Choisissez à nouveau.'**
  String get conflictChanged;

  /// Écran de conflit (S14)
  ///
  /// In fr, this message translates to:
  /// **'Plus aucune note en conflit.'**
  String get conflictNone;

  /// Écran de conflit (S14)
  ///
  /// In fr, this message translates to:
  /// **'La résolution a échoué. Vos choix sont conservés : réessayez.'**
  String get conflictFailed;

  /// Enregistrement vocal
  ///
  /// In fr, this message translates to:
  /// **'Enregistrer un message vocal'**
  String get editorAddVoice;

  /// Enregistrement vocal
  ///
  /// In fr, this message translates to:
  /// **'Enregistrement en cours'**
  String get voiceRecording;

  /// Enregistrement vocal
  ///
  /// In fr, this message translates to:
  /// **'En pause'**
  String get voicePaused;

  /// Enregistrement vocal
  ///
  /// In fr, this message translates to:
  /// **'Pause'**
  String get voicePause;

  /// Enregistrement vocal
  ///
  /// In fr, this message translates to:
  /// **'Reprendre'**
  String get voiceResume;

  /// Enregistrement vocal
  ///
  /// In fr, this message translates to:
  /// **'Supprimer l\'enregistrement'**
  String get voiceDelete;

  /// Enregistrement vocal
  ///
  /// In fr, this message translates to:
  /// **'Arrêter et ajouter à la note'**
  String get voiceStop;

  /// Enregistrement vocal
  ///
  /// In fr, this message translates to:
  /// **'Écouter'**
  String get voicePlay;

  /// Enregistrement vocal
  ///
  /// In fr, this message translates to:
  /// **'Enregistrement introuvable'**
  String get voiceNotFound;

  /// Enregistrement vocal
  ///
  /// In fr, this message translates to:
  /// **'Notium n\'a pas accès au micro.'**
  String get voicePermissionDenied;

  /// Enregistrement vocal
  ///
  /// In fr, this message translates to:
  /// **'L\'enregistrement a échoué.'**
  String get voiceFailed;

  /// Enregistrement vocal
  ///
  /// In fr, this message translates to:
  /// **'Reculer de 10 secondes'**
  String get voiceBack;

  /// Enregistrement vocal
  ///
  /// In fr, this message translates to:
  /// **'Avancer de 10 secondes'**
  String get voiceForward;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'fr'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'fr':
      return AppLocalizationsFr();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
