import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:image_picker/image_picker.dart';
import 'package:zerotrace/utils.dart';
import 'package:zerotrace/auth_screen/widgets/custom_button.dart'; // Assuming this is your custom button widget

class EditProfileScreen extends ConsumerStatefulWidget {
  static const String routeName = '/edit-profile';

  const EditProfileScreen({super.key});

  @override
  ConsumerState<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends ConsumerState<EditProfileScreen> with SingleTickerProviderStateMixin {
  late AnimationController _fadeController;
  late Animation<double> _fadeAnimation;

  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _aboutController = TextEditingController();
  String? _profileImageUrl;
  File? _newProfileImage;

  @override
  void initState() {
    super.initState();
    _fadeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
    _fadeAnimation = CurvedAnimation(parent: _fadeController, curve: Curves.easeIn);
    _fadeController.forward(); // Start the fade animation on load
    _loadUserData();
  }

  @override
  void dispose() {
    _fadeController.dispose();
    _nameController.dispose();
    _aboutController.dispose();
    super.dispose();
  }

  Future<void> _loadUserData() async {
    User? user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      DocumentSnapshot userDoc = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();
      if (userDoc.exists) {
        Map<String, dynamic> data = userDoc.data() as Map<String, dynamic>;
        setState(() {
          _nameController.text = data['name'] ?? '';
          _aboutController.text = data['about'] ?? '';
          _profileImageUrl = data['profileImage'] ?? '';
        });
      }
    }
  }

  Future<void> _pickImage() async {
    final pickedFile = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (pickedFile != null) {
      setState(() {
        _newProfileImage = File(pickedFile.path);
      });
    }
  }

  Future<void> _saveProfile() async {
    User? user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      try {
        String? newProfileImageUrl;
        if (_newProfileImage != null) {
          final storageRef = FirebaseStorage.instance.ref().child('profile_pictures/${user.uid}');
          await storageRef.putFile(_newProfileImage!);
          newProfileImageUrl = await storageRef.getDownloadURL();
        }

        await FirebaseFirestore.instance.collection('users').doc(user.uid).update({
          'name': _nameController.text.trim().isEmpty ? null : _nameController.text.trim(),
          'about': _aboutController.text.trim().isEmpty ? null : _aboutController.text.trim(),
          'profileImage': newProfileImageUrl ?? _profileImageUrl,
        });

        showSnackBar(context: context, content: 'Profile updated successfully');
        Navigator.pop(context); // Return to SettingsPage
      } catch (e) {
        showSnackBar(context: context, content: 'Error updating profile: $e');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black, // Black background for modern look
      appBar: AppBar(
        backgroundColor: Colors.black,
        elevation: 0, // No shadow for a flat, modern design
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios, color: Colors.blueAccent),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Edit Profile',
          style: TextStyle(
            color: Colors.blueAccent,
            fontSize: 24,
            fontWeight: FontWeight.bold,
            letterSpacing: 0.5, // Slight modern touch
          ),
        ),
      ),
      body: FadeTransition(
        opacity: _fadeAnimation,
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Profile picture section with edit option
              Center(
                child: GestureDetector(
                  onTap: _pickImage,
                  child: CircleAvatar(
                    radius: 60,
                    backgroundColor: Colors.transparent, // No background color
                    child: ClipOval(
                      child: _newProfileImage != null
                          ? Image.file(
                              _newProfileImage!,
                              width: 120,
                              height: 120,
                              fit: BoxFit.cover,
                              errorBuilder: (context, error, stackTrace) {
                                return const Icon(Icons.person, size: 120, color: Colors.grey);
                              },
                            )
                          : _profileImageUrl != null && _profileImageUrl!.isNotEmpty
                              ? Image.network(
                                  _profileImageUrl!,
                                  width: 120,
                                  height: 120,
                                  fit: BoxFit.cover,
                                  loadingBuilder: (context, child, loadingProgress) {
                                    if (loadingProgress == null) return child;
                                    return const CircularProgressIndicator(color: Colors.blueAccent);
                                  },
                                  errorBuilder: (context, error, stackTrace) {
                                    return const Icon(Icons.person, size: 120, color: Colors.grey);
                                  },
                                )
                              : const Icon(Icons.person, size: 120, color: Colors.grey),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              // Name field
              TextField(
                controller: _nameController,
                decoration: InputDecoration(
                  labelText: 'Name',
                  labelStyle: const TextStyle(color: Colors.blueAccent),
                  filled: true,
                  fillColor: Colors.grey[900], // Dark grey for contrast
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: Colors.blueAccent, width: 2),
                  ),
                ),
                style: const TextStyle(color: Colors.white, fontSize: 16),
              ),
              const SizedBox(height: 16),
              // About field
              TextField(
                controller: _aboutController,
                decoration: InputDecoration(
                  labelText: 'About',
                  labelStyle: const TextStyle(color: Colors.blueAccent),
                  filled: true,
                  fillColor: Colors.grey[900], // Dark grey for contrast
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: Colors.blueAccent, width: 2),
                  ),
                ),
                style: const TextStyle(color: Colors.white, fontSize: 16),
                maxLines: 3,
              ),
              const SizedBox(height: 30),
              // Save button with CustomButton (updated for onPressed)
              Center(
                child: CustomButton(
                  text: 'Save Changes',
                  onPressed: _saveProfile, // Changed from onTap to onPressed
                
                ),
              ),
              const SizedBox(height: 20),
              // Additional Info or Placeholder (optional modern touch)
              const Center(
                child: Text(
                  'Update your profile to personalize your experience.',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 14,
                    fontWeight: FontWeight.w400,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}