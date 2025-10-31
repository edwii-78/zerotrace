import 'package:flutter/material.dart';
import 'package:swipe_to/swipe_to.dart';
import 'package:zerotrace/common/message_enum.dart';
import 'package:zerotrace/features/chats/widgets/display_text_image_gif.dart';

void log(String message) => debugPrint('[${DateTime.now()}] MyMessageCard - $message');

const backgroundColor = Color.fromRGBO(5, 20, 50, 1);
const darkBlue = Color.fromARGB(255, 5, 71, 202);

class MyMessageCard extends StatelessWidget {
  final String message;
  final String date;
  final MessageEnum type;
  final GestureDragUpdateCallback? onLeftSwipe;
  final String repliedText;
  final String username;
  final MessageEnum repliedMessageType;
  final bool isSeen;
  final String senderId;
  final String receiverUserId;
  final bool isFirstInSequence;

  const MyMessageCard({
    super.key,
    required this.message,
    required this.date,
    required this.type,
    required this.onLeftSwipe,
    required this.repliedText,
    required this.username,
    required this.repliedMessageType,
    required this.isSeen,
    required this.senderId,
    required this.receiverUserId,
    this.isFirstInSequence = true,
  });

  @override
  Widget build(BuildContext context) {
    final isReplying = repliedText.isNotEmpty;
    log('Rendering: Type=${type.name}, Sender=$senderId, IsSeen=$isSeen, IsReplying=$isReplying');

    return SwipeTo(
      onLeftSwipe: (details) {
        if (onLeftSwipe != null) {
          onLeftSwipe!(details);
          log('Left swipe detected: Message="$message", Type=${type.name}');
        }
      },
      child: Align(
        alignment: Alignment.centerRight,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.of(context).size.width * 0.75,
          ),
          child: Card(
            elevation: 0,
            color: Colors.transparent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.only(
                topLeft: const Radius.circular(16),
                topRight: const Radius.circular(16),
                bottomLeft: const Radius.circular(16),
                bottomRight: isFirstInSequence ? const Radius.circular(4) : const Radius.circular(16),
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
                  topLeft: const Radius.circular(16),
                  topRight: const Radius.circular(16),
                  bottomLeft: const Radius.circular(16),
                  bottomRight: isFirstInSequence ? const Radius.circular(4) : const Radius.circular(16),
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
                              isMe: true,
                              receiverUserId: receiverUserId,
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
                            isMe: true,
                            receiverUserId: receiverUserId,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Positioned(
                    bottom: 6,
                    right: 12,
                    child: Row(
                      children: [
                        Text(
                          date,
                          style: const TextStyle(
                            fontSize: 12,
                            color: Colors.white,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Icon(
                          isSeen ? Icons.done_all : Icons.done,
                          size: 18,
                          color: isSeen ? Colors.blueAccent : Colors.blue[300],
                        ),
                      ],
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