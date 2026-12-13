import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hf_model_vault/models/hf_models.dart';
import 'package:hf_model_vault/services/download_manager.dart';
import 'package:hf_model_vault/services/zip64_archiver.dart';

void main() {
  test('HfRepoFile categorizes weights, gguf, and configs accurately', () {
    const safetensor = HfRepoFile(path: 'model-00001-of-00002.safetensors', size: 1024);
    const gguf = HfRepoFile(path: 'qwen2.5-3b-q4_k_m.gguf', size: 2048);
    const cfg = HfRepoFile(path: 'tokenizer_config.json', size: 512);

    expect(safetensor.category, RepoFileCategory.weights);
    expect(gguf.category, RepoFileCategory.gguf);
    expect(cfg.category, RepoFileCategory.config);
  });

  test('formatBytes and estimateVram format cleanly', () {
    expect(formatBytes(512), '512 B');
    expect(formatBytes(2048), '2.0 KB');
    expect(formatBytes(5 * 1024 * 1024), '5.0 MB');
    expect(formatBytes(3 * 1024 * 1024 * 1024), '3.00 GB');
    expect(estimateVram(2 * 1024 * 1024 * 1024), '~2.30 GB VRAM');
  });

  test('DownloadManager validates repoId and blocks path traversal', () {
    expect(DownloadManager.isSafeRepoId('Qwen/Qwen2.5-1.5B-Instruct'), isTrue);
    expect(DownloadManager.isSafeRepoId('../evil'), isFalse);
    expect(DownloadManager.isSafeRepoId('a/b/c'), isFalse);

    expect(DownloadManager.sanitizeRelativeFilePath('subdir/model.safetensors'), 'subdir/model.safetensors');
    expect(DownloadManager.sanitizeRelativeFilePath('../../etc/passwd'), isNull);
    expect(DownloadManager.sanitizeRelativeFilePath('/abs/path'), isNull);
    expect(DownloadManager.sanitizeRelativeFilePath(r'win\path'), isNull);
  });

  test('Zip64Archiver creates valid Store-mode zip archive', () async {
    final tmpDir = await Directory.systemTemp.createTemp('hf_zip_test_');
    try {
      final sub = Directory('${tmpDir.path}/repo')..createSync();
      File('${sub.path}/config.json').writeAsStringSync('{"architectures":["Qwen2ForCausalLM"]}');
      File('${sub.path}/README.md').writeAsStringSync('# Test Model');

      final zipPath = '${tmpDir.path}/repo.zip';
      final zipFile = await Zip64Archiver.archiveDirectoryStore(sub, zipPath);
      expect(await zipFile.exists(), isTrue);
      final bytes = await zipFile.readAsBytes();
      // ZIP local file header signature PK\x03\x04
      expect(bytes.sublist(0, 4), [0x50, 0x4B, 0x03, 0x04]);
    } finally {
      await tmpDir.delete(recursive: true);
    }
  });
}
