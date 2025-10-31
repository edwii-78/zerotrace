import 'dart:convert' as convert;
import 'dart:typed_data';
import 'package:encrypt/encrypt.dart' as encrypt;
import 'package:pointycastle/ecc/api.dart' as ecc;
import 'package:pointycastle/ecc/curves/secp256r1.dart';
import 'package:pointycastle/key_generators/api.dart' as keygen;
import 'package:pointycastle/key_generators/ec_key_generator.dart';
import 'package:pointycastle/api.dart';
import 'package:pointycastle/random/fortuna_random.dart';
import 'package:pointycastle/block/aes_fast.dart';
import 'package:pointycastle/block/modes/gcm.dart';
import 'package:crypto/crypto.dart';
import 'dart:math';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:zerotrace/features/chats/encryption/file_cleanup_service.dart';
import 'package:convert/convert.dart' show hex;

// Centralized logging function
void log(String message) {
  debugPrint('[${DateTime.now()}] EncryptionService - $message');
}

class EncryptionService {
  final FlutterSecureStorage _secureStorage = const FlutterSecureStorage();
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final ECCurve_secp256r1 curve = ECCurve_secp256r1();
  final FileCleanupService _fileCleanupService = FileCleanupService();

  // Helper method to check available storage space using path_provider
  Future<void> _checkStorageSpace(int requiredBytes) async {
    final tempDir = await getTemporaryDirectory();
    // Since path_provider doesn't provide availableBytes directly, use a heuristic
    if (!tempDir.existsSync()) {
      log('Temporary directory does not exist');
      throw Exception('Temporary directory unavailable');
    }
    // Attempt to estimate available space via filesystem stats (limited precision)
    final stat = tempDir.statSync();
    // Note: stat.size reflects directory size, not free space; this is a fallback check
    // For precise free space, consider platform-specific code (e.g., Dart FFI or plugin)
    // Here, we assume a minimum threshold (e.g., 1 GB free) as a heuristic
    const minimumFreeSpaceThreshold = 1024 * 1024 * 1024; // 1 GB
    if (requiredBytes > minimumFreeSpaceThreshold) {
      log('Warning: Required space $requiredBytes bytes exceeds heuristic threshold $minimumFreeSpaceThreshold bytes');
      // Add additional check to ensure directory is writable
      final testFile = File('${tempDir.path}/test_${DateTime.now().millisecondsSinceEpoch}');
      try {
        await testFile.writeAsBytes(Uint8List(1024)); // Test write 1 KB
        await testFile.delete();
      } catch (e) {
        log('Storage check failed: Unable to write to temp directory: $e');
        throw Exception('Insufficient storage space or write permissions');
      }
    }
    log('Storage check passed for $requiredBytes bytes (heuristic)');
  }

  // Helper method to create a SecureRandom instance
  SecureRandom _createSecureRandom() {
    final secureRandom = FortunaRandom();
    final random = Random.secure();
    final seedBytes = Uint8List(32);
    for (int i = 0; i < seedBytes.length; i++) {
      seedBytes[i] = random.nextInt(256);
    }
    secureRandom.seed(KeyParameter(seedBytes));
    log('SecureRandom initialized with FortunaRandom');
    return secureRandom;
  }

  // Helper method to generate a 16-byte IV for AES
  String generateSecureIV() {
    final random = Random.secure();
    final ivBytes = List<int>.generate(16, (_) => random.nextInt(256));
    final ivBase64 = convert.base64Encode(ivBytes);
    log('Generated secure IV: $ivBase64');
    return ivBase64;
  }

  // Helper method to initialize ECKeyGenerator
  ECKeyGenerator _initializeKeyGenerator() {
    final parameters = keygen.ECKeyGeneratorParameters(curve);
    final generator = ECKeyGenerator();
    final secureRandom = _createSecureRandom();
    generator.init(ParametersWithRandom(parameters, secureRandom));
    log('ECKeyGenerator initialized');
    return generator;
  }

