import 'package:flutter/material.dart';
import '../main.dart';
import '../models/hf_models.dart';
import '../services/download_manager.dart';
import '../services/hf_api_service.dart';
import 'repo_detail_screen.dart';

class ExploreScreen extends StatefulWidget {
  const ExploreScreen({
    super.key,
    required this.api,
    required this.downloadManager,
  });

  final HfApiService api;
  final DownloadManager downloadManager;

  @override
  State<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends State<ExploreScreen> {
  final _searchController = TextEditingController();
  List<HfModelSummary> _models = [];
  bool _abliteratedOnly = false;
  HfSortMode _sortMode = HfSortMode.trending;
  bool _loading = false;
  String? _error;

  static const _quickQueries = [
    'Qwen2.5',
    'Llama-3.2',
    'DeepSeek-R1',
    'gemma-2',
    'Mistral-7B',
    'Phi-3.5',
  ];

  @override
  void initState() {
    super.initState();
    _runSearch('');
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String? _extractDirectRepoId(String input) {
    var s = input.trim();
    if (s.startsWith('https://huggingface.co/')) {
      s = s.substring('https://huggingface.co/'.length);
    } else if (s.startsWith('http://huggingface.co/')) {
      s = s.substring('http://huggingface.co/'.length);
    }
    final parts = s.split('/').where((p) => p.isNotEmpty).toList();
    if (parts.length >= 2 && !s.contains(' ')) {
      return '${parts[0]}/${parts[1]}';
    }
    return null;
  }

  Future<void> _runSearch(String raw) async {
    final direct = _extractDirectRepoId(raw);
    if (direct != null) {
      if (!mounted) return;
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => RepoDetailScreen(
            repoId: direct,
            api: widget.api,
            downloadManager: widget.downloadManager,
          ),
        ),
      );
      return;
    }

    var effectiveQuery = raw.trim();
    if (_abliteratedOnly && !effectiveQuery.toLowerCase().contains('abliterated')) {
      effectiveQuery = effectiveQuery.isEmpty ? 'abliterated' : '$effectiveQuery abliterated';
    }

    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await widget.api.searchModels(
        effectiveQuery,
        sort: _sortMode,
        token: widget.downloadManager.hfToken,
      );
      if (!mounted) return;
      setState(() {
        _models = results;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Container(
              width: 10,
              height: 10,
              decoration: const BoxDecoration(
                color: HfVaultApp.accent,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 10),
            const Text('HF Model Vault'),
          ],
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: TextField(
              controller: _searchController,
              textInputAction: TextInputAction.search,
              onSubmitted: _runSearch,
              decoration: InputDecoration(
                hintText: 'Search or paste repo (e.g. Qwen/Qwen2.5-3B)',
                prefixIcon: const Icon(Icons.search, color: HfVaultApp.textMuted, size: 20),
                suffixIcon: IconButton(
                  icon: const Icon(Icons.arrow_forward_rounded, color: HfVaultApp.accent),
                  onPressed: () => _runSearch(_searchController.text),
                ),
              ),
            ),
          ),
          SizedBox(
            height: 36,
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              scrollDirection: Axis.horizontal,
              children: [
                FilterChip(
                  label: Text(
                    _sortMode == HfSortMode.trending ? '🔥 Trending' : '⬇ Top Downloads',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: _sortMode == HfSortMode.trending ? Colors.black : HfVaultApp.textPrimary,
                    ),
                  ),
                  selected: _sortMode == HfSortMode.trending,
                  selectedColor: const Color(0xFFF97316),
                  showCheckmark: false,
                  backgroundColor: HfVaultApp.surfaceHigh,
                  side: BorderSide(
                    color: _sortMode == HfSortMode.trending ? const Color(0xFFF97316) : HfVaultApp.border,
                  ),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                  onSelected: (_) {
                    setState(() {
                      _sortMode = _sortMode == HfSortMode.trending
                          ? HfSortMode.downloads
                          : HfSortMode.trending;
                    });
                    _runSearch(_searchController.text);
                  },
                ),
                const SizedBox(width: 8),
                FilterChip(
                  label: Text(
                    'Abliterated',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: _abliteratedOnly ? Colors.black : HfVaultApp.accent,
                    ),
                  ),
                  selected: _abliteratedOnly,
                  selectedColor: HfVaultApp.accent,
                  checkmarkColor: Colors.black,
                  backgroundColor: HfVaultApp.surfaceHigh,
                  side: const BorderSide(color: HfVaultApp.accent),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                  onSelected: (val) {
                    setState(() => _abliteratedOnly = val);
                    _runSearch(_searchController.text);
                  },
                ),
                const SizedBox(width: 8),
                for (final q in _quickQueries) ...[
                  ActionChip(
                    label: Text(q, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500)),
                    backgroundColor: HfVaultApp.surfaceHigh,
                    side: const BorderSide(color: HfVaultApp.border),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                    onPressed: () {
                      _searchController.text = q;
                      _runSearch(q);
                    },
                  ),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          ),
          const SizedBox(height: 10),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator(color: HfVaultApp.accent))
                : _error != null
                    ? _ErrorView(
                        message: _error!,
                        onRetry: () => _runSearch(_searchController.text),
                      )
                    : _models.isEmpty
                        ? const Center(
                            child: Text(
                              'No repositories found.',
                              style: TextStyle(color: HfVaultApp.textMuted),
                            ),
                          )
                        : RefreshIndicator(
                            color: HfVaultApp.accent,
                            onRefresh: () => _runSearch(_searchController.text),
                            child: ListView.separated(
                              padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                              itemCount: _models.length,
                              separatorBuilder: (_, _) => const SizedBox(height: 10),
                              itemBuilder: (context, i) => _ModelCard(
                                model: _models[i],
                                api: widget.api,
                                token: widget.downloadManager.hfToken,
                                onTap: () => Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => RepoDetailScreen(
                                      repoId: _models[i].id,
                                      api: widget.api,
                                      downloadManager: widget.downloadManager,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
          ),
        ],
      ),
    );
  }
}

