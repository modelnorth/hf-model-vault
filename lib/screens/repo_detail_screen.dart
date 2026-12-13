import 'package:flutter/material.dart';
import '../main.dart';
import '../models/hf_models.dart';
import '../services/download_manager.dart';
import '../services/hf_api_service.dart';

enum _FileFilter { all, weightsAndConfigs, ggufOnly, configsOnly }

class RepoDetailScreen extends StatefulWidget {
  const RepoDetailScreen({
    super.key,
    required this.repoId,
    required this.api,
    required this.downloadManager,
  });

  final String repoId;
  final HfApiService api;
  final DownloadManager downloadManager;

  @override
  State<RepoDetailScreen> createState() => _RepoDetailScreenState();
}

class _RepoDetailScreenState extends State<RepoDetailScreen> {
  List<HfRepoFile> _files = [];
  final Set<String> _selectedPaths = {};
  _FileFilter _filter = _FileFilter.all;
  bool _loading = true;
  String? _error;
  int? _freeBytes;

  @override
  void initState() {
    super.initState();
    _loadFiles();
  }

  Future<void> _loadFiles() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final files = await widget.api.getRepoFiles(
        widget.repoId,
        token: widget.downloadManager.hfToken,
      );
      final free = await widget.downloadManager.getFreeBytes();
      if (!mounted) return;
      setState(() {
        _files = files;
        _freeBytes = free;
        _selectedPaths
          ..clear()
          ..addAll(files.map((f) => f.path));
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

  List<HfRepoFile> get _filteredFiles {
    return _files.where((f) {
      switch (_filter) {
        case _FileFilter.all:
          return true;
        case _FileFilter.weightsAndConfigs:
          return f.category == RepoFileCategory.weights || f.category == RepoFileCategory.config;
        case _FileFilter.ggufOnly:
          return f.category == RepoFileCategory.gguf;
        case _FileFilter.configsOnly:
          return f.category == RepoFileCategory.config;
      }
    }).toList();
  }

  Future<void> _enqueue(List<HfRepoFile> list) async {
    if (list.isEmpty) return;
    final total = list.fold<int>(0, (sum, f) => sum + f.size);
    final free = await widget.downloadManager.getFreeBytes();
    if (free != null && total > free && mounted) {
      final proceed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: HfVaultApp.surface,
          title: const Text('Low Storage Warning'),
          content: Text(
            'Selected files need ${formatBytes(total)}, but only ${formatBytes(free)} is free at ${widget.downloadManager.rootDir}.\n\nQueue anyway?',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: HfVaultApp.accent, foregroundColor: Colors.black),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Queue Anyway'),
            ),
          ],
        ),
      );
      if (proceed != true) return;
    }

    final writable = await widget.downloadManager.hasStorageWriteAccess();
    if (!writable && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Cannot write to ${widget.downloadManager.rootDir}. Check Storage settings or All Files Access.',
          ),
        ),
      );
      return;
    }
    await widget.downloadManager.enqueueFiles(widget.repoId, list);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Queued ${list.length} file(s) (${formatBytes(total)}) → ${widget.downloadManager.repoTargetDir(widget.repoId)}',
        ),
        backgroundColor: HfVaultApp.surfaceHigh,
      ),
    );
  }

  Future<void> _previewFile(String filePath) async {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: HfVaultApp.bg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.72,
        minChildSize: 0.45,
        maxChildSize: 0.94,
        builder: (ctx, sc) => FutureBuilder<String>(
          future: widget.api.fetchTextPreview(
            widget.repoId,
            filePath,
            token: widget.downloadManager.hfToken,
          ),
          builder: (ctx, snap) => Column(
            children: [
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        filePath,
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    IconButton(icon: const Icon(Icons.close_rounded), onPressed: () => Navigator.pop(ctx)),
                  ],
                ),
              ),
              const Divider(height: 1, color: HfVaultApp.border),
              Expanded(
                child: snap.connectionState == ConnectionState.waiting
                    ? const Center(child: CircularProgressIndicator(color: HfVaultApp.accent))
                    : snap.hasError
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(20),
                              child: Text('${snap.error}', style: const TextStyle(color: HfVaultApp.textMuted)),
                            ),
                          )
                        : SingleChildScrollView(
                            controller: sc,
                            padding: const EdgeInsets.all(16),
                            child: SelectableText(
                              snap.data ?? '',
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 12,
                                height: 1.45,
                                color: HfVaultApp.textPrimary,
                              ),
                            ),
                          ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final visible = _filteredFiles;
    final selectedFiles = _files.where((f) => _selectedPaths.contains(f.path)).toList();
    final selectedBytes = selectedFiles.fold<int>(0, (sum, f) => sum + f.size);
    final totalBytes = _files.fold<int>(0, (sum, f) => sum + f.size);
    final targetDir = widget.downloadManager.repoTargetDir(widget.repoId);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.repoId,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: HfVaultApp.accent))
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.lock_outline_rounded, size: 38, color: HfVaultApp.accent),
                        const SizedBox(height: 12),
                        Text(
                          _error!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: HfVaultApp.textMuted, fontSize: 13.5),
                        ),
                        const SizedBox(height: 14),
                        FilledButton.tonal(onPressed: _loadFiles, child: const Text('Retry')),
                      ],
                    ),
                  ),
                )
              : Column(
                  children: [
                    Container(
                      margin: const EdgeInsets.fromLTRB(16, 4, 16, 10),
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
                              Text(
                                '${_files.length} files · ${formatBytes(totalBytes)}',
                                style: const TextStyle(
                                  color: HfVaultApp.textPrimary,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 14,
                                ),
                              ),
                              const Spacer(),
                              TextButton(
                                onPressed: () {
                                  setState(() {
                                    if (_selectedPaths.length == visible.length) {
                                      _selectedPaths.clear();
                                    } else {
                                      _selectedPaths.addAll(visible.map((f) => f.path));
                                    }
                                  });
                                },
                                child: Text(
                                  _selectedPaths.length == visible.length ? 'Clear' : 'Select All',
                                  style: const TextStyle(color: HfVaultApp.accent, fontSize: 12.5),
                                ),
                              ),
                            ],
                          ),
                          Text(
                            'Target: $targetDir/${_freeBytes != null ? ' · Free: ${formatBytes(_freeBytes!)}' : ''}',
                            style: const TextStyle(
                              color: HfVaultApp.textMuted,
                              fontSize: 11.5,
                              fontFamily: 'monospace',
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 12),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: HfVaultApp.accent,
                                foregroundColor: Colors.black,
                                padding: const EdgeInsets.symmetric(vertical: 12),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              ),
                              icon: const Icon(Icons.downloading_rounded, size: 19),
                              label: Text(
                                'Download Full Repo + README (${formatBytes(totalBytes)})',
                                style: const TextStyle(fontWeight: FontWeight.w700),
                              ),
                              onPressed: () => _enqueue(_files),
                            ),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(
                      height: 36,
                      child: ListView(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        scrollDirection: Axis.horizontal,
                        children: [
                          _filterChip('All', _FileFilter.all),
                          const SizedBox(width: 8),
                          _filterChip('Weights + Configs', _FileFilter.weightsAndConfigs),
                          const SizedBox(width: 8),
                          _filterChip('GGUF Only', _FileFilter.ggufOnly),
                          const SizedBox(width: 8),
                          _filterChip('Configs / JSON', _FileFilter.configsOnly),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 90),
                        itemCount: visible.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 6),
                        itemBuilder: (context, i) {
                          final file = visible[i];
                          final checked = _selectedPaths.contains(file.path);
                          return InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () => setState(() {
                              if (checked) {
                                _selectedPaths.remove(file.path);
                              } else {
                                _selectedPaths.add(file.path);
                              }
                            }),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                              decoration: BoxDecoration(
                                color: HfVaultApp.surface,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: checked ? HfVaultApp.accent.withValues(alpha: 0.45) : HfVaultApp.border,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Checkbox(
                                    value: checked,
                                    activeColor: HfVaultApp.accent,
                                    checkColor: Colors.black,
                                    onChanged: (v) => setState(() {
                                      if (v == true) {
                                        _selectedPaths.add(file.path);
                                      } else {
                                        _selectedPaths.remove(file.path);
                                      }
                                    }),
                                  ),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          file.path,
                                          style: const TextStyle(
                                            color: HfVaultApp.textPrimary,
                                            fontSize: 13,
                                            fontWeight: FontWeight.w500,
                                          ),
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '${formatBytes(file.size)} · ${file.category.name.toUpperCase()}',
                                          style: const TextStyle(
                                            color: HfVaultApp.textMuted,
                                            fontSize: 11,
                                            fontFamily: 'monospace',
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (file.category == RepoFileCategory.config)
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      tooltip: 'Preview file',
                                      icon: const Icon(Icons.visibility_outlined, size: 18, color: HfVaultApp.accent),
                                      onPressed: () => _previewFile(file.path),
                                    ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
      bottomNavigationBar: selectedFiles.isEmpty || _loading || _error != null
          ? null
          : SafeArea(
              child: Container(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                decoration: const BoxDecoration(
                  color: Color(0xFF0E1116),
                  border: Border(top: BorderSide(color: HfVaultApp.border)),
                ),
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: HfVaultApp.surfaceHigh,
                    foregroundColor: HfVaultApp.textPrimary,
                    side: const BorderSide(color: HfVaultApp.accent),
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: () => _enqueue(selectedFiles),
                  child: Text(
                    'Download ${selectedFiles.length} Selected (${formatBytes(selectedBytes)})',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ),
    );
  }

  Widget _filterChip(String label, _FileFilter value) {
    final selected = _filter == value;
    return ChoiceChip(
      label: Text(label, style: TextStyle(fontSize: 12, color: selected ? Colors.black : HfVaultApp.textPrimary)),
      selected: selected,
      selectedColor: HfVaultApp.accent,
      backgroundColor: HfVaultApp.surfaceHigh,
      side: BorderSide(color: selected ? HfVaultApp.accent : HfVaultApp.border),
      onSelected: (_) => setState(() => _filter = value),
    );
  }
}