  // Helper method to encode Uint8List to String
  String _encodeKeyToString(Uint8List bytes) {
    final encoded = convert.base64Encode(bytes);
    log('Key bytes encoded to String');
    return encoded;
  }

  // Helper method to convert BigInt to Uint8List
  Uint8List _bigIntToBytes(BigInt bigInt) {
    final hexString = bigInt.toRadixString(16).padLeft(64, '0');
    final byteList = <int>[];
    for (int i = 0; i < hexString.length; i += 2) {
      byteList.add(int.parse(hexString.substring(i, i + 2), radix: 16));
    }
    log('Converted BigInt to Uint8List');
    return Uint8List.fromList(byteList);
  }

  // Helper method to derive AES key using ECDH
  Uint8List _deriveSharedSecret(ecc.ECPrivateKey privateKey, ecc.ECPublicKey publicKey) {
    final sharedPoint = (publicKey.Q! * privateKey.d!)!;
    final xBytes = _bigIntToBytes(sharedPoint.x!.toBigInteger()!);
    // Fixed syntax: Removed illegal '最終' characters that were accidentally included
    final yBytes = _bigIntToBytes(sharedPoint.y!.toBigInteger()!);
    final sharedSecretBytes = Uint8List.fromList([...xBytes, ...yBytes]);
    final derivedKey = sha256.convert(sharedSecretBytes).bytes.sublist(0, 32);
    log('Derived shared secret');
    return Uint8List.fromList(derivedKey);
  }

  // Helper method to encrypt with ECIES-like scheme
  encrypt.Encrypted _eciesEncrypt(Uint8List data, ecc.ECPublicKey publicKey) {
    final generator = _initializeKeyGenerator();
    final pair = generator.generateKeyPair();
    final ephemeralPrivate = pair.privateKey as ecc.ECPrivateKey;
    final ephemeralPublic = pair.publicKey as ecc.ECPublicKey;
    final sharedSecret = _deriveSharedSecret(ephemeralPrivate, publicKey);
    final aesKey = encrypt.Key(sharedSecret);
    final ivBase64 = generateSecureIV();
    final iv = encrypt.IV(convert.base64Decode(ivBase64));
    final encrypter = encrypt.Encrypter(encrypt.AES(aesKey, mode: encrypt.AESMode.gcm));
    final encrypted = encrypter.encryptBytes(data, iv: iv);
    final result = Uint8List.fromList([...ephemeralPublic.Q!.getEncoded(false), ...iv.bytes, ...encrypted.bytes]);
    log('ECIES encryption completed');
    return encrypt.Encrypted(result);
  }

  // Helper method to decrypt with ECIES-like scheme
  Uint8List _eciesDecrypt(encrypt.Encrypted encrypted, ecc.ECPrivateKey privateKey) {
    final bytes = encrypted.bytes;
    if (bytes.length < 65 + 16) {
      log('Invalid encrypted data length: ${bytes.length}');
      throw Exception('Invalid encrypted data');
    }

    final publicKeyBytes = bytes.sublist(0, 65);
    final ivBytes = bytes.sublist(65, 65 + 16);
    final cipherText = bytes.sublist(65 + 16);

    final ephemeralPublic = _publicKeyFromBytes(publicKeyBytes);
    final sharedSecret = _deriveSharedSecret(privateKey, ephemeralPublic);
    final aesKey = encrypt.Key(sharedSecret);
    final iv = encrypt.IV(ivBytes);
    final encrypter = encrypt.Encrypter(encrypt.AES(aesKey, mode: encrypt.AESMode.gcm));
    final decrypted = encrypter.decryptBytes(encrypt.Encrypted(cipherText), iv: iv);
    log('ECIES decryption completed');
    return Uint8List.fromList(decrypted);
  }

  // Generate a 256-bit AES key
  Future<encrypt.Key> generateKey() async {
    final random = Random.secure();
    final keyBytes = List<int>.generate(32, (_) => random.nextInt(256));
    final key = encrypt.Key(Uint8List.fromList(keyBytes));
    log('Generated new 256-bit AES key');
    return key;
  }

