/// Raison d'une erreur, traduite par les ARB d'après son code (relecture S4 6.1) : aucun
/// message d'exception n'est montré tel quel (souvent en anglais, ou technique).
library;

import 'dart:io';

import '../data/backup.dart';
import '../data/circuits/brouter_api.dart';
import '../data/garmin/garmin_api.dart';
import '../data/migrations.dart';
import '../data/strava_zip.dart';
import '../domain/domain.dart';
import 'l10n/app_text.dart';
import 'settings/garmin_text.dart';

/// Raison de l'erreur [e], en français, minuscule et sans point (à placer après « : »).
String errorText(AppText t, Object e) => switch (e) {
  FileFormatException(:final error, :final message) => fileErrorText(t, error, message),
  BackupException(:final error) => t.backupError(error.name),
  StravaZipException(error: StravaZipError.notZip) => t.fileError(FileError.corrupt.name, ''),
  StravaZipException(error: StravaZipError.noCsv) => t.importIssueNoCsv,
  CircuitException(:final error) => t.circuitError(error.name),
  GarminException(:final error) => garminErrorText(t, error),
  NewerDataException() => t.errorNewerData,
  FileSystemException() => t.errorStorage,
  FormatException() => t.errorUnreadable,
  _ => t.errorUnexpected,
};

/// Raison d'un fichier refusé par un lecteur ; [detail] ne sert qu'aux codes qui citent une
/// colonne ou un numéro d'activité de `activities.csv`.
String fileErrorText(AppText t, FileError error, [String detail = '']) =>
    t.fileError(error.name, detail);
