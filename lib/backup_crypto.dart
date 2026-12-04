// Optional password for backup files that leave the phone (shared to
// WhatsApp, Drive...). AES-256-GCM with a key from the password (PBKDF2,
// SHA-256). Without the password the file can't be read or changed.

import 'dart:convert';

import 'package:cryptography/cryptography.dart';

const _iterations = 60000;

class WrongPasswordException implements Exception {}

/// True if [text] is a locked backup (needs a password).
bool isLockedBackup(String text) {
  try {
    final m = jsonDecode(text);
    return m is Map && m['locked'] == 1;
  } catch (_) {
    return false;
  }
}

Future<SecretKey> _key(String password, List<int> salt, int iterations) =>
    Pbkdf2(macAlgorithm: Hmac.sha256(), iterations: iterations, bits: 256)
        .deriveKeyFromPassword(password: password, nonce: salt);

/// Locks a backup's text with [password].
Future<String> lockBackup(String text, String password) async {
  final aes = AesGcm.with256bits();
  final salt = SecretKeyData.random(length: 16).bytes;
  final key = await _key(password, salt, _iterations);
  final box = await aes.encrypt(utf8.encode(text), secretKey: key);
  return const JsonEncoder.withIndent(' ').convert({
    'app': 'ghar_hisab',
    'locked': 1,
    'kdf': 'pbkdf2-sha256',
    'iterations': _iterations,
    'salt': base64Encode(salt),
    'nonce': base64Encode(box.nonce),
    'data': base64Encode(box.cipherText),
    'mac': base64Encode(box.mac.bytes),
  });
}

/// Opens a locked backup. Throws [WrongPasswordException] if the password
/// is wrong (or the file was changed).
Future<String> unlockBackup(String text, String password) async {
  final m = jsonDecode(text) as Map<String, dynamic>;
  final iters = (m['iterations'] as num?)?.toInt() ?? _iterations;
  if (iters < 1000 || iters > 500000) {
    throw const FormatException('Invalid KDF iterations');
  }
  final key = await _key(password, base64Decode(m['salt'] as String), iters);
  try {
    final clear = await AesGcm.with256bits().decrypt(
      SecretBox(base64Decode(m['data'] as String),
          nonce: base64Decode(m['nonce'] as String),
          mac: Mac(base64Decode(m['mac'] as String))),
      secretKey: key,
    );
    return utf8.decode(clear);
  } on SecretBoxAuthenticationError {
    throw WrongPasswordException();
  }
}
