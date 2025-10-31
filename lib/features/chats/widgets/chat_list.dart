import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:zerotrace/common/message_enum.dart';
import 'package:zerotrace/common/message_reply_provider.dart';
import 'package:zerotrace/common/widgets/loader.dart';
import 'package:zerotrace/features/chats/chat_controller.dart';
import 'package:zerotrace/features/chats/widgets/my_message_card.dart';
import 'package:zerotrace/features/chats/widgets/sender_message_card.dart';
import 'package:zerotrace/model/message.dart';

// Centralized logging function
void log(String message) => debugPrint('[${DateTime.now()}] $message');

class ChatList extends ConsumerStatefulWidget {
  final String recieverUserId;
  final bool isGroupChat;
  const ChatList({
    super.key,
    required this.recieverUserId,
    required this.isGroupChat,
  });

  @override
  ConsumerState<ConsumerStatefulWidget> createState() => _ChatListState();
}

class _ChatListState extends ConsumerState<ChatList> {
  final ScrollController messageController = ScrollController();

  @override
  void initState() {
    super.initState();
    log('ChatList initialized for receiver: ${widget.recieverUserId}, isGroupChat: ${widget.isGroupChat}');
  }

  @override
  void dispose() {
    super.dispose();
    messageController.dispose();
    log('ChatList disposed for receiver: ${widget.recieverUserId}');
  }

  void onMessageSwipe(
      String message,
      bool isMe,
      MessageEnum messageEnum,
      ) {
    ref.read(messageReplyProvider.state).update(
          (state) => MessageReply(
        message,
        isMe,
        messageEnum,
      ),
    );
    log('Message swiped: $message, isMe: $isMe, type: ${messageEnum.name}');
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Message>>(
      stream: widget.isGroupChat
          ? ref.read(chatControllerProvider).groupChatStream(widget.recieverUserId)
          : ref.read(chatControllerProvider).chatStream(widget.recieverUserId),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          log('ChatList loading messages for receiver: ${widget.recieverUserId}');
          return const Loader();
        }

        if (snapshot.hasError) {
          log('Error loading messages: ${snapshot.error}');
          return Center(child: Text('Error: ${snapshot.error}', style: const TextStyle(color: Colors.white)));
        }

        if (!snapshot.hasData || snapshot.data!.isEmpty) {
          log('No messages available for receiver: ${widget.recieverUserId}');
          return const Center(child: Text('No messages yet', style: TextStyle(color: Colors.white)));
        }

        SchedulerBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            messageController.jumpTo(messageController.position.maxScrollExtent);
          }
        });

        log('Rendering ${snapshot.data!.length} messages for receiver: ${widget.recieverUserId}');

        return ListView.builder(
          controller: messageController,
          itemCount: snapshot.data?.length ?? 0,
          cacheExtent: 1000.0, // Added to cache 1000 pixels of off-screen content
          itemBuilder: (context, index) {
            final messageData = snapshot.data![index];
            var timeSent = DateFormat.Hm().format(messageData.timeSent);

            if (!messageData.isSeen &&
                messageData.recieverid == FirebaseAuth.instance.currentUser!.uid) {
              ref.read(chatControllerProvider).setChatMessageSeen(
                context,
                widget.recieverUserId,
                messageData.messageId,
              );
              log('Marked message as seen: ${messageData.messageId}');
            }
            if (messageData.senderId == FirebaseAuth.instance.currentUser!.uid) {
              return MyMessageCard(
                message: messageData.text,
                date: timeSent,
                type: messageData.type,
                repliedText: messageData.repliedMessage,
                username: messageData.repliedTo,
                repliedMessageType: messageData.repliedMessageType,
                onLeftSwipe: (details) => onMessageSwipe(
                  messageData.text,
                  true,
                  messageData.type,
                ),
                isSeen: messageData.isSeen,
                senderId: messageData.senderId,
                receiverUserId: widget.recieverUserId, // Added receiverUserId
              );
            }
            return SenderMessageCard(
              message: messageData.text,
              date: timeSent,
              type: messageData.type,
              username: messageData.repliedTo,
              repliedMessageType: messageData.repliedMessageType,
              onRightSwipe: (details) => onMessageSwipe(
                messageData.text,
                false,
                messageData.type,
              ),
              repliedText: messageData.repliedMessage,
              senderId: messageData.senderId,
              receiverUserId: widget.recieverUserId, // Added receiverUserId
            );
          },
        );
      },
    );
  }
}