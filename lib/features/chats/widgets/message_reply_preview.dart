import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:zerotrace/common/message_reply_provider.dart';
import 'package:zerotrace/features/chats/widgets/display_text_image_gif.dart';

// Define color constants to match SenderMessageCard
const backgroundColor = Color.fromRGBO(5, 20, 50, 1);
const darkBlue = Color.fromARGB(255, 5, 71, 202);

class MessageReplyPreview extends ConsumerWidget {
  final String receiverName; // Receiver's name passed from parent widget
  final String receiverUserId; // Added parameter for receiverUserId

  const MessageReplyPreview({
    super.key,
    required this.receiverName, // Required parameter
    required this.receiverUserId, // Required parameter
  });

  void cancelReply(WidgetRef ref) {
    ref.read(messageReplyProvider.state).update((state) => null);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final messageReply = ref.watch(messageReplyProvider);

    // If no reply is being previewed, return an empty container
    if (messageReply == null) return const SizedBox.shrink();

    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.85, // Compact width
        ),
        child: Card(
          elevation: 0,
          color: Colors.transparent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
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
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                  color: darkBlue.withOpacity(0.3),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Left vertical bar (modern accent)
                  Container(
                    width: 4,
                    decoration: BoxDecoration(
                      color: darkBlue,
                      borderRadius: const BorderRadius.only(
                        topLeft: Radius.circular(12),
                        bottomLeft: Radius.circular(12),
                      ),
                    ),
                  ),
                  // Main content
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                messageReply.isMe ? 'Me' : receiverName, // Use receiverName instead of 'Opposite'
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: Colors.white70,
                                  fontSize: 14,
                                ),
                              ),
                              GestureDetector(
                                onTap: () => cancelReply(ref),
                                child: const Icon(
                                  Icons.close,
                                  size: 18,
                                  color: Colors.white70,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4), // Reduced spacing
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: darkBlue.withOpacity(0.5),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: DisplayTextImageGIF(
                              message: messageReply.message,
                              type: messageReply.messageEnum,
                              isMe: messageReply.isMe, // Adjusted to reflect the reply context
                              receiverUserId: receiverUserId, // Pass the receiverUserId
                            ),
                          ),
                        ],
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