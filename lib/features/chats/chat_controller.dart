import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:zerotrace/common/message_enum.dart';
import 'package:zerotrace/common/message_reply_provider.dart';
import 'package:zerotrace/auth_screen/auth_controller.dart';
import 'package:zerotrace/features/chats/chat_repository.dart';
import 'package:zerotrace/model/chat_contact.dart';
import 'package:zerotrace/model/message.dart';
import 'package:zerotrace/features/chats/encryption/encryption_service.dart';
import 'package:connectivity_plus/connectivity_plus.dart'; // Ensure this package is in pubspec.yaml

// Centralized logging function
void log(String message) => debugPrint('[${DateTime.now()}] ChatController - $message');

final chatControllerProvider = Provider((ref) {
  final chatRepository = ref.watch(chatRepositoryProvider);
  return ChatController(
    chatRepository: chatRepository,
    ref: ref,
    encryptionService: EncryptionService(),
  );
});

final typingStateProvider = StateProvider<bool>((ref) => false);
final recordingStateProvider = StateProvider<bool>((ref) => false);

class ChatController {
  final ChatRepository chatRepository;
  final ProviderRef ref;
  final EncryptionService encryptionService;

  ChatController({
    required this.chatRepository,
    required this.ref,
    required this.encryptionService,
  }) {
    log('ChatController initialized');
  }

  void startTyping() {
    ref.read(typingStateProvider.notifier).state = true;
    chatRepository.updateTypingStatus(true);
    log('Typing started');
  }

  void stopTyping() {
    ref.read(typingStateProvider.notifier).state = false;
    chatRepository.updateTypingStatus(false);
    log('Typing stopped');
  }

  void startRecording() {
    ref.read(recordingStateProvider.notifier).state = true;
    chatRepository.updateRecordingStatus(true);
    log('Recording started');
  }

  void stopRecording() {
    ref.read(recordingStateProvider.notifier).state = false;
    chatRepository.updateRecordingStatus(false);
    log('Recording stopped');
  }

  Stream<List<ChatContact>> chatContacts() {
    log('Fetching chat contacts');
    return chatRepository.getChatContacts();
  }

  Stream<List<Message>> chatStream(String receiverUserId) {
    log('Fetching chat stream for receiver: $receiverUserId');
    return chatRepository.getChatStream(receiverUserId).handleError((error) {
      log('Error in chat stream for $receiverUserId: $error');
      return Stream.value([]);
    });
  }

  Stream<List<Message>> groupChatStream(String groupId) {
    log('Fetching group chat stream for group: $groupId');
    return chatRepository.getGroupChatStream(groupId).handleError((error) {
      log('Error in group chat stream for $groupId: $error');
      return Stream.value([]);
    });
  }

