// Real file scanning API
import 'dart:io';
import 'dart:math' as math;
import 'dart:math';

// Define the structs
class ScanRequest {
  final List<String> roots;
  final String task;
  final int minSizeBytes;

  ScanRequest({
    required this.roots,
    required this.task,
    required this.minSizeBytes,
  });
}

class ScanItem {
  final String path;
  final int size;
  final String? groupId;

  ScanItem({
    required this.path,
    required this.size,
    this.groupId,
  });
}

class ScanResult {
  final List<ScanItem> items;
  final String summary;
  final List<List<String>> duplicates;
  final int totalSize;
  final int duplicateSize;

  ScanResult({
    required this.items,
    required this.summary,
    required this.duplicates,
    required this.totalSize,
    required this.duplicateSize,
  });
}

// Real file scanning API
class RustApi {
  static Future<String> wipexVersion() async {
    return "wipeX 0.1.0";
  }

  static Future<ScanResult> runScan(ScanRequest request) async {
    try {
      List<ScanItem> items = [];
      List<List<String>> duplicates = [];
      String summary = '';
      int totalSize = 0;
      int duplicateSize = 0;
      
      if (request.task == 'duplicates') {
        // Real duplicate scanning
        final result = await _scanDuplicates(request.roots.first, request.minSizeBytes);
        items = result['items'] as List<ScanItem>;
        duplicates = result['duplicates'] as List<List<String>>;
        totalSize = result['totalSize'] as int;
        duplicateSize = result['duplicateSize'] as int;
        summary = 'Found ${duplicates.length} duplicate groups, ${_formatBytes(duplicateSize)} can be freed';
      } else if (request.task == 'big_files') {
        // Real big files scanning
        final result = await _scanBigFiles(request.roots.first);
        items = result['items'] as List<ScanItem>;
        totalSize = result['totalSize'] as int;
        summary = 'Found ${items.length} large files, ${_formatBytes(totalSize)} total';
      } else if (request.task == 'all_files') {
        // List all files from all provided roots
        final aggregated = <ScanItem>[];
        int aggSize = 0;
        for (final root in request.roots) {
          final result = await _scanAllFiles(root, request.minSizeBytes);
          aggregated.addAll((result['items'] as List<ScanItem>));
          aggSize += (result['totalSize'] as int);
        }
        // Sort by size desc
        aggregated.sort((a, b) => b.size.compareTo(a.size));
        items = aggregated;
        totalSize = aggSize;
        summary = 'Indexed ${items.length} files, total ${_formatBytes(totalSize)}';
      }
      
      return ScanResult(
        items: items,
        summary: summary,
        duplicates: duplicates,
        totalSize: totalSize,
        duplicateSize: duplicateSize,
      );
    } catch (e) {
      // Return empty result on any error
      return ScanResult(
        items: [],
        summary: 'Scan failed: ${e.toString()}',
        duplicates: [],
        totalSize: 0,
        duplicateSize: 0,
      );
    }
  }

  static Future<Map<String, dynamic>> _scanAllFiles(String rootPath, int minSizeBytes) async {
    final directory = Directory(rootPath);
    if (!await directory.exists()) {
      return {
        'items': <ScanItem>[],
        'totalSize': 0,
      };
    }

    final items = <ScanItem>[];
    int totalSize = 0;
    int fileCount = 0;

    try {
      await for (final entity in directory.list(recursive: true, followLinks: false)) {
        if (entity is File) {
          try {
            final stat = await entity.stat();
            if (stat.size < minSizeBytes) continue;
            // Limit guard to avoid extremely long scans
            fileCount++;
            if (fileCount > 20000) break;
            items.add(ScanItem(path: entity.path, size: stat.size, groupId: null));
            totalSize += stat.size;
          } catch (_) {
            continue;
          }
        }
      }
    } catch (_) {}

    return {
      'items': items,
      'totalSize': totalSize,
    };
  }

