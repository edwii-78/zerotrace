import 'dart:io'; // Added to resolve undefined 'File' class
import 'dart:typed_data';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

// Centralized logging function for debugging
void log(String message) => debugPrint('[${DateTime.now()}] CommonFirebaseStorageRepository - $message');

final commonFirebaseStorageRepositoryProvider = Provider(
  (ref) => CommonFirebaseStorageRepository(
    firebaseStorage: FirebaseStorage.instance,
  ),
);

class CommonFirebaseStorageRepository {
  final FirebaseStorage firebaseStorage;

  CommonFirebaseStorageRepository({
    required this.firebaseStorage,
  });

  /// Uploads a file to Firebase Storage and returns the download URL.
  /// This method is only available on non-web platforms.
  Future<String> storeFileToFirebase(String ref, File file) async {
    if (kIsWeb) {
      log('File upload not supported on web platform at path: $ref');
      throw UnsupportedError('File upload is not supported on web platforms.');
    }

    try {
      log('Starting file upload to Firebase Storage at path: $ref');
      log('File path: ${file.path}, size: ${await file.length()} bytes');

      UploadTask uploadTask = firebaseStorage.ref().child(ref).putFile(file);
      TaskSnapshot snap = await uploadTask;

      String downloadUrl = await snap.ref.getDownloadURL();
      log('File uploaded successfully. Download URL: $downloadUrl');

      return downloadUrl;
    } catch (e) {
      log('Error uploading file to Firebase Storage at path $ref: $e');
      throw Exception('Failed to upload file to Firebase Storage: $e');
    }
  }

  /// Uploads raw bytes (Uint8List) to Firebase Storage and returns the download URL.
  /// This is used for encrypted data to avoid file system operations that might corrupt binary data.
  /// Works on all platforms, including web.
  Future<String> storeBytesToFirebase(String ref, Uint8List data) async {
    try {
      log('Starting bytes upload to Firebase Storage at path: $ref');
      log('Data size: ${data.length} bytes');
      if (data.isEmpty) {
        log('Error: Attempted to upload empty data to $ref');
        throw Exception('Cannot upload empty data');
      }
      log('First 16 bytes of data: ${data.sublist(0, data.length < 16 ? data.length : 16).map((b) => b.toRadixString(16).padLeft(2, '0')).join(' ')}');

      UploadTask uploadTask = firebaseStorage.ref().child(ref).putData(data);
      TaskSnapshot snap = await uploadTask;

      String downloadUrl = await snap.ref.getDownloadURL();
      log('Bytes uploaded successfully. Download URL: $downloadUrl');

      return downloadUrl;
    } catch (e) {
      log('Error uploading bytes to Firebase Storage at path $ref: $e');
      throw Exception('Failed to upload bytes to Firebase Storage: $e');
    }
  }
}