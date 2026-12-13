enum RepoFileCategory { weights, gguf, config, other }

class HfModelSummary {
  const HfModelSummary({
    required this.id,
    required this.author,
    required this.downloads,
    required this.likes,
    this.trendingScore = 0,
    this.pipelineTag,
    this.tags = const [],
    this.isGated = false,
  });

  final String id;
  final String author;
  final int downloads;
  final int likes;
  final int trendingScore;
  final String? pipelineTag;
  final List<String> tags;
  final bool isGated;

  bool get isHot => trendingScore >= 25 || downloads >= 250000;

  String get modelName {
    final idx = id.indexOf('/');
    return idx >= 0 ? id.substring(idx + 1) : id;
  }

  factory HfModelSummary.fromJson(Map<String, dynamic> json) {
    final id = (json['id'] ?? json['modelId'] ?? '').toString();
    final slash = id.indexOf('/');
    final author = slash > 0 ? id.substring(0, slash) : (json['author'] ?? 'unknown').toString();
    final gatedRaw = json['gated'];
    return HfModelSummary(
      id: id,
      author: author,
      downloads: (json['downloads'] as num?)?.toInt() ?? 0,
      likes: (json['likes'] as num?)?.toInt() ?? 0,
      trendingScore: (json['trendingScore'] as num?)?.toInt() ?? 0,
      pipelineTag: json['pipeline_tag']?.toString(),
      tags: (json['tags'] as List?)?.map((e) => e.toString()).toList() ?? const [],
      isGated: gatedRaw != null && gatedRaw != false && gatedRaw != 'false',
    );
  }
}

class HfRepoFile {
  const HfRepoFile({
    required this.path,
    required this.size,
    this.sha256,
    this.isLfs = false,
  });

  final String path;
  final int size;
  final String? sha256;
  final bool isLfs;

  String get fileName => path.split('/').last;

  RepoFileCategory get category {
    final lower = path.toLowerCase();
    if (lower.endsWith('.gguf')) return RepoFileCategory.gguf;
    if (lower.endsWith('.safetensors') ||
        lower.endsWith('.bin') ||
        lower.endsWith('.pt') ||
        lower.endsWith('.pth') ||
        lower.endsWith('.onnx') ||
        lower.endsWith('.msgpack')) {
      return RepoFileCategory.weights;
    }
    if (lower.endsWith('.json') ||
        lower.endsWith('.model') ||
        lower.endsWith('.txt') ||
        lower.endsWith('.tiktoken') ||
        lower.endsWith('.py') ||
        lower.endsWith('.md')) {
      return RepoFileCategory.config;
    }
    return RepoFileCategory.other;
  }

  factory HfRepoFile.fromJson(Map<String, dynamic> json) {
    final lfs = json['lfs'] as Map<String, dynamic>?;
    final size = (lfs?['size'] as num?)?.toInt() ?? (json['size'] as num?)?.toInt() ?? 0;
    final oid = lfs?['oid']?.toString();
    return HfRepoFile(
      path: (json['path'] ?? '').toString(),
      size: size,
      sha256: oid,
      isLfs: lfs != null,
    );
  }
}

enum DownloadStatus { queued, downloading, paused, completed, failed, cancelled }

class DownloadTask {
  DownloadTask({
    required this.id,
    required this.repoId,
    required this.filePath,
    required this.targetPath,
    required this.totalBytes,
    this.downloadedBytes = 0,
    this.bytesPerSecond = 0,
    this.status = DownloadStatus.queued,
    this.errorMessage,
    this.sha256,
  });

  final String id;
  final String repoId;
  final String filePath;
  final String targetPath;
  int totalBytes;
  int downloadedBytes;
  double bytesPerSecond;
  DownloadStatus status;
  String? errorMessage;
  final String? sha256;

  String get fileName => filePath.split('/').last;

  double get progress {
    if (totalBytes <= 0) return status == DownloadStatus.completed ? 1.0 : 0.0;
    return (downloadedBytes / totalBytes).clamp(0.0, 1.0);
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'repoId': repoId,
        'filePath': filePath,
        'targetPath': targetPath,
        'totalBytes': totalBytes,
        'downloadedBytes': downloadedBytes,
        'status': status.name,
        'errorMessage': errorMessage,
        'sha256': sha256,
      };

  factory DownloadTask.fromJson(Map<String, dynamic> json) {
    final statusName = (json['status'] ?? 'paused').toString();
    var parsedStatus = DownloadStatus.values.firstWhere(
      (s) => s.name == statusName,
      orElse: () => DownloadStatus.paused,
    );
    // Any in-flight task from a previous app session resumes as paused.
    if (parsedStatus == DownloadStatus.downloading || parsedStatus == DownloadStatus.queued) {
      parsedStatus = DownloadStatus.paused;
    }
    return DownloadTask(
      id: (json['id'] ?? '').toString(),
      repoId: (json['repoId'] ?? '').toString(),
      filePath: (json['filePath'] ?? '').toString(),
      targetPath: (json['targetPath'] ?? '').toString(),
      totalBytes: (json['totalBytes'] as num?)?.toInt() ?? 0,
      downloadedBytes: (json['downloadedBytes'] as num?)?.toInt() ?? 0,
      status: parsedStatus,
      errorMessage: json['errorMessage']?.toString(),
      sha256: json['sha256']?.toString(),
    );
  }
}

String formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  if (bytes < 1024 * 1024 * 1024) return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
}

String formatCompactCount(int n) {
  if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(1)}M';
  if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)}K';
  return '$n';
}

String formatSpeed(double bytesPerSec) {
  if (bytesPerSec <= 0) return '0 B/s';
  if (bytesPerSec < 1024 * 1024) return '${(bytesPerSec / 1024).toStringAsFixed(0)} KB/s';
  return '${(bytesPerSec / (1024 * 1024)).toStringAsFixed(2)} MB/s';
}

String formatEta(int remainingBytes, double bytesPerSec) {
  if (remainingBytes <= 0 || bytesPerSec <= 1024) return '--';
  final secs = (remainingBytes / bytesPerSec).round();
  if (secs < 60) return '${secs}s';
  final mins = secs ~/ 60;
  final remSecs = secs % 60;
  if (mins < 60) return '${mins}m ${remSecs}s';
  final hrs = mins ~/ 60;
  final remMins = mins % 60;
  return '${hrs}h ${remMins}m';
}

String estimateVram(int totalRepoBytes) {
  if (totalRepoBytes <= 0) return '--';
  // ~1.15x accounts for KV cache + runtime overhead at native precision of the repo.
  final estBytes = (totalRepoBytes * 1.15).round();
  return '~${formatBytes(estBytes)} VRAM';
}
