/// Lecture CSV (RFC 4180) : guillemets, guillemets doublés, virgules et retours à la ligne
/// dans les champs, fins de ligne CRLF ou LF.
///
/// Interne au domaine : non exporté par `domain.dart`.
library;

/// Lignes de [text], chacune une liste de champs. Les lignes vides sont omises ; une marque
/// d'ordre d'octets (BOM) en tête est ignorée. Lève `FormatException` si un guillemet n'est
/// pas fermé.
List<List<String>> parseCsv(String text) {
  final rows = <List<String>>[];
  var row = <String>[];
  final field = StringBuffer();
  var quoted = false, fieldStarted = false;
  var i = text.startsWith('﻿') ? 1 : 0;
  void endField() {
    row.add(field.toString());
    field.clear();
    fieldStarted = false;
  }

  void endRow() {
    endField();
    if (row.length > 1 || row.first.isNotEmpty) rows.add(row);
    row = <String>[];
  }

  while (i < text.length) {
    final c = text[i];
    if (quoted) {
      if (c == '"') {
        if (i + 1 < text.length && text[i + 1] == '"') {
          field.write('"');
          i++;
        } else {
          quoted = false;
        }
      } else {
        field.write(c);
      }
    } else if (c == '"' && !fieldStarted) {
      quoted = true;
      fieldStarted = true;
    } else if (c == ',') {
      endField();
    } else if (c == '\n' || c == '\r') {
      if (c == '\r' && i + 1 < text.length && text[i + 1] == '\n') i++;
      endRow();
    } else {
      field.write(c);
      fieldStarted = true;
    }
    i++;
  }
  if (quoted) {
    throw const FormatException('CSV invalide : guillemet non fermé (fichier tronqué ?).');
  }
  if (fieldStarted || field.isNotEmpty || row.isNotEmpty) endRow();
  return rows;
}
