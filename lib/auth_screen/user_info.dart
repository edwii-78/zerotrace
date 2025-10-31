import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart'; // Added for addPostFrameCallback
import 'package:image_picker/image_picker.dart';
import 'package:zerotrace/user_model.dart';
import 'package:zerotrace/utils.dart';
import 'package:zerotrace/screens/homepage.dart';
import 'package:zerotrace/auth_screen/otp_screen.dart';
import 'package:zerotrace/auth_screen/widgets/custom_button.dart';

class UserInfoScreen extends StatefulWidget {
  static const String routeName = "/userinfo";

  const UserInfoScreen({super.key});

  @override
  State<UserInfoScreen> createState() => _UserInfoScreenState();
}

class _UserInfoScreenState extends State<UserInfoScreen>
    with SingleTickerProviderStateMixin {
  final TextEditingController nameController = TextEditingController();
  final TextEditingController aboutController = TextEditingController();
  File? imageFile;
  bool isLoading = false;

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseStorage _storage = FirebaseStorage.instance;

  UserModel? currentUser;

  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;
  late Animation<double> _scaleAnimation;

  bool _isAnimationControllerDisposed = false;

  @override
  void initState() {
    super.initState();
    loadUserData();

    // Initialize animation controller
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    )..forward();

    _fadeAnimation = CurvedAnimation(
      parent: _animationController,
      curve: Curves.easeInOut,
    );

    _scaleAnimation = Tween<double>(begin: 0.9, end: 1.0).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeOutBack),
    );
  }

  @override
  void dispose() {
    _isAnimationControllerDisposed = true; // Mark controller as disposed
    _animationController.dispose();
    nameController.dispose();
    aboutController.dispose();
    super.dispose();
  }

  void _safeForwardAnimation() {
    if (!_isAnimationControllerDisposed && !_animationController.isAnimating && mounted) {
      _animationController.forward();
    }
  }

  void _safeReverseAnimation() {
    if (!_isAnimationControllerDisposed && _animationController.isAnimating && mounted) {
      _animationController.reverse();
    }
  }

  Future<void> loadUserData() async {
    final user = _auth.currentUser;
    if (user == null) return;

    try {
      final userDoc = await _firestore.collection("users").doc(user.uid).get();
      if (userDoc.exists && mounted) {
        final userData = userDoc.data() as Map<String, dynamic>;
        setState(() {
          currentUser = UserModel.fromMap(userData);
          nameController.text = currentUser?.name ?? "";
          aboutController.text = currentUser?.about ?? "";
        });
      }
    } catch (e) {
      if (mounted) {
        showSnackBar(context: context, content: "Error loading user data: $e");
      }
    }
  }

  Future<File?> pickImageFromGallery() async {
    try {
      final pickedImage = await ImagePicker().pickImage(source: ImageSource.gallery);
      return pickedImage != null ? File(pickedImage.path) : null;
    } catch (e) {
      if (mounted) {
        showSnackBar(context: context, content: "Gallery error: $e");
      }
      return null;
    }
  }

  Future<File?> captureImageFromCamera() async {
    try {
      final pickedImage = await ImagePicker().pickImage(source: ImageSource.camera);
      return pickedImage != null ? File(pickedImage.path) : null;
    } catch (e) {
      if (mounted) {
        showSnackBar(context: context, content: "Camera error: $e");
      }
      return null;
    }
  }

  void selectImageSource() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.black,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library, color: Colors.blueAccent),
              title: const Text("Gallery", style: TextStyle(color: Colors.white)),
              onTap: () async {
                Navigator.pop(context);
                final img = await pickImageFromGallery();
                if (img != null && mounted) {
                  setState(() {
                    imageFile = img;
                  });
                  _safeReverseAnimation();
                  _safeForwardAnimation(); // Direct call instead of .then()
                }
              },
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt, color: Colors.blueAccent),
              title: const Text("Camera", style: TextStyle(color: Colors.white)),
              onTap: () async {
                Navigator.pop(context);
                final img = await captureImageFromCamera();
                if (img != null && mounted) {
                  setState(() {
                    imageFile = img;
                  });
                  _safeReverseAnimation();
                  _safeForwardAnimation(); // Direct call instead of .then()
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<String> uploadImage(File image) async {
    final ref = _storage.ref().child("profile_images/${_auth.currentUser!.uid}.jpg");
    final uploadTask = ref.putFile(image);
    final snapshot = await uploadTask;
    return await snapshot.ref.getDownloadURL();
  }

  Future<void> saveUserData() async {
    final name = nameController.text.trim();
    final about = aboutController.text.trim();

    if (name.isEmpty || about.isEmpty) {
      if (mounted) {
        showSnackBar(context: context, content: "Please fill in all fields");
      }
      return;
    }

    setState(() => isLoading = true);

    try {
      String uploadedImageUrl = currentUser?.profilePic ?? "";
      if (imageFile != null) {
        uploadedImageUrl = await uploadImage(imageFile!);
      }

      final updatedUser = UserModel(
        uid: _auth.currentUser!.uid,
        name: name,
        profilePic: uploadedImageUrl,
        about: about,
        isOnline: true,
        phoneNumber: _auth.currentUser!.phoneNumber ?? "",
        groupId: currentUser?.groupId ?? [],
      );

      await _firestore.collection("users").doc(_auth.currentUser!.uid).set(
            updatedUser.toMap(),
            SetOptions(merge: true),
          );

      if (mounted) {
        showSnackBar(context: context, content: "Profile updated successfully!");
        _safeReverseAnimation();
        // Perform navigation immediately
        Navigator.pushAndRemoveUntil(
          context,
          _createSlideRoute(const HomePage()),
          (route) => false,
        );
        // Use addPostFrameCallback to ensure _safeForwardAnimation is called after the frame is rendered
        SchedulerBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _safeForwardAnimation();
          }
        });
      }
    } catch (e) {
      if (mounted) {
        showSnackBar(context: context, content: "Error: $e");
      }
    } finally {
      if (mounted) {
        setState(() => isLoading = false);
      }
    }
  }

  // Custom Slide Route Transition
  Route _createSlideRoute(Widget page) {
    return PageRouteBuilder(
      transitionDuration: const Duration(milliseconds: 300),
      pageBuilder: (context, animation, secondaryAnimation) => page,
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        const begin = Offset(1.0, 0.0); // Slide from right
        const end = Offset.zero;
        const curve = Curves.easeInOut;
        var tween = Tween(begin: begin, end: end).chain(CurveTween(curve: curve));
        return SlideTransition(
          position: animation.drive(tween),
          child: child,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          children: [
            // Animated Back Arrow and Title
            Positioned(
              top: 20,
              left: 20,
              child: FadeTransition(
                opacity: _fadeAnimation,
                child: Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.arrow_back, color: Colors.blueAccent),
                      onPressed: () {
                        _safeReverseAnimation();
                        Navigator.pushReplacementNamed(
                          context,
                          OtpScreen.routeName,
                        );
                        // Use addPostFrameCallback to ensure forward animation runs after the frame
                        SchedulerBinding.instance.addPostFrameCallback((_) {
                          if (mounted) _safeForwardAnimation();
                        });
                      },
                    ),
                    const Text(
                      "Profile Setup",
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: Color.fromARGB(255, 255, 255, 255),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            // Main Content
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 30, vertical: 60),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    // Redesigned Animated Profile Picture
                    FadeTransition(
                      opacity: _fadeAnimation,
                      child: ScaleTransition(
                        scale: _scaleAnimation,
                        child: GestureDetector(
                          onTap: selectImageSource,
                          child: Stack(
                            alignment: Alignment.bottomRight,
                            children: [
                              Container(
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(color: Colors.blueAccent, width: 2),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.blueAccent.withOpacity(0.4),
                                      blurRadius: 20,
                                      spreadRadius: 5,
                                    ),
                                  ],
                                ),
                                child: CircleAvatar(
                                  radius: 100,
                                  backgroundColor: Colors.black, // Black background inside
                                  backgroundImage: imageFile != null
                                      ? FileImage(imageFile!)
                                      : (currentUser?.profilePic?.isNotEmpty ?? false
                                          ? NetworkImage(currentUser!.profilePic!)
                                          : null) as ImageProvider?,
                                  child: imageFile == null &&
                                          (currentUser?.profilePic?.isEmpty ?? true)
                                      ? const Icon(Icons.person,
                                          size: 100, color: Colors.blueAccent) // Blue icon
                                      : null,
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: const BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Colors.blueAccent,
                                ),
                                child: const Icon(Icons.camera_alt,
                                    size: 28, color: Colors.white),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 50),
                    // Animated Name Field
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 300),
                      curve: Curves.easeInOut,
                      child: TextField(
                        controller: nameController,
                        style: const TextStyle(color: Colors.white),
                        decoration: InputDecoration(
                          labelText: "Your Name",
                          labelStyle: const TextStyle(color: Colors.blueAccent),
                          filled: true,
                          fillColor: Colors.blueAccent.withOpacity(0.1),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide:
                                const BorderSide(color: Colors.blueAccent, width: 1),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide:
                                const BorderSide(color: Colors.blueAccent, width: 2),
                          ),
                          prefixIcon: const Icon(Icons.person, color: Colors.blueAccent),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    // Animated About Field
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 300),
                      curve: Curves.easeInOut,
                      child: TextField(
                        controller: aboutController,
                        maxLines: 3,
                        style: const TextStyle(color: Colors.white),
                        decoration: InputDecoration(
                          labelText: "About You",
                          labelStyle: const TextStyle(color: Colors.blueAccent),
                          filled: true,
                          fillColor: Colors.blueAccent.withOpacity(0.1),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide:
                                const BorderSide(color: Colors.blueAccent, width: 1),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide:
                                const BorderSide(color: Colors.blueAccent, width: 2),
                          ),
                          prefixIcon:
                              const Icon(Icons.info_outline, color: Colors.blueAccent),
                        ),
                      ),
                    ),
                    const SizedBox(height: 40),
                    // Animated Continue Button
                    ScaleTransition(
                      scale: _scaleAnimation,
                      child: SizedBox(
                        width: double.infinity,
                        height: 50,
                        child: CustomButton(
                          text: isLoading ? "Saving..." : "Continue",
                          onPressed: isLoading ? () {} : saveUserData,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}