  // Generate ECC key pair for the user
  Future<void> generateECCKeyPair() async {
    final userId = _auth.currentUser?.uid;
    if (userId == null) {
      log('User not authenticated');
      throw Exception('User not authenticated');
    }

    const privateKeyName = 'ecc_private_key';
    const publicKeyName = 'ecc_public_key';

    String? storedPrivateKey = await _secureStorage.read(key: privateKeyName);
    if (storedPrivateKey != null) {
      log('ECC key pair already exists for user: $userId');
      final userDocRef = _firestore.collection('users').doc(userId);
      final userDoc = await userDocRef.get();
      if (!userDoc.exists || !userDoc.data()!.containsKey('publicKey')) {
        final storedPublicKey = await _secureStorage.read(key: publicKeyName);
        if (storedPublicKey == null) {
          throw Exception('Public key not found in secure storage');
        }
        await userDocRef.set({
          'publicKey': storedPublicKey,
        }, SetOptions(merge: true));
        log('Public key uploaded to Firestore');
      }
      return;
    }

    final generator = _initializeKeyGenerator();
    final pair = generator.generateKeyPair();
    final privateKey = pair.privateKey as ecc.ECPrivateKey;
    final publicKey = pair.publicKey as ecc.ECPublicKey;

    final privateKeyBytes = _bigIntToBytes(privateKey.d!);
    final publicKeyBytes = publicKey.Q!.getEncoded(false);
    final privateKeyString = _encodeKeyToString(privateKeyBytes);
    final publicKeyString = _encodeKeyToString(publicKeyBytes);

    await _secureStorage.write(key: privateKeyName, value: privateKeyString);
    await _secureStorage.write(key: publicKeyName, value: publicKeyString);
    log('ECC keys stored in secure storage');

    final userDocRef = _firestore.collection('users').doc(userId);
    final userDoc = await userDocRef.get();
    if (!userDoc.exists) {
      await userDocRef.set({
        'uid': userId,
        'createdAt': FieldValue.serverTimestamp(),
      });
    }

    await userDocRef.set({
      'publicKey': publicKeyString,
    }, SetOptions(merge: true));
    log('ECC public key stored in Firestore');
  }

  // Generate ECC key pair for a specific user
  Future<void> generateECCKeyPairForUser(String userId) async {
    final userDocRef = _firestore.collection('users').doc(userId);
    final userDoc = await userDocRef.get();
    if (userDoc.exists && userDoc.data()!.containsKey('publicKey')) {
      log('ECC key pair already exists in Firestore for user: $userId');
      return;
    }

    if (!userDoc.exists) {
      await userDocRef.set({
        'uid': userId,
        'createdAt': FieldValue.serverTimestamp(),
      });
    }

    final generator = _initializeKeyGenerator();
    final pair = generator.generateKeyPair();
    final publicKey = pair.publicKey as ecc.ECPublicKey;

    final publicKeyBytes = publicKey.Q!.getEncoded(false);
    final publicKeyString = _encodeKeyToString(publicKeyBytes);

    await userDocRef.set({
      'publicKey': publicKeyString,
    }, SetOptions(merge: true));
    log('ECC public key stored in Firestore for user: $userId');
  }

  // Get ECC private key
  Future<ecc.ECPrivateKey> getECCPrivateKey() async {
    const keyName = 'ecc_private_key';
    final storedKey = await _secureStorage.read(key: keyName);
    if (storedKey == null) {
      await generateECCKeyPair();
      return getECCPrivateKey();
    }
    final privateKeyBytes = convert.base64Decode(storedKey);
    final privateKey = ecc.ECPrivateKey(BigInt.parse(hex.encode(privateKeyBytes), radix: 16), curve);
    log('ECC private key retrieved');
    return privateKey;
  }

  // Get ECC public key from bytes
  ecc.ECPublicKey _publicKeyFromBytes(Uint8List bytes) {
    final point = curve.curve.decodePoint(bytes)!;
    final publicKey = ecc.ECPublicKey(point, curve);
    log('Public key deserialized');
    return publicKey;
  }

