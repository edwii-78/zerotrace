import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:zerotrace/auth_screen/welcome_screen.dart';

class AccountPage extends StatelessWidget {
  static const String routeName = '/account';

  const AccountPage({super.key});

  Future<void> signOut(BuildContext context) async {
    await FirebaseAuth.instance.signOut();
    Navigator.pushReplacementNamed(context, WelcomeScreen.routeName);
  }

  Future<void> deleteAccount(BuildContext context) async {
    User? user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      try {
        // Delete user data from Firestore
        await FirebaseFirestore.instance.collection('users').doc(user.uid).delete();
        
        // Delete user from Authentication
        await user.delete();

        // Delete profile picture from Firebase Storage (if exists)
        final storageRef = FirebaseStorage.instance.ref().child('profile_pictures/${user.uid}');
        try {
          await storageRef.delete();
        } catch (e) {
          // Ignore if the file doesn't exist, but log for debugging
          debugPrint('Profile picture deletion skipped or failed: $e');
        }

        // Redirect to WelcomeScreen after successful deletion
        Navigator.pushReplacementNamed(context, WelcomeScreen.routeName);

        // Show success message
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Account deleted successfully', style: TextStyle(color: Colors.white)),
            backgroundColor: Colors.blueAccent,
          ),
        );
      } catch (e) {
        // Show error message if deletion fails
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error deleting account: $e', style: TextStyle(color: Colors.white)),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  void showDeleteConfirmation(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.grey[900], // Dark background for modern look
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16), // Rounded corners
        ),
        title: const Text(
          'Delete Account',
          style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold),
        ),
        content: const Text(
          'Are you sure you want to delete your account? This action cannot be undone.',
          style: TextStyle(color: Colors.white70, fontSize: 16),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text(
              'Cancel',
              style: TextStyle(color: Colors.blueAccent, fontSize: 16),
            ),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              deleteAccount(context);
            },
            child: const Text(
              'Delete',
              style: TextStyle(color: Colors.red, fontSize: 16),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black, // Pure black background for modern look
      appBar: AppBar(
        backgroundColor: Colors.black,
        elevation: 0, // No shadow for a flat, modern design
        title: const Text(
          'Account',
          style: TextStyle(
            color: Colors.blueAccent, // Blue accent for title
            fontSize: 24,
            fontWeight: FontWeight.bold,
            letterSpacing: 0.5, // Slight modern touch
          ),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios, color: Colors.blueAccent),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Account Actions with modern cards
            Card(
              color: Colors.grey[900], // Dark grey card for contrast
              elevation: 4, // Subtle shadow for depth
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12), // Rounded corners
              ),
              margin: const EdgeInsets.only(bottom: 16),
              child: Column(
                children: [
                  _buildActionTile(
                    context,
                    icon: Icons.logout,
                    title: 'Sign Out',
                    color: Colors.blueAccent,
                    onTap: () => signOut(context),
                  ),
                  const Divider(color: Colors.grey, thickness: 0.5),
                  _buildActionTile(
                    context,
                    icon: Icons.delete,
                    title: 'Delete Account',
                    color: Colors.red,
                    onTap: () => showDeleteConfirmation(context),
                  ),
                ],
              ),
            ),
            // Additional Info or Placeholder (optional modern touch)
            const Text(
              'Manage your account securely and efficiently.',
              style: TextStyle(
                color: Colors.white70,
                fontSize: 14,
                fontWeight: FontWeight.w400,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionTile(BuildContext context,
      {required IconData icon,
      required String title,
      required Color color,
      required VoidCallback onTap}) {
    return ListTile(
      leading: Icon(
        icon,
        color: color,
        size: 28, // Larger, modern icon size
      ),
      title: Text(
        title,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 16,
          fontWeight: FontWeight.w500,
        ),
      ),
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12), // Rounded corners
      ),
      tileColor: Colors.grey[900], // Match card background
    );
  }
}