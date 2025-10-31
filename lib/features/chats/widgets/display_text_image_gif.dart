import 'package:audioplayers/audioplayers.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:zerotrace/common/message_enum.dart';
import 'package:zerotrace/features/chats/widgets/video_player_item.dart';
import 'package:zerotrace/features/chats/encryption/encryption_service.dart';
import 'package:zerotrace/features/chats/encryption/file_cleanup_service.dart';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'dart:convert';
import 'dart:math';
import 'package:connectivity_plus/connectivity_plus.dart'; // Added for network check

void log(String message) => debugPrint('[${DateTime.now()}] $message');

const darkBlue = Color.fromARGB(255, 5, 71, 202);

class DisplayTextImageGIF extends StatefulWidget {
  final String message;
  final MessageEnum type;
  final bool isMe;
  final String receiverUserId;

  const DisplayTextImageGIF({
    super.key,
    required this.message,
    required this.type,
    required this.isMe,
    required this.receiverUserId,
  });

  @override
  _DisplayTextImageGIFState createState() => _DisplayTextImageGIFState();
}

class _DisplayTextImageGIFState extends State<DisplayTextImageGIF> {
  AudioPlayer? _audioPlayer;
  bool _isPlaying = false;
  double _audioPosition = 0.0;
  double _audioDuration = 0.0;
  String? _decryptedMediaPath; // Unified path for all media types
  Future<File?>? _decryptedFuture; // Cached future for media decryption
  final EncryptionService _encryptionService = EncryptionService();
  final FileCleanupService _fileCleanupService = FileCleanupService();

  @override
  void initState() {
    super.initState();
    _audioPlayer = AudioPlayer();
    _audioPlayer!.onPlayerStateChanged.listen((state) {
      if (mounted) {
        setState(() {
          _isPlaying = state == PlayerState.playing;
        });
      }
    });
    _audioPlayer!.onPositionChanged.listen((position) {
      if (mounted) {
        setState(() {
          _audioPosition = position.inSeconds.toDouble();
        });
      }
    });
    _audioPlayer!.onDurationChanged.listen((duration) {
      if (mounted) {
        setState(() {
          _audioDuration = duration.inSeconds.toDouble();
        });
      }
    });
    _fileCleanupService.initialize();

    // Initialize the future only once in initState
    if (widget.type != MessageEnum.text && widget.type != MessageEnum.gif) {
      _decryptedFuture = _downloadAndDecryptFile(widget.message, widget.receiverUserId);
      _decryptedFuture!.then((file) {
        if (file != null && mounted) {
          setState(() {
            _decryptedMediaPath = file.path;
          });
        }
      }).catchError((e) {
        log('Initialization error for ${widget.type.name}: $e');
      });
    }
    log('DisplayTextImageGIF initialized: Type=${widget.type.name}, isMe=${widget.isMe}');
  }

  @override
  void dispose() {
    _audioPlayer?.stop();
    _audioPlayer?.dispose();
    _fileCleanupService.dispose();
    log('DisplayTextImageGIF disposed');
    super.dispose();
  }