  Future<encrypt.Key> getMasterKey() async {
    final userId = _auth.currentUser?.uid;
    if (userId == null) {
      log('User not authenticated');
      throw Exception('User not authenticated');
    }

    const keyName = 'master_key';
    String? storedKey = await _secureStorage.read(key: keyName);

    if (storedKey == null) {
      final newKey = await generateKey();
      final keyBytesEncoded = _encodeKeyToString(newKey.bytes);
      await _secureStorage.write(key: keyName, value: keyBytesEncoded);
      final keyHash = sha256.convert(newKey.bytes).toString();
      log('Master key generated and stored with hash: $keyHash');
      return newKey;
    }

    final key = encrypt.Key.fromBase64(storedKey);
    final keyHash = sha256.convert(key.bytes).toString();
    log('Master key retrieved with hash: $keyHash');
    return key;
  }

  // Store chat key with ECC
  Future<void> storeChatKeyWithECC(String receiverId, encrypt.Key chatKey) async {
    final senderId = _auth.currentUser!.uid;

    final receiverDoc = await _firestore.collection('users').doc(receiverId).get();
    if (!receiverDoc.exists) {
      throw Exception('Receiver user document does not exist');
    }

    String? publicKeyString = receiverDoc['publicKey'] as String?;
    if (publicKeyString == null) {
      await generateECCKeyPairForUser(receiverId);
      final updatedReceiverDoc = await _firestore.collection('users').doc(receiverId).get();
      publicKeyString = updatedReceiverDoc['publicKey'] as String;
    }

    final publicKeyBytes = convert.base64Decode(publicKeyString);
    final publicKey = _publicKeyFromBytes(publicKeyBytes);

    final encryptedChatKeyForReceiver = _eciesEncrypt(chatKey.bytes, publicKey);

    await _firestore
        .collection('users')
        .doc(receiverId)
        .collection('chat_keys')
        .doc(senderId)
        .set({
      'encryptedKey': encryptedChatKeyForReceiver.base64,
    });

    final masterKey = await getMasterKey();
    final ivBase64 = generateSecureIV();
    final iv = encrypt.IV(convert.base64Decode(ivBase64));
    final aesEncrypter = encrypt.Encrypter(encrypt.AES(masterKey, mode: encrypt.AESMode.gcm));
    final encryptedChatKeyForSender = aesEncrypter.encryptBytes(chatKey.bytes, iv: iv);
    final senderKeyData = '${convert.base64Encode(iv.bytes)}:${convert.base64Encode(encryptedChatKeyForSender.bytes)}';

    log('Storing sender chat key data: $senderKeyData');
    if (senderKeyData.split(':').length != 2) {
      log('Invalid sender key data format before storage');
      throw Exception('Failed to format sender chat key data');
    }

    await _firestore
        .collection('users')
        .doc(senderId)
        .collection('chat_keys')
        .doc(receiverId)
        .set({
      'encryptedKey': senderKeyData,
    });
    log('Chat key stored with ECC for chat with $receiverId');
  }

