/// Coffre de la clé personnelle Garmin : le coffre Android (`flutter_secure_storage`), jamais
/// SQLite, la sauvegarde `.sillage` ni un journal.
library;

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Lecture, écriture et effacement de la clé.
abstract interface class KeyVault {
  /// Clé rangée, ou null.
  Future<String?> read();

  /// Range [key] (remplace la précédente).
  Future<void> write(String key);

  /// Efface la clé.
  Future<void> delete();
}

/// [KeyVault] du téléphone : valeur chiffrée par une clé du Keystore Android (RSA OAEP +
/// AES-GCM, options par défaut du paquet), dans un fichier de préférences exclu des
/// sauvegardes Android (`res/xml/backup_rules.xml`, `data_extraction_rules.xml`).
class SecureKeyVault implements KeyVault {
  /// Crée l'accès au coffre.
  const SecureKeyVault();

  static const _name = 'garmin_personal_api_key';
  static const _storage = FlutterSecureStorage();

  @override
  Future<String?> read() => _storage.read(key: _name);

  @override
  Future<void> write(String key) => _storage.write(key: _name, value: key);

  @override
  Future<void> delete() => _storage.delete(key: _name);
}

/// [KeyVault] en mémoire (tests).
class MemoryKeyVault implements KeyVault {
  /// Crée un coffre, vide ou avec [key].
  MemoryKeyVault([this.key]);

  /// Clé actuelle.
  String? key;

  @override
  Future<String?> read() async => key;

  @override
  Future<void> write(String key) async => this.key = key;

  @override
  Future<void> delete() async => key = null;
}
