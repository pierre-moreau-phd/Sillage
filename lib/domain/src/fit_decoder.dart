/// Décodeur du protocole FIT (Garmin), indépendant du profil : rend les messages et leurs
/// champs valides. Référence : https://developer.garmin.com/fit/protocol/
///
/// Gère l'en-tête de 12 ou 14 octets (CRC d'en-tête facultatif), le CRC du fichier (0 = non
/// calculé, toléré), les fichiers enchaînés, les types locaux redéfinis, les architectures
/// petit- et gros-boutiste, les en-têtes à horodatage compressé, les champs développeur
/// (sautés) et les valeurs invalides (sentinelles du protocole : champ omis).
///
/// Interne au domaine : non exporté par `domain.dart`.
library;

import 'dart:convert';
import 'dart:typed_data';

/// Numéro du champ `timestamp`, commun à tous les messages.
const int fitTimestampField = 253;

/// Un message FIT décodé : numéro global et champs valides (numéro de champ → valeur).
///
/// Valeur : `int` ou `double` (sans échelle ni décalage), `String`, ou liste pour un tableau
/// (éléments invalides à null).
class FitMessage {
  /// Crée un message.
  FitMessage(this.global, this.fields);

  /// Numéro global du message (20 = `record`, 18 = `session`…).
  final int global;

  /// Champs valides.
  final Map<int, Object> fields;

  /// Valeur numérique du champ [field] (premier élément valide d'un tableau) ; null sinon.
  num? number(int field) {
    final v = fields[field];
    if (v is num) return v;
    if (v is List) {
      for (final e in v) {
        if (e is num) return e;
      }
    }
    return null;
  }
}

/// Décode [bytes] ; lève `FormatException` avec un message clair si le fichier est invalide.
List<FitMessage> decodeFit(Uint8List bytes) {
  final out = <FitMessage>[];
  var offset = 0;
  do {
    offset = _FitFile(bytes, offset, out).decode();
    // Fichiers enchaînés : un autre en-tête peut suivre ; d'autres octets sont ignorés.
  } while (_looksLikeHeader(bytes, offset));
  return out;
}

bool _looksLikeHeader(Uint8List b, int at) =>
    b.length - at >= 12 &&
    b[at] >= 12 &&
    b[at + 8] == 0x2E && // .
    b[at + 9] == 0x46 && // F
    b[at + 10] == 0x49 && // I
    b[at + 11] == 0x54; // T

/// CRC-16 du protocole FIT sur bytes[start, end).
int fitCrc(Uint8List bytes, int start, int end) {
  const table = [
    0x0000, 0xCC01, 0xD801, 0x1400, 0xF001, 0x3C00, 0x2800, 0xE401, //
    0xA001, 0x6C00, 0x7800, 0xB401, 0x5000, 0x9C01, 0x8801, 0x4400,
  ];
  var crc = 0;
  for (var i = start; i < end; i++) {
    final b = bytes[i];
    var tmp = table[crc & 0xF];
    crc = ((crc >> 4) & 0x0FFF) ^ tmp ^ table[b & 0xF];
    tmp = table[crc & 0xF];
    crc = ((crc >> 4) & 0x0FFF) ^ tmp ^ table[(b >> 4) & 0xF];
  }
  return crc;
}

/// Définition d'un type de message local.
class _Definition {
  _Definition(this.global, this.endian, this.fields, this.devSize)
    : size = fields.fold(devSize, (s, f) => s + f.size);

  final int global;
  final Endian endian;
  final List<({int number, int size, int baseType})> fields;
  final int devSize;
  final int size;

  bool get hasTimestamp => fields.any((f) => f.number == fitTimestampField);
}

class _FitFile {
  _FitFile(this.b, this.start, this.out) : data = ByteData.sublistView(b);

  final Uint8List b;
  final ByteData data;
  final int start;
  final List<FitMessage> out;
  final Map<int, _Definition> defs = {};
  int? lastTimestamp;
  late int pos, end;

  Never _fail(String message) => throw FormatException(message);

  void _need(int n, String what) {
    if (pos + n > end) _fail('Fichier FIT tronqué ou corrompu ($what coupé à l\'octet $pos).');
  }

  int decode() {
    if (b.length - start < 12) _fail('Fichier FIT trop court pour un en-tête.');
    if (String.fromCharCodes(b, start + 8, start + 12) != '.FIT') {
      _fail('Signature « .FIT » absente : ce n\'est pas un fichier FIT.');
    }
    final headerSize = b[start];
    if (headerSize < 12 || b.length - start < headerSize) {
      _fail('En-tête FIT invalide ($headerSize octets annoncés).');
    }
    final dataSize = data.getUint32(start + 4, Endian.little);
    if (headerSize >= 14) {
      final crc = data.getUint16(start + 12, Endian.little);
      if (crc != 0 && crc != fitCrc(b, start, start + 12)) _fail('CRC de l\'en-tête FIT faux.');
    }
    pos = start + headerSize;
    end = pos + dataSize;
    if (end + 2 > b.length) {
      _fail('Fichier FIT tronqué : $dataSize octets de données annoncés, ${b.length - pos} lus.');
    }
    final crc = data.getUint16(end, Endian.little);
    if (crc != 0 && crc != fitCrc(b, start, end)) {
      _fail('CRC du fichier FIT faux : fichier corrompu.');
    }
    while (pos < end) {
      final header = b[pos++];
      if (header & 0x80 != 0) {
        _compressed(header);
      } else if (header & 0x40 != 0) {
        _definition(header);
      } else {
        final message = _data(_definitionOf(header & 0x0F));
        final ts = message.fields[fitTimestampField];
        if (ts is int) lastTimestamp = ts;
      }
    }
    return end + 2;
  }