  // Get chat key with ECC with retry logic
  Future<encrypt.Key> getChatKeyWithECC(String receiverId) async {
    final userId = _auth.currentUser!.uid;
    const maxRetries = 3;
    for (int attempt = 1; attempt <= maxRetries; attempt++) {
      try {
        final doc = await _firestore
            .collection('users')
            .doc(userId)
            .collection('chat_keys')
            .doc(receiverId)
            .get();

        if (!doc.exists) {
          final newKey = await generateKey();
          await storeChatKeyWithECC(receiverId, newKey);
          log('New ECC chat key generated on attempt $attempt');
          return newKey;
        }

        final keyData = doc['encryptedKey'] as String;
        if (keyData.contains(':')) {
          final parts = keyData.split(':');
          if (parts.length != 2) throw Exception('Invalid key data format: $keyData');
          final iv = encrypt.IV(convert.base64Decode(parts[0]));
          final encryptedKey = encrypt.Encrypted(convert.base64Decode(parts[1]));
          final masterKey = await getMasterKey();
          final encrypter = encrypt.Encrypter(encrypt.AES(masterKey, mode: encrypt.AESMode.gcm));
          log('Attempting AES decryption with IV: ${parts[0]} and ciphertext: ${parts[1]} on attempt $attempt');
          final decryptedKeyBytes = encrypter.decryptBytes(encryptedKey, iv: iv);
          log('Chat key retrieved (AES) on attempt $attempt');
          return encrypt.Key(Uint8List.fromList(decryptedKeyBytes));
        } else {
          final encryptedKey = encrypt.Encrypted.fromBase64(keyData);
          final privateKey = await getECCPrivateKey();
          final decryptedBytes = _eciesDecrypt(encryptedKey, privateKey);
          log('Chat key retrieved (ECC) on attempt $attempt');
          return encrypt.Key(Uint8List.fromList(decryptedBytes));
        }
      } catch (e) {
        log('Failed to retrieve chat key on attempt $attempt: $e');
        if (attempt == maxRetries) {
          throw Exception('Failed to decrypt chat key after $maxRetries attempts: Contact support');
        }
        await Future.delayed(Duration(milliseconds: 500 * attempt));
      }
    }
    throw Exception('Unexpected failure in getChatKeyWithECC');
  }

  // Encrypt text
  Future<Map<String, String>> encryptText(String text, encrypt.Key key) async {
    final ivBase64 = generateSecureIV();
    final iv = encrypt.IV(convert.base64Decode(ivBase64));
    final encrypter = encrypt.Encrypter(encrypt.AES(key, mode: encrypt.AESMode.gcm));
    final encrypted = encrypter.encrypt(text, iv: iv);
    log('Text encrypted');
    return {
      'iv': ivBase64,
      'data': encrypted.base64,
    };
  }

  // Decrypt text
  String decryptText(String encryptedData, String ivString, encrypt.Key key) {
    final iv = encrypt.IV(convert.base64Decode(ivString));
    final encrypter = encrypt.Encrypter(encrypt.AES(key, mode: encrypt.AESMode.gcm));
    final encrypted = encrypt.Encrypted(convert.base64Decode(encryptedData));
    final decrypted = encrypter.decrypt(encrypted, iv: iv);
    log('Text decrypted');
    return decrypted;
  }