  Future<File?> _downloadAndDecryptFile(String message, String receiverUserId) async {
    File? encryptedFile;
    File? decryptedFile;
    RandomAccessFile? fileHandle;
    const maxRetries = 3;
    const baseDownloadTimeoutSeconds = 60; // Increased timeout for reliability

    try {
      // Network connectivity check
      final connectivityResult = await Connectivity().checkConnectivity();
      if (connectivityResult == ConnectivityResult.none) {
        log('No network connectivity available');
        throw Exception('No network connectivity available');
      }
      log('Network connectivity confirmed: $connectivityResult');

      final lastColonIndex = message.lastIndexOf(':');
      if (lastColonIndex == -1) {
        log('Invalid message format: No IV found in $message');
        throw Exception('Invalid message format');
      }
      final url = message.substring(0, lastColonIndex);
      final ivBase64 = message.substring(lastColonIndex + 1);
      log('Extracted URL: $url, IV: $ivBase64');

      final uri = Uri.parse(url);
      if (!uri.isAbsolute) {
        log('Invalid URL: $url');
        throw Exception('Invalid URL');
      }

      // Firebase Storage URL debugging
      if (!url.contains('firebasestorage.googleapis.com') || !url.contains('alt=media') || !url.contains('token=')) {
        log('Firebase Storage URL may be malformed or missing required parameters: $url');
        throw Exception('Invalid Firebase Storage URL structure');
      }
      log('Firebase Storage URL validated: $url');

      final tempDir = await getTemporaryDirectory();
      encryptedFile = File('${tempDir.path}/temp_enc_${DateTime.now().millisecondsSinceEpoch}');

      // Download phase with improved timeout and backoff
      int attempt = 1;
      int downloadedSize = 0;
      while (attempt <= maxRetries) {
        try {
          final timeoutDuration = Duration(seconds: baseDownloadTimeoutSeconds + (20 * (attempt - 1)));
          log('Attempting download $attempt with timeout: ${timeoutDuration.inSeconds}s');
          final response = await http.get(uri).timeout(timeoutDuration);
          if (response.statusCode == 200) {
            downloadedSize = response.bodyBytes.length;
            await encryptedFile.writeAsBytes(response.bodyBytes);
            _fileCleanupService.registerTempFile(encryptedFile.path);
            log('Encrypted file downloaded: ${encryptedFile.path}, size: $downloadedSize bytes');
            break;
          } else {
            log('Download attempt $attempt failed: Status ${response.statusCode}');
            if (attempt == maxRetries) throw Exception('Failed to download file after $maxRetries attempts');
          }
        } catch (e) {
          log('Download attempt $attempt error: $e');
          if (attempt == maxRetries) throw Exception('Download failed after $maxRetries attempts: $e');
          final backoffDelay = Duration(seconds: pow(2, attempt).toInt()); // Exponential backoff: 2s, 4s, 8s
          log('Waiting ${backoffDelay.inSeconds}s before retry $attempt');
          await Future.delayed(backoffDelay);
        }
        attempt++;
      }

      if (downloadedSize < 16) {
        log('Downloaded file too small: $downloadedSize bytes');
        throw Exception('Downloaded file too small to contain valid data');
      }

      // Decryption phase
      final chatKey = await _encryptionService.getChatKeyWithECC(receiverUserId);
      log('Chat key retrieved for decryption');
      int decryptAttempt = 1;
      while (decryptAttempt <= maxRetries) {
        try {
          final (decrypted, handle) = await _encryptionService.decryptFile(encryptedFile, ivBase64, chatKey);
          decryptedFile = decrypted;
          fileHandle = handle;
          if (decryptedFile != null) {
            _fileCleanupService.registerTempFile(decryptedFile.path);
            log('File decrypted: ${decryptedFile.path}');
            return decryptedFile; // Return decrypted file
          } else {
            log('Decryption returned null file on attempt $decryptAttempt');
            if (decryptAttempt == maxRetries) throw Exception('Decryption failed after $maxRetries attempts');
          }
        } catch (e) {
          log('Decryption attempt $decryptAttempt failed: $e');
          if (decryptAttempt == maxRetries) throw Exception('Decryption failed after $maxRetries attempts: $e');
          await Future.delayed(Duration(milliseconds: 1000)); // Increased delay for decryption retries
        }
        decryptAttempt++;
      }
      return null; // Fallback return
    } catch (e) {
      log('Error in _downloadAndDecryptFile: $e');
      rethrow; // Rethrow to ensure caller handles the error
    } finally {
      if (fileHandle != null) {
        await fileHandle.close();
        log('Closed RandomAccessFile handle');
      }
      // Only clean up encrypted file if decryption fails or is not needed
      if (encryptedFile != null && encryptedFile.existsSync() && decryptedFile == null) {
        await encryptedFile.delete();
        log('Cleaned up encrypted file: ${encryptedFile.path}');
      }
    }
  }

