import 'package:flutter/material.dart';
import '../main.dart';
import '../models/hf_models.dart';
import '../services/download_manager.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.downloadManager});

  final DownloadManager downloadManager;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final TextEditingController _tokenController;
  late final TextEditingController _customPathController;
  List<StorageVolumeOption> _volumes = const [];
  bool _obscure = true;
  bool? _writable;
  int? _freeBytes;

  @override
  void initState() {
    super.initState();
    _tokenController = TextEditingController(text: widget.downloadManager.hfToken);
    _customPathController = TextEditingController(text: widget.downloadManager.rootDir);
    _refreshStorage();
  }

  @override
  void dispose() {
    _tokenController.dispose();
    _customPathController.dispose();
    super.dispose();
  }

  Future<void> _refreshStorage() async {
    final vols = await widget.downloadManager.detectStorageVolumes();
    final ok = await widget.downloadManager.hasStorageWriteAccess();
    final free = await widget.downloadManager.getFreeBytes();
    if (!mounted) return;
    setState(() {
      _volumes = vols;
      _writable = ok;
      _freeBytes = free;
      _customPathController.text = widget.downloadManager.rootDir;
    });
  }

  Future<void> _selectPath(String path) async {
    await widget.downloadManager.setRootDir(path);
    final ok = await widget.downloadManager.hasStorageWriteAccess(path);
    final free = await widget.downloadManager.getFreeBytes(path);
    if (!mounted) return;
    setState(() {
      _writable = ok;
      _freeBytes = free;
      _customPathController.text = widget.downloadManager.rootDir;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(ok ? 'Storage set to $path' : 'Saved $path (check write permission / exFAT mount)'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Vault Settings')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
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
                    const Expanded(
                      child: Text(
                        'Storage Destination (Internal / External)',
                        style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: _refreshStorage,
                      icon: const Icon(Icons.refresh_rounded, size: 16, color: HfVaultApp.accent),
                      label: const Text('Scan', style: TextStyle(color: HfVaultApp.accent)),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                for (final vol in _volumes)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => _selectPath(vol.path),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: widget.downloadManager.rootDir == vol.path
                              ? HfVaultApp.accent.withValues(alpha: 0.12)
                              : HfVaultApp.surfaceHigh,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: widget.downloadManager.rootDir == vol.path
                                ? HfVaultApp.accent
                                : HfVaultApp.border,
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              vol.isExternal ? Icons.usb_rounded : Icons.phone_android_rounded,
                              size: 18,
                              color: widget.downloadManager.rootDir == vol.path
                                  ? HfVaultApp.accent
                                  : HfVaultApp.textMuted,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    vol.label,
                                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                                  ),
                                  Text(
                                    vol.path,
                                    style: const TextStyle(
                                      color: HfVaultApp.textMuted,
                                      fontFamily: 'monospace',
                                      fontSize: 11,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                            if (widget.downloadManager.rootDir == vol.path)
                              const Icon(Icons.check_circle_rounded, size: 18, color: HfVaultApp.accent),
                          ],
                        ),
                      ),
                    ),
                  ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _customPathController,
                        style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                        decoration: const InputDecoration(
                          hintText: '/storage/XXXX-XXXX/Models',
                          labelText: 'Custom Path',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: HfVaultApp.accent,
                        foregroundColor: Colors.black,
                      ),
                      onPressed: () => _selectPath(_customPathController.text),
                      child: const Text('Use'),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Icon(
                      _writable == true ? Icons.check_circle_rounded : Icons.warning_amber_rounded,
                      size: 16,
                      color: _writable == true ? const Color(0xFF4ADE80) : HfVaultApp.accent,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        _writable == true
                            ? 'Write access verified (${_freeBytes != null ? '${formatBytes(_freeBytes!)} free' : widget.downloadManager.rootDir})'
                            : 'Cannot write to selected path — verify drive is exFAT & All Files Access is granted',
                        style: const TextStyle(color: HfVaultApp.textMuted, fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: HfVaultApp.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: HfVaultApp.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Hugging Face Token (Optional)',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Only needed for gated models (Llama, Gemma) or private repos. Stored locally on device.',
                  style: TextStyle(color: HfVaultApp.textMuted, fontSize: 12),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _tokenController,
                  obscureText: _obscure,
                  decoration: InputDecoration(
                    hintText: 'hf_...',
                    suffixIcon: IconButton(
                      icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                      onPressed: () => setState(() => _obscure = !_obscure),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: HfVaultApp.accent,
                        foregroundColor: Colors.black,
                      ),
                      onPressed: () async {
                        await widget.downloadManager.setToken(_tokenController.text);
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Hugging Face token saved.')),
                        );
                      },
                      child: const Text('Save Token'),
                    ),
                    const SizedBox(width: 10),
                    TextButton(
                      onPressed: () async {
                        _tokenController.clear();
                        await widget.downloadManager.setToken('');
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Token cleared.')),
                        );
                      },
                      child: const Text('Clear'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: HfVaultApp.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: HfVaultApp.border),
            ),
            child: ListenableBuilder(
              listenable: widget.downloadManager,
              builder: (context, _) => Column(
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Concurrent Downloads', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                            SizedBox(height: 2),
                            Text('Parallel shard transfers (1–3)', style: TextStyle(color: HfVaultApp.textMuted, fontSize: 12)),
                          ],
                        ),
                      ),
                      SegmentedButton<int>(
                        segments: const [
                          ButtonSegment(value: 1, label: Text('1')),
                          ButtonSegment(value: 2, label: Text('2')),
                          ButtonSegment(value: 3, label: Text('3')),
                        ],
                        selected: {widget.downloadManager.maxConcurrent},
                        onSelectionChanged: (s) => widget.downloadManager.setMaxConcurrent(s.first),
                      ),
                    ],
                  ),
                  const Divider(height: 22, color: HfVaultApp.border),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    activeThumbColor: HfVaultApp.accent,
                    title: const Text(
                      'Auto-Archive Repo to .zip',
                      style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5),
                    ),
                    subtitle: const Text(
                      'Creates a ZIP64 Store archive (0% CPU) when all files finish',
                      style: TextStyle(color: HfVaultApp.textMuted, fontSize: 12),
                    ),
                    value: widget.downloadManager.autoArchiveZip,
                    onChanged: widget.downloadManager.setAutoArchiveZip,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
