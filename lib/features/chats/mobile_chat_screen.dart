import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:zerotrace/features/chats/chat_repository.dart';
import 'package:zerotrace/common/widgets/loader.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:zerotrace/features/chats/chat_controller.dart';
import 'package:zerotrace/auth_screen/auth_controller.dart';
import 'package:zerotrace/features/chats/widgets/bottom_chat_field.dart';
import 'package:zerotrace/user_model.dart';
import 'package:zerotrace/features/chats/widgets/chat_list.dart';
// For logging
import 'package:zerotrace/features/chats/receiver_profile_screen.dart'; // New import

// Centralized logging function (Added)
void log(String message) => debugPrint('[${DateTime.now()}] $message');

class MobileChatScreen extends ConsumerStatefulWidget {
  static const String routeName = '/mobile-chat-screen';

  final String name;
  final String uid; // Should be recipient's ID
  final bool isGroupChat;
  final String profilePic;
  final String phoneNumber;
  final String messageId;

  const MobileChatScreen({
    super.key,
    required this.name,
    required this.uid, // Ensure this is the recipient's ID
    required this.isGroupChat,
    required this.profilePic,
    required this.phoneNumber,
    required this.messageId,
  });

  @override
  ConsumerState<MobileChatScreen> createState() => _MobileChatScreenState();
}

class _MobileChatScreenState extends ConsumerState<MobileChatScreen> with SingleTickerProviderStateMixin {
  late AnimationController _animationController; // Add AnimationController
  late Animation<double> _animation; // Optional: Define animation if needed

