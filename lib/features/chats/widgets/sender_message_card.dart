import 'package:flutter/material.dart';
import 'package:swipe_to/swipe_to.dart';
import 'package:zerotrace/common/message_enum.dart';
import 'package:zerotrace/features/chats/widgets/display_text_image_gif.dart';

// Centralized logging function
void log(String message) => debugPrint('[${DateTime.now()}] $message');

const backgroundColor = Color.fromRGBO(5, 20, 50, 1);
const darkBlue = Color.fromARGB(255, 5, 71, 202);

class SenderMessageCard extends StatelessWidget {
  const SenderMessageCard({
    super.key,
    required this.message,
    required this.date,
    required this.type,
    required this.onRightSwipe,
    required this.repliedText,
    required this.username,
    required this.repliedMessageType,
    required this.senderId,
    required this.receiverUserId, // Added parameter
    this.isFirstInSequence = true, // Added to control extending portion
  });

  final String message;
  final String date;
  final MessageEnum type;
  final GestureDragUpdateCallback? onRightSwipe;
  final String repliedText;
  final String username;
  final MessageEnum repliedMessageType;
  final String senderId;
  final String receiverUserId; // Added parameter
  final bool isFirstInSequence; // Added to control extending portion

  @override
  Widget build(BuildContext context) {
    final isReplying = repliedText.isNotEmpty;
    log('Rendering SenderMessageCard: Type=${type.name}, Sender=$senderId');

    return SwipeTo(
      onRightSwipe: (details) {
        if (onRightSwipe != null) {
          onRightSwipe!(details);
          log('Right swipe detected on message: $message');
        }
      },
      child: Align(
        alignment: Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.of(context).size.width * 0.75, // Dynamic up to 75% of screen
          ),
          child: Card(
            elevation: 0,
            color: Colors.transparent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.only(
                topLeft: isFirstInSequence ? const Radius.circular(4) : const Radius.circular(16), // Extending portion
                topRight: const Radius.circular(16),
                bottomLeft: isFirstInSequence ? const Radius.circular(4) : const Radius.circular(16), // Extending portion
                bottomRight: const Radius.circular(16),
              ),
            ),
            margin: const EdgeInsets.symmetric(horizontal: 15, vertical: 6),
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Colors.black.withOpacity(0.3),
                    Colors.black.withOpacity(0.1),
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.only(
                  topLeft: isFirstInSequence ? const Radius.circular(4) : const Radius.circular(16), // Extending portion
                  topRight: const Radius.circular(16),
                  bottomLeft: isFirstInSequence ? const Radius.circular(4) : const Radius.circular(16), // Extending portion
                  bottomRight: const Radius.circular(16),
                ),
                boxShadow: [
                  BoxShadow(
                    color: darkBlue.withOpacity(0.3),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Stack(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (isReplying) ...[
                          Text(
                            username,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              color: Colors.white70,
                              fontSize: 14,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: darkBlue.withOpacity(0.5),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: DisplayTextImageGIF(
                              message: repliedText,
                              type: repliedMessageType,
                              isMe: false, // Sender is not the current user
                              receiverUserId: receiverUserId, // Pass receiverUserId
                            ),
                          ),
                          const SizedBox(height: 10),
                        ],
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: darkBlue.withOpacity(0.8),
                            borderRadius: BorderRadius.circular(10),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withOpacity(0.2),
                                blurRadius: 6,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: DisplayTextImageGIF(
                            message: message,
                            type: type,
                            isMe: false, // Sender is not the current user
                            receiverUserId: receiverUserId, // Pass receiverUserId
                          ),
                        ),
                      ],
                    ),
                  ),
                  Positioned(
                    bottom: 6,
                    right: 12,
                    child: Text(
                      date,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Colors.white,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}