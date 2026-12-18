import 'note_store.dart';

/// Durée de conservation dans la corbeille avant la purge (§8.1, D-07).
const trashRetention = Duration(days: 30);

/// Délai après lequel un retour au premier plan relance la purge (D-32),
/// pour une application restée ouverte longtemps.
const trashPurgeInterval = Duration(hours: 24);

/// Notes de [trash] supprimées depuis plus de [trashRetention] à [now]
/// (CA-8.1-2 : J+29 reste, J+31 part).
///
/// Prototype : la date de suppression est la date de modification du fichier
/// déplacé dans `.trash` (voir [NoteStore.moveToTrash]). Une copie reçue par
/// synchronisation prend la date de sa réception : sa purge peut être plus
/// tardive, jamais plus précoce.
List<Note> expiredTrash(List<Note> trash, DateTime now) => [
  for (final note in trash)
    if (now.difference(note.modified) > trashRetention) note,
];
