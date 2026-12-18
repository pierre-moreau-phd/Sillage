/// Format binaire des tracés (`tracks/<id>.trk`), version 3 (les versions 1 et 2 se lisent toujours).
///
/// Petit-boutiste. En-tête de 20 octets :
///
/// | Octets | Contenu |
/// | --- | --- |
/// | 0–3 | `SLTK` (ASCII) |
/// | 4 | version du format (1 à 3) |
/// | 5–7 | réservé (0) |
/// | 8–11 | nombre de points (uint32) |
/// | 12–19 | t0 : instant de référence, en ms depuis le 01-01-1970 UTC (int64) |
///
/// Puis, pour chaque point, dans l'ordre du temps :
///
/// 1. drapeaux (1 octet) : bit 0 altitude, bit 1 précision, bit 2 fréquence cardiaque ; depuis la
///    version 2, bit 3 cadence, bit 4 puissance ; depuis la version 3, bit 5 distance de la
///    montre ;
/// 2. Δt en ms depuis le point précédent (depuis t0 pour le premier) : varint non signé ;
/// 3. Δlat puis Δlon en 1e-7 degré depuis le point précédent (depuis 0 pour le premier) :
///    varints zigzag ;
/// 4. si bit 0 : altitude en cm, Δ depuis la dernière altitude écrite (depuis 0) : varint zigzag ;
/// 5. si bit 1 : précision horizontale en cm : varint non signé ;
/// 6. si bit 2 : fréquence cardiaque en battements/min : varint non signé ;
/// 7. si bit 3 : cadence par minute ; si bit 4 : puissance en watts : varints non signés ;
/// 8. si bit 5 : distance de la montre en cm, Δ depuis la dernière écrite (depuis 0) : varint
///    zigzag.
///
/// Varint : 7 bits par octet, bit de poids fort = « la suite continue » (comme Protocol Buffers).
/// Quantification : temps à la milliseconde, position à 1e-7 degré (environ 1 cm), altitude et
/// précision au centimètre. Un point GPS par seconde tient en 9 à 12 octets.
library;

import 'dart:typed_data';

import '../domain/domain.dart';

/// Version du format écrite par [encodeTrack].
const int trackFormatVersion = 3;

const List<int> _magic = [0x53, 0x4C, 0x54, 0x4B]; // « SLTK »
const int _headerLength = 20;
const int _flagEle = 1, _flagAccuracy = 2, _flagHr = 4, _flagCadence = 8, _flagPower = 16;
const int _flagOdometer = 32;

/// Encode [points] (dans l'ordre du temps) au format `.trk`.
///
/// Lève `ArgumentError` si un point est antérieur au précédent.
Uint8List encodeTrack(List<TrackPoint> points) {
  final out = _Writer();
  final t0 = points.isEmpty ? 0 : points.first.time.millisecondsSinceEpoch;
  final header = ByteData(_headerLength);
  for (var i = 0; i < 4; i++) {
    header.setUint8(i, _magic[i]);
  }
  header.setUint8(4, trackFormatVersion);
  header.setUint32(8, points.length, Endian.little);
  header.setInt64(12, t0, Endian.little);
  out.bytes(header.buffer.asUint8List());

  var time = t0, lat = 0, lon = 0, ele = 0, odometer = 0;
  for (final p in points) {
    final t = p.time.millisecondsSinceEpoch;
    if (t < time) throw ArgumentError('Points dans le désordre : ${p.time.toIso8601String()}');
    final qLat = (p.lat * 1e7).round(), qLon = (p.lon * 1e7).round();
    final flags =
        (p.ele != null ? _flagEle : 0) |
        (p.accuracy != null ? _flagAccuracy : 0) |
        (p.hr != null ? _flagHr : 0) |
        (p.cadence != null ? _flagCadence : 0) |
        (p.power != null ? _flagPower : 0) |
        (p.odometer != null ? _flagOdometer : 0);
    out.byte(flags);
    out.unsigned(t - time);
    out.signed(qLat - lat);
    out.signed(qLon - lon);
    if (p.ele != null) {
      final qEle = (p.ele! * 100).round();
      out.signed(qEle - ele);
      ele = qEle;
    }
    if (p.accuracy != null) out.unsigned((p.accuracy! * 100).round());
    if (p.hr != null) out.unsigned(p.hr!);
    if (p.cadence != null) out.unsigned(p.cadence!);
    if (p.power != null) out.unsigned(p.power!);
    if (p.odometer != null) {
      final q = (p.odometer! * 100).round();
      out.signed(q - odometer);
      odometer = q;
    }
    time = t;
    lat = qLat;
    lon = qLon;
  }
  return out.take();
}

