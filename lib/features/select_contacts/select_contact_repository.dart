import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_contacts/flutter_contacts.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:zerotrace/utils.dart';
import 'package:zerotrace/features/chats/mobile_chat_screen.dart';

// ✅ Fix: Add the missing provider
final selectContactRepositoryProvider = Provider(
  (ref) => SelectContactRepository(firestore: FirebaseFirestore.instance),
);

class SelectContactRepository {
  final FirebaseFirestore firestore;

  SelectContactRepository({
    required this.firestore,
  });

  Future<List<Contact>> getContacts() async {
    List<Contact> contacts = [];
    try {
      if (await FlutterContacts.requestPermission()) {
        contacts = await FlutterContacts.getContacts(withProperties: true);
      }
    } catch (e) {
      // Remove context usage here, and manage error handling via other means if needed
    }
    return contacts;
  }

  // Updated method to accept BuildContext as a parameter
  void selectContact(Contact selectedContact, String formattedPhoneNumber, BuildContext context) async {
    try {
      var userCollection = await firestore.collection('users').get();
      bool isFound = false;

      for (var document in userCollection.docs) {
        Map<String, dynamic>? data = document.data();

        if (!data.containsKey("phoneNumber")) continue;

        String? storedPhoneNumber = data["phoneNumber"];
        if (storedPhoneNumber == null || storedPhoneNumber.isEmpty) continue;

        String normalizedStoredPhone = normalizePhoneNumber(storedPhoneNumber);

        // Compare formatted phone numbers
        if (formattedPhoneNumber == normalizedStoredPhone) {
          isFound = true;

          String profileImageUrl = data['profileImage'] ?? ''; // Get the profile image URL from the correct field
          String uid = data['uid'] ?? '';  // Retrieve the UID

          // Navigate to the chat screen with all required information, including profile image
          Navigator.pushNamed(
            context,
            MobileChatScreen.routeName,
            arguments: {
              'name': data['name'],              // Required ✅
              'uid': uid,                         // Required ✅
              'profilePic': profileImageUrl,     // Use profileImage from Firestore ✅
              'phoneNumber': data['phoneNumber'], // User's phone number ✅
              'isGroupChat': false,              // Default to false ✅
            },
          );
          break;
        }
      }

      if (!isFound) {
        showSnackBar(context: context, content: '⚠️ This number does not exist on this app.');
      }
    } catch (e) {
      showSnackBar(context: context, content: '❌ Error: ${e.toString()}');
    }
  }

  // ✅ Function to normalize phone numbers for comparison
  String normalizePhoneNumber(String phoneNumber) {
    return phoneNumber
        .replaceAll(RegExp(r'\s+'), '') // Remove spaces
        .replaceAll(RegExp(r'[-()]'), '') // Remove dashes and parentheses
        .replaceAll(RegExp(r'^\+91'), '') // Remove +91 if present
        .trim();
  }
}
