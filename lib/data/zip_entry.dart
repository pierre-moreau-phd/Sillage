/// Écriture d'une entrée de zip sur le disque, plafonnée (relecture S4 2.3) : une entrée qui
/// annonce plus de [maxBytes] est refusée, les autres sont décompressées en flux vers le
/// fichier, jamais entières en mémoire.
library;

import 'package:archive/archive_io.dart';

/// Écrit [entry] dans [path] en flux. Rend faux, sans rien écrire, si sa taille annoncée
/// dépasse [maxBytes].
bool writeZipEntry(ArchiveFile entry, String path, int maxBytes) {
  if (entry.size > maxBytes) return false;
  final out = OutputFileStream(path);
  try {
    entry.writeContent(out);
  } finally {
    out.closeSync();
  }
  return true;
}
