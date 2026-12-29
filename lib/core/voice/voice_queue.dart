import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../encryption/key_manager.dart';
import '../encryption/vault_cipher.dart';

class QueuedAudio {
  const QueuedAudio({
    required this.id,
    required this.createdAt,
    required this.context,
    required this.originalName,
    required this.bytes,
  });

  final String id;
  final DateTime createdAt;

  /// Where the voice note was recorded, such as `journal`.
  final String context;
  final String originalName;
  final int bytes;

  Map<String, dynamic> toJson() => {
    'id': id,
    'created_at': createdAt.toIso8601String(),
    'context': context,
    'original_name': originalName,
    'bytes': bytes,
  };

  factory QueuedAudio.fromJson(Map<String, dynamic> json) => QueuedAudio(
    id: json['id'] as String,
    createdAt: DateTime.parse(json['created_at'] as String),
    context: json['context'] as String? ?? 'journal',
    originalName: json['original_name'] as String? ?? 'voice.wav',
    bytes: json['bytes'] as int? ?? 0,
  );
}

/// Keeps unavailable voice recordings encrypted on disk until a model can run.
class EncryptedAudioQueue {
  EncryptedAudioQueue({Directory? root, VaultCipher? cipher})
    : _rootOverride = root,
      _cipherOverride = cipher;

  final Directory? _rootOverride;
  final VaultCipher? _cipherOverride;

  Directory? _rootCache;
  VaultCipher? _cipherCache;

  Future<Directory> _root() async {
    final cached = _rootCache;
    if (cached != null) return cached;
    final dir =
        _rootOverride ??
        Directory(
          p.join((await getApplicationSupportDirectory()).path, 'voice_queue'),
        );
    await Directory(p.join(dir.path, 'audio')).create(recursive: true);
    _rootCache = dir;
    return dir;
  }

  Future<VaultCipher> _cipher() async {
    final cached = _cipherCache;
    if (cached != null) return cached;
    final cipher =
        _cipherOverride ??
        VaultCipher(await KeyManager().hexKey('voice_queue_key'));
    _cipherCache = cipher;
    return cipher;
  }

  Future<File> _indexFile() async =>
      File(p.join((await _root()).path, 'index.enc'));

  Future<List<QueuedAudio>> list() async {
    final file = await _indexFile();
    if (!await file.exists()) return const [];
    try {
      final plain = await (await _cipher()).decrypt(await file.readAsBytes());
      final decoded = jsonDecode(utf8.decode(plain));
      if (decoded is! List) return const [];
      return [
        for (final item in decoded)
          if (item is Map)
            QueuedAudio.fromJson(Map<String, dynamic>.from(item)),
      ]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    } catch (_) {
      // A broken index must not hide queued audio files.
      return const [];
    }
  }

  Future<QueuedAudio> enqueue(
    String wavPath, {
    String context = 'journal',
  }) async {
    final root = await _root();
    final bytes = await File(wavPath).readAsBytes();
    final id = const Uuid().v4();
    final encrypted = await (await _cipher()).encrypt(bytes);
    final audioFile = File(p.join(root.path, 'audio', '$id.enc'));
    await audioFile.writeAsBytes(encrypted, flush: true);

    final item = QueuedAudio(
      id: id,
      createdAt: DateTime.now().toUtc(),
      context: context,
      originalName: p.basename(wavPath),
      bytes: bytes.length,
    );
    final items = await list();
    await _writeIndex([item, ...items]);
    return item;
  }

  /// Decrypts one queued WAV into a temporary file for transcription.
  Future<File> materialize(QueuedAudio item, {Directory? targetDir}) async {
    final root = await _root();
    final source = File(p.join(root.path, 'audio', '${item.id}.enc'));
    final bytes = await (await _cipher()).decrypt(await source.readAsBytes());
    final dir = targetDir ?? await getTemporaryDirectory();
    await dir.create(recursive: true);
    final out = File(p.join(dir.path, 'queued_${item.id}.wav'));
    await out.writeAsBytes(bytes, flush: true);
    return out;
  }

  Future<void> remove(String id) async {
    final root = await _root();
    final items = await list();
    final audio = File(p.join(root.path, 'audio', '$id.enc'));
    if (await audio.exists()) await audio.delete();
    await _writeIndex(items.where((item) => item.id != id).toList());
  }

  Future<int> pendingCount() async => (await list()).length;

  Future<void> _writeIndex(List<QueuedAudio> items) async {
    final file = await _indexFile();
    final plain = utf8.encode(
      jsonEncode([for (final item in items) item.toJson()]),
    );
    final encrypted = await (await _cipher()).encrypt(plain);
    final temp = File('${file.path}.tmp');
    await temp.writeAsBytes(encrypted, flush: true);
    await temp.rename(file.path);
  }
}

final audioQueueProvider = Provider<EncryptedAudioQueue>(
  (ref) => EncryptedAudioQueue(),
);

final voiceQueueCountProvider = FutureProvider<int>(
  (ref) => ref.watch(audioQueueProvider).pendingCount(),
);
