/// Lecture tolérante des nombres JSON (`jsonDecode` rend `5` en `int`).
///
/// Interne au domaine : non exporté par `domain.dart`.
library;

/// Lit un nombre JSON en `double`.
double readDouble(Object? value) => (value! as num).toDouble();

/// Lit un nombre JSON en `double`, ou null.
double? readDoubleOrNull(Object? value) => (value as num?)?.toDouble();

/// Lit une date ISO 8601 et la rend en UTC.
DateTime readUtc(Object? value) => DateTime.parse(value! as String).toUtc();

/// Écrit une date en ISO 8601 UTC.
String writeUtc(DateTime time) => time.toUtc().toIso8601String();

/// Lit une liste de paires `[[a, b], …]`.
List<(double, double)> readPairs(Object? value) => [
  for (final pair in (value! as List<Object?>).cast<List<Object?>>())
    (readDouble(pair[0]), readDouble(pair[1])),
];

/// Écrit une liste de paires en `[[a, b], …]`.
List<List<double>> writePairs(List<(double, double)> pairs) => [
  for (final (a, b) in pairs) [a, b],
];