  Future<void> _playAudio() async {
    try {
      if (_decryptedMediaPath != null && File(_decryptedMediaPath!).existsSync()) {
        if (_isPlaying) {
          await _audioPlayer!.pause();
          log('Audio paused');
        } else {
          await _audioPlayer!.play(DeviceFileSource(_decryptedMediaPath!));
          log('Audio playing from cached path: $_decryptedMediaPath');
        }
      } else {
        final decryptedFile = await _decryptedFuture;
        if (decryptedFile == null) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Failed to decrypt audio')),
          );
          return;
        }
        _decryptedMediaPath = decryptedFile.path;
        if (_isPlaying) {
          await _audioPlayer!.pause();
          log('Audio paused');
        } else {
          await _audioPlayer!.play(DeviceFileSource(decryptedFile.path));
          log('Audio playing from newly decrypted path: ${decryptedFile.path}');
        }
      }
    } catch (e) {
      log('Audio error: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Audio error: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: widget.isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
      children: [
        Flexible(
          child: widget.type == MessageEnum.text
              ? Text(widget.message, style: const TextStyle(fontSize: 16))
              : widget.type == MessageEnum.audio
                  ? Container(
                      padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            Colors.black.withOpacity(0.3),
                            Colors.black.withOpacity(0.1),
                          ],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(8),
                        boxShadow: [
                          BoxShadow(
                            color: darkBlue.withOpacity(0.2),
                            blurRadius: 4,
                            offset: const Offset(0, 1),
                          ),
                        ],
                      ),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 6),
                        decoration: BoxDecoration(
                          color: darkBlue.withOpacity(0.8),
                          borderRadius: BorderRadius.circular(6),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.05),
                              blurRadius: 2,
                              offset: const Offset(0, 1),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            GestureDetector(
                              onTap: _playAudio,
                              child: Container(
                                width: 28,
                                height: 28,
                                decoration: BoxDecoration(
                                  color: darkBlue.withOpacity(0.9),
                                  shape: BoxShape.circle,
                                  boxShadow: [
                                    BoxShadow(
                                      color: darkBlue.withOpacity(0.3),
                                      blurRadius: 4,
                                      offset: const Offset(0, 2),
                                    ),
                                  ],
                                ),
                                child: Center(
                                  child: Icon(
                                    _isPlaying ? Icons.pause : Icons.play_arrow,
                                    size: 18,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            SizedBox(
                              width: 100,
                              child: Slider(
                                value: _audioPosition,
                                max: _audioDuration > 0 ? _audioDuration : 1.0,
                                activeColor: Colors.white,
                                inactiveColor: Colors.white.withOpacity(0.2),
                                onChanged: (value) {
                                  setState(() {
                                    _audioPosition = value;
                                    _audioPlayer!.seek(Duration(seconds: value.toInt()));
                                  });
                                },
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              '${_audioPosition.toStringAsFixed(0)}s / ${_audioDuration.toStringAsFixed(0)}s',
                              style: TextStyle(
                                color: Colors.white.withOpacity(0.7),
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  : widget.type == MessageEnum.video
                      ? _buildMediaWidget(
                          future: _decryptedFuture,
                          builder: (file) => VideoPlayerItem(videoUrl: file.path),
                        )
                      : widget.type == MessageEnum.gif
                          ? CachedNetworkImage(imageUrl: widget.message)
                          : _buildMediaWidget(
                              future: _decryptedFuture,
                              builder: (file) => Image.file(file),
                            ),
        ),
      ],
    );
  }

  // Helper method to build media widgets with cached future
  Widget _buildMediaWidget({
    required Future<File?>? future,
    required Widget Function(File) builder,
  }) {
    if (_decryptedMediaPath != null && File(_decryptedMediaPath!).existsSync()) {
      return builder(File(_decryptedMediaPath!));
    }
    return FutureBuilder<File?>(
      future: future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const CircularProgressIndicator();
        }
        if (snapshot.hasData && snapshot.data != null) {
          _decryptedMediaPath = snapshot.data!.path; // Cache the path
          return builder(snapshot.data!);
        }
        return Text('Error loading media: ${snapshot.error ?? "Unknown error"}');
      },
    );
  }
}