  static Future<Map<String, dynamic>> _scanDuplicates(String rootPath, int minSizeBytes) async {
    final directory = Directory(rootPath);
    if (!await directory.exists()) {
      return {
        'items': <ScanItem>[],
        'duplicates': <List<String>>[],
        'totalSize': 0,
        'duplicateSize': 0,
      };
    }

    // First pass: collect files by size only (much faster)
    Map<int, List<FileInfo>> sizeGroups = {};
    int totalSize = 0;
    int fileCount = 0;

    try {
      await for (final entity in directory.list(recursive: true)) {
        if (entity is File) {
          try {
            final stat = await entity.stat();
            if (stat.size >= minSizeBytes) {
              totalSize += stat.size;
              fileCount++;
              
              // Limit scan to prevent extremely long scans
              if (fileCount > 10000) {
                break;
              }
              
              final fileInfo = FileInfo(
                path: entity.path,
                size: stat.size,
                hash: '', // Will calculate hash only for potential duplicates
              );
              
              sizeGroups.putIfAbsent(stat.size, () => []).add(fileInfo);
            }
          } catch (e) {
            // Skip files that can't be read
            continue;
          }
        }
      }
    } catch (e) {
      // If directory listing fails, return empty results
      return {
        'items': <ScanItem>[],
        'duplicates': <List<String>>[],
        'totalSize': 0,
        'duplicateSize': 0,
      };
    }

    // Second pass: only hash files that have the same size (potential duplicates)
    Map<String, List<FileInfo>> hashGroups = {};
    
    for (final sizeGroup in sizeGroups.values) {
      if (sizeGroup.length > 1) {
        // Only hash files that have the same size
        for (final fileInfo in sizeGroup) {
          final file = File(fileInfo.path);
          final hash = await _getFileHash(file);
          final key = '${fileInfo.size}_$hash';
          hashGroups.putIfAbsent(key, () => []).add(FileInfo(
            path: fileInfo.path,
            size: fileInfo.size,
            hash: hash,
          ));
        }
      }
    }

    // Find actual duplicates
    List<ScanItem> items = [];
    List<List<String>> duplicates = [];
    int duplicateSize = 0;

    for (final group in hashGroups.values) {
      if (group.length > 1) {
        // This is a duplicate group
        final groupId = 'Group_${duplicates.length + 1}';
        final groupSize = group.first.size;
        duplicateSize += groupSize * (group.length - 1); // Size that can be freed
        
        List<String> duplicatePaths = [];
        for (final fileInfo in group) {
          items.add(ScanItem(
            path: fileInfo.path,
            size: fileInfo.size,
            groupId: groupId,
          ));
          duplicatePaths.add(fileInfo.path.split('\\').last);
        }
        duplicates.add(duplicatePaths);
      }
    }

    return {
      'items': items,
      'duplicates': duplicates,
      'totalSize': totalSize,
      'duplicateSize': duplicateSize,
    };
  }

  static Future<Map<String, dynamic>> _scanBigFiles(String rootPath) async {
    final directory = Directory(rootPath);
    if (!await directory.exists()) {
      return {
        'items': <ScanItem>[],
        'totalSize': 0,
      };
    }

    List<FileInfo> allFiles = [];

    int fileCount = 0;
    try {
      await for (final entity in directory.list(recursive: true)) {
        if (entity is File) {
          try {
            final stat = await entity.stat();
            allFiles.add(FileInfo(
              path: entity.path,
              size: stat.size,
              hash: '',
            ));
            
            // Limit scan to prevent extremely long scans
            fileCount++;
            if (fileCount > 5000) {
              break;
            }
          } catch (e) {
            // Skip files that can't be read
            continue;
          }
        }
      }
    } catch (e) {
      // If directory listing fails, return empty results
      return {
        'items': <ScanItem>[],
        'totalSize': 0,
      };
    }

    // Sort by size and take top 50
    allFiles.sort((a, b) => b.size.compareTo(a.size));
    final topFiles = allFiles.take(50).toList();

    List<ScanItem> items = [];
    int totalSize = 0;

    for (final fileInfo in topFiles) {
      items.add(ScanItem(
        path: fileInfo.path,
        size: fileInfo.size,
        groupId: null,
      ));
      totalSize += fileInfo.size;
    }

    return {
      'items': items,
      'totalSize': totalSize,
    };
  }

  static Future<String> _getFileHash(File file) async {
    try {
      // Use a faster hash method - only read first 1KB and last 1KB
      final stat = await file.stat();
      if (stat.size == 0) return 'empty';
      
      int hash = stat.size;
      
      // Read first 1KB
      final firstBytes = await file.openRead(0, math.min(1024, stat.size)).first;
      for (int i = 0; i < firstBytes.length; i++) {
        hash = hash * 31 + firstBytes[i];
      }
      
      // Read last 1KB if file is larger than 2KB
      if (stat.size > 2048) {
        final lastBytes = await file.openRead(math.max(0, stat.size - 1024), stat.size).first;
        for (int i = 0; i < lastBytes.length; i++) {
          hash = hash * 31 + lastBytes[i];
        }
      }
      
      return hash.toString();
    } catch (e) {
      return 'error';
    }
  }

  static String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
  }

  static Future<int> deleteItems(List<String> paths) async {
    int deletedCount = 0;
    
    for (final path in paths) {
      try {
        final file = File(path);
        if (await file.exists()) {
          await file.delete();
          deletedCount++;
        }
      } catch (e) {
        // Continue with other files even if one fails
        continue;
      }
    }
    
    return deletedCount;
  }

  static Future<int> secureDeleteItems(List<String> paths, int passes) async {
    try {
      // For now, simulate secure deletion by doing multiple regular deletions
      // This is a temporary implementation until FFI is properly set up
      int deletedCount = 0;
      
      for (final path in paths) {
        try {
          final file = File(path);
          if (await file.exists()) {
            // Simulate secure deletion by overwriting with random data
            final random = Random();
            final bytes = List.generate(1024, (index) => random.nextInt(256));
            
            // Write random data multiple times based on passes
            for (int pass = 0; pass < passes; pass++) {
              await file.writeAsBytes(bytes);
            }
            
            // Finally delete the file
            await file.delete();
            deletedCount++;
          }
        } catch (e) {
          // Continue with other files even if one fails
          continue;
        }
      }
      
      return deletedCount;
    } catch (e) {
      // Fallback to regular deletion if secure deletion fails
      return await deleteItems(paths);
    }
  }
}

class FileInfo {
  final String path;
  final int size;
  final String hash;

  FileInfo({
    required this.path,
    required this.size,
    required this.hash,
  });
}
