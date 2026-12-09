// Écrivain FIT minimal (Dart pur), pour fabriquer des fichiers d'essai réalistes.
//
// Suit le protocole officiel (https://developer.garmin.com/fit/protocol/) : en-tête de 12 ou
// 14 octets, messages de définition et de données, types locaux (redéfinissables), en-têtes à
// horodatage compressé, champs développeur, architecture petit- ou gros-boutiste, CRC.
// Utilisé par `tool/parcours.dart` et par les tests du lecteur.

import 'dart:convert';
import 'dart:typed_data';

/// Types de base FIT (octet complet, bit d'« endianness » compris).
abstract final class FitBase {
  /// enum (1 octet).
  static const enum_ = 0x00;

  /// sint8.
  static const sint8 = 0x01;

  /// uint8.
  static const uint8 = 0x02;

  /// sint16.
  static const sint16 = 0x83;

  /// uint16.
  static const uint16 = 0x84;

  /// sint32.
  static const sint32 = 0x85;

  /// uint32.
  static const uint32 = 0x86;

  /// Chaîne UTF-8 terminée par zéro.
  static const string = 0x07;

  /// uint32z (0 = invalide).
  static const uint32z = 0x8C;

  /// byte.
  static const byte = 0x0D;
}

/// Un champ d'une définition : numéro, taille en octets, type de base.
typedef FitFieldDef = (int number, int size, int baseType);

/// Secondes FIT (depuis le 31-12-1989 00:00 UTC) d'un instant.
int fitSeconds(DateTime t) => t.toUtc().difference(DateTime.utc(1989, 12, 31)).inSeconds;

/// Semicercles d'un angle en degrés.
int semicircles(double degrees) => (degrees * 2147483648 / 180).round();

class _Def {
  _Def(this.global, this.fields, this.dev, this.endian);

  final int global;
  final List<FitFieldDef> fields;
  final List<(int number, int size, int devIndex)> dev;
  final Endian endian;
}

/// Construit un fichier FIT message par message.
class FitWriter {
  /// Crée un écrivain ; [bigEndian] fixe l'architecture par défaut des définitions.
  FitWriter({this.bigEndian = false});

  /// Architecture gros-boutiste par défaut.
  final bool bigEndian;

  final BytesBuilder _data = BytesBuilder();
  final Map<int, _Def> _defs = {};

  /// Définit (ou redéfinit) le type local [local] pour le message global [global].
  void define(
    int local,
    int global,
    List<FitFieldDef> fields, {
    List<(int number, int size, int devIndex)> dev = const [],
    bool? bigEndian,
  }) {
    final endian = (bigEndian ?? this.bigEndian) ? Endian.big : Endian.little;
    final header = 0x40 | (dev.isEmpty ? 0 : 0x20) | (local & 0x0F);
    final g = ByteData(2)..setUint16(0, global, endian);
    _data
      ..addByte(header)
      ..addByte(0)
      ..addByte(endian == Endian.big ? 1 : 0)
      ..add(g.buffer.asUint8List())
      ..addByte(fields.length);
    for (final (n, size, type) in fields) {
      _data.add([n, size, type]);
    }
    if (dev.isNotEmpty) {
      _data.addByte(dev.length);
      for (final (n, size, index) in dev) {
        _data.add([n, size, index]);
      }
    }
    _defs[local] = _Def(global, fields, dev, endian);
  }

  /// Écrit un message de données du type local [local] ; [values] dans l'ordre des champs
  /// (null = valeur invalide du type), [devBytes] = octets bruts des champs développeur.
  void write(int local, List<Object?> values, {List<int> devBytes = const []}) {
    _data.addByte(local & 0x0F);
    _body(local, values, devBytes);
  }

  /// Écrit un message avec un en-tête à horodatage compressé ([local] de 0 à 3, décalage =
  /// les 5 bits de poids faible de l'horodatage [timestamp]).
  void writeCompressed(int local, int timestamp, List<Object?> values) {
    _data.addByte(0x80 | ((local & 0x03) << 5) | (timestamp & 0x1F));
    _body(local, values, const []);
  }

  void _body(int local, List<Object?> values, List<int> devBytes) {
    final def = _defs[local]!;
    for (var i = 0; i < def.fields.length; i++) {
      final (_, size, type) = def.fields[i];
      _data.add(_encode(values[i], size, type, def.endian));
    }
    final devSize = def.dev.fold(0, (s, d) => s + d.$2);
    _data.add(devBytes.length == devSize ? devBytes : List.filled(devSize, 0xFF));
  }

  static List<int> _encode(Object? v, int size, int type, Endian e) {
    if (type == FitBase.string) {
      final bytes = utf8.encode((v as String?) ?? '');
      return [for (var i = 0; i < size; i++) i < bytes.length && i < size - 1 ? bytes[i] : 0];
    }
    final d = ByteData(size);
    final n = v as num?;
    switch (type) {
      case FitBase.enum_ || FitBase.uint8 || FitBase.byte:
        d.setUint8(0, n?.toInt() ?? 0xFF);
      case FitBase.sint8:
        d.setInt8(0, n?.toInt() ?? 0x7F);
      case FitBase.sint16:
        d.setInt16(0, n?.toInt() ?? 0x7FFF, e);
      case FitBase.uint16:
        d.setUint16(0, n?.toInt() ?? 0xFFFF, e);
      case FitBase.sint32:
        d.setInt32(0, n?.toInt() ?? 0x7FFFFFFF, e);
      case FitBase.uint32:
        d.setUint32(0, n?.toInt() ?? 0xFFFFFFFF, e);
      case FitBase.uint32z:
        d.setUint32(0, n?.toInt() ?? 0, e);
      default:
        throw ArgumentError('type de base non géré : $type');
    }
    return d.buffer.asUint8List();
  }

  /// Fichier complet : en-tête de [headerSize] octets (12 ou 14), données, CRC du fichier
  /// (0 si [withCrc] est faux, comme le permet le protocole).
  Uint8List finish({int headerSize = 14, bool withCrc = true}) {
    final data = _data.toBytes();
    final header = ByteData(headerSize)
      ..setUint8(0, headerSize)
      ..setUint8(1, 0x20) // protocole 2.0
      ..setUint16(2, 2132, Endian.little) // profil 21.32
      ..setUint32(4, data.length, Endian.little);
    final h = header.buffer.asUint8List()..setAll(8, '.FIT'.codeUnits);
    if (headerSize >= 14 && withCrc) header.setUint16(12, fitCrc(h, 0, 12), Endian.little);
    final out = Uint8List(headerSize + data.length + 2)
      ..setAll(0, h)
      ..setAll(headerSize, data);
    final crc = withCrc ? fitCrc(out, 0, headerSize + data.length) : 0;
    ByteData.sublistView(out).setUint16(headerSize + data.length, crc, Endian.little);
    return out;
  }
}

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
