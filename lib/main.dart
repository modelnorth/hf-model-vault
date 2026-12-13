import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'screens/downloads_screen.dart';
import 'screens/explore_screen.dart';
import 'screens/settings_screen.dart';
import 'services/download_manager.dart';
import 'services/hf_api_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: Color(0xFF0E1116),
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );
  final downloadManager = DownloadManager();
  await downloadManager.init();
  runApp(HfVaultApp(downloadManager: downloadManager));
}

class HfVaultApp extends StatelessWidget {
  const HfVaultApp({super.key, required this.downloadManager});

  final DownloadManager downloadManager;

  static const bg = Color(0xFF0B0D10);
  static const surface = Color(0xFF13171E);
  static const surfaceHigh = Color(0xFF1A2029);
  static const border = Color(0xFF232B36);
  static const accent = Color(0xFFE5A93C);
  static const textPrimary = Color(0xFFF3F5F8);
  static const textMuted = Color(0xFF8B95A5);

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'HF Vault',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: bg,
        colorScheme: const ColorScheme.dark(
          primary: accent,
          secondary: accent,
          surface: surface,
          onPrimary: Color(0xFF111317),
          onSurface: textPrimary,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: bg,
          elevation: 0,
          scrolledUnderElevation: 0,
          centerTitle: false,
          titleTextStyle: TextStyle(
            color: textPrimary,
            fontSize: 20,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.3,
          ),
        ),
        cardTheme: CardThemeData(
          color: surface,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: const BorderSide(color: border, width: 1),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: surface,
          hintStyle: const TextStyle(color: textMuted, fontSize: 14),
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: border),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: border),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: accent, width: 1.4),
          ),
        ),
        useMaterial3: true,
      ),
      home: MainShell(downloadManager: downloadManager),
    );
  }
}

class MainShell extends StatefulWidget {
  const MainShell({super.key, required this.downloadManager});

  final DownloadManager downloadManager;

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  final _api = HfApiService();
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.downloadManager,
      builder: (context, _) {
        final activeCount = widget.downloadManager.activeCount;
        return Scaffold(
          body: IndexedStack(
            index: _tab,
            children: [
              ExploreScreen(api: _api, downloadManager: widget.downloadManager),
              DownloadsScreen(downloadManager: widget.downloadManager),
              SettingsScreen(downloadManager: widget.downloadManager),
            ],
          ),
          bottomNavigationBar: Container(
            decoration: const BoxDecoration(
              color: Color(0xFF0E1116),
              border: Border(top: BorderSide(color: HfVaultApp.border, width: 1)),
            ),
            child: NavigationBar(
              backgroundColor: const Color(0xFF0E1116),
              indicatorColor: HfVaultApp.accent.withValues(alpha: 0.16),
              selectedIndex: _tab,
              onDestinationSelected: (i) => setState(() => _tab = i),
              destinations: [
                const NavigationDestination(
                  icon: Icon(Icons.explore_outlined),
                  selectedIcon: Icon(Icons.explore, color: HfVaultApp.accent),
                  label: 'Explore',
                ),
                NavigationDestination(
                  icon: Badge(
                    isLabelVisible: activeCount > 0,
                    label: Text('$activeCount'),
                    backgroundColor: HfVaultApp.accent,
                    textColor: Colors.black,
                    child: const Icon(Icons.download_outlined),
                  ),
                  selectedIcon: Badge(
                    isLabelVisible: activeCount > 0,
                    label: Text('$activeCount'),
                    backgroundColor: HfVaultApp.accent,
                    textColor: Colors.black,
                    child: const Icon(Icons.download, color: HfVaultApp.accent),
                  ),
                  label: 'Queue',
                ),
                const NavigationDestination(
                  icon: Icon(Icons.tune_outlined),
                  selectedIcon: Icon(Icons.tune, color: HfVaultApp.accent),
                  label: 'Vault',
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