  @override
  void initState() {
    super.initState();
    // Initialize AnimationController with this as the ticker provider
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500), // Match the AnimatedOpacity duration
    );
    // Optional: Define animation (e.g., for opacity)
    _animation = CurvedAnimation(parent: _animationController, curve: Curves.easeInOut);
    _animationController.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _animationController.dispose(); // Dispose of the AnimationController
    super.dispose();
  }

  void _markMessagesAsSeen(BuildContext context, WidgetRef ref, String chatId, String userId) async {
    final chatController = ref.read(chatControllerProvider);

    QuerySnapshot querySnapshot = await FirebaseFirestore.instance
        .collection("chats")
        .doc(chatId)
        .collection("messages")
        .where("receiverId", isEqualTo: userId)
        .where("isSeen", isEqualTo: false)
        .get();

    for (var doc in querySnapshot.docs) {
      chatController.setChatMessageSeen(context, userId, doc.id);
    }
  }

  void _navigateToReceiverProfile(BuildContext context) {
    Navigator.pushNamed(
      context,
      ReceiverProfileScreen.routeName,
      arguments: {'receiverUid': widget.uid},
    );
  }

  @override
  Widget build(BuildContext context) {
    // Use Consumer to access Riverpod providers within the build method
    return Consumer(
      builder: (context, ref, child) {
        log('MobileChatScreen: uid (recipient) = ${widget.uid}, isGroupChat = ${widget.isGroupChat}, senderId = ${ref.read(userDataAuthProvider).value?.uid}');
        return FutureBuilder<UserModel?>(
          future: ref.read(userDataAuthProvider.future),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Scaffold(body: Center(child: Loader()));
            }

            if (!snapshot.hasData || snapshot.data == null) {
              log('Error: User data not available');
              return const Scaffold(
                body: Center(child: Text("Error loading user data", style: TextStyle(color: Colors.white))),
              );
            }

            String userId = snapshot.data!.uid; // Sender's ID
            if (widget.uid == userId) {
              log('Warning: MobileChatScreen uid matches senderId (${widget.uid}). This may cause self-session errors.');
            }
            _markMessagesAsSeen(context, ref, widget.uid, userId); // Use uid as chatId, userId as sender

            return Scaffold(
              backgroundColor: Colors.black, // Dark background for modern look
              appBar: AppBar(
                backgroundColor: Colors.black,
                elevation: 0, // No shadow for a flat, modern design
                titleSpacing: 0,
                title: Row(
                  children: [
                    const SizedBox(width: 8),
                    // Profile picture with Hero animation for transition
                    GestureDetector(
                      onTap: () => _navigateToReceiverProfile(context), // Already correctly set
                      child: Hero(
                        tag: 'profile_${widget.uid}',
                        child: CircleAvatar(
                          radius: 24,
                          backgroundColor: Colors.transparent, // Remove blue background
                          child: ClipOval(
                            child: widget.profilePic.isNotEmpty
                                ? Image.network(
                                    widget.profilePic,
                                    width: 48,
                                    height: 48,
                                    fit: BoxFit.cover,
                                    loadingBuilder: (context, child, loadingProgress) {
                                      if (loadingProgress == null) return child;
                                      return const CircularProgressIndicator(color: Colors.grey);
                                    },
                                    errorBuilder: (context, error, stackTrace) {
                                      return const Icon(Icons.person, size: 48, color: Colors.grey);
                                    },
                                  )
                                : const Icon(Icons.person, size: 48, color: Colors.grey),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: GestureDetector(
                        onTap: () => _navigateToReceiverProfile(context), // Ensure tapping name redirects
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              widget.name.isNotEmpty ? widget.name : "Unknown User",
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.bold, // Bold for modern emphasis
                                letterSpacing: 0.5, // Slight modern touch
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                            Consumer(
                              builder: (context, ref, _) {
                                final isTyping = ref.watch(typingStatusProvider(widget.uid)).value ?? false;
                                final isRecording = ref.watch(recordingStatusProvider(widget.uid)).value ?? false;

                                return Text(
                                  isRecording
                                      ? 'Recording...'
                                      : isTyping
                                          ? 'Typing...'
                                          : widget.isGroupChat ? '' : 'Online',
                                  style: TextStyle(
                                    color: isRecording
                                        ? Colors.red
                                        : isTyping
                                            ? Colors.blueAccent
                                            : Colors.grey,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500, // Lighter weight for modern look
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                centerTitle: false,
                actions: [
                  IconButton(
                    onPressed: () {},
                    icon: const Icon(Icons.video_call, color: Colors.blueAccent, size: 24), // Larger, modern icon
                  ),
                  IconButton(
                    onPressed: () {},
                    icon: const Icon(Icons.call, color: Colors.blueAccent, size: 24), // Larger, modern icon
                  ),
                  IconButton(
                    onPressed: () {},
                    icon: const Icon(Icons.more_vert, color: Colors.blueAccent, size: 24), // Larger, modern icon
                  ),
                ],
              ),
              body: Column(
                children: [
                  Consumer(
                    builder: (context, ref, _) {
                      if (!mounted) return const SizedBox.shrink(); // Safety check
                      final isTyping = ref.watch(typingStatusProvider(widget.uid)).value ?? false;
                      final isRecording = ref.watch(recordingStatusProvider(widget.uid)).value ?? false;

                      if (isTyping || isRecording) {
                        if (!_animationController.isAnimating) _animationController.forward();
                        return FadeTransition(
                          opacity: _animation,
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
                            decoration: BoxDecoration(
                              color: Colors.grey[900], // Slightly lighter dark for contrast
                              borderRadius: BorderRadius.circular(8), // Rounded for modern look
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                if (isTyping) ...[
                                  Text(
                                    'Typing...',
                                    style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w500),
                                  ),
                                  const SizedBox(width: 8),
                                  AnimatedOpacity(
                                    opacity: _animation.value,
                                    duration: const Duration(milliseconds: 500),
                                    child: const Icon(Icons.keyboard, color: Colors.blueAccent, size: 20),
                                  ),
                                ],
                                if (isRecording) ...[
                                  Text(
                                    'Recording...',
                                    style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w500),
                                  ),
                                  const SizedBox(width: 8),
                                  AnimatedIcon(
                                    icon: AnimatedIcons.play_pause,
                                    progress: _animationController,
                                    color: Colors.red,
                                    size: 20, // Larger, modern size
                                  ),
                                ],
                              ],
                            ),
                          ),
                        );
                      }
                      if (_animationController.isAnimating) _animationController.reverse();
                      return const SizedBox.shrink();
                    },
                  ),
                  Expanded(
                    child: ChatList(
                      recieverUserId: widget.uid,
                      isGroupChat: widget.isGroupChat,
                    ),
                  ),
                  widget.isGroupChat
                      ? BottomChatField(
                          recieverUserId: widget.uid,
                          isGroupChat: widget.isGroupChat,
                          receiverName: widget.name,
                        )
                      : StreamBuilder<UserModel>(
                          stream: ref.read(authControllerProvider).userDataById(widget.uid),
                          builder: (context, snapshot) {
                            String receiverName = widget.name;
                            if (snapshot.hasData && snapshot.data != null) {
                              UserModel user = snapshot.data!;
                              receiverName = user.name.isNotEmpty ? user.name : widget.name;
                            }
                            return BottomChatField(
                              recieverUserId: widget.uid,
                              isGroupChat: widget.isGroupChat,
                              receiverName: receiverName,
                            );
                          },
                        ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildChatTitle(String name, String profilePic, {bool isOnline = false}) {
    return Consumer(
      builder: (context, ref, _) {
        final isTyping = ref.watch(typingStatusProvider(widget.uid)).value ?? false;
        final isRecording = ref.watch(recordingStatusProvider(widget.uid)).value ?? false;

        return Row(
          children: [
            const SizedBox(width: 8),
            CircleAvatar(
              radius: 24,
              backgroundColor: Colors.transparent, // Remove blue background
              child: ClipOval(
                child: profilePic.isNotEmpty
                    ? Image.network(
                        profilePic,
                        width: 48,
                        height: 48,
                        fit: BoxFit.cover,
                        loadingBuilder: (context, child, loadingProgress) {
                          if (loadingProgress == null) return child;
                          return const CircularProgressIndicator(color: Colors.grey);
                        },
                        errorBuilder: (context, error, stackTrace) {
                          return const Icon(Icons.person, size: 48, color: Colors.grey);
                        },
                      )
                    : const Icon(Icons.person, size: 48, color: Colors.grey),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    name.isNotEmpty ? name : "Unknown User",
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.bold, // Bold for modern emphasis
                      letterSpacing: 0.5, // Slight modern touch
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    isRecording
                        ? 'Recording...'
                        : isTyping
                            ? 'Typing...'
                            : isOnline
                                ? 'Online'
                                : '',
                    style: TextStyle(
                      color: isRecording
                          ? Colors.red
                          : isTyping
                              ? Colors.blueAccent
                              : isOnline
                                  ? Colors.grey
                                  : Colors.grey,
                      fontSize: 12,
                      fontWeight: FontWeight.w500, // Lighter weight for modern look
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}