/// Décode un tracé écrit par [encodeTrack].
///
/// Lève `FormatException` si l'en-tête est inconnu, la version non prise en charge ou le
/// fichier tronqué.
List<TrackPoint> decodeTrack(Uint8List bytes) {
  final (count, t0) = _header(bytes);
  var time = t0;
  final r = _Reader(bytes, _headerLength);
  var lat = 0, lon = 0, ele = 0, odometer = 0;
  final points = <TrackPoint>[];
  for (var i = 0; i < count; i++) {
    final flags = r.byte();
    time += r.unsigned();
    lat += r.signed();
    lon += r.signed();
    double? pointEle, accuracy, pointOdometer;
    int? hr, cadence, power;
    if (flags & _flagEle != 0) {
      ele += r.signed();
      pointEle = ele / 100;
    }
    if (flags & _flagAccuracy != 0) accuracy = r.unsigned() / 100;
    if (flags & _flagHr != 0) hr = r.unsigned();
    if (flags & _flagCadence != 0) cadence = r.unsigned();
    if (flags & _flagPower != 0) power = r.unsigned();
    if (flags & _flagOdometer != 0) {
      odometer += r.signed();
      pointOdometer = odometer / 100;
    }
    points.add(
      TrackPoint(
        time: DateTime.fromMillisecondsSinceEpoch(time, isUtc: true),
        lat: lat / 1e7,
        lon: lon / 1e7,
        ele: pointEle,
        accuracy: accuracy,
        hr: hr,
        cadence: cadence,
        power: power,
        odometer: pointOdometer,
      ),
    );
  }
  if (!r.atEnd) throw const FormatException('Octets en trop à la fin du tracé.');
  return points;
}

/// Positions seules d'un tracé écrit par [encodeTrack], en degrés (carte de chaleur) : mêmes
/// contrôles que [decodeTrack], sans créer de point ni de date.
List<(double lat, double lon)> decodeTrackPath(Uint8List bytes) {
  final (count, _) = _header(bytes);
  final r = _Reader(bytes, _headerLength);
  var lat = 0, lon = 0;
  final path = <(double, double)>[];
  for (var i = 0; i < count; i++) {
    final flags = r.byte();
    r.unsigned();
    lat += r.signed();
    lon += r.signed();
    if (flags & _flagEle != 0) r.signed();
    if (flags & _flagAccuracy != 0) r.unsigned();
    if (flags & _flagHr != 0) r.unsigned();
    if (flags & _flagCadence != 0) r.unsigned();
    if (flags & _flagPower != 0) r.unsigned();
    if (flags & _flagOdometer != 0) r.signed();
    path.add((lat / 1e7, lon / 1e7));
  }
  if (!r.atEnd) throw const FormatException('Octets en trop à la fin du tracé.');
  return path;
}

/// Vérifie l'en-tête ; rend le nombre de points et t0 (ms).
(int count, int t0) _header(Uint8List bytes) {
  if (bytes.length < _headerLength) throw const FormatException('Tracé trop court.');
  for (var i = 0; i < 4; i++) {
    if (bytes[i] != _magic[i]) throw const FormatException("Ce n'est pas un tracé Sillage.");
  }
  final view = ByteData.sublistView(bytes);
  final version = view.getUint8(4);
  if (version < 1 || version > trackFormatVersion) {
    throw FormatException('Version de tracé non prise en charge : $version.');
  }
  return (view.getUint32(8, Endian.little), view.getInt64(12, Endian.little));
}

/// Tampon d'écriture extensible.
class _Writer {
  Uint8List _buffer = Uint8List(1024);
  int _length = 0;

  void _ensure(int more) {
    if (_length + more <= _buffer.length) return;
    final bigger = Uint8List((_buffer.length + more) * 2)..setRange(0, _length, _buffer);
    _buffer = bigger;
  }

  void byte(int b) {
    _ensure(1);
    _buffer[_length++] = b;
  }

  void bytes(Uint8List data) {
    _ensure(data.length);
    _buffer.setRange(_length, _length + data.length, data);
    _length += data.length;
  }

  void unsigned(int value) {
    _ensure(10);
    var v = value;
    while (v >= 0x80) {
      _buffer[_length++] = (v & 0x7F) | 0x80;
      v >>= 7;
    }
    _buffer[_length++] = v;
  }

  void signed(int value) => unsigned((value << 1) ^ (value >> 63));

  Uint8List take() => Uint8List.sublistView(_buffer, 0, _length);
}

/// Lecture séquentielle, avec contrôle de fin de fichier.
class _Reader {
  _Reader(this._bytes, this._offset);

  final Uint8List _bytes;
  int _offset;

  bool get atEnd => _offset == _bytes.length;

  int byte() {
    if (_offset >= _bytes.length) throw const FormatException('Tracé tronqué.');
    return _bytes[_offset++];
  }

  int unsigned() {
    var result = 0, shift = 0;
    while (true) {
      final b = byte();
      result |= (b & 0x7F) << shift;
      if (b < 0x80) return result;
      shift += 7;
      if (shift > 63) throw const FormatException('Nombre invalide dans le tracé.');
    }
  }

  int signed() {
    final u = unsigned();
    return (u >>> 1) ^ -(u & 1);
  }
}
