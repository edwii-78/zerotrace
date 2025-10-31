import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:zerotrace/auth_screen/auth_controller.dart';
import 'package:zerotrace/user_model.dart';

class ReceiverProfileScreen extends ConsumerStatefulWidget {
  static const String routeName = '/receiver-profile';

  final String receiverUid; // Receiver's user ID

  const ReceiverProfileScreen({super.key, required this.receiverUid});

  @override
  ConsumerState<ReceiverProfileScreen> createState() => _ReceiverProfileScreenState();
}

class _ReceiverProfileScreenState extends ConsumerState<ReceiverProfileScreen> with SingleTickerProviderStateMixin {
  late AnimationController _fadeController;
  late Animation<double> _fadeAnimation;

  @override
  void initState() {
    super.initState();
    _fadeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
    _fadeAnimation = CurvedAnimation(parent: _fadeController, curve: Curves.easeIn);
    _fadeController.forward(); // Start the fade animation on load
  }

  @override
  void dispose() {
    _fadeController.dispose();
    super.dispose();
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
          'Profile',
          style: TextStyle(
            color: Colors.blueAccent,
            fontSize: 24,
            fontWeight: FontWeight.bold,
            letterSpacing: 0.5, // Slight modern touch
          ),
        ),
      ),
      body: Consumer(
        builder: (context, ref, child) {
          final userStream = ref.watch(authControllerProvider).userDataById(widget.receiverUid);
          return StreamBuilder<UserModel>(
            stream: userStream,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator(color: Colors.blueAccent));
              }

              if (!snapshot.hasData || snapshot.data == null) {
                return const Center(
                  child: Text(
                    'User not found',
                    style: TextStyle(color: Colors.white70, fontSize: 16),
                  ),
                );
              }

              final user = snapshot.data!;
              return FadeTransition(
                opacity: _fadeAnimation,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Profile picture with Hero animation for transition
                      Center(
                        child: Hero(
                          tag: 'profile_${widget.receiverUid}',
                          child: CircleAvatar(
                            radius: 60,
                            backgroundColor: Colors.transparent, // No background color
                            child: ClipOval(
                              child: user.profilePic.isNotEmpty
                                  ? Image.network(
                                      user.profilePic,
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
                      // Name
                      Center(
                        child: Text(
                          user.name.isNotEmpty ? user.name : 'Unknown User',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 28,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0.5,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                      const SizedBox(height: 10),
                      // Phone Number
                      Center(
                        child: Text(
                          user.phoneNumber.isNotEmpty ? user.phoneNumber : 'No phone number',
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 16,
                            fontWeight: FontWeight.w500,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                      const SizedBox(height: 20),
                      // About (if available)
                      if (user.about.isNotEmpty) ...[
                        const Text(
                          'About',
                          style: TextStyle(
                            color: Colors.blueAccent,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0.5,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          user.about,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 16,
                            fontWeight: FontWeight.w400,
                            height: 1.5, // Line height for readability
                          ),
                          textAlign: TextAlign.justify,
                        ),
                      ],
                      const SizedBox(height: 30),
                      // Additional Info or Placeholder (optional modern touch)
                      const Center(
                        child: Text(
                          'View and manage your chat connection securely.',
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
              );
            },
          );
        },
      ),
    );
  }
}