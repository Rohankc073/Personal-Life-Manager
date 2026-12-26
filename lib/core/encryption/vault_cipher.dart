import 'package:cryptography/cryptography.dart';

/// AES-256-GCM for vault files and audio. Output: nonce + ciphertext + tag.
class VaultCipher {
  VaultCipher(String hexKey)
    : _key = SecretKey(
        List.generate(
          32,
          (i) => int.parse(hexKey.substring(i * 2, i * 2 + 2), radix: 16),
        ),
      );

  final SecretKey _key;
  final _aes = AesGcm.with256bits();

  Future<List<int>> encrypt(List<int> plain) async =>
      (await _aes.encrypt(plain, secretKey: _key)).concatenation();

  Future<List<int>> decrypt(List<int> data) => _aes.decrypt(
    SecretBox.fromConcatenation(data, nonceLength: 12, macLength: 16),
    secretKey: _key,
  );
}
