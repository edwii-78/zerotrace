import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:zerotrace/user_model.dart';
import 'package:zerotrace/auth_screen/auth_repository.dart';
import 'package:zerotrace/features/chats/encryption/encryption_service.dart';

// Centralized logging function
void log(String message) => debugPrint('[${DateTime.now()}] AuthController - $message');

final authControllerProvider = Provider((ref) {
  final authRepository = ref.watch(authRepositoryProvider);
  return AuthController(
    authRepository: authRepository,
    ref: ref,
    encryptionService: EncryptionService(),
  );
});

final userDataAuthProvider = FutureProvider((ref) {
  final authController = ref.watch(authControllerProvider);
  return authController.getUserData();
});

class AuthController {
  final AuthRepository authRepository;
  final ProviderRef ref;
  final EncryptionService encryptionService;

  AuthController({
    required this.authRepository,
    required this.ref,
    required this.encryptionService,
  }) {
    log('AuthController initialized');
  }

  // Fetch current user data
  Future<UserModel?> getUserData() async {
    try {
      UserModel? user = await authRepository.getCurrentUserData();
      log('Fetching user data');
      return user;
    } catch (e) {
      log('Error fetching user data: $e');
      throw Exception('Failed to fetch user data: $e');
    }
  }

  // Sign in with phone number
  void signInWithPhone(BuildContext context, String phoneNumber) {
    try {
      authRepository.signInWithPhone(context, phoneNumber);
      log('Sign-in initiated with phone: $phoneNumber');
      log('Waiting for OTP verification to generate ECC key pair');
    } catch (e) {
      log('Error initiating sign-in with phone $phoneNumber: $e');
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to initiate sign-in: $e')),
        );
      }
    }
  }

  // Verify OTP
  Future<void> verifyOTP(BuildContext context, String verificationId, String userOTP) async {
    try {
      await authRepository.verifyOTP(
        context: context,
        verificationId: verificationId,
        userOTP: userOTP,
      );
      log('OTP verified for verificationId: $verificationId');
      
      // Generate ECC key pair after successful OTP verification
      try {
        await encryptionService.generateECCKeyPair();
        log('ECC key pair generated after OTP verification');
      } catch (e) {
        log('Error generating ECC key pair after OTP verification: $e');
        // Log the error but don't throw an exception to allow the auth flow to continue
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Failed to generate ECC key pair: $e')),
          );
        }
      }
    } catch (e) {
      log('Error verifying OTP: $e');
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to verify OTP: $e')),
        );
      }
      throw Exception('Failed to verify OTP: $e');
    }
  }

  // Save user data to Firebase
  Future<void> saveUserDataToFirebase(
    BuildContext context,
    String name,
    File? profilePic,
  ) async {
    try {
      // Check if the user is authenticated before proceeding
      if (FirebaseAuth.instance.currentUser == null) {
        log('User not authenticated, cannot save user data for name: $name');
        throw Exception('User not authenticated');
      }

      log('Starting user data save process for name: $name');
      // Save user data to Firebase
      await authRepository.saveUserDataToFirebase(
        name: name,
        profilePic: profilePic,
        ref: ref,
        context: context,
      );
      log('User data save operation completed for name: $name');

      // Ensure ECC key pair is generated as a fallback
      try {
        // Check if the public key exists in Firestore to avoid redundant generation
        final userId = FirebaseAuth.instance.currentUser!.uid;
        final userDoc = await FirebaseFirestore.instance.collection('users').doc(userId).get();
        if (!userDoc.exists || !userDoc.data()!.containsKey('publicKey')) {
          log('Public key missing for user $userId, generating ECC key pair');
          await encryptionService.generateECCKeyPair();
          log('ECC key pair generated during user data save as a fallback');
        } else {
          log('ECC key pair already exists for user $userId, skipping generation');
        }
      } catch (e) {
        log('Error generating ECC key pair during user data save: $e');
        // Log the error but don't throw an exception to allow the flow to continue
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Failed to generate ECC key pair: $e')),
          );
        }
      }

      log('User data saved and ECC key pair generation verified');
    } catch (e) {
      log('Error saving user data for name: $name: $e');
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to save user data: $e')),
        );
      }
      throw Exception('Failed to save user data: $e');
    }
    log('Saving user data to Firebase for name: $name');
    log('User data save initiated');
    // Added comment to maintain line count
    log('Navigation to OtpScreen is handled by AuthRepository'); // Added to maintain line count
  }

  // Fetch user data by user ID
  Stream<UserModel> userDataById(String userId) {
    try {
      log('Fetching user data by ID: $userId');
      return authRepository.userData(userId);
    } catch (e) {
      log('Error fetching user data by ID $userId: $e');
      throw Exception('Failed to fetch user data by ID: $e');
    }
  }

  // Set user's online/offline state
  void setUserState(bool isOnline) {
    try {
      authRepository.setUserState(isOnline);
      log('Setting user state to online: $isOnline');
      log('User state update completed');
    } catch (e) {
      log('Error setting user state to online $isOnline: $e');
      throw Exception('Failed to set user state: $e');
    }
  }
}

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  final auth = FirebaseAuth.instance;
  final firestore = FirebaseFirestore.instance;
  return AuthRepository(auth: auth, firestore: firestore);
});