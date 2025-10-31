import 'dart:io';
import 'package:flutter/foundation.dart';
import 'dart:async';

// Centralized logging function
void log(String message) => debugPrint('[${DateTime.now()}] FileCleanupService - $message');

class FileCleanupService {
  static final FileCleanupService _instance = FileCleanupService._internal();
  factory FileCleanupService() => _instance;
  FileCleanupService._internal();

  // Map to store file paths and their creation timestamps
  final Map<String, DateTime> _tempFiles = {};
  Timer? _cleanupTimer;
  static const Duration _cleanupInterval = Duration(minutes: 30); // Check every 30 minutes
  static const Duration _fileRetentionPeriod = Duration(hours: 6); // Changed to 6 hours

  // Initialize the cleanup service
  void initialize() {
    if (_cleanupTimer == null) {
      _cleanupTimer = Timer.periodic(_cleanupInterval, (timer) {
        _cleanupOldFiles();
      });
      log('File cleanup service initialized with interval: $_cleanupInterval');
    }
  }

  // Register a temporary file
  void registerTempFile(String filePath) {
    _tempFiles[filePath] = DateTime.now();
    log('Registered temporary file: $filePath');
  }

  // Cleanup old files
  void _cleanupOldFiles() {
    final now = DateTime.now();
    final filesToRemove = <String>[];

    for (var entry in _tempFiles.entries) {
      final filePath = entry.key;
      final creationTime = entry.value;
      final age = now.difference(creationTime);

      if (age > _fileRetentionPeriod) {
        filesToRemove.add(filePath);
      }
    }

    for (var filePath in filesToRemove) {
      try {
        final file = File(filePath);
        if (file.existsSync()) {
          file.deleteSync();
          log('Deleted old temporary file: $filePath');
        }
        _tempFiles.remove(filePath);
      } catch (e) {
        log('Error deleting temporary file $filePath: $e');
      }
    }

    log('Cleanup completed. Remaining temp files: ${_tempFiles.length}');
  }

  // Manual cleanup (e.g., on app shutdown)
  void dispose() {
    _cleanupTimer?.cancel();
    _cleanupOldFiles(); // Final cleanup
    _tempFiles.clear();
    log('File cleanup service disposed');
  }
}