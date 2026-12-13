import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/hf_models.dart';
import 'hf_api_service.dart';
import 'zip64_archiver.dart';

class StorageVolumeOption {
  const StorageVolumeOption({
    required this.label,
    required this.path,
    required this.isExternal,
  });

  final String label;
  final String path;
  final bool isExternal;
}

class DownloadManager extends ChangeNotifier {
  static const _prefsTasksKey = 'hf_vault_tasks_v1';
  static const _prefsTokenKey = 'hf_vault_token_v1';
  static const _prefsRootDirKey = 'hf_vault_root_dir_v1';
  static const _prefsAutoZipKey = 'hf_vault_auto_zip_v1';
  static const _platformChannel = MethodChannel('com.hfvault/platform');
  static const defaultInternalRootDir = '/storage/emulated/0/Download/Models';

  final List<DownloadTask> _tasks = [];
  final Map<String, bool> _cancelFlags = {};
  final Map<String, HttpClientRequest> _activeRequests = {};
  final Set<String> _archivingRepos = {};

  String _hfToken = '';
  String _rootDir = defaultInternalRootDir;
  bool _autoArchiveZip = false;
  int _maxConcurrent = 2;
  int _activeCount = 0;

  List<DownloadTask> get tasks => List.unmodifiable(_tasks);
  String get hfToken => _hfToken;
  String get rootDir => _rootDir;
  bool get autoArchiveZip => _autoArchiveZip;
  int get maxConcurrent => _maxConcurrent;
  bool isArchivingRepo(String repoId) => _archivingRepos.contains(repoId);

  int get activeCount =>
      _tasks.where((t) => t.status == DownloadStatus.downloading || t.status == DownloadStatus.queued).length;