  // Encrypt file with streaming and return both the encrypted file and IV
  Future<(File, String)> encryptFile(File file, encrypt.Key key) async {
    File? encryptedFile;
    IOSink? output;
    try {
      log('Validating input file: ${file.path}');
      if (!file.existsSync()) {
        log('Error: Input file does not exist');
        throw Exception('Input file does not exist');
      }
      final fileSize = await file.length();
      if (fileSize == 0) {
        log('Error: Input file is empty');
        throw Exception('Input file is empty');
      }
      log('Input file validated, size: $fileSize bytes');

      // Check storage space before encryption
      await _checkStorageSpace(fileSize + 16); // Include 16 bytes for tag

      final ivBase64 = generateSecureIV();
      final iv = encrypt.IV(convert.base64Decode(ivBase64));
      final aesKey = key.bytes;

      final aesEngine = AESFastEngine();
      final gcm = GCMBlockCipher(aesEngine);
      gcm.init(true, AEADParameters(KeyParameter(aesKey), 128, iv.bytes, Uint8List(0)));

      final tempDir = await getTemporaryDirectory();
      encryptedFile = File('${tempDir.path}/enc_${file.path.split('/').last}_${DateTime.now().millisecondsSinceEpoch}');
      output = encryptedFile.openWrite();

      const chunkSize = 262144; // 256 KB chunks (increased from 64 KB for better performance with large files)
      var totalBytesProcessed = 0;
      await for (var chunk in file.openRead()) {
        final chunkAsUint8List = Uint8List.fromList(chunk);
        final chunkBuffer = Uint8List(chunkAsUint8List.length + 16); // Extra space for block alignment
        final processedLength = gcm.processBytes(chunkAsUint8List, 0, chunkAsUint8List.length, chunkBuffer, 0);
        output.add(chunkBuffer.sublist(0, processedLength));
        totalBytesProcessed += chunkAsUint8List.length;
        log('Processed chunk of size: ${chunkAsUint8List.length} bytes');
      }
      log('Total bytes processed before finalization: $totalBytesProcessed');

      const tagSize = 16;
      final finalBuffer = Uint8List(32); // Enough for remaining ciphertext + tag
      final finalLength = gcm.doFinal(finalBuffer, 0);
      log('doFinal output length: $finalLength bytes');
      if (finalLength < tagSize) {
        log('Error: doFinal output $finalLength bytes is less than tag size $tagSize');
        throw Exception('Invalid doFinal output length');
      }

      final remainingCiphertextLength = finalLength - tagSize;
      if (remainingCiphertextLength > 0) {
        final remainingCiphertext = finalBuffer.sublist(0, remainingCiphertextLength);
        output.add(remainingCiphertext);
        log('Appended remaining ciphertext: $remainingCiphertextLength bytes');
      }
      final tag = finalBuffer.sublist(remainingCiphertextLength, finalLength);
      output.add(tag);
      log('GCM tag appended, size: ${tag.length} bytes');
      await output.close();

      await encryptedFile.parent.create(recursive: true);
      _fileCleanupService.registerTempFile(encryptedFile.path);
      final encryptedSize = await encryptedFile.length();
      if (encryptedSize < tagSize) {
        log('Error: Encrypted file size $encryptedSize bytes is less than tag size $tagSize');
        throw Exception('Encrypted file too small');
      }
      log('File encrypted, size: $encryptedSize bytes');
      log('Encrypted file saved to: ${encryptedFile.path}');
      return (encryptedFile, ivBase64);
    } catch (e) {
      log('Error encrypting file ${file.path}: $e');
      if (encryptedFile != null && encryptedFile.existsSync()) {
        await encryptedFile.delete();
        log('Cleaned up temporary encrypted file');
      }
      throw Exception('Failed to encrypt file: $e');
    } finally {
      await output?.close();
    }
  }

