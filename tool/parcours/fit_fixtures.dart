// Fichiers FIT d'essai, tirés des sorties générées (mêmes points que les GPX).

import 'dart:math' as math;
import 'dart:typed_data';

import 'fit_writer.dart';
import 'readme.dart';

/// Fréquence cardiaque synthétique (battements/min) à [t] secondes du départ : montée
/// progressive vers 150 avec une légère ondulation. Déterministe.
int syntheticHr(int t) => (118 + 32 * (1 - math.exp(-t / 240)) + 4 * math.sin(t / 45)).round();

/// Vitesse (m/s) au point [i], d'après la distance théorique le long du tracé.
double _speedAt(Generated g, int i) {
  final s = g.samples;
  final a = s[math.max(0, i - 1)], b = s[math.min(s.length - 1, i + 1)];
  return b.t > a.t ? (b.s - a.s) / (b.t - a.t) : 0;
}

/// Champs du message `event` (21) : timestamp, event, event_type, data.
const List<FitFieldDef> _eventFields = [
  (253, 4, FitBase.uint32),
  (0, 1, FitBase.enum_),
  (1, 1, FitBase.enum_),
  (3, 4, FitBase.uint32),
];

void _fileId(FitWriter w, int t0) {
  w
    ..define(0, 0, const [
      (0, 1, FitBase.enum_), // type : 4 = activité
      (1, 2, FitBase.uint16), // fabricant : 255 = développement
      (2, 2, FitBase.uint16), // produit
      (3, 4, FitBase.uint32z), // numéro de série
      (4, 4, FitBase.uint32), // date de création
    ])
    ..write(0, [4, 255, 1, 20261209, t0]);
}

void _summary(FitWriter w, int local, int t0, int tEnd, double meters, int sport, int sub) {
  final elapsed = (tEnd - t0) * 1000, distance = (meters * 100).round();
  w
    // Tour unique (19) : timestamp, start_time, total_elapsed_time, total_distance, event, type.
    ..define(local, 19, const [
      (253, 4, FitBase.uint32),
      (2, 4, FitBase.uint32),
      (7, 4, FitBase.uint32),
      (9, 4, FitBase.uint32),
      (0, 1, FitBase.enum_),
      (1, 1, FitBase.enum_),
    ])
    ..write(local, [tEnd, t0, elapsed, distance, 9, 1])
    // Séance (18) : timestamp, start_time, sport, sub_sport, total_elapsed_time, total_distance.
    ..define(local, 18, const [
      (253, 4, FitBase.uint32),
      (2, 4, FitBase.uint32),
      (5, 1, FitBase.enum_),
      (6, 1, FitBase.enum_),
      (7, 4, FitBase.uint32),
      (9, 4, FitBase.uint32),
    ])
    ..write(local, [tEnd, t0, sport, sub, elapsed, distance])
    // Activité (34) : timestamp, num_sessions, type, event, event_type.
    ..define(local, 34, const [
      (253, 4, FitBase.uint32),
      (1, 2, FitBase.uint16),
      (2, 1, FitBase.enum_),
      (3, 1, FitBase.enum_),
      (4, 1, FitBase.enum_),
    ])
    ..write(local, [tEnd, 1, 0, 26, 1]);
}

/// Course B en FIT petit-boutiste, en-tête de 14 octets : `file_id`, champ développeur
/// (`developer_data_id`, `field_description`, puissance sur chaque `record`), types locaux
/// redéfinis (0 : `file_id` puis `record` ; 1 et 2 plusieurs fois), un `record` sur dix à
/// horodatage compressé (type local 3), deux `record` sans position avant le signal GPS,
/// cardio invalide (0xFF) une fois sur 97, `event` start et stop_all, tour, séance, activité.
Uint8List portionFit(Generated g) {
  final w = FitWriter();
  final t0 = fitSeconds(g.scenario.start);
  _fileId(w, t0);
  w
    ..define(1, 207, const [(3, 1, FitBase.uint8), (4, 4, FitBase.uint32)])
    ..write(1, [0, 1])
    ..define(1, 206, const [
      (0, 1, FitBase.uint8), // developer_data_index
      (1, 1, FitBase.uint8), // field_definition_number
      (2, 1, FitBase.uint8), // fit_base_type_id
      (3, 16, FitBase.string), // field_name
      (8, 8, FitBase.string), // units
    ])
    ..write(1, [0, 0, FitBase.uint16, 'Puissance', 'W'])
    ..define(2, 21, _eventFields)
    ..write(2, [t0 - 2, 0, 0, 0]) // timer start
    ..define(
      0,
      20,
      const [
        (253, 4, FitBase.uint32),
        (0, 4, FitBase.sint32),
        (1, 4, FitBase.sint32),
        (3, 1, FitBase.uint8),
        (78, 4, FitBase.uint32), // enhanced_altitude
        (73, 4, FitBase.uint32), // enhanced_speed
      ],
      dev: const [(0, 2, 0)],
    )
    ..define(3, 20, const [
      (0, 4, FitBase.sint32),
      (1, 4, FitBase.sint32),
      (3, 1, FitBase.uint8),
      (78, 4, FitBase.uint32),
      (73, 4, FitBase.uint32),
    ]);
  for (final dt in [2, 1]) {
    w.write(0, [t0 - dt, null, null, syntheticHr(0), null, 0], devBytes: const [0, 0]);
  }
  for (var i = 0; i < g.points.length; i++) {
    final p = g.points[i];
    final ts = fitSeconds(p.time);
    final hr = i % 97 == 50 ? null : syntheticHr(ts - t0);
    final ele = ((p.nEle + 500) * 5).round(), speed = (_speedAt(g, i) * 1000).round();
    final values = [semicircles(p.nLat), semicircles(p.nLon), hr, ele, speed];
    if (i % 10 == 5) {
      w.writeCompressed(3, ts, values);
    } else {
      final power = 180 + (ts - t0) % 40;
      w.write(0, [ts, ...values], devBytes: [power & 0xFF, power >> 8]);
    }
  }
  final tEnd = fitSeconds(g.points.last.time);
  w.write(2, [tEnd, 0, 4, 0]); // timer stop_all
  _summary(w, 2, t0, tEnd, g.samples.last.s, 1, 0);
  return w.finish();
}

