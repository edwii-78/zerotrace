import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:zerotrace/screens/settings/AccountPage.dart';// Add this import
import 'package:zerotrace/screens/settings/edit_profile_screen.dart'; // New import

class SettingsPage extends StatelessWidget {
  static const String routeName = '/settings';

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  SettingsPage({super.key});

  Future<Map<String, dynamic>?> getUserData() async {
    User? user = _auth.currentUser;
    if (user != null) {
      DocumentSnapshot userDoc =
          await _firestore.collection('users').doc(user.uid).get();
      return userDoc.data() as Map<String, dynamic>?;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black, // Pure black background for modern look
      appBar: AppBar(
        backgroundColor: Colors.black,
        elevation: 0, // No shadow for a flat, modern design
        title: const Text(
          'Settings',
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
        actions: [
          IconButton(
            icon: const Icon(Icons.edit, color: Colors.blueAccent),
            onPressed: () {
              Navigator.pushNamed(
                context,
                EditProfileScreen.routeName,
              );
            },
            tooltip: 'Edit Profile',
          ),
        ],
      ),
      body: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        child: FutureBuilder<Map<String, dynamic>?>(
          future: getUserData(),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(
                child: CircularProgressIndicator(color: Colors.blueAccent),
              );
            }
            if (snapshot.hasError || snapshot.data == null) {
              return const Center(
                child: Text(
                  'Error loading user data',
                  style: TextStyle(color: Colors.white70, fontSize: 16),
                ),
              );
            }

            Map<String, dynamic>? userData = snapshot.data;
            String name = userData?['name'] ?? 'Unknown User';
            String about = userData?['about'] ?? 'Hey there! I am using this app.';
            String profileImage =
                userData?['profileImage'] ?? 'assets/profile_image.png';

            return SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Profile section with modern card design
                  Card(
                    color: Colors.grey[900], // Dark grey card for contrast
                    elevation: 4, // Subtle shadow for depth
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12), // Rounded corners
                    ),
                    margin: const EdgeInsets.only(bottom: 20),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 40,
                            backgroundColor: Colors.transparent, // No blue background
                            child: ClipOval(
                              child: profileImage.startsWith('http')
                                  ? Image.network(
                                      profileImage,
                                      width: 80,
                                      height: 80,
                                      fit: BoxFit.cover,
                                      loadingBuilder: (context, child, loadingProgress) {
                                        if (loadingProgress == null) return child;
                                        return const CircularProgressIndicator(
                                            color: Colors.blueAccent);
                                      },
                                      errorBuilder: (context, error, stackTrace) {
                                        return const Icon(Icons.person,
                                            size: 80, color: Colors.grey);
                                      },
                                    )
                                  : Image.asset(
                                      profileImage,
                                      width: 80,
                                      height: 80,
                                      fit: BoxFit.cover,
                                      errorBuilder: (context, error, stackTrace) {
                                        return const Icon(Icons.person,
                                            size: 80, color: Colors.grey);
                                      },
                                    ),
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  name,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 24,
                                    fontWeight: FontWeight.bold,
                                    letterSpacing: 0.5,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                                Text(
                                  _auth.currentUser?.phoneNumber ?? '',
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  // About Me section with modern styling
                  const Text(
                    'About Me',
                    style: TextStyle(
                      color: Colors.blueAccent,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.5,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    about,
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 16,
                      fontWeight: FontWeight.w400,
                      height: 1.5, // Line height for readability
                    ),
                  ),
                  const SizedBox(height: 30),
                  // Settings Section with modern list tiles
                  ListView(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    children: [
                      _buildSettingsTile(
                        context,
                        icon: Icons.account_circle,
                        title: 'Account',
                        onTap: () {
                          Navigator.pushNamed(context, AccountPage.routeName);
                        },
                      ),
                      _buildSettingsTile(
                        context,
                        icon: Icons.photo_album,
                        title: 'My Media',
                        onTap: () {},
                      ),
                      _buildSettingsTile(
                        context,
                        icon: Icons.notifications,
                        title: 'Notifications',
                        onTap: () {},
                      ),
                      _buildSettingsTile(
                        context,
                        icon: Icons.help,
                        title: 'Help',
                        onTap: () {},
                      ),
                      _buildSettingsTile(
                        context,
                        icon: Icons.share,
                        title: 'Share App',
                        onTap: () {},
                      ),
                      _buildSettingsTile(
                        context,
                        icon: Icons.color_lens,
                        title: 'Change Theme',
                        onTap: () {},
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildSettingsTile(BuildContext context,
      {required IconData icon,
      required String title,
      required VoidCallback onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Card(
        elevation: 6, // Increased elevation for a floating effect
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16), // More pronounced curve
        ),
        margin: const EdgeInsets.symmetric(vertical: 10), // Slightly more spacing
        child: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Colors.grey[850]!, // Darker grey
                Colors.grey[900]!, // Slightly lighter grey
              ],
            ),
            borderRadius: BorderRadius.circular(16), // Match card curve
            boxShadow: [
              BoxShadow(
                color: Colors.blueAccent.withOpacity(0.2), // Subtle blue glow
                blurRadius: 8,
                spreadRadius: 1,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: ListTile(
            leading: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.blueAccent.withOpacity(0.1), // Subtle icon background
              ),
              child: Icon(
                icon,
                color: Colors.blueAccent, // Blue accent for icons
                size: 30, // Slightly larger icon
              ),
            ),
            title: Text(
              title,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w600, // Bolder for modern look
                letterSpacing: 0.3,
              ),
            ),
            trailing: const Icon(
              Icons.arrow_forward_ios,
              color: Colors.blueAccent,
              size: 20,
            ),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16), // Match container curve
            ),
          ),
        ),
      ),
    );
  }
}