  void sendTextMessage(
    BuildContext context,
    String text,
    String receiverUserId,
    bool isGroupChat,
  ) {
    final messageReply = ref.read(messageReplyProvider);
    final userData = ref.read(userDataAuthProvider).value;
    if (userData == null) {
      log('User data not available');
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('User data not available')),
        );
      }
      return;
    }

    final senderId = userData.uid;
    if (receiverUserId == senderId) {
      log('Error: Cannot send message to self (senderId = receiverUserId = $senderId)');
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Cannot send message to yourself')),
        );
      }
      return;
    }

    try {
      chatRepository.sendTextMessage(
        context: context,
        text: text,
        recieverUserId: receiverUserId,
        senderUser: userData,
        messageReply: messageReply,
        isGroupChat: isGroupChat,
      );
      ref.read(messageReplyProvider.notifier).update((state) => null);
      log('Text message sent successfully to $receiverUserId');
      log('Text message processed with ECC');
    } catch (e) {
      log('Error sending text message to $receiverUserId: $e');
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to send text message: $e')),
        );
      }
    }
  }

  void sendFileMessage(
    BuildContext context,
    File file,
    String receiverUserId,
    MessageEnum messageType,
    bool isGroupChat,
  ) async {
    final messageReply = ref.read(messageReplyProvider);
    final userData = ref.read(userDataAuthProvider).value;
    if (userData == null) {
      log('User data not available');
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('User data not available')),
        );
      }
      return;
    }

    final senderId = userData.uid;
    if (receiverUserId == senderId) {
      log('Error: Cannot send file to self (senderId = receiverUserId = $senderId)');
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Cannot send file to yourself')),
        );
      }
      return;
    }

    try {
      // Step 0: Check network connectivity
      final connectivityResult = await Connectivity().checkConnectivity();
      if (connectivityResult == ConnectivityResult.none) {
        log('No network connectivity available');
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('No network connection')),
          );
        }
        return;
      }
      log('Network connectivity confirmed: $connectivityResult');

      // Step 1: Validate the File object
      log('Validating file before sending to $receiverUserId');
      if (!file.existsSync()) {
        log('Error: File does not exist at path: ${file.path}');
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('File does not exist: ${file.path}')),
          );
        }
        return;
      }
      log('File exists at path: ${file.path}');

      // Step 2: Check if the file is readable
      try {
        final size = await file.length();
        log('File is readable, size: $size bytes');
      } catch (e) {
        log('Error: File is not readable: $e');
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('File is not readable: $e')),
          );
        }
        return;
      }

      // Step 3: Proceed with sending the file
      log('Preparing to send file to $receiverUserId');
      log('File type: ${messageType.type}');

      chatRepository.sendFileMessage(
        context: context,
        file: file,
        recieverUserId: receiverUserId,
        senderUserData: userData,
        messageType: messageType,
        ref: ref,
        messageReply: messageReply,
        isGroupChat: isGroupChat,
      );
      ref.read(messageReplyProvider.notifier).update((state) => null);
      log('File message sent successfully to $receiverUserId, Type=${messageType.name}');
      log('File message processed with ECC');
      log('File validation and sending process completed successfully');
    } catch (e) {
      log('Failed to send file message to $receiverUserId: $e');
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to send file: $e')),
        );
      }
    }
  }

  void sendGIFMessage(
    BuildContext context,
    String gifUrl,
    String receiverUserId,
    bool isGroupChat,
  ) {
    final messageReply = ref.read(messageReplyProvider);
    int gifUrlPartIndex = gifUrl.lastIndexOf('-') + 1;
    String gifUrlPart = gifUrl.substring(gifUrlPartIndex);
    String newGifUrl = 'https://i.giphy.com/media/$gifUrlPart/200.gif';

    final senderId = ref.read(userDataAuthProvider).value?.uid ?? '';
    if (receiverUserId == senderId) {
      log('Error: Cannot send GIF to self (senderId = receiverUserId = $senderId)');
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Cannot send GIF to yourself')),
        );
      }
      return;
    }

    try {
      ref.read(userDataAuthProvider).whenData(
        (value) {
          chatRepository.sendGIFMessage(
            context: context,
            gifUrl: newGifUrl,
            recieverUserId: receiverUserId,
            senderUser: value!,
            messageReply: messageReply,
            isGroupChat: isGroupChat,
          );
          log('GIF message sent successfully to $receiverUserId');
        },
      );
      ref.read(messageReplyProvider.notifier).update((state) => null);
    } catch (e) {
      log('Error sending GIF message to $receiverUserId: $e');
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to send GIF: $e')),
        );
      }
    }
  }

  void setChatMessageSeen(
    BuildContext context,
    String receiverUserId,
    String messageId,
  ) {
    try {
      chatRepository.setChatMessageSeen(context, receiverUserId, messageId);
      log('Message marked as seen: MessageId=$messageId, Receiver=$receiverUserId');
    } catch (e) {
      log('Error marking message as seen: MessageId=$messageId, Receiver=$receiverUserId, Error=$e');
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to mark message as seen: $e')),
        );
      }
    }
  }
}