  double get totalBytesPerSecond => _tasks
      .where((t) => t.status == DownloadStatus.downloading)
      .fold<double>(0, (sum, t) => sum + t.bytesPerSecond);

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    _hfToken = prefs.getString(_prefsTokenKey) ?? '';
    _autoArchiveZip = prefs.getBool(_prefsAutoZipKey) ?? false;
    final savedRoot = prefs.getString(_prefsRootDirKey);
    if (savedRoot != null && savedRoot.trim().isNotEmpty) {
      _rootDir = savedRoot.trim();
    }
    final raw = prefs.getString(_prefsTasksKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        final list = jsonDecode(raw) as List<dynamic>;
        _tasks
          ..clear()
          ..addAll(list.whereType<Map<String, dynamic>>().map(DownloadTask.fromJson));
      } catch (_) {
        // Ignore corrupted persisted state.
      }
    }
    notifyListeners();
  }

  Future<void> setToken(String token) async {
    _hfToken = token.trim();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsTokenKey, _hfToken);
    notifyListeners();
  }

  Future<void> setRootDir(String path) async {
    final cleaned = path.trim().replaceAll(RegExp(r'/+$'), '');
    if (cleaned.isEmpty) return;
    _rootDir = cleaned;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsRootDirKey, _rootDir);
    notifyListeners();
  }

  Future<List<StorageVolumeOption>> detectStorageVolumes() async {
    final volumes = <StorageVolumeOption>[
      const StorageVolumeOption(
        label: 'Internal Storage (Download/Models)',
        path: defaultInternalRootDir,
        isExternal: false,
      ),
    ];

    try {
      final storageDir = Directory('/storage');
      if (await storageDir.exists()) {
        await for (final entity in storageDir.list(followLinks: false)) {
          if (entity is! Directory) continue;
          final name = entity.path.split('/').last;
          if (name == 'emulated' || name == 'self' || name.startsWith('.')) continue;
          volumes.add(
            StorageVolumeOption(
              label: 'External Drive ($name)',
              path: '${entity.path}/Models',
              isExternal: true,
            ),
          );
        }
      }
    } catch (_) {
      // /storage listing may be restricted on some devices; internal remains available.
    }
    return volumes;
  }

  Future<void> setAutoArchiveZip(bool enabled) async {
    _autoArchiveZip = enabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefsAutoZipKey, enabled);
    notifyListeners();
  }

  Future<int?> getFreeBytes([String? customPath]) async {
    try {
      final res = await _platformChannel.invokeMethod<int>(
        'getFreeBytes',
        {'path': (customPath ?? _rootDir).trim()},
      );
      return (res != null && res >= 0) ? res : null;
    } catch (_) {
      return null;
    }
  }

  Future<String> archiveRepoToZip(String repoId) async {
    final dir = Directory(repoTargetDir(repoId));
    if (!await dir.exists()) {
      throw Exception('Model folder does not exist.');
    }
    _archivingRepos.add(repoId);
    notifyListeners();
    try {
      final zipPath = '${dir.path}.zip';
      await Zip64Archiver.archiveDirectoryStore(dir, zipPath);
      return zipPath;
    } finally {
      _archivingRepos.remove(repoId);
      notifyListeners();
    }
  }

  void setMaxConcurrent(int value) {
    _maxConcurrent = value.clamp(1, 3);
    notifyListeners();
    _pumpQueue();
  }

  static bool isSafeRepoId(String repoId) {
    final parts = repoId.split('/');
    if (parts.length != 2) return false;
    final seg = RegExp(r'^[A-Za-z0-9._-]+$');
    return parts.every((p) => p.isNotEmpty && p != '.' && p != '..' && seg.hasMatch(p));
  }

  static String? sanitizeRelativeFilePath(String rawPath) {
    if (rawPath.isEmpty || rawPath.startsWith('/') || rawPath.contains('\\')) return null;
    final segments = rawPath.split('/');
    if (segments.any((s) => s.isEmpty || s == '.' || s == '..')) return null;
    return segments.join('/');
  }

  String repoTargetDir(String repoId) {
    if (!isSafeRepoId(repoId)) {
      throw ArgumentError('Unsafe repository ID: $repoId');
    }
    final folder = repoId.replaceAll('/', '__');
    return '$_rootDir/$folder';
  }

  Future<bool> hasStorageWriteAccess([String? customPath]) async {
    final target = (customPath ?? _rootDir).trim();
    try {
      final dir = Directory(target);
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      final probe = File('$target/.write_test');
      await probe.writeAsString('ok');
      await probe.delete();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> enqueueFiles(String repoId, List<HfRepoFile> files) async {
    final repoFolder = repoTargetDir(repoId);
    for (final file in files) {
      final safeRel = sanitizeRelativeFilePath(file.path);
      if (safeRel == null) continue;
      final id = '$repoId::$safeRel';
      final targetPath = '$repoFolder/$safeRel';
      final existingIdx = _tasks.indexWhere((t) => t.id == id);

      if (existingIdx >= 0) {
        final existing = _tasks[existingIdx];
        if (existing.status == DownloadStatus.completed && await File(targetPath).exists()) {
          continue;
        }
        existing.status = DownloadStatus.queued;
        existing.errorMessage = null;
        if (file.size > 0) existing.totalBytes = file.size;
      } else {
        _tasks.insert(
          0,
          DownloadTask(
            id: id,
            repoId: repoId,
            filePath: file.path,
            targetPath: targetPath,
            totalBytes: file.size,
            sha256: file.sha256,
            status: DownloadStatus.queued,
          ),
        );
      }
    }
    await _persist();
    notifyListeners();
    _pumpQueue();
  }

  void pauseTask(String taskId) {
    final idx = _tasks.indexWhere((t) => t.id == taskId);
    if (idx < 0) return;
    _cancelFlags[taskId] = true;
    _activeRequests[taskId]?.abort();
    _tasks[idx].status = DownloadStatus.paused;
    _tasks[idx].bytesPerSecond = 0;
    _persist();
    notifyListeners();
  }

  void resumeTask(String taskId) {
    final idx = _tasks.indexWhere((t) => t.id == taskId);
    if (idx < 0) return;
    _cancelFlags[taskId] = false;
    _tasks[idx].status = DownloadStatus.queued;
    _tasks[idx].errorMessage = null;
    _persist();
    notifyListeners();
    _pumpQueue();
  }

  Future<void> removeTask(String taskId, {bool deleteFile = false}) async {
    _cancelFlags[taskId] = true;
    _activeRequests[taskId]?.abort();
    final idx = _tasks.indexWhere((t) => t.id == taskId);
    if (idx >= 0) {
      final task = _tasks[idx];
      _tasks.removeAt(idx);
      if (deleteFile) {
        for (final path in [task.targetPath, '${task.targetPath}.part']) {
          final f = File(path);
          if (await f.exists()) await f.delete();
        }
      }
    }
    await _persist();
    notifyListeners();
  }

  Future<void> clearCompleted() async {
    _tasks.removeWhere((t) => t.status == DownloadStatus.completed);
    await _persist();
    notifyListeners();
  }

  void pauseRepo(String repoId) {
    for (final t in _tasks.where((t) => t.repoId == repoId)) {
      if (t.status == DownloadStatus.downloading || t.status == DownloadStatus.queued) {
        _cancelFlags[t.id] = true;
        _activeRequests[t.id]?.abort();
        t.status = DownloadStatus.paused;
        t.bytesPerSecond = 0;
      }
    }
    _persist();
    notifyListeners();
  }

  void resumeRepo(String repoId) {
    for (final t in _tasks.where((t) => t.repoId == repoId)) {
      if (t.status == DownloadStatus.paused || t.status == DownloadStatus.failed) {
        _cancelFlags[t.id] = false;
        t.status = DownloadStatus.queued;
        t.errorMessage = null;
      }
    }
    _persist();
    notifyListeners();
    _pumpQueue();
  }

  Future<void> removeRepo(String repoId) async {
    final matching = _tasks.where((t) => t.repoId == repoId).toList();
    for (final t in matching) {
      await removeTask(t.id, deleteFile: t.status != DownloadStatus.completed);
    }
  }

  void _pumpQueue() {
    while (_activeCount < _maxConcurrent) {
      final nextIdx = _tasks.lastIndexWhere((t) => t.status == DownloadStatus.queued);
      if (nextIdx < 0) break;
      final task = _tasks[nextIdx];
      _activeCount++;
      task.status = DownloadStatus.downloading;
      _cancelFlags[task.id] = false;
      notifyListeners();
      unawaited(_runDownload(task).whenComplete(() {
        _activeCount = (_activeCount - 1).clamp(0, _maxConcurrent);
        _activeRequests.remove(task.id);
        _persist();
        _syncForegroundNotification();
        _maybeAutoArchiveRepo(task.repoId);
        notifyListeners();
        _pumpQueue();
      }));
    }
    _syncForegroundNotification();
  }

  Future<void> _maybeAutoArchiveRepo(String repoId) async {
    if (!_autoArchiveZip || _archivingRepos.contains(repoId)) return;
    final repoTasks = _tasks.where((t) => t.repoId == repoId).toList();
    if (repoTasks.isEmpty) return;
    final allDone = repoTasks.every((t) => t.status == DownloadStatus.completed);
    if (!allDone) return;
    try {
      await archiveRepoToZip(repoId);
    } catch (_) {
      // Keep raw folder intact if archiving fails.
    }
  }

  void _syncForegroundNotification() {
    final active = _tasks.where((t) => t.status == DownloadStatus.downloading).toList();
    if (active.isEmpty) {
      _platformChannel.invokeMethod<void>('stopForeground').catchError((_) {});
      return;
    }
    final first = active.first;
    final totalBytes = active.fold<int>(0, (s, t) => s + t.totalBytes);
    final downBytes = active.fold<int>(0, (s, t) => s + t.downloadedBytes);
    final pct = totalBytes > 0 ? ((downBytes * 100) ~/ totalBytes).clamp(0, 100) : -1;
    final speed = formatSpeed(totalBytesPerSecond);
    _platformChannel.invokeMethod<void>('updateForeground', {
      'title': '${first.repoId} (${active.length} active)',
      'text': '${formatBytes(downBytes)} / ${formatBytes(totalBytes)} · $speed',
      'progress': pct,
    }).catchError((_) {});
  }

  Future<void> _runDownload(DownloadTask task) async {
    final targetFile = File(task.targetPath);
    final partFile = File('${task.targetPath}.part');
    final client = HttpClient()..autoUncompress = false;

    try {
      await targetFile.parent.create(recursive: true);

      if (await targetFile.exists() && task.totalBytes > 0 && await targetFile.length() == task.totalBytes) {
        task.downloadedBytes = task.totalBytes;
        task.status = DownloadStatus.completed;
        task.bytesPerSecond = 0;
        return;
      }

      var existingBytes = await partFile.exists() ? await partFile.length() : 0;
      if (task.totalBytes > 0 && existingBytes > task.totalBytes) {
        await partFile.delete();
        existingBytes = 0;
      }

      final url = Uri.parse(HfApiService.resolveUrl(task.repoId, task.filePath));
      final response = await _openWithRedirects(client, url, existingBytes, task);

      if (_cancelFlags[task.id] == true) {
        task.status = DownloadStatus.paused;
        return;
      }

      if (response.statusCode == 401 || response.statusCode == 403) {
        task.status = DownloadStatus.failed;
        task.errorMessage = 'Auth required (401/403). Add HF token in Settings.';
        return;
      }
      if (response.statusCode != 200 && response.statusCode != 206) {
        task.status = DownloadStatus.failed;
        task.errorMessage = 'HTTP ${response.statusCode}';
        return;
      }

      final isPartial = response.statusCode == 206;
      if (!isPartial && existingBytes > 0) {
        existingBytes = 0;
      }

      if (task.totalBytes <= 0 && response.contentLength > 0) {
        task.totalBytes = isPartial ? existingBytes + response.contentLength : response.contentLength;
      }

      task.downloadedBytes = existingBytes;
      final sink = partFile.openWrite(mode: isPartial ? FileMode.append : FileMode.write);

      var bytesSinceTick = 0;
      var lastTick = DateTime.now();

      try {
        await for (final chunk in response) {
          if (_cancelFlags[task.id] == true) {
            task.status = DownloadStatus.paused;
            task.bytesPerSecond = 0;
            await sink.flush();
            await sink.close();
            return;
          }
          sink.add(chunk);
          task.downloadedBytes += chunk.length;
          bytesSinceTick += chunk.length;

          final now = DateTime.now();
          final elapsedMs = now.difference(lastTick).inMilliseconds;
          if (elapsedMs >= 500) {
            final instant = (bytesSinceTick * 1000) / elapsedMs;
            task.bytesPerSecond = task.bytesPerSecond <= 0
                ? instant
                : (task.bytesPerSecond * 0.55) + (instant * 0.45);
            bytesSinceTick = 0;
            lastTick = now;
            _syncForegroundNotification();
            notifyListeners();
          }
        }
        await sink.flush();
        await sink.close();
      } catch (e) {
        await sink.close();
        if (_cancelFlags[task.id] == true) {
          task.status = DownloadStatus.paused;
          task.bytesPerSecond = 0;
          return;
        }
        rethrow;
      }

      if (await targetFile.exists()) {
        await targetFile.delete();
      }
      await partFile.rename(targetFile.path);

      if (task.sha256 != null && task.sha256!.length == 64) {
        final ok = await _verifySha256(targetFile, task.sha256!);
        if (!ok) {
          task.status = DownloadStatus.failed;
          task.errorMessage = 'SHA-256 verification failed — tap retry.';
          task.bytesPerSecond = 0;
          return;
        }
      }

      task.status = DownloadStatus.completed;
      task.bytesPerSecond = 0;
      if (task.totalBytes <= 0) {
        task.totalBytes = task.downloadedBytes;
      }
    } catch (e) {
      if (_cancelFlags[task.id] == true) {
        task.status = DownloadStatus.paused;
      } else {
        task.status = DownloadStatus.failed;
        task.errorMessage = e.toString().replaceFirst('Exception: ', '');
      }
      task.bytesPerSecond = 0;
    } finally {
      client.close(force: false);
    }
  }

  Future<HttpClientResponse> _openWithRedirects(
    HttpClient client,
    Uri initialUri,
    int rangeStart,
    DownloadTask task,
  ) async {
    var current = initialUri;
    for (var hop = 0; hop < 6; hop++) {
      if (current.scheme != 'https') {
        throw Exception('Blocked non-HTTPS URL: ${current.scheme}');
      }
      final req = await client.getUrl(current);
      req.followRedirects = false;
      req.headers.set('User-Agent', 'HFModelVault/1.0');
      req.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
      if (rangeStart > 0) {
        req.headers.set('Range', 'bytes=$rangeStart-');
      }
      if (_hfToken.isNotEmpty && current.host.endsWith('huggingface.co')) {
        req.headers.set('Authorization', 'Bearer $_hfToken');
      }
      _activeRequests[task.id] = req;
      final resp = await req.close();
      if (resp.isRedirect || resp.statusCode == 301 || resp.statusCode == 302 || resp.statusCode == 307 || resp.statusCode == 308) {
        final loc = resp.headers.value(HttpHeaders.locationHeader);
        await resp.drain<void>();
        if (loc == null) return resp;
        current = current.resolve(loc);
        continue;
      }
      return resp;
    }
    throw Exception('Too many redirects');
  }

  Future<bool> _verifySha256(File file, String expectedHex) async {
    final digest = await sha256.bind(file.openRead()).first;
    return digest.toString().toLowerCase() == expectedHex.toLowerCase();
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(_tasks.map((t) => t.toJson()).toList());
    await prefs.setString(_prefsTasksKey, encoded);
  }
}