class _ModelCard extends StatefulWidget {
  const _ModelCard({
    required this.model,
    required this.api,
    required this.token,
    required this.onTap,
  });

  final HfModelSummary model;
  final HfApiService api;
  final String token;
  final VoidCallback onTap;

  @override
  State<_ModelCard> createState() => _ModelCardState();
}

class _ModelCardState extends State<_ModelCard> {
  RepoSizeSummary? _sizeSummary;

  @override
  void initState() {
    super.initState();
    _sizeSummary = widget.api.cachedSize(widget.model.id);
    if (_sizeSummary == null) {
      _loadSize();
    }
  }

  Future<void> _loadSize() async {
    final res = await widget.api.fetchRepoSizeSummary(
      widget.model.id,
      token: widget.token,
    );
    if (mounted && res != null) {
      setState(() => _sizeSummary = res);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAbliterated = widget.model.id.toLowerCase().contains('abliterated');

    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: widget.onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: HfVaultApp.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: HfVaultApp.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    widget.model.author,
                    style: const TextStyle(
                      color: HfVaultApp.textMuted,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (widget.model.isHot)
                  Container(
                    margin: const EdgeInsets.only(right: 6),
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF97316).withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Text(
                      '🔥 HOT',
                      style: TextStyle(
                        color: Color(0xFFFB923C),
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                if (isAbliterated)
                  Container(
                    margin: const EdgeInsets.only(right: 6),
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFB7185).withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Text(
                      'ABLITERATED',
                      style: TextStyle(
                        color: Color(0xFFFB7185),
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                if (widget.model.isGated)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: HfVaultApp.accent.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Text(
                      'GATED',
                      style: TextStyle(
                        color: HfVaultApp.accent,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              widget.model.modelName,
              style: const TextStyle(
                color: HfVaultApp.textPrimary,
                fontSize: 15.5,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.2,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                if (_sizeSummary != null)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: HfVaultApp.accent.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: HfVaultApp.accent.withValues(alpha: 0.35)),
                    ),
                    child: Text(
                      '${formatBytes(_sizeSummary!.totalBytes)} · ${estimateVram(_sizeSummary!.totalBytes)}',
                      style: const TextStyle(
                        color: HfVaultApp.accent,
                        fontSize: 11,
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  )
                else if (widget.model.pipelineTag != null)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: HfVaultApp.surfaceHigh,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: HfVaultApp.border),
                    ),
                    child: Text(
                      widget.model.pipelineTag!,
                      style: const TextStyle(color: HfVaultApp.textMuted, fontSize: 11),
                    ),
                  ),
                const Spacer(),
                const Icon(Icons.download_rounded, size: 14, color: HfVaultApp.textMuted),
                const SizedBox(width: 4),
                Text(
                  formatCompactCount(widget.model.downloads),
                  style: const TextStyle(color: HfVaultApp.textMuted, fontSize: 12),
                ),
                const SizedBox(width: 12),
                const Icon(Icons.favorite_border_rounded, size: 14, color: HfVaultApp.textMuted),
                const SizedBox(width: 4),
                Text(
                  formatCompactCount(widget.model.likes),
                  style: const TextStyle(color: HfVaultApp.textMuted, fontSize: 12),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off_rounded, color: HfVaultApp.textMuted, size: 36),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: HfVaultApp.textMuted, fontSize: 13),
            ),
            const SizedBox(height: 14),
            FilledButton.tonal(
              onPressed: onRetry,
              child: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}
