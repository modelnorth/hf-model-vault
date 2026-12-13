import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/hf_models.dart';

class HfApiException implements Exception {
  const HfApiException(this.message, {this.statusCode});
  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

class RepoSizeSummary {
  const RepoSizeSummary({required this.totalBytes, required this.fileCount});
  final int totalBytes;
  final int fileCount;
}

enum HfSortMode { trending, downloads }

class HfApiService {
  static const _base = 'https://huggingface.co';
  final Map<String, RepoSizeSummary> _sizeCache = {};

  Map<String, String> _headers(String? token) {
    final headers = <String, String>{
      'Accept': 'application/json',
      'User-Agent': 'HFModelVault/1.0',
    };
    if (token != null && token.trim().isNotEmpty) {
      headers['Authorization'] = 'Bearer ${token.trim()}';
    }
    return headers;
  }

  RepoSizeSummary? cachedSize(String repoId) => _sizeCache[repoId];

  Future<List<HfModelSummary>> searchModels(
    String query, {
    HfSortMode sort = HfSortMode.trending,
    String? token,
  }) async {
    final trimmed = query.trim();
    final sortKey = sort == HfSortMode.trending ? 'trendingScore' : 'downloads';
    final uri = Uri.parse('$_base/api/models').replace(queryParameters: {
      if (trimmed.isNotEmpty) 'search': trimmed,
      'sort': sortKey,
      'direction': '-1',
      'limit': '25',
    });

    final resp = await http.get(uri, headers: _headers(token)).timeout(const Duration(seconds: 20));
    if (resp.statusCode != 200) {
      throw HfApiException('Hugging Face API error (${resp.statusCode})', statusCode: resp.statusCode);
    }

    final decoded = jsonDecode(resp.body) as List<dynamic>;
    return decoded
        .whereType<Map<String, dynamic>>()
        .map(HfModelSummary.fromJson)
        .where((m) => m.id.isNotEmpty)
        .toList();
  }

  Future<RepoSizeSummary?> fetchRepoSizeSummary(String repoId, {String? token}) async {
    if (_sizeCache.containsKey(repoId)) return _sizeCache[repoId];
    try {
      final files = await getRepoFiles(repoId, token: token);
      final total = files.fold<int>(0, (sum, f) => sum + f.size);
      final summary = RepoSizeSummary(totalBytes: total, fileCount: files.length);
      _sizeCache[repoId] = summary;
      return summary;
    } catch (_) {
      return null;
    }
  }

  Future<List<HfRepoFile>> getRepoFiles(
    String repoId, {
    String revision = 'main',
    String? token,
  }) async {
    final cleanRepo = repoId.trim().replaceAll(RegExp(r'^/+|/+$'), '');
    final uri = Uri.parse('$_base/api/models/$cleanRepo/tree/$revision?recursive=true');
    final resp = await http.get(uri, headers: _headers(token)).timeout(const Duration(seconds: 25));

    if (resp.statusCode == 401 || resp.statusCode == 403) {
      throw const HfApiException(
        'Access denied (401/403). This repo is gated or private — add your Hugging Face token in Settings.',
      );
    }
    if (resp.statusCode == 404) {
      throw HfApiException('Repository "$cleanRepo" not found (404).', statusCode: 404);
    }
    if (resp.statusCode != 200) {
      throw HfApiException('Failed to fetch repo tree (${resp.statusCode}).', statusCode: resp.statusCode);
    }

    final decoded = jsonDecode(resp.body) as List<dynamic>;
    final files = decoded
        .whereType<Map<String, dynamic>>()
        .where((entry) => entry['type'] == 'file')
        .map(HfRepoFile.fromJson)
        .toList();

    files.sort((a, b) {
      final catCmp = a.category.index.compareTo(b.category.index);
      return catCmp != 0 ? catCmp : a.path.compareTo(b.path);
    });

    final total = files.fold<int>(0, (sum, f) => sum + f.size);
    _sizeCache[cleanRepo] = RepoSizeSummary(totalBytes: total, fileCount: files.length);

    return files;
  }

  Future<String> fetchTextPreview(
    String repoId,
    String filePath, {
    String revision = 'main',
    String? token,
  }) async {
    final url = resolveUrl(repoId, filePath, revision: revision);
    final resp = await http.get(
      Uri.parse(url),
      headers: {
        ..._headers(token),
        'Range': 'bytes=0-65535',
      },
    ).timeout(const Duration(seconds: 15));
    if (resp.statusCode != 200 && resp.statusCode != 206) {
      throw HfApiException('Preview unavailable (HTTP ${resp.statusCode})');
    }
    return utf8.decode(resp.bodyBytes, allowMalformed: true);
  }

  static String resolveUrl(String repoId, String filePath, {String revision = 'main'}) {
    final encodedPath = filePath.split('/').map(Uri.encodeComponent).join('/');
    return '$_base/$repoId/resolve/$revision/$encodedPath?download=true';
  }
}