  // Decrypt file with streaming using provided IV, returning the decrypted file and the RandomAccessFile for caller to close
  Future<(File, RandomAccessFile)> decryptFile(File encryptedFile, String ivBase64, encrypt.Key key) async {
    File? decryptedFile;
    RandomAccessFile? file;
    IOSink? output;
    try {
      log('Validating encrypted file: ${encryptedFile.path}');
      if (!encryptedFile.existsSync()) {
        log('Error: Encrypted file does not exist');
        throw Exception('Encrypted file does not exist');
      }
      final encryptedSize = await encryptedFile.length();
      const tagSize = 16; // AES-GCM standard tag size (128 bits)
      if (encryptedSize < tagSize) {
        log('Error: Encrypted file too small to contain tag, size: $encryptedSize bytes');
        throw Exception('Encrypted file too small to contain tag');
      }
      log('Encrypted file validated, size: $encryptedSize bytes');

      // Check storage space before decryption
      await _checkStorageSpace(encryptedSize - tagSize); // Approximate decrypted size

      final iv = encrypt.IV(convert.base64Decode(ivBase64));
      log('Using IV for decryption: $ivBase64');
      final aesKey = key.bytes;
      final keyHash = sha256.convert(aesKey).toString();
      log('Using AES key with hash: $keyHash');

      final aesEngine = AESFastEngine();
      final gcm = GCMBlockCipher(aesEngine);
      gcm.init(false, AEADParameters(KeyParameter(aesKey), 128, iv.bytes, Uint8List(0)));

      file = await encryptedFile.open();
      final fileSize = await file.length();
      final ciphertextSize = fileSize - tagSize;
      if (ciphertextSize < 0) {
        log('Error: Ciphertext size calculated as negative: $ciphertextSize');
        throw Exception('Invalid encrypted file size');
      }
      log('Calculated ciphertext size: $ciphertextSize bytes, tag size: $tagSize bytes');

      final tempDir = await getTemporaryDirectory();
      decryptedFile = File('${tempDir.path}/dec_${encryptedFile.path.split('/').last}_${DateTime.now().millisecondsSinceEpoch}');
      output = decryptedFile.openWrite();

      const chunkSize = 262144; // 256 KB chunks (increased from 64 KB for better performance with large files)
      int bytesProcessed = 0;
      const maxRetries = 3;

      // Retry logic for decryption streaming
      for (int attempt = 1; attempt <= maxRetries; attempt++) {
        try {
          bytesProcessed = 0; // Reset for each attempt
          await for (var chunk in encryptedFile.openRead()) {
            final chunkAsUint8List = Uint8List.fromList(chunk);
            final remainingBytes = fileSize - bytesProcessed;
            final bytesToProcess = min(chunkAsUint8List.length, remainingBytes);
            final outputBuffer = Uint8List(bytesToProcess + 16); // Extra space for block alignment

            if (bytesProcessed + bytesToProcess < fileSize) {
              // Process full chunk (ciphertext only)
              final processedLength = gcm.processBytes(chunkAsUint8List, 0, bytesToProcess, outputBuffer, 0);
              // Safe to use ! here as output is initialized before the loop and reassigned on retries
              output!.add(outputBuffer.sublist(0, processedLength));
              log('Decrypted chunk of size: $bytesToProcess bytes');
            } else {
              // Last chunk: includes remaining ciphertext and tag
              final processedLength = gcm.processBytes(chunkAsUint8List, 0, bytesToProcess, outputBuffer, 0);
              // Safe to use ! here as output is guaranteed non-null at this point
              output!.add(outputBuffer.sublist(0, processedLength));
              log('Decrypted final chunk of size: $bytesToProcess bytes (includes tag)');

              // Finalize decryption
              final finalBuffer = Uint8List(16); // Enough for any final output
              final finalLength = gcm.doFinal(finalBuffer, 0); // Corrected to 2 arguments
              log('GCM decryption finalized, additional bytes: $finalLength');
              if (finalLength > 0) {
                // Safe to use ! as output remains non-null
                output!.add(finalBuffer.sublist(0, finalLength));
              }
            }
            bytesProcessed += bytesToProcess;
          }
          // If we reach here without throwing, break the retry loop
          break;
        } catch (e) {
          log('Decryption attempt $attempt failed: $e');
          if (attempt == maxRetries) {
            throw Exception('Failed to decrypt file after $maxRetries attempts: $e');
          }
          // Reset GCM state for retry
          gcm.reset();
          gcm.init(false, AEADParameters(KeyParameter(aesKey), 128, iv.bytes, Uint8List(0)));
          // Clear output for retry
          output = decryptedFile.openWrite();
          await Future.delayed(Duration(milliseconds: 500 * attempt));
          log('Retrying decryption, attempt ${attempt + 1} of $maxRetries');
        }
      }

      if (bytesProcessed != fileSize) {
        log('Error: Processed $bytesProcessed bytes, expected $fileSize');
        throw Exception('Incomplete file processing');
      }

      // Safe to use ! as output is non-null after successful decryption
      await output!.close();

      _fileCleanupService.registerTempFile(decryptedFile.path);
      final decryptedSize = await decryptedFile.length();
      if (decryptedSize == 0) {
        log('Warning: Decrypted file is empty');
      }
      log('File decrypted, size: $decryptedSize bytes');
      log('Decrypted file saved to: ${decryptedFile.path}');
      return (decryptedFile, file);
    } catch (e) {
      log('Error decrypting file ${encryptedFile.path}: $e');
      if (decryptedFile != null && decryptedFile.existsSync()) {
        await decryptedFile.delete();
        log('Cleaned up temporary decrypted file');
      }
      if (file != null) {
        await file.close();
        log('Closed RandomAccessFile due to error');
      }
      throw Exception('Failed to decrypt file: $e');
    } finally {
      if (output != null) {
        await output.close();
        log('Output sink closed in finally block');
      }
    }
  }
}