  _Definition _definitionOf(int local) =>
      defs[local] ?? _fail('Message FIT de type local $local sans définition préalable.');

  void _compressed(int header) {
    final def = _definitionOf((header >> 5) & 0x03);
    final offset = header & 0x1F;
    final last = lastTimestamp;
    int? ts;
    if (last != null) {
      ts = (last & ~0x1F) + offset;
      if (offset < (last & 0x1F)) ts += 0x20;
      lastTimestamp = ts;
    }
    final message = _data(def);
    if (ts != null && !def.hasTimestamp) message.fields[fitTimestampField] = ts;
  }

  void _definition(int header) {
    _need(5, 'définition');
    final endian = b[pos + 1] == 1 ? Endian.big : Endian.little;
    final global = data.getUint16(pos + 2, endian);
    final count = b[pos + 4];
    pos += 5;
    _need(count * 3, 'définition');
    final fields = [
      for (var i = 0; i < count; i++)
        (number: b[pos + 3 * i], size: b[pos + 3 * i + 1], baseType: b[pos + 3 * i + 2]),
    ];
    pos += count * 3;
    var devSize = 0;
    if (header & 0x20 != 0) {
      _need(1, 'définition développeur');
      final devCount = b[pos++];
      _need(devCount * 3, 'définition développeur');
      for (var i = 0; i < devCount; i++) {
        devSize += b[pos + 3 * i + 1];
      }
      pos += devCount * 3;
    }
    defs[header & 0x0F] = _Definition(global, endian, fields, devSize);
  }

  FitMessage _data(_Definition def) {
    _need(def.size, 'message ${def.global}');
    final fields = <int, Object>{};
    for (final f in def.fields) {
      final v = _value(pos, f.size, f.baseType, def.endian);
      if (v != null) fields[f.number] = v;
      pos += f.size;
    }
    pos += def.devSize; // champs développeur : ignorés
    final message = FitMessage(def.global, fields);
    out.add(message);
    return message;
  }

  /// Valeur d'un champ ; null si invalide ou de type inconnu.
  Object? _value(int at, int size, int baseType, Endian endian) {
    final type = baseType & 0x1F;
    if (type == 7) return _string(at, size);
    final width = switch (type) {
      0 || 1 || 2 || 10 || 13 => 1,
      3 || 4 || 11 => 2,
      5 || 6 || 8 || 12 => 4,
      9 || 14 || 15 || 16 => 8,
      _ => 0,
    };
    if (width == 0 || size == 0 || size % width != 0) return null;
    if (size == width) return _scalar(at, type, endian);
    final list = [for (var i = 0; i < size ~/ width; i++) _scalar(at + i * width, type, endian)];
    return list.any((e) => e != null) ? list : null;
  }

  num? _scalar(int at, int type, Endian e) {
    final num v;
    final bool invalid;
    switch (type) {
      case 0 || 2 || 13: // enum, uint8, byte
        v = b[at];
        invalid = v == 0xFF;
      case 1: // sint8
        v = data.getInt8(at);
        invalid = v == 0x7F;
      case 10: // uint8z
        v = b[at];
        invalid = v == 0;
      case 3: // sint16
        v = data.getInt16(at, e);
        invalid = v == 0x7FFF;
      case 4 || 11: // uint16, uint16z
        v = data.getUint16(at, e);
        invalid = type == 4 ? v == 0xFFFF : v == 0;
      case 5: // sint32
        v = data.getInt32(at, e);
        invalid = v == 0x7FFFFFFF;
      case 6 || 12: // uint32, uint32z
        v = data.getUint32(at, e);
        invalid = type == 6 ? v == 0xFFFFFFFF : v == 0;
      case 8: // float32
        v = data.getFloat32(at, e);
        invalid = data.getUint32(at, e) == 0xFFFFFFFF || !v.isFinite;
      case 9: // float64
        v = data.getFloat64(at, e);
        invalid = data.getInt64(at, e) == -1 || !v.isFinite;
      default: // 14 sint64, 15 uint64, 16 uint64z (valeur brute sur 64 bits)
        v = data.getInt64(at, e);
        invalid = type == 14 ? v == 0x7FFFFFFFFFFFFFFF : (type == 15 ? v == -1 : v == 0);
    }
    return invalid ? null : v;
  }

  String? _string(int at, int size) {
    var stop = at;
    while (stop < at + size && b[stop] != 0) {
      stop++;
    }
    if (stop == at) return null;
    return utf8.decode(Uint8List.sublistView(b, at, stop), allowMalformed: true);
  }
}