/// Aller-retour à vélo en FIT gros-boutiste, en-tête de 12 octets : message `sport` (12),
/// `altitude` et `speed` simples (pas « enhanced »), et l'arrêt de 60 s au demi-tour enregistré
/// comme une montre : chrono arrêté (`event` stop_all), aucun `record` pendant l'arrêt, chrono
/// relancé (`start`).
Uint8List rideFit(Generated g) {
  final w = FitWriter(bigEndian: true);
  final t0 = fitSeconds(g.scenario.start);
  final (stopIndex, resumeIndex) = stopRange(g);
  _fileId(w, t0);
  w
    ..define(1, 12, const [(0, 1, FitBase.enum_), (1, 1, FitBase.enum_), (3, 16, FitBase.string)])
    ..write(1, [2, 7, 'Vélo route'])
    ..define(2, 21, _eventFields)
    ..write(2, [t0, 0, 0, 0])
    ..define(0, 20, const [
      (253, 4, FitBase.uint32),
      (0, 4, FitBase.sint32),
      (1, 4, FitBase.sint32),
      (2, 2, FitBase.uint16), // altitude
      (6, 2, FitBase.uint16), // speed
      (3, 1, FitBase.uint8),
    ]);
  for (var i = 0; i < g.points.length; i++) {
    if (i > stopIndex && i < resumeIndex) continue;
    final p = g.points[i];
    final ts = fitSeconds(p.time);
    if (i == resumeIndex) w.write(2, [ts, 0, 0, 0]); // timer start
    w.write(0, [
      ts,
      semicircles(p.nLat),
      semicircles(p.nLon),
      ((p.nEle + 500) * 5).round(),
      (_speedAt(g, i) * 1000).round(),
      syntheticHr(ts - t0),
    ]);
    if (i == stopIndex) w.write(2, [ts, 0, 4, 0]); // timer stop_all
  }
  final tEnd = fitSeconds(g.points.last.time);
  w.write(2, [tEnd, 0, 4, 0]);
  _summary(w, 1, t0, tEnd, g.samples.last.s, 2, 7);
  return w.finish(headerSize: 12);
}

/// Indices de l'arrivée à l'arrêt et du dernier échantillon immobile (reprise).
(int, int) stopRange(Generated g) {
  final s = g.samples;
  var first = -1, last = -1;
  for (var i = 1; i < s.length; i++) {
    if (s[i].s == s[i - 1].s) {
      if (first < 0) first = i - 1;
      last = i;
    }
  }
  return (first, last);
}

/// Course sur tapis : séance running / treadmill, `record` avec distance, vitesse et cardio
/// mais sans position. Sillage doit la refuser (pas de tracé).
Uint8List treadmillFit(DateTime start) {
  final w = FitWriter();
  final t0 = fitSeconds(start);
  _fileId(w, t0);
  w
    ..define(2, 21, _eventFields)
    ..write(2, [t0, 0, 0, 0])
    ..define(0, 20, const [
      (253, 4, FitBase.uint32),
      (5, 4, FitBase.uint32), // distance (cm)
      (6, 2, FitBase.uint16), // speed (mm/s)
      (3, 1, FitBase.uint8),
    ]);
  for (var t = 0; t <= 300; t++) {
    w.write(0, [t0 + t, t * 300, 3000, syntheticHr(t)]);
  }
  w.write(2, [t0 + 300, 0, 4, 0]);
  _summary(w, 2, t0, t0 + 300, 900, 1, 1);
  return w.finish();
}
