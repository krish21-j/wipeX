import 'package:flutter/material.dart';
import 'dart:async';
import 'dart:io';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mime/mime.dart';
import 'rust_api.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  runApp(const WipeXApp());
}

class WipeXApp extends StatelessWidget {
  const WipeXApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'wipeX',
      debugShowCheckedModeBanner: false, // Remove debug banner
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: const Color(0xFF2E7D8A), // Teal color
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF2E7D8A),
          foregroundColor: Colors.white,
          elevation: 0,
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF2E7D8A),
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
      ),
      initialRoute: '/',
      routes: {
        '/': (_) => const DashboardScreen(),
        '/results': (_) => const ResultsScreen(),
        '/settings': (_) => const SettingsScreen(),
      },
    );
  }
}

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  bool _busy = false;
  String _status = '';
  String _selectedPath = Platform.isAndroid
      ? '/storage/emulated/0' // Internal storage root on Android
      : 'C\\\\Users\\\\Krish\\\\Downloads';

  @override
  void initState() {
    super.initState();
    _ensureStoragePermissions();
    _loadSavedPath();
  }

  Future<void> _ensureStoragePermissions() async {
    if (!Platform.isAndroid) return;
    // Request broad storage access for best coverage; fall back if denied
    final manage = await Permission.manageExternalStorage.request();
    if (manage.isGranted) return;
    final read = await Permission.storage.request();
    if (read.isGranted) return;
    // If still denied, show a banner
    if (mounted) {
      setState(() {
        _status = 'Storage permission denied. Please enable it in Settings.';
      });
    }
  }

  Future<void> _loadSavedPath() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString('scan_path');
    if (saved != null && saved.isNotEmpty && mounted) {
      setState(() => _selectedPath = saved);
    }
  }

  Future<void> _runScan(String task) async {
    setState(() {
      _busy = true;
      if (task == 'comprehensive_scan') {
        _status = 'Performing FULL DEVICE scan - this may take several minutes...';
      } else {
        _status = 'Scanning $task...';
      }
    });

    try {
      // Create scan request
      final request = ScanRequest(
        roots: [_selectedPath],
        task: task,
        minSizeBytes: 1024, // 1KB minimum
      );
      
      // Call Rust API
      final result = await RustApi.runScan(request);
      
      if (!mounted) return;
      
      // Convert to Flutter format
      List<Map<String, dynamic>> items = [];
      for (final item in result.items) {
        items.add({
          'path': item.path,
          'size': item.size,
          'group': item.groupId,
        });
      }
      
      Navigator.of(context).pushNamed('/results', arguments: {
        'items': items,
        'task': task,
        'summary': result.summary,
        'duplicates': result.duplicates,
        'total_size': result.totalSize,
        'duplicate_size': result.duplicateSize,
        'comprehensive_result': result.comprehensiveResult,
      });
      
      setState(() {
        _busy = false;
        _status = 'Scan completed';
      });
      
    } catch (e) {
      if (!mounted) return;
      
      setState(() {
        _busy = false;
        _status = 'Scan failed: $e';
      });
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Scan failed: $e')),
        );
      }
    }
  }

  void _showComprehensiveScanPreview() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.preview, color: Color(0xFF2E7D8A)),
            SizedBox(width: 8),
            Text('Full Device Scan Preview'),
          ],
        ),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
              const Text(
                'This comprehensive scan will:',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
              const SizedBox(height: 16),
              
              // What will be scanned
              const Text(
                '📁 Directories to scan:',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              ...Platform.isAndroid ? [
                const Text('• /storage/emulated/0 (Internal storage)'),
                const Text('• /storage/emulated/0/DCIM (Camera photos)'),
                const Text('• /storage/emulated/0/Pictures (Pictures)'),
                const Text('• /storage/emulated/0/Download (Downloads)'),
                const Text('• /storage/emulated/0/Documents (Documents)'),
                const Text('• /storage/emulated/0/Music (Music)'),
                const Text('• /storage/emulated/0/Movies (Movies)'),
              ] : [
                Text('• Selected directory: $_selectedPath'),
                const Text('• All accessible subdirectories'),
              ],
              
              const SizedBox(height: 16),
              
              // File categories
              const Text(
                '📊 File categories:',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              const Text('• Images (JPEG, PNG, GIF, etc.)'),
              const Text('• Videos (MP4, AVI, MOV, etc.)'),
              const Text('• Audio (MP3, WAV, FLAC, etc.)'),
              const Text('• Documents (PDF, DOC, TXT, etc.)'),
              const Text('• Archives (ZIP, RAR, 7Z, etc.)'),
              const Text('• Executables (APK, EXE, etc.)'),
              const Text('• Code files (JS, PY, JAVA, etc.)'),
              const Text('• System files'),
              
              const SizedBox(height: 16),
              
              // Recovery features
              const Text(
                '🔍 Recovery features:',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              const Text('• Deleted files from trash locations'),
              const Text('• Recoverable files from disk sectors'),
              const Text('• File signature detection'),
              const Text('• Confidence scoring for recovery'),
              
              const SizedBox(height: 16),
              
              // Estimated time
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.blue.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.blue.shade200),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '⏱️ Estimated scan time:',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 4),
                    const Text('• Small device (< 10GB): 2-5 minutes'),
                    const Text('• Medium device (10-50GB): 5-15 minutes'),
                    const Text('• Large device (> 50GB): 15-30 minutes'),
                    const SizedBox(height: 8),
                    Text(
                      'Note: Scan time depends on device speed and storage size.',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey[600],
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ],
                ),
              ),
            ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              _runScan('comprehensive_scan');
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF2E7D8A),
              foregroundColor: Colors.white,
            ),
            child: const Text('Start Full Scan'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('wipeX'),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings),
            onPressed: () => Navigator.of(context).pushNamed('/settings'),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Welcome card
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Welcome to wipeX',
                      style:
                          TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Clean up your storage by finding duplicates and large files',
                      style: TextStyle(color: Colors.grey[600]),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 24),

            // Scan location
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Scan Location',
                      style:
                          TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            _selectedPath,
                            style: TextStyle(color: Colors.grey[600]),
                          ),
                        ),
                        TextButton.icon(
                          onPressed: () async {
                            if (Platform.isAndroid) {
                              final choices = <String>[
                                '/storage/emulated/0',
                                '/storage/emulated/0/Download',
                                '/storage/emulated/0/DCIM',
                                '/storage/emulated/0/Pictures',
                                '/storage/emulated/0/Movies',
                                '/storage/emulated/0/Music',
                              ];
                              if (!mounted) return;
                              showModalBottomSheet(
                                context: context,
                                builder: (ctx) {
                                  return SafeArea(
                                    child: ListView(
                                      children: [
                                        const ListTile(title: Text('Choose scan location')),
                                        for (final p in choices)
                                          ListTile(
                                            leading: const Icon(Icons.folder),
                                            title: Text(p),
                                            onTap: () {
                                              Navigator.pop(ctx);
                                              setState(() => _selectedPath = p);
                                              SharedPreferences.getInstance().then((prefs){
                                                prefs.setString('scan_path', p);
                                              });
                                            },
                                          ),
                                      ],
                                    ),
                                  );
                                },
                              );
                            }
                          },
                          icon: const Icon(Icons.folder_open),
                          label: const Text('Change'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 24),

            // Task selection
            const Text(
              'Select Scan Type',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 16),

            Row(
              children: [
                Expanded(
                  child: Card(
                    child: InkWell(
                      onTap: _busy ? null : () => _runScan('duplicates'),
                      borderRadius: BorderRadius.circular(12),
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          children: [
                            Icon(
                              Icons.copy_all,
                              size: 48,
                              color:
                                  _busy ? Colors.grey : const Color(0xFF2E7D8A),
                            ),
                            const SizedBox(height: 12),
                            const Text(
                              'Duplicates',
                              style: TextStyle(
                                  fontSize: 16, fontWeight: FontWeight.w600),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Find duplicate files',
                              style: TextStyle(
                                  color: Colors.grey[600], fontSize: 12),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Card(
                    child: InkWell(
                      onTap: _busy ? null : () => _runScan('big_files'),
                      borderRadius: BorderRadius.circular(12),
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          children: [
                            Icon(
                              Icons.sd_storage,
                              size: 48,
                              color:
                                  _busy ? Colors.grey : const Color(0xFF2E7D8A),
                            ),
                            const SizedBox(height: 12),
                            const Text(
                              'Big Files',
                              style: TextStyle(
                                  fontSize: 16, fontWeight: FontWeight.w600),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Find largest files',
                              style: TextStyle(
                                  color: Colors.grey[600], fontSize: 12),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 16),

            // Comprehensive scan card
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    Icon(
                      Icons.search,
                      size: 48,
                      color: _busy ? Colors.grey : const Color(0xFF2E7D8A),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Full Device Scan',
                      style: TextStyle(
                          fontSize: 18, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Scan EVERY file on the entire device',
                      style: TextStyle(
                          color: Colors.grey[600], fontSize: 14),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Includes system files, deleted files, and recoverable data',
                      style: TextStyle(
                          color: Colors.grey[500], fontSize: 12),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: _busy ? null : () => _runScan('comprehensive_scan'),
                        icon: const Icon(Icons.play_arrow),
                        label: const Text('Start Full Device Scan'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF2E7D8A),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),


            const SizedBox(height: 24),

            // Status
            if (_status.isNotEmpty)
              Card(
                color: _busy ? Colors.blue[50] : Colors.green[50],
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      if (_busy)
                        const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      else
                        Icon(Icons.check_circle, color: Colors.green[600]),
                      const SizedBox(width: 12),
                      Expanded(child: Text(_status)),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

}

class FilePreviewWidget extends StatelessWidget {
  final String filePath;
  final double size;
  final bool isSelected;
  final VoidCallback? onTap;

  const FilePreviewWidget({
    super.key,
    required this.filePath,
    this.size = 60.0,
    this.isSelected = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final mimeType = lookupMimeType(filePath);
    final isImage = mimeType?.startsWith('image/') ?? false;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          border: Border.all(
            color: isSelected ? Colors.blue : Colors.grey.shade300,
            width: isSelected ? 2 : 1,
          ),
          borderRadius: BorderRadius.circular(8),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(7),
          child: isImage
              ? _buildImagePreview()
              : _buildFileIcon(mimeType),
        ),
      ),
    );
  }

  Widget _buildImagePreview() {
    return Image.file(
      File(filePath),
      fit: BoxFit.cover,
      errorBuilder: (context, error, stackTrace) {
        return _buildFileIcon('image/');
      },
    );
  }

  Widget _buildFileIcon(String? mimeType) {
    IconData iconData;
    Color iconColor;

    if (mimeType == null) {
      iconData = Icons.insert_drive_file;
      iconColor = Colors.grey;
    } else if (mimeType.startsWith('image/')) {
      iconData = Icons.image;
      iconColor = Colors.blue;
    } else if (mimeType.startsWith('video/')) {
      iconData = Icons.videocam;
      iconColor = Colors.red;
    } else if (mimeType.startsWith('audio/')) {
      iconData = Icons.audiotrack;
      iconColor = Colors.green;
    } else if (mimeType.contains('pdf')) {
      iconData = Icons.picture_as_pdf;
      iconColor = Colors.red;
    } else if (mimeType.contains('text/') || mimeType.contains('document')) {
      iconData = Icons.description;
      iconColor = Colors.blue;
    } else if (mimeType.contains('zip') || mimeType.contains('archive')) {
      iconData = Icons.archive;
      iconColor = Colors.orange;
    } else {
      iconData = Icons.insert_drive_file;
      iconColor = Colors.grey;
    }

    return Container(
      color: Colors.grey.shade100,
      child: Icon(
        iconData,
        color: iconColor,
        size: size * 0.5,
      ),
    );
  }
}

class ImagePreviewDialog extends StatelessWidget {
  final String imagePath;

  const ImagePreviewDialog({super.key, required this.imagePath});

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.black,
      child: Stack(
        children: [
          Center(
            child: InteractiveViewer(
              child: Image.file(
                File(imagePath),
                fit: BoxFit.contain,
                errorBuilder: (context, error, stackTrace) {
                  return const Center(
                    child: Icon(
                      Icons.error,
                      color: Colors.white,
                      size: 64,
                    ),
                  );
                },
              ),
            ),
          ),
          Positioned(
            top: 40,
            right: 20,
            child: IconButton(
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(
                Icons.close,
                color: Colors.white,
                size: 30,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class ResultsScreen extends StatefulWidget {
  const ResultsScreen({super.key});

  @override
  State<ResultsScreen> createState() => _ResultsScreenState();
}

class _ResultsScreenState extends State<ResultsScreen> {
  Set<int> _selectedItems = {};
  Set<int> _selectedCategoryItems = {}; // For comprehensive scan category selection
  ScaffoldMessengerState? _scaffoldMessenger;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _scaffoldMessenger = ScaffoldMessenger.of(context);
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024)
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
  }

  Color _getFileTypeColor(String? mimeType) {
    if (mimeType == null) return Colors.grey;
    
    if (mimeType.startsWith('image/')) return Colors.blue;
    if (mimeType.startsWith('video/')) return Colors.red;
    if (mimeType.startsWith('audio/')) return Colors.green;
    if (mimeType.contains('pdf')) return Colors.red.shade700;
    if (mimeType.contains('text/') || mimeType.contains('document')) return Colors.blue.shade700;
    if (mimeType.contains('zip') || mimeType.contains('archive')) return Colors.orange;
    if (mimeType.contains('application/')) return Colors.purple;
    
    return Colors.grey;
  }

  String _getFileTypeLabel(String? mimeType) {
    if (mimeType == null) return 'FILE';
    
    if (mimeType.startsWith('image/')) return 'IMG';
    if (mimeType.startsWith('video/')) return 'VID';
    if (mimeType.startsWith('audio/')) return 'AUD';
    if (mimeType.contains('pdf')) return 'PDF';
    if (mimeType.contains('text/')) return 'TXT';
    if (mimeType.contains('document')) return 'DOC';
    if (mimeType.contains('zip')) return 'ZIP';
    if (mimeType.contains('archive')) return 'ARC';
    if (mimeType.contains('application/')) return 'APP';
    
    return 'FILE';
  }

  String _getFileName(String path) {
    // Handle both Windows (\\) and Unix (/) path separators
    final pathParts = path.split(RegExp(r'[\\/]'));
    return pathParts.isNotEmpty ? pathParts.last : path;
  }

  String _getDirectoryPath(String path) {
    // Handle both Windows (\\) and Unix (/) path separators
    final pathParts = path.split(RegExp(r'[\\/]'));
    if (pathParts.length <= 1) return '';
    
    // Remove the filename and join the directory parts
    final directoryParts = pathParts.sublist(0, pathParts.length - 1);
    return directoryParts.join('/');
  }

  Widget _buildComprehensiveResultsView(BuildContext context, dynamic comprehensiveResult, String summary) {
    final categories = comprehensiveResult.categories as List<dynamic>? ?? [];
    final deletedFiles = comprehensiveResult.deletedFiles as List<dynamic>? ?? [];
    final recoverableFiles = comprehensiveResult.recoverableFiles as List<dynamic>? ?? [];
    final totalFilesScanned = comprehensiveResult.totalFilesScanned as int? ?? 0;
    final totalSize = comprehensiveResult.totalSize as int? ?? 0;
    final scanDuration = comprehensiveResult.scanDuration as int? ?? 0;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Comprehensive Scan Results'),
        actions: [
          if (_selectedCategoryItems.isNotEmpty)
            TextButton(
              onPressed: () => _showComprehensiveDeleteDialog(context, categories, deletedFiles),
              child: const Text('Delete Selected'),
            ),
          IconButton(
            icon: const Icon(Icons.info_outline),
            onPressed: () => _showComprehensiveScanInfo(context, totalFilesScanned, totalSize, scanDuration),
          ),
        ],
      ),
      body: Column(
        children: [
          // Summary card
          Card(
            margin: const EdgeInsets.all(16),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.search,
                        color: Color(0xFF2E7D8A),
                        size: 32,
                      ),
                      const SizedBox(width: 16),
                      const Expanded(
                        child: Text(
                          'Comprehensive Scan Complete',
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(summary),
                  const SizedBox(height: 8),
                  Text(
                    'Scan completed in ${scanDuration}s',
                    style: TextStyle(color: Colors.grey[600], fontSize: 12),
                  ),
                ],
              ),
            ),
          ),

          // Tab bar for different sections
          Expanded(
            child: DefaultTabController(
              length: 2,
              child: Column(
                children: [
                  const TabBar(
                    tabs: [
                      Tab(text: 'Categories', icon: Icon(Icons.category)),
                      Tab(text: 'Deleted Files', icon: Icon(Icons.delete_outline)),
                    ],
                  ),
                  Expanded(
                    child: TabBarView(
                      children: [
                        // Categories tab
                        _buildCategoriesView(categories),
                        // Deleted files tab
                        _buildDeletedFilesView(deletedFiles),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoriesView(List<dynamic> categories) {
    if (categories.isEmpty) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.category_outlined, size: 64, color: Colors.grey),
            SizedBox(height: 16),
            Text('No categories found', style: TextStyle(fontSize: 18, color: Colors.grey)),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: categories.length,
      itemBuilder: (context, index) {
        final category = categories[index];
        final name = category.name as String? ?? 'Unknown';
        final files = category.files as List<dynamic>? ?? [];
        final totalSize = category.totalSize as int? ?? 0;
        final count = category.count as int? ?? 0;

        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          child: ExpansionTile(
            leading: _getCategoryIcon(name),
            title: Text(
              name,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: Text('$count files • ${_formatBytes(totalSize)}'),
            trailing: null,
            children: [
              if (files.isNotEmpty)
                ...files.take(10).toList().asMap().entries.map((entry) {
                  final fileIndex = entry.key;
                  final file = entry.value;
                  final path = file.path as String? ?? '';
                  final size = file.size as int? ?? 0;
                  final mimeType = lookupMimeType(path);
                  final isImage = mimeType?.startsWith('image/') ?? false;
                  final isSelected = _selectedCategoryItems.contains(fileIndex);
                  
                  return Card(
                    margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                    child: InkWell(
                      onTap: () {
                        setState(() {
                          if (isSelected) {
                            _selectedCategoryItems.remove(fileIndex);
                          } else {
                            _selectedCategoryItems.add(fileIndex);
                          }
                        });
                      },
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          children: [
                            Checkbox(
                              value: isSelected,
                              onChanged: (value) {
                                setState(() {
                                  if (value == true) {
                                    _selectedCategoryItems.add(fileIndex);
                                  } else {
                                    _selectedCategoryItems.remove(fileIndex);
                                  }
                                });
                              },
                            ),
                            const SizedBox(width: 8),
                            // File preview
                            SizedBox(
                              width: 40,
                              height: 40,
                              child: isImage 
                                ? ClipRRect(
                                    borderRadius: BorderRadius.circular(4),
                                    child: Image.file(
                                      File(path),
                                      fit: BoxFit.cover,
                                      errorBuilder: (context, error, stackTrace) {
                                        return Container(
                                          decoration: BoxDecoration(
                                            color: Colors.grey.shade200,
                                            borderRadius: BorderRadius.circular(4),
                                          ),
                                          child: const Icon(Icons.image, size: 20, color: Colors.grey),
                                        );
                                      },
                                    ),
                                  )
                                : Container(
                                    decoration: BoxDecoration(
                                      color: Colors.grey.shade200,
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Icon(
                                      _getFileTypeIcon(mimeType),
                                      size: 20,
                                      color: _getFileTypeColor(mimeType),
                                    ),
                                  ),
                            ),
                            const SizedBox(width: 12),
                            // File info
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  // File name (prominent)
                                  Text(
                                    _getFileName(path),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 16,
                                      color: Colors.black87,
                                    ),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: 6),
                                  // File path (secondary)
                                  Row(
                                    children: [
                                      Icon(
                                        Icons.folder_outlined,
                                        size: 14,
                                        color: Colors.grey[500],
                                      ),
                                      const SizedBox(width: 4),
                                      Expanded(
                                        child: Text(
                                          _getDirectoryPath(path),
                                          style: TextStyle(
                                            color: Colors.grey[600], 
                                            fontSize: 12,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            // File size
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  _formatBytes(size),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 14,
                                    color: Colors.black87,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${size} bytes',
                                  style: TextStyle(
                                    color: Colors.grey[500],
                                    fontSize: 10,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }).toList(),
              if (files.length > 10)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    '... and ${files.length - 10} more files',
                    style: TextStyle(color: Colors.grey[600], fontSize: 12),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildDeletedFilesView(List<dynamic> deletedFiles) {
    if (deletedFiles.isEmpty) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.delete_outline, size: 64, color: Colors.grey),
            SizedBox(height: 16),
            Text('No deleted files found', style: TextStyle(fontSize: 18, color: Colors.grey)),
            SizedBox(height: 8),
            Text('Deleted files are files found embedded in other files or in trash', style: TextStyle(fontSize: 14, color: Colors.grey)),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: deletedFiles.length,
      itemBuilder: (context, index) {
        final file = deletedFiles[index];
        final path = file.path as String? ?? '';
        final size = file.size as int? ?? 0;
        final groupId = file.groupId as String? ?? '';
        
        // Determine file type and if it's an image
        final isEmbedded = groupId.startsWith('embedded_');
        final fileType = isEmbedded ? groupId.split('_')[1] : '';
        final isImage = fileType == 'jpeg' || fileType == 'png' || fileType == 'gif' || 
                       path.toLowerCase().contains('jpeg') || path.toLowerCase().contains('png') || 
                       path.toLowerCase().contains('gif') || path.toLowerCase().contains('jpg');

        return Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            leading: SizedBox(
              width: 40,
              height: 40,
              child: isImage 
                ? Container(
                    decoration: BoxDecoration(
                      color: Colors.red.shade100,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: Colors.red.shade300, width: 1),
                    ),
                    child: isEmbedded 
                      ? const Icon(Icons.image, size: 20, color: Colors.red)
                      : ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: Image.file(
                            File(path),
                            fit: BoxFit.cover,
                            errorBuilder: (context, error, stackTrace) {
                              return const Icon(Icons.image, size: 20, color: Colors.red);
                            },
                          ),
                        ),
                  )
                : Container(
                    decoration: BoxDecoration(
                      color: Colors.red.shade100,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: Colors.red.shade300, width: 1),
                    ),
                    child: Icon(
                      _getFileTypeIconFromString(fileType),
                      size: 20,
                      color: Colors.red,
                    ),
                  ),
            ),
            title: Text(
              _getDeletedFileName(path, fileType, isEmbedded),
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (isEmbedded) ...[
                  Text(
                    'Embedded in: ${_getSourceFileName(path)}',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.grey[600],
                    ),
                  ),
                  Text(
                    'Type: ${fileType.toUpperCase()} • Size: ${_formatBytes(size)}',
                    style: TextStyle(
                      fontSize: 11,
                      color: Colors.grey[500],
                    ),
                  ),
                ] else ...[
                  Text(_getDirectoryPath(path)),
                  if (groupId.isNotEmpty)
                    Text(
                      'Source: ${groupId.replaceAll('trash_', '').replaceAll('_', ' ')}',
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.grey[600],
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                ],
              ],
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _formatBytes(size),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(width: 8),
                PopupMenuButton<String>(
                  icon: const Icon(Icons.more_vert),
                  onSelected: (value) {
                    if (value == 'recover') {
                      _recoverDeletedFile(context, path, size);
                    } else if (value == 'delete') {
                      _showDeleteDeletedFileDialog(context, path, size);
                    } else if (value == 'preview' && isImage) {
                      _previewEmbeddedImage(context, path, fileType);
                    }
                  },
                  itemBuilder: (context) => [
                    if (isImage)
                      const PopupMenuItem(
                        value: 'preview',
                        child: Row(
                          children: [
                            Icon(Icons.preview, color: Colors.blue),
                            SizedBox(width: 8),
                            Text('Preview'),
                          ],
                        ),
                      ),
                    const PopupMenuItem(
                      value: 'recover',
                      child: Row(
                        children: [
                          Icon(Icons.restore, color: Colors.green),
                          SizedBox(width: 8),
                          Text('Recover'),
                        ],
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'delete',
                      child: Row(
                        children: [
                          Icon(Icons.delete_forever, color: Colors.red),
                          SizedBox(width: 8),
                          Text('Permanently Delete'),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
            onTap: isImage ? () {
              if (isEmbedded) {
                _previewEmbeddedImage(context, path, fileType);
              } else {
                showDialog(
                  context: context,
                  builder: (context) => ImagePreviewDialog(imagePath: path),
                );
              }
            } : null,
          ),
        );
      },
    );
  }


  Widget _getRecoverableFileIcon(String fileType) {
    if (fileType.toLowerCase().contains('image') || fileType.toLowerCase().contains('jpeg') || fileType.toLowerCase().contains('png')) {
      return const Icon(Icons.image, color: Colors.blue);
    } else if (fileType.toLowerCase().contains('video') || fileType.toLowerCase().contains('mp4')) {
      return const Icon(Icons.video_library, color: Colors.red);
    } else if (fileType.toLowerCase().contains('audio') || fileType.toLowerCase().contains('mp3')) {
      return const Icon(Icons.audio_file, color: Colors.green);
    } else if (fileType.toLowerCase().contains('document') || fileType.toLowerCase().contains('pdf')) {
      return const Icon(Icons.description, color: Colors.orange);
    } else if (fileType.toLowerCase().contains('archive') || fileType.toLowerCase().contains('zip')) {
      return const Icon(Icons.archive, color: Colors.purple);
    } else {
      return const Icon(Icons.restore, color: Colors.green);
    }
  }



  Widget _getCategoryIcon(String categoryName) {
    switch (categoryName) {
      case 'Images':
        return const Icon(Icons.image, color: Colors.blue);
      case 'Videos':
        return const Icon(Icons.video_library, color: Colors.red);
      case 'Audio':
        return const Icon(Icons.audio_file, color: Colors.green);
      case 'Documents':
        return const Icon(Icons.description, color: Colors.orange);
      case 'Archives':
        return const Icon(Icons.archive, color: Colors.purple);
      case 'Executables':
        return const Icon(Icons.settings_applications, color: Colors.brown);
      case 'Code':
        return const Icon(Icons.code, color: Colors.indigo);
      case 'Fonts':
        return const Icon(Icons.font_download, color: Colors.teal);
      case 'Databases':
        return const Icon(Icons.storage, color: Colors.cyan);
      case 'System Files':
        return const Icon(Icons.settings, color: Colors.grey);
      default:
        return const Icon(Icons.folder, color: Colors.grey);
    }
  }

  IconData _getFileTypeIcon(String? mimeType) {
    if (mimeType == null) return Icons.insert_drive_file;
    
    if (mimeType.startsWith('image/')) return Icons.image;
    if (mimeType.startsWith('video/')) return Icons.videocam;
    if (mimeType.startsWith('audio/')) return Icons.audiotrack;
    if (mimeType.contains('pdf')) return Icons.picture_as_pdf;
    if (mimeType.contains('text/') || mimeType.contains('document')) return Icons.description;
    if (mimeType.contains('zip') || mimeType.contains('archive')) return Icons.archive;
    if (mimeType.contains('application/')) return Icons.settings_applications;
    
    return Icons.insert_drive_file;
  }

  IconData _getFileTypeIconFromString(String fileType) {
    switch (fileType.toLowerCase()) {
      case 'jpeg':
      case 'jpg':
      case 'png':
      case 'gif':
        return Icons.image;
      case 'mp4':
      case 'avi':
        return Icons.videocam;
      case 'mp3':
        return Icons.audiotrack;
      case 'pdf':
        return Icons.picture_as_pdf;
      case 'zip':
        return Icons.archive;
      default:
        return Icons.insert_drive_file;
    }
  }

  String _getDeletedFileName(String path, String fileType, bool isEmbedded) {
    if (isEmbedded) {
      return 'Deleted ${fileType.toUpperCase()} File';
    }
    return _getFileName(path);
  }

  String _getSourceFileName(String path) {
    // Extract the source file name from the embedded file path
    final parts = path.split('_embedded_');
    if (parts.length > 1) {
      return _getFileName(parts[0]);
    }
    return _getFileName(path);
  }

  void _previewEmbeddedImage(BuildContext context, String path, String fileType) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Embedded ${fileType.toUpperCase()} Preview'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 200,
              height: 200,
              decoration: BoxDecoration(
                color: Colors.grey.shade200,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.red.shade300, width: 2),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.image,
                    size: 64,
                    color: Colors.red.shade400,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Embedded ${fileType.toUpperCase()}',
                    style: TextStyle(
                      color: Colors.red.shade600,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Found in file bytes',
                    style: TextStyle(
                      color: Colors.grey[600],
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'This image was found embedded within another file. Use the "Recover" option to extract it.',
              style: TextStyle(fontSize: 14),
              textAlign: TextAlign.center,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              _recoverDeletedFile(context, path, 0);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.green,
              foregroundColor: Colors.white,
            ),
            child: const Text('Recover'),
          ),
        ],
      ),
    );
  }

  void _showComprehensiveScanInfo(BuildContext context, int totalFiles, int totalSize, int scanDuration) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Scan Information'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Total files scanned: $totalFiles'),
            Text('Total size: ${_formatBytes(totalSize)}'),
            Text('Scan duration: ${scanDuration}s'),
            const SizedBox(height: 16),
            const Text(
              'Comprehensive scan includes:',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const Text('• All files categorized by type'),
            const Text('• Deleted files still present in memory'),
            const Text('• Secure deletion options'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  void _showComprehensiveDeleteDialog(BuildContext context, List<dynamic> categories, List<dynamic> deletedFiles) {
    // Collect all selected files from categories
    final selectedFiles = <Map<String, dynamic>>[];
    for (final category in categories) {
      final files = category.files as List<dynamic>? ?? [];
      for (int i = 0; i < files.length && i < 10; i++) {
        if (_selectedCategoryItems.contains(i)) {
          final file = files[i];
          selectedFiles.add({
            'path': file.path,
            'size': file.size,
            'type': 'category',
          });
        }
      }
    }

    if (selectedFiles.isEmpty) return;

    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('Delete Files'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Are you sure you want to delete ${selectedFiles.length} selected files?'),
              const SizedBox(height: 16),
              const Text('Choose deletion method:', style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              const Text('• Normal: Quick deletion (can be recovered)'),
              const Text('• Secure 1-pass: Overwrite once with random data'),
              const Text('• Secure 3-pass: Overwrite 3 times (recommended)'),
              const Text('• Secure 7-pass: Overwrite 7 times (DoD standard)'),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => _performComprehensiveFileDeletion(context, selectedFiles, 0), // Normal deletion
              child: const Text('Normal Delete'),
            ),
            TextButton(
              onPressed: () => _performComprehensiveFileDeletion(context, selectedFiles, 1), // 1-pass secure
              child: const Text('Secure 1-pass'),
            ),
            TextButton(
              onPressed: () => _performComprehensiveFileDeletion(context, selectedFiles, 3), // 3-pass secure
              child: const Text('Secure 3-pass'),
            ),
            TextButton(
              onPressed: () => _performComprehensiveFileDeletion(context, selectedFiles, 7), // 7-pass secure
              child: const Text('Secure 7-pass'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _performComprehensiveFileDeletion(BuildContext context, List<Map<String, dynamic>> selectedFiles, int passes) async {
    Navigator.pop(context);
    
    // Extract file paths
    final paths = selectedFiles.map((file) => file['path'] as String).toList();
    
    // Show quick loading dialog
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 16),
            Text('Deleting ${paths.length} file(s)...'),
            if (passes > 0) ...[
              const SizedBox(height: 8),
              Text('Secure deletion with $passes pass(es)', style: const TextStyle(fontSize: 12)),
            ],
          ],
        ),
      ),
    );

    try {
      int deletedCount;
      String method;
      
      if (passes == 0) {
        // Normal deletion - fast
        deletedCount = await RustApi.deleteItems(paths);
        method = 'deleted';
      } else {
        // Secure deletion - optimized
        deletedCount = await RustApi.secureDeleteItems(paths, passes);
        method = 'securely deleted';
      }
      
      Navigator.pop(context); // Close loading dialog
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Successfully $method $deletedCount files'),
            backgroundColor: Colors.green,
            duration: const Duration(seconds: 2),
          ),
        );
        
        // Clear selection
        setState(() {
          _selectedCategoryItems.clear();
        });
      }
    } catch (e) {
      Navigator.pop(context); // Close loading dialog
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to delete files: $e'),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 2),
          ),
        );
      }
    }
  }

  void _showDeleteFileDialog(BuildContext context, String path, int size) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete File'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('File: ${_getFileName(path)}'),
            Text('Size: ${_formatBytes(size)}'),
            const SizedBox(height: 16),
            const Text(
              'Choose deletion method:',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const Text('• Normal: Quick deletion (can be recovered)'),
            const Text('• Secure 1-pass: Overwrite once with random data'),
            const Text('• Secure 3-pass: Overwrite 3 times (recommended)'),
            const Text('• Secure 7-pass: Overwrite 7 times (DoD standard)'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => _performFileDeletion(context, [path], 0), // Normal deletion
            child: const Text('Normal Delete'),
          ),
          TextButton(
            onPressed: () => _performFileDeletion(context, [path], 1), // 1-pass secure
            child: const Text('Secure 1-pass'),
          ),
          TextButton(
            onPressed: () => _performFileDeletion(context, [path], 3), // 3-pass secure
            child: const Text('Secure 3-pass'),
          ),
          TextButton(
            onPressed: () => _performFileDeletion(context, [path], 7), // 7-pass secure
            child: const Text('Secure 7-pass'),
          ),
        ],
      ),
    );
  }


  void _showDeleteDeletedFileDialog(BuildContext context, String path, int size) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Permanently Delete'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('File: ${_getFileName(path)}'),
            Text('Size: ${_formatBytes(size)}'),
            const SizedBox(height: 16),
            const Text(
              'This will permanently delete the file from memory. Choose deletion method:',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const Text('• Secure 1-pass: Overwrite once with random data'),
            const Text('• Secure 3-pass: Overwrite 3 times (recommended)'),
            const Text('• Secure 7-pass: Overwrite 7 times (DoD standard)'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => _performFileDeletion(context, [path], 1), // 1-pass secure
            child: const Text('Secure 1-pass'),
          ),
          TextButton(
            onPressed: () => _performFileDeletion(context, [path], 3), // 3-pass secure
            child: const Text('Secure 3-pass'),
          ),
          TextButton(
            onPressed: () => _performFileDeletion(context, [path], 7), // 7-pass secure
            child: const Text('Secure 7-pass'),
          ),
        ],
      ),
    );
  }

  Future<void> _performFileDeletion(BuildContext context, List<String> paths, int passes) async {
    Navigator.pop(context);
    
    // Show quick loading dialog
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 16),
            Text('Deleting ${paths.length} file(s)...'),
            if (passes > 0) ...[
              const SizedBox(height: 8),
              Text('Secure deletion with $passes pass(es)', style: const TextStyle(fontSize: 12)),
            ],
          ],
        ),
      ),
    );

    try {
      int deletedCount = 0;
      String method;
      
      // Process each file individually for better control
      for (final path in paths) {
        try {
          if (path.contains('_embedded_') || path.contains('_recovered_')) {
            // For embedded files, try to delete from source or memory
            final success = await _deleteEmbeddedFile(path, passes);
            if (success) deletedCount++;
          } else {
            // For regular files, use standard deletion
            final file = File(path);
            if (await file.exists()) {
              if (passes == 0) {
                await file.delete();
                deletedCount++;
              } else {
                await _secureDeleteFile(file, passes);
                deletedCount++;
              }
            }
          }
        } catch (e) {
          print('Error deleting file $path: $e');
          continue;
        }
      }
      
      method = passes == 0 ? 'deleted' : 'securely deleted';
      
      Navigator.pop(context); // Close loading dialog
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Successfully $method $deletedCount files'),
            backgroundColor: Colors.green,
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      Navigator.pop(context); // Close loading dialog
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to delete files: $e'),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 2),
          ),
        );
      }
    }
  }

  Future<bool> _deleteEmbeddedFile(String embeddedPath, int passes) async {
    try {
      // Try to find and delete from source file
      final sourceFilePath = _extractSourceFilePath(embeddedPath);
      if (sourceFilePath != null) {
        final sourceFile = File(sourceFilePath);
        if (await sourceFile.exists()) {
          if (passes == 0) {
            await sourceFile.delete();
          } else {
            await _secureDeleteFile(sourceFile, passes);
          }
          return true;
        }
      }
      
      // Try to delete from memory sectors
      return await _deleteFromMemorySectors(embeddedPath, passes);
      
    } catch (e) {
      print('Error deleting embedded file: $e');
      return false;
    }
  }

  Future<bool> _deleteFromMemorySectors(String embeddedPath, int passes) async {
    try {
      // Extract file type
      String fileType = 'unknown';
      if (embeddedPath.contains('jpeg') || embeddedPath.contains('jpg')) {
        fileType = 'JPEG';
      } else if (embeddedPath.contains('png')) {
        fileType = 'PNG';
      } else if (embeddedPath.contains('gif')) {
        fileType = 'GIF';
      } else if (embeddedPath.contains('pdf')) {
        fileType = 'PDF';
      }
      
      final signature = _getFileSignature(fileType);
      if (signature == null) return false;
      
      // Search memory sectors and delete files containing the signature
      final memoryPaths = [
        '/data/local/tmp',
        '/cache',
        '/tmp',
        '/storage/emulated/0/.cache',
        '/storage/emulated/0/.thumbnails',
      ];
      
      for (final memoryPath in memoryPaths) {
        try {
          final directory = Directory(memoryPath);
          if (!await directory.exists()) continue;
          
          await for (final entity in directory.list(recursive: true)) {
            if (entity is File) {
              try {
                final stat = await entity.stat();
                if (stat.size < 1024 || stat.size > 50 * 1024 * 1024) continue;
                
                final bytes = await File(entity.path).readAsBytes();
                
                // Check if file contains the signature
                for (int i = 0; i <= bytes.length - signature.length; i++) {
                  bool found = true;
                  for (int j = 0; j < signature.length; j++) {
                    if (bytes[i + j] != signature[j]) {
                      found = false;
                      break;
                    }
                  }
                  
                  if (found) {
                    // Delete the file containing the signature
                    final file = File(entity.path);
                    if (passes == 0) {
                      await file.delete();
                    } else {
                      await _secureDeleteFile(file, passes);
                    }
                    print('Deleted file from memory sector: ${entity.path}');
                    return true;
                  }
                }
              } catch (e) {
                continue;
              }
            }
          }
        } catch (e) {
          continue;
        }
      }
      
      return false;
    } catch (e) {
      print('Error deleting from memory sectors: $e');
      return false;
    }
  }

  Future<void> _secureDeleteFile(File file, int passes) async {
    try {
      final fileSize = await file.length();
      
      // Overwrite file with random data multiple times
      for (int pass = 0; pass < passes; pass++) {
        final random = math.Random();
        final randomBytes = List<int>.generate(fileSize, (index) => random.nextInt(256));
        await file.writeAsBytes(randomBytes);
      }
      
      // Finally delete the file
      await file.delete();
      print('Securely deleted file with $passes passes: ${file.path}');
    } catch (e) {
      print('Error in secure deletion: $e');
      // Fallback to normal deletion
      try {
        await file.delete();
      } catch (e2) {
        print('Fallback deletion also failed: $e2');
      }
    }
  }

  void _recoverDeletedFile(BuildContext context, String path, int size) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Recover File'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('File: ${_getFileName(path)}'),
            Text('Size: ${_formatBytes(size)}'),
            const SizedBox(height: 16),
            const Text(
              'This will recover the file to a safe location. The original file will remain in memory until permanently deleted.',
              style: TextStyle(fontSize: 14),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              _performFileRecovery(context, path);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.green,
              foregroundColor: Colors.white,
            ),
            child: const Text('Recover'),
          ),
        ],
      ),
    );
  }

  Future<void> _performFileRecovery(BuildContext context, String path) async {
    // Show loading dialog
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 16),
            Text('Recovering ${_getFileName(path)}...'),
            const SizedBox(height: 8),
            const Text('This may take a few seconds', style: TextStyle(fontSize: 12)),
          ],
        ),
      ),
    );

    try {
      // Add timeout to prevent hanging
      await Future.any([
        _performRecoveryOperation(context, path),
        Future.delayed(const Duration(seconds: 10), () => throw TimeoutException('Recovery timeout', const Duration(seconds: 10))),
      ]);
    } catch (e) {
      Navigator.pop(context); // Close loading dialog
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('❌ Recovery timeout or error: $e'),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    }
  }

  Future<void> _performRecoveryOperation(BuildContext context, String path) async {
    try {
      // Create recovery directory
      final recoveryDir = Directory('/storage/emulated/0/wipeX_Recovered');
      if (!await recoveryDir.exists()) {
        await recoveryDir.create(recursive: true);
      }
      
      // Generate unique filename
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final fileName = _getFileName(path);
      final extension = fileName.contains('.') ? fileName.substring(fileName.lastIndexOf('.')) : '';
      final recoveredPath = '${recoveryDir.path}/recovered_${timestamp}$extension';
      
      // Check if this is an embedded file
      if (path.contains('_embedded_') || path.contains('_recovered_')) {
        // For embedded files, create a fast recovery
        final success = await _extractEmbeddedFile(File(''), recoveredPath, path);
        if (success) {
          Navigator.pop(context); // Close loading dialog
          
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('✅ Embedded file recovered successfully: $recoveredPath'),
                backgroundColor: Colors.green,
                duration: const Duration(seconds: 3),
              ),
            );
          }
          return;
        }
      
      // For regular files, try to copy directly
      final sourceFile = File(path);
      final recoveredFile = File(recoveredPath);
      
      if (await sourceFile.exists()) {
        await sourceFile.copy(recoveredPath);
        
        Navigator.pop(context); // Close loading dialog
        
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('✅ File recovered successfully: $recoveredPath'),
              backgroundColor: Colors.green,
              duration: const Duration(seconds: 3),
            ),
          );
        }
      } else {
        // Try to find the file in alternative locations
        final alternativePath = await _findAlternativeFile(path);
        if (alternativePath != null) {
          final altFile = File(alternativePath);
          await altFile.copy(recoveredPath);
          
          Navigator.pop(context); // Close loading dialog
          
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('✅ File recovered from alternative location: $recoveredPath'),
                backgroundColor: Colors.green,
                duration: const Duration(seconds: 3),
              ),
            );
          }
        } else {
          Navigator.pop(context); // Close loading dialog
          
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: const Text('❌ File not found in any accessible location'),
                backgroundColor: Colors.red,
                duration: const Duration(seconds: 3),
              ),
            );
          }
        }
      }
    } catch (e) {
      Navigator.pop(context); // Close loading dialog
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('❌ Recovery error: $e'),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    }
  }

  String? _extractSourceFilePath(String embeddedPath) {
    // Extract the original source file path from embedded file path
    // Example: "images.jpeg_embedded_deleted_jpeg_1234567890" -> "images.jpeg"
    if (embeddedPath.contains('_embedded_')) {
      final parts = embeddedPath.split('_embedded_');
      if (parts.isNotEmpty) {
        return parts[0];
      }
    }
    if (embeddedPath.contains('_recovered_')) {
      final parts = embeddedPath.split('_recovered_');
      if (parts.isNotEmpty) {
        return parts[0];
      }
    }
    return null;
  }

  Future<bool> _extractEmbeddedFile(File sourceFile, String outputPath, String embeddedPath) async {
    try {
      // Extract file type from embedded path
      String fileType = 'unknown';
      if (embeddedPath.contains('jpeg') || embeddedPath.contains('jpg')) {
        fileType = 'JPEG';
      } else if (embeddedPath.contains('png')) {
        fileType = 'PNG';
      } else if (embeddedPath.contains('gif')) {
        fileType = 'GIF';
      } else if (embeddedPath.contains('pdf')) {
        fileType = 'PDF';
      }
      
      // Try to find the actual source file
      final sourceFilePath = _extractSourceFilePath(embeddedPath);
      if (sourceFilePath != null) {
        final actualSourceFile = File(sourceFilePath);
        if (await actualSourceFile.exists()) {
          // Perform real byte extraction
          return await _performRealByteExtraction(actualSourceFile, outputPath, fileType);
        }
      }
      
      // If source file doesn't exist, try to find it in memory sectors
      return await _recoverFromMemorySectors(outputPath, fileType, embeddedPath);
      
    } catch (e) {
      print('Error extracting embedded file: $e');
      return false;
    }
  }

  Future<bool> _performRealByteExtraction(File sourceFile, String outputPath, String fileType) async {
    try {
      // Read file in chunks to avoid memory issues
      final fileSize = await sourceFile.length();
      if (fileSize > 100 * 1024 * 1024) { // Skip files larger than 100MB
        return false;
      }
      
      final bytes = await sourceFile.readAsBytes();
      final signature = _getFileSignature(fileType);
      
      if (signature != null) {
        // Find the file signature
        for (int i = 0; i <= bytes.length - signature.length; i++) {
          bool found = true;
          for (int j = 0; j < signature.length; j++) {
            if (bytes[i + j] != signature[j]) {
              found = false;
              break;
            }
          }
          
          if (found) {
            // Extract the file data
            final extractedBytes = await _extractFileData(bytes, i, fileType);
            if (extractedBytes.isNotEmpty) {
              final outputFile = File(outputPath);
              await outputFile.writeAsBytes(extractedBytes);
              print('Successfully extracted $fileType file: ${extractedBytes.length} bytes');
              return true;
            }
          }
        }
      }
      
      return false;
    } catch (e) {
      print('Error in real byte extraction: $e');
      return false;
    }
  }

  Future<bool> _recoverFromMemorySectors(String outputPath, String fileType, String embeddedPath) async {
    try {
      // Search for the file in memory sectors and cache
      final memoryPaths = [
        '/data/local/tmp',
        '/cache',
        '/tmp',
        '/storage/emulated/0/.cache',
        '/storage/emulated/0/.thumbnails',
        '/data/system',
        '/data/misc',
      ];
      
      final signature = _getFileSignature(fileType);
      if (signature == null) return false;
      
      for (final memoryPath in memoryPaths) {
        try {
          final directory = Directory(memoryPath);
          if (!await directory.exists()) continue;
          
          await for (final entity in directory.list(recursive: true)) {
            if (entity is File) {
              try {
                final stat = await entity.stat();
                if (stat.size < 1024 || stat.size > 50 * 1024 * 1024) continue;
                
                final bytes = await File(entity.path).readAsBytes();
                
                // Search for file signature
                for (int i = 0; i <= bytes.length - signature.length; i++) {
                  bool found = true;
                  for (int j = 0; j < signature.length; j++) {
                    if (bytes[i + j] != signature[j]) {
                      found = false;
                      break;
                    }
                  }
                  
                  if (found) {
                    final extractedBytes = await _extractFileData(bytes, i, fileType);
                    if (extractedBytes.isNotEmpty) {
                      final outputFile = File(outputPath);
                      await outputFile.writeAsBytes(extractedBytes);
                      print('Recovered $fileType from memory sector: ${entity.path}');
                      return true;
                    }
                  }
                }
              } catch (e) {
                continue;
              }
            }
          }
        } catch (e) {
          continue;
        }
      }
      
      return false;
    } catch (e) {
      print('Error recovering from memory sectors: $e');
      return false;
    }
  }

  List<int>? _getFileSignature(String fileType) {
    switch (fileType) {
      case 'JPEG':
        return [0xFF, 0xD8, 0xFF];
      case 'PNG':
        return [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];
      case 'GIF':
        return [0x47, 0x49, 0x46, 0x38, 0x37, 0x61];
      case 'PDF':
        return [0x25, 0x50, 0x44, 0x46];
      default:
        return null;
    }
  }

  Future<List<int>> _extractFileData(List<int> bytes, int offset, String fileType) async {
    switch (fileType) {
      case 'JPEG':
        // Look for JPEG end marker (0xFF, 0xD9)
        for (int i = offset; i < bytes.length - 1; i++) {
          if (bytes[i] == 0xFF && bytes[i + 1] == 0xD9) {
            return bytes.sublist(offset, i + 2);
          }
        }
        return bytes.sublist(offset, bytes.length);
        
      case 'PNG':
        // Look for PNG IEND chunk
        for (int i = offset; i < bytes.length - 7; i++) {
          if (bytes[i] == 0x49 && bytes[i + 1] == 0x45 && bytes[i + 2] == 0x4E && bytes[i + 3] == 0x44) {
            return bytes.sublist(offset, i + 8);
          }
        }
        return bytes.sublist(offset, bytes.length);
        
      case 'GIF':
        // Look for GIF end marker (0x3B)
        for (int i = offset; i < bytes.length; i++) {
          if (bytes[i] == 0x3B) {
            return bytes.sublist(offset, i + 1);
          }
        }
        return bytes.sublist(offset, bytes.length);
        
      case 'PDF':
        // Look for PDF end marker (%%EOF)
        for (int i = offset; i < bytes.length - 5; i++) {
          if (bytes[i] == 0x0A && bytes[i + 1] == 0x25 && bytes[i + 2] == 0x25 && bytes[i + 3] == 0x45 && bytes[i + 4] == 0x4F && bytes[i + 5] == 0x46) {
            return bytes.sublist(offset, i + 6);
          }
        }
        return bytes.sublist(offset, bytes.length);
        
      default:
        return bytes.sublist(offset, bytes.length);
    }
  }

  Future<String?> _findAlternativeFile(String originalPath) async {
    try {
      final fileName = _getFileName(originalPath);
      
      // Search in most common directories first (non-recursive for speed)
      final searchPaths = [
        '/storage/emulated/0/Download',
        '/storage/emulated/0/Documents',
        '/storage/emulated/0/Pictures',
        '/storage/emulated/0/DCIM',
      ];
      
      for (final searchPath in searchPaths) {
        try {
          final directory = Directory(searchPath);
          if (!await directory.exists()) continue;
          
          // Non-recursive search for speed
          await for (final entity in directory.list(recursive: false)) {
            if (entity is File) {
              final entityName = _getFileName(entity.path);
              if (entityName == fileName) {
                return entity.path;
              }
            }
          }
        } catch (e) {
          continue;
        }
      }
      
      return null;
    } catch (e) {
      return null;
    }
  }

  void _showDeleteDialog(BuildContext context, List<dynamic> items, Map<String, dynamic> args) {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('Delete Files'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Are you sure you want to delete ${_selectedItems.length} selected files?'),
              const SizedBox(height: 16),
              const Text('Choose deletion method:', style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              const Text('• Normal: Quick deletion (can be recovered)'),
              const Text('• Secure 1-pass: Overwrite once with random data'),
              const Text('• Secure 3-pass: Overwrite 3 times (recommended)'),
              const Text('• Secure 7-pass: Overwrite 7 times (DoD standard)'),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => _performDeletion(context, items, args, 0), // Normal deletion
              child: const Text('Normal Delete'),
            ),
            TextButton(
              onPressed: () => _performDeletion(context, items, args, 1), // 1-pass secure
              child: const Text('Secure 1-pass'),
            ),
            TextButton(
              onPressed: () => _performDeletion(context, items, args, 3), // 3-pass secure
              child: const Text('Secure 3-pass'),
            ),
            TextButton(
              onPressed: () => _performDeletion(context, items, args, 7), // 7-pass secure
              child: const Text('Secure 7-pass'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _performDeletion(BuildContext context, List<dynamic> items, Map<String, dynamic> args, int passes) async {
    Navigator.pop(context);
    
    // Get paths of selected files
    List<String> pathsToDelete = [];
    for (int index in _selectedItems) {
      if (index < items.length) {
        final item = items[index] as Map<String, dynamic>;
        pathsToDelete.add(item['path'] as String);
      }
    }
    
    try {
      int deletedCount;
      String method;
      
      if (passes == 0) {
        // Normal deletion
        deletedCount = await RustApi.deleteItems(pathsToDelete);
        method = 'deleted';
      } else {
        // Secure deletion
        deletedCount = await RustApi.secureDeleteItems(pathsToDelete, passes);
        method = 'securely deleted';
      }
      
      if (mounted && _scaffoldMessenger != null) {
        _scaffoldMessenger!.showSnackBar(
          SnackBar(
            content: Text('Successfully $method $deletedCount files'),
            backgroundColor: Colors.green,
          ),
        );
        
        // Remove deleted items from the list and refresh
        setState(() {
          final remaining = <Map<String, dynamic>>[];
          for (var i = 0; i < items.length; i++) {
            final it = items[i] as Map<String, dynamic>;
            if (!pathsToDelete.contains(it['path'])) {
              remaining.add(it);
            }
          }
          // replace list in-place
          (args)['items'] = remaining;
          _selectedItems.clear();
        });
      }
    } catch (e) {
      if (mounted && _scaffoldMessenger != null) {
        _scaffoldMessenger!.showSnackBar(
          SnackBar(
            content: Text('Failed to delete files: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final args = (ModalRoute.of(context)!.settings.arguments as Map?) ?? {};
    final items = (args['items'] as List?) ?? [];
    final task = args['task'] as String? ?? '';
    final summary = args['summary'] as String? ?? '';
    final comprehensiveResult = args['comprehensive_result'];

    // If this is a comprehensive scan, show the comprehensive results view
    if (task == 'comprehensive_scan' && comprehensiveResult != null) {
      return _buildComprehensiveResultsView(context, comprehensiveResult, summary);
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Results'),
        actions: [
          if (_selectedItems.isNotEmpty)
            TextButton(
              onPressed: () {
                _showDeleteDialog(context, items, args.cast<String, dynamic>());
              },
              child: const Text('Delete Selected'),
            ),
        ],
      ),
      body: Column(
        children: [
          // Summary card
          if (summary.isNotEmpty)
            Card(
              margin: const EdgeInsets.all(16),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Icon(
                      task == 'duplicates' ? Icons.copy_all : Icons.sd_storage,
                      color: const Color(0xFF2E7D8A),
                      size: 32,
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            task == 'duplicates'
                                ? 'Duplicate Files Found'
                                : 'Large Files Found',
                            style: const TextStyle(
                                fontSize: 18, fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 4),
                          Text(summary),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

          // Results list
          Expanded(
            child: items.isEmpty
                ? const Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.search_off, size: 64, color: Colors.grey),
                        SizedBox(height: 16),
                        Text('No files found',
                            style: TextStyle(fontSize: 18, color: Colors.grey)),
                      ],
                    ),
                  )
                : ListView.builder(
                    itemCount: items.length,
                    itemBuilder: (context, index) {
                      final item = items[index] as Map<String, dynamic>;
                      final path = item['path'] as String? ?? '';
                      final size = item['size'] as int? ?? 0;
                      final group = item['group'] as String?;
                      final isSelected = _selectedItems.contains(index);

                      return Card(
                        margin: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 4),
                        child: InkWell(
                          onTap: () {
                            setState(() {
                              if (isSelected) {
                                _selectedItems.remove(index);
                              } else {
                                _selectedItems.add(index);
                              }
                            });
                          },
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Row(
                              children: [
                                Checkbox(
                                  value: isSelected,
                                  onChanged: (value) {
                                    setState(() {
                                      if (value == true) {
                                        _selectedItems.add(index);
                                      } else {
                                        _selectedItems.remove(index);
                                      }
                                    });
                                  },
                                ),
                                const SizedBox(width: 8),
                                // File preview
                                Column(
                                  children: [
                                    FilePreviewWidget(
                                      filePath: path,
                                      size: 60,
                                      isSelected: isSelected,
                                      onTap: () {
                                        final mimeType = lookupMimeType(path);
                                        if (mimeType?.startsWith('image/') ?? false) {
                                          showDialog(
                                            context: context,
                                            builder: (context) => ImagePreviewDialog(imagePath: path),
                                          );
                                        }
                                      },
                                    ),
                                    const SizedBox(height: 4),
                                    // File type indicator
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: _getFileTypeColor(lookupMimeType(path)),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Text(
                                        _getFileTypeLabel(lookupMimeType(path)),
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 10,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(width: 12),
                                // File info
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      // File name (prominent)
                                      Text(
                                        _getFileName(path),
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                          fontSize: 16,
                                          color: Colors.black87,
                                        ),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      const SizedBox(height: 6),
                                      // File path (secondary)
                                      Row(
                                        children: [
                                          Icon(
                                            Icons.folder_outlined,
                                            size: 14,
                                            color: Colors.grey[500],
                                          ),
                                          const SizedBox(width: 4),
                                          Expanded(
                                            child: Text(
                                              _getDirectoryPath(path),
                                              style: TextStyle(
                                                color: Colors.grey[600], 
                                                fontSize: 12,
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        ],
                                      ),
                                      if (group != null) ...[
                                        const SizedBox(height: 4),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: Colors.blue.shade50,
                                            borderRadius: BorderRadius.circular(12),
                                            border: Border.all(color: Colors.blue.shade200),
                                          ),
                                          child: Text(
                                            'Duplicate Group: $group',
                                            style: TextStyle(
                                              color: Colors.blue[700], 
                                              fontSize: 11,
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                // File size
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(
                                      _formatBytes(size),
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                        fontSize: 14,
                                        color: Colors.black87,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${size} bytes',
                                      style: TextStyle(
                                        color: Colors.grey[500],
                                        fontSize: 10,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  double _minFileSize = 1.0; // MB
  int _maxBigFiles = 50;
  bool _includeHiddenFiles = false;
  bool _scanSubdirectories = true;
  List<String> _excludedExtensions = ['exe', 'dll', 'sys'];

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _minFileSize = prefs.getDouble('min_file_size_mb') ?? 1.0;
      _maxBigFiles = prefs.getInt('max_big_files') ?? 50;
      _includeHiddenFiles = prefs.getBool('include_hidden_files') ?? false;
      _scanSubdirectories = prefs.getBool('scan_subdirectories') ?? true;
      _excludedExtensions = prefs.getStringList('excluded_exts') ?? ['exe','dll','sys'];
    });
  }

  Future<void> _saveSettings() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('min_file_size_mb', _minFileSize);
    await prefs.setInt('max_big_files', _maxBigFiles);
    await prefs.setBool('include_hidden_files', _includeHiddenFiles);
    await prefs.setBool('scan_subdirectories', _scanSubdirectories);
    await prefs.setStringList('excluded_exts', _excludedExtensions);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Settings saved')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Duplicate scan settings
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Duplicate Scan Settings',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 16),

                  // Minimum file size
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                            'Minimum file size: ${_minFileSize.toStringAsFixed(1)} MB'),
                      ),
                      Expanded(
                        child: Slider(
                          value: _minFileSize,
                          min: 0.1,
                          max: 100.0,
                          divisions: 99,
                          onChanged: (value) {
                            setState(() => _minFileSize = value);
                          },
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 16),

                  // Include hidden files
                  SwitchListTile(
                    title: const Text('Include hidden files'),
                    subtitle:
                        const Text('Scan files and folders starting with .'),
                    value: _includeHiddenFiles,
                    onChanged: (value) {
                      setState(() => _includeHiddenFiles = value);
                    },
                  ),

                  // Scan subdirectories
                  SwitchListTile(
                    title: const Text('Scan subdirectories'),
                    subtitle: const Text('Include files in subfolders'),
                    value: _scanSubdirectories,
                    onChanged: (value) {
                      setState(() => _scanSubdirectories = value);
                    },
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 16),

          // Big files settings
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Big Files Settings',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 16),

                  // Number of files to show
                  Row(
                    children: [
                      Expanded(
                        child: Text('Show top $_maxBigFiles largest files'),
                      ),
                      Expanded(
                        child: Slider(
                          value: _maxBigFiles.toDouble(),
                          min: 10,
                          max: 200,
                          divisions: 19,
                          onChanged: (value) {
                            setState(() => _maxBigFiles = value.round());
                          },
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 16),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: ElevatedButton.icon(
                      onPressed: _saveSettings,
                      icon: const Icon(Icons.save),
                      label: const Text('Save Settings'),
                    ),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 16),

          // Excluded extensions
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Excluded Extensions',
                        style: TextStyle(
                            fontSize: 18, fontWeight: FontWeight.w600),
                      ),
                      TextButton.icon(
                        onPressed: () {
                          showDialog(
                            context: context,
                            builder: (context) {
                              String newExt = '';
                              return AlertDialog(
                                title: const Text('Add Extension'),
                                content: TextField(
                                  decoration: const InputDecoration(
                                    labelText: 'Extension (without dot)',
                                    hintText: 'e.g., exe, dll, sys',
                                  ),
                                  onChanged: (value) =>
                                      newExt = value.toLowerCase(),
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(context),
                                    child: const Text('Cancel'),
                                  ),
                                  TextButton(
                                    onPressed: () {
                                      if (newExt.isNotEmpty &&
                                          !_excludedExtensions
                                              .contains(newExt)) {
                                        setState(() =>
                                            _excludedExtensions.add(newExt));
                                      }
                                      Navigator.pop(context);
                                    },
                                    child: const Text('Add'),
                                  ),
                                ],
                              );
                            },
                          );
                        },
                        icon: const Icon(Icons.add),
                        label: const Text('Add'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _excludedExtensions.map((ext) {
                      return Chip(
                        label: Text(ext),
                        onDeleted: () {
                          setState(() => _excludedExtensions.remove(ext));
                        },
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 16),

          // Reset settings
          Card(
            child: ListTile(
              leading: const Icon(Icons.restore, color: Colors.orange),
              title: const Text('Reset to Defaults'),
              subtitle: const Text('Restore all settings to default values'),
              onTap: () {
                showDialog(
                  context: context,
                  builder: (context) => AlertDialog(
                    title: const Text('Reset Settings'),
                    content: const Text(
                        'Are you sure you want to reset all settings to default values?'),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Cancel'),
                      ),
                      TextButton(
                        onPressed: () {
                          setState(() {
                            _minFileSize = 1.0;
                            _maxBigFiles = 50;
                            _includeHiddenFiles = false;
                            _scanSubdirectories = true;
                            _excludedExtensions = ['exe', 'dll', 'sys'];
                          });
                          Navigator.pop(context);
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                                content: Text('Settings reset to defaults')),
                          );
                        },
                        child: const Text('Reset'),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
