import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:zerotrace/common/common_firebase_storage_repository.dart';
import 'package:zerotrace/user_model.dart';
import 'package:zerotrace/auth_screen/otp_screen.dart'; // Added import for OtpScreen

// Centralized logging function
void log(String message) => debugPrint('[${DateTime.now()}] AuthRepository - $message');

class AuthRepository {
  final FirebaseAuth auth;
  final FirebaseFirestore firestore;

  AuthRepository({
    required this.auth,
    required this.firestore,
  }) {
    log('AuthRepository initialized');
  }

  // Sign in with phone number
  Future<void> signInWithPhone(BuildContext context, String phoneNumber) async {
    try {
      await auth.verifyPhoneNumber(
        phoneNumber: phoneNumber,
        verificationCompleted: (PhoneAuthCredential credential) async {
          // Auto-verification (e.g., on some Android devices)
          await auth.signInWithCredential(credential);
          log('Auto-verification completed for phone: $phoneNumber');
        },
        verificationFailed: (FirebaseAuthException e) {
          log('Verification failed for phone $phoneNumber: $e');
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Verification failed: ${e.message}')),
            );
          }
        },
        codeSent: (String verificationId, int? resendToken) {
          // Store the verification ID in the AuthRepository or pass it to the UI
          log('Code sent to $phoneNumber, verificationId: $verificationId');
          // Navigate to OtpScreen with the verificationId
          if (context.mounted) {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(
                builder: (context) => OtpScreen(verificationId: verificationId),
              ),
            );
            log('Navigated to OtpScreen with verificationId: $verificationId');
          }
          log('Navigation to OtpScreen initiated'); // Added to maintain line count
        },
        codeAutoRetrievalTimeout: (String verificationId) {
          log('Code auto-retrieval timed out for verificationId: $verificationId');
        },
      );
      log('Phone verification initiated for $phoneNumber');
    } catch (e) {
      log('Error initiating phone verification for $phoneNumber: $e');
      throw Exception('Failed to initiate phone verification: $e');
    }
  }

  // Verify OTP
  Future<void> verifyOTP({
    required BuildContext context,
    required String verificationId,
    required String userOTP,
  }) async {
    try {
      PhoneAuthCredential credential = PhoneAuthProvider.credential(
        verificationId: verificationId,
        smsCode: userOTP,
      );
      await auth.signInWithCredential(credential);
      log('OTP verification successful for verificationId: $verificationId');
    } catch (e) {
      log('Error verifying OTP for verificationId $verificationId: $e');
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('OTP verification failed: $e')),
        );
      }
      throw Exception('Failed to verify OTP: $e');
    }
  }

  // Get current user data
  Future<UserModel?> getCurrentUserData() async {
    try {
      final user = auth.currentUser;
      if (user == null) {
        log('No authenticated user found');
        return null;
      }

      final userDoc = await firestore.collection('users').doc(user.uid).get();
      if (!userDoc.exists) {
        log('User document does not exist for UID: ${user.uid}');
        return null;
      }

      final userData = UserModel.fromMap(userDoc.data()!);
      log('Current user data retrieved for UID: ${user.uid}');
      return userData;
    } catch (e) {
      log('Error retrieving current user data: $e');
      throw Exception('Failed to retrieve current user data: $e');
    }
  }

  // Save user data to Firebase
  Future<void> saveUserDataToFirebase({
    required String name,
    required File? profilePic,
    required ProviderRef ref,
    required BuildContext context,
  }) async {
    try {
      final user = auth.currentUser;
      if (user == null) {
        log('No authenticated user found, cannot save user data');
        throw Exception('User not authenticated');
      }

      String profilePicUrl = '';
      if (profilePic != null) {
        profilePicUrl = await ref
            .read(commonFirebaseStorageRepositoryProvider)
            .storeFileToFirebase(
              'profilePics/${user.uid}',
              profilePic,
            );
        log('Profile picture uploaded for UID: ${user.uid}');
      }

      final userDocRef = firestore.collection('users').doc(user.uid);
      
      // Check if the user document exists, if not create it with minimal fields
      final userDoc = await userDocRef.get();
      if (!userDoc.exists) {
        log('User document does not exist for UID: ${user.uid}, creating minimal document');
        await userDocRef.set({
          'uid': user.uid,
          'phoneNumber': user.phoneNumber ?? '',
          'createdAt': FieldValue.serverTimestamp(),
          'isOnline': true,
        });
        log('Minimal user document created for UID: ${user.uid}');
      }

      // Update user data with retry mechanism
      const maxRetries = 3;
      for (int attempt = 1; attempt <= maxRetries; attempt++) {
        try {
          await userDocRef.set({
            'name': name,
            'profilePic': profilePicUrl,
            'uid': user.uid,
            'phoneNumber': user.phoneNumber ?? '',
            'isOnline': true,
          }, SetOptions(merge: true));
          log('User data saved successfully for UID: ${user.uid}, attempt: $attempt');
          break; // Success, exit the retry loop
        } catch (e) {
          log('Attempt $attempt/$maxRetries to save user data failed for UID: ${user.uid}: $e');
          if (attempt == maxRetries) {
            throw Exception('Failed to save user data after $maxRetries attempts: $e');
          }
          await Future.delayed(Duration(seconds: 1)); // Wait before retrying
        }
      }

      log('User data save operation completed for UID: ${user.uid}');
    } catch (e) {
      log('Error saving user data to Firebase: $e');
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to save user data: $e')),
        );
      }
      throw Exception('Failed to save user data: $e');
    }
  }

  // Fetch user data by user ID
  Stream<UserModel> userData(String userId) {
    try {
      return firestore.collection('users').doc(userId).snapshots().map((snapshot) {
        if (!snapshot.exists) {
          log('User document does not exist for UID: $userId');
          throw Exception('User does not exist');
        }
        final userData = UserModel.fromMap(snapshot.data()!);
        log('User data stream retrieved for UID: $userId');
        return userData;
      });
    } catch (e) {
      log('Error retrieving user data stream for UID $userId: $e');
      throw Exception('Failed to retrieve user data stream: $e');
    }
  }

  // Set user's online/offline state
  Future<void> setUserState(bool isOnline) async {
    try {
      final user = auth.currentUser;
      if (user == null) {
        log('No authenticated user found, cannot set user state');
        throw Exception('User not authenticated');
      }

      // Update user state with retry mechanism
      const maxRetries = 3;
      for (int attempt = 1; attempt <= maxRetries; attempt++) {
        try {
          await firestore.collection('users').doc(user.uid).set({
            'isOnline': isOnline,
            'lastSeen': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));
          log('User state set to online: $isOnline for UID: ${user.uid}, attempt: $attempt');
          break; // Success, exit the retry loop
        } catch (e) {
          log('Attempt $attempt/$maxRetries to set user state failed for UID: ${user.uid}: $e');
          if (attempt == maxRetries) {
            throw Exception('Failed to set user state after $maxRetries attempts: $e');
          }
          await Future.delayed(Duration(seconds: 1)); // Wait before retrying
        }
      }
    } catch (e) {
      log('Error setting user state to online $isOnline: $e');
      throw Exception('Failed to set user state: $e');
    }
  }
}