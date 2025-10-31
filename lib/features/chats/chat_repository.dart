import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import 'package:encrypt/encrypt.dart' as encrypt;
import 'package:zerotrace/common/message_enum.dart';
import 'package:zerotrace/common/message_reply_provider.dart';
import 'package:zerotrace/common/common_firebase_storage_repository.dart';
import 'package:zerotrace/utils.dart';
import 'package:zerotrace/model/chat_contact.dart';
import 'package:zerotrace/model/message.dart';
import 'package:zerotrace/user_model.dart';
import 'package:zerotrace/features/chats/encryption/encryption_service.dart';
import 'dart:convert';
import 'dart:math';

void log(String message) => debugPrint('[${DateTime.now()}] ChatRepository - $message');

final chatRepositoryProvider = Provider(
  (ref) => ChatRepository(
    firestore: FirebaseFirestore.instance,
    auth: FirebaseAuth.instance,
    encryptionService: EncryptionService(),
  ),
);

final typingStatusProvider = StreamProvider.family<bool, String>((ref, userId) {
  final chatRepo = ref.watch(chatRepositoryProvider);
  return chatRepo.getTypingStatus(userId);
});

final recordingStatusProvider = StreamProvider.family<bool, String>((ref, userId) {
  final chatRepo = ref.watch(chatRepositoryProvider);
  return chatRepo.getRecordingStatus(userId);
});

class ChatRepository {
  final FirebaseFirestore firestore;
  final FirebaseAuth auth;
  final EncryptionService encryptionService;

  ChatRepository({
    required this.firestore,
    required this.auth,
    required this.encryptionService,
  });

  Stream<bool> getTypingStatus(String userId) {
    return firestore
        .collection('users')
        .doc(userId)
        .snapshots()
        .map((snapshot) => snapshot.data()?['isTyping'] ?? false);
  }

  Stream<bool> getRecordingStatus(String userId) {
    return firestore
        .collection('users')
        .doc(userId)
        .snapshots()
        .map((snapshot) => snapshot.data()?['isRecording'] ?? false);
  }

  Future<void> updateTypingStatus(bool isTyping) async {
    try {
      await firestore
          .collection('users')
          .doc(auth.currentUser!.uid)
          .update({'isTyping': isTyping});
      log('Typing status updated to $isTyping');
    } catch (e) {
      log('Error updating typing status: $e');
      throw Exception('Failed to update typing status: $e');
    }
  }

  Future<void> updateRecordingStatus(bool isRecording) async {
    try {
      await firestore
          .collection('users')
          .doc(auth.currentUser!.uid)
          .update({'isRecording': isRecording});
      log('Recording status updated to $isRecording');
    } catch (e) {
      log('Error updating recording status: $e');
      throw Exception('Failed to update recording status: $e');
    }
  }

  Stream<List<ChatContact>> getChatContacts() {
    return firestore
        .collection('users')
        .doc(auth.currentUser!.uid)
        .collection('chats')
        .snapshots()
        .asyncMap((event) async {
      List<ChatContact> contacts = [];
      for (var document in event.docs) {
        var chatContact = ChatContact.fromMap(document.data());
        var userData = await firestore
            .collection('users')
            .doc(chatContact.contactId)
            .get();
        var user = UserModel.fromMap(userData.data()!);

        contacts.add(
          ChatContact(
            name: user.name,
            profilePic: user.profilePic,
            contactId: chatContact.contactId,
            timeSent: chatContact.timeSent,
            lastMessage: chatContact.lastMessage,
          ),
        );
      }
      log('Retrieved ${contacts.length} chat contacts');
      return contacts;
    });
  }

  Stream<List<Message>> getChatStream(String recieverUserId) {
    if (auth.currentUser == null) {
      log('User is not authenticated');
      throw Exception("User is not authenticated");
    }

    return firestore
        .collection('users')
        .doc(auth.currentUser!.uid)
        .collection('chats')
        .doc(recieverUserId)
        .collection('messages')
        .orderBy('timeSent')
        .snapshots()
        .asyncMap((event) async {
      if (event.docs.isEmpty) {
        log('No messages found for receiver: $recieverUserId');
        return [];
      }
      try {
        final masterKey = await encryptionService.getMasterKey();
        final chatKeyECC = await encryptionService.getChatKeyWithECC(recieverUserId);
        List<Message> messages = [];
        for (var doc in event.docs) {
          var message = Message.fromMap(doc.data());
          if (message.type == MessageEnum.text) {
            try {
              final parts = message.text.split(':');
              if (parts.length != 2) {
                throw Exception('Invalid encrypted message format: ${message.text}');
              }
              final encryptedData = parts[0];
              final iv = parts[1];
              final decryptedText = encryptionService.decryptText(encryptedData, iv, chatKeyECC);
              messages.add(Message(
                senderId: message.senderId,
                recieverid: message.recieverid,
                text: decryptedText,
                type: message.type,
                timeSent: message.timeSent,
                messageId: message.messageId,
                isSeen: message.isSeen,
                seenTime: message.seenTime,
                expiryTime: message.expiryTime,
                repliedMessage: message.repliedMessage,
                repliedTo: message.repliedTo,
                repliedMessageType: message.repliedMessageType,
              ));
            } catch (e) {
              log('Failed to decrypt message ${message.messageId} for $recieverUserId: $e');
              messages.add(Message(
                senderId: message.senderId,
                recieverid: message.recieverid,
                text: 'Message decryption failed: $e',
                type: message.type,
                timeSent: message.timeSent,
                messageId: message.messageId,
                isSeen: message.isSeen,
                seenTime: message.seenTime,
                expiryTime: message.expiryTime,
                repliedMessage: message.repliedMessage,
                repliedTo: message.repliedTo,
                repliedMessageType: message.repliedMessageType,
              ));
            }
          } else {
            messages.add(message);
          }
        }
        log('Chat stream retrieved with ECC for $recieverUserId');
        return messages;
      } catch (e) {
        log('Error retrieving chat stream for $recieverUserId: $e');
        throw Exception('Failed to retrieve chat stream: $e');
      }
    });
  }

  Stream<List<Message>> getGroupChatStream(String groupId) {
    return firestore
        .collection('groups')
        .doc(groupId)
        .collection('chats')
        .orderBy('timeSent')
        .snapshots()
        .asyncMap((event) async {
      if (event.docs.isEmpty) {
        log('No messages found for group: $groupId');
        return [];
      }
      final masterKey = await encryptionService.getMasterKey();
      final chatKeyECC = await encryptionService.getChatKeyWithECC(groupId);
      List<Message> messages = [];
      for (var document in event.docs) {
        var message = Message.fromMap(document.data());
        if (message.type == MessageEnum.text) {
          try {
            final parts = message.text.split(':');
            if (parts.length != 2) {
              throw Exception('Invalid encrypted message format: ${message.text}');
            }
            final encryptedData = parts[0];
            final iv = parts[1];
            final decryptedText = encryptionService.decryptText(encryptedData, iv, chatKeyECC);
            messages.add(Message(
              senderId: message.senderId,
              recieverid: message.recieverid,
              text: decryptedText,
              type: message.type,
              timeSent: message.timeSent,
              messageId: message.messageId,
              isSeen: message.isSeen,
              seenTime: message.seenTime,
              expiryTime: message.expiryTime,
              repliedMessage: message.repliedMessage,
              repliedTo: message.repliedTo,
              repliedMessageType: message.repliedMessageType,
            ));
          } catch (e) {
            log('Failed to decrypt group message ${message.messageId} for $groupId: $e');
            messages.add(Message(
              senderId: message.senderId,
              recieverid: message.recieverid,
              text: 'Message decryption failed: $e',
              type: message.type,
              timeSent: message.timeSent,
              messageId: message.messageId,
              isSeen: message.isSeen,
              seenTime: message.seenTime,
              expiryTime: message.expiryTime,
              repliedMessage: message.repliedMessage,
              repliedTo: message.repliedTo,
              repliedMessageType: message.repliedMessageType,
            ));
          }
        } else {
          messages.add(message);
        }
      }
      log('Group chat stream retrieved with ECC for $groupId');
      return messages;
    });
  }

  void _saveDataToContactsSubcollection(
    UserModel senderUserData,
    UserModel? recieverUserData,
    String text,
    DateTime timeSent,
    String recieverUserId,
    bool isGroupChat,
  ) async {
    try {
      if (isGroupChat) {
        await firestore.collection('groups').doc(recieverUserId).update({
          'lastMessage': text,
          'timeSent': DateTime.now().millisecondsSinceEpoch,
        });
        log('Updated group chat contact for group: $recieverUserId');
      } else {
        var recieverChatContact = ChatContact(
          name: senderUserData.name,
          profilePic: senderUserData.profilePic,
          contactId: senderUserData.uid,
          timeSent: timeSent,
          lastMessage: text,
        );
        await firestore
            .collection('users')
            .doc(recieverUserId)
            .collection('chats')
            .doc(auth.currentUser!.uid)
            .set(recieverChatContact.toMap());

        var senderChatContact = ChatContact(
          name: recieverUserData!.name,
          profilePic: recieverUserData.profilePic,
          contactId: recieverUserData.uid,
          timeSent: timeSent,
          lastMessage: text,
        );
        await firestore
            .collection('users')
            .doc(auth.currentUser!.uid)
            .collection('chats')
            .doc(recieverUserId)
            .set(senderChatContact.toMap());
        log('Updated chat contacts for sender and receiver: $recieverUserId');
      }
    } catch (e) {
      log('Error saving data to contacts subcollection for $recieverUserId: $e');
      throw Exception('Failed to save data to contacts subcollection: $e');
    }
  }

  void _saveMessageToMessageSubcollection({
    required String recieverUserId,
    required String text,
    required DateTime timeSent,
    required String messageId,
    required String username,
    required MessageEnum messageType,
    required MessageReply? messageReply,
    required String senderUsername,
    required String? recieverUserName,
    required bool isGroupChat,
    required String iv,
  }) async {
    try {
      final message = Message(
        senderId: auth.currentUser!.uid,
        recieverid: recieverUserId,
        text: text,
        type: messageType,
        timeSent: timeSent,
        messageId: messageId,
        isSeen: false,
        seenTime: null,
        expiryTime: null,
        repliedMessage: messageReply == null ? '' : messageReply.message,
        repliedTo: messageReply == null
            ? ''
            : messageReply.isMe
                ? senderUsername
                : recieverUserName ?? '',
        repliedMessageType:
            messageReply == null ? MessageEnum.text : messageReply.messageEnum,
      );
      if (isGroupChat) {
        await firestore
            .collection('groups')
            .doc(recieverUserId)
            .collection('chats')
            .doc(messageId)
            .set(message.toMap());
        log('Saved group message: MessageId=$messageId, GroupId=$recieverUserId');
      } else {
        await firestore
            .collection('users')
            .doc(auth.currentUser!.uid)
            .collection('chats')
            .doc(recieverUserId)
            .collection('messages')
            .doc(messageId)
            .set(message.toMap());

        await firestore
            .collection('users')
            .doc(recieverUserId)
            .collection('chats')
            .doc(auth.currentUser!.uid)
            .collection('messages')
            .doc(messageId)
            .set(message.toMap());
        log('Saved message for sender and receiver: MessageId=$messageId, Receiver=$recieverUserId');
      }
    } catch (e) {
      log('Error saving message to subcollection for $recieverUserId: $e');
      throw Exception('Failed to save message to subcollection: $e');
    }
  }

  void sendTextMessage({
    required BuildContext context,
    required String text,
    required String recieverUserId,
    required UserModel senderUser,
    required MessageReply? messageReply,
    required bool isGroupChat,
  }) async {
    try {
      var timeSent = DateTime.now();
      UserModel? recieverUserData;

      final masterKey = await encryptionService.getMasterKey();
      log('Master key retrieved for sending text message to $recieverUserId');

      final chatKeyECC = await encryptionService.getChatKeyWithECC(recieverUserId);
      final encrypted = await encryptionService.encryptText(text, chatKeyECC);
      final encryptedText = '${encrypted['data']}:${encrypted['iv']}';

      if (!isGroupChat) {
        var userDataMap = await firestore.collection('users').doc(recieverUserId).get();
        if (!userDataMap.exists) {
          log('Receiver user document does not exist: $recieverUserId');
          throw Exception('Receiver user does not exist');
        }
        recieverUserData = UserModel.fromMap(userDataMap.data()!);
      }

      var messageId = const Uuid().v1();

      _saveDataToContactsSubcollection(
        senderUser,
        recieverUserData,
        text,
        timeSent,
        recieverUserId,
        isGroupChat,
      );

      _saveMessageToMessageSubcollection(
        recieverUserId: recieverUserId,
        text: encryptedText,
        timeSent: timeSent,
        messageType: MessageEnum.text,
        messageId: messageId,
        username: senderUser.name,
        messageReply: messageReply,
        recieverUserName: recieverUserData?.name,
        senderUsername: senderUser.name,
        isGroupChat: isGroupChat,
        iv: encrypted['iv']!,
      );
      log('Text message sent successfully to $recieverUserId');
      log('Text message sent with ECC');
    } catch (e) {
      log('Send text message error to $recieverUserId: $e');
      showSnackBar(context: context, content: e.toString());
    }
  }

  void sendFileMessage({
    required BuildContext context,
    required File file,
    required String recieverUserId,
    required UserModel senderUserData,
    required ProviderRef ref,
    required MessageEnum messageType,
    required MessageReply? messageReply,
    required bool isGroupChat,
  }) async {
    File? encryptedFile;
    try {
      var timeSent = DateTime.now();
      var messageId = const Uuid().v1();

      log('Validating file: ${file.path}');
      if (!file.existsSync()) {
        log('Error: File does not exist at ${file.path}');
        throw Exception('File does not exist');
      }
      final fileSize = await file.length();
      log('File validated, size: $fileSize bytes');

      final chatKeyECC = await encryptionService.getChatKeyWithECC(recieverUserId);
      log('Chat key retrieved for file encryption with ECC');

      final (encryptedFileResult, ivBase64) = await encryptionService.encryptFile(file, chatKeyECC);
      encryptedFile = encryptedFileResult;
      log('File encrypted: ${encryptedFile.path}, IV: $ivBase64');

      log('Uploading encrypted file to Firebase Storage');
      String fileUrl = '';
      const maxUploadRetries = 3;
      for (int attempt = 1; attempt <= maxUploadRetries; attempt++) {
        try {
          fileUrl = await ref
              .read(commonFirebaseStorageRepositoryProvider)
              .storeFileToFirebase(
                'chat/${messageType.type}/${senderUserData.uid}/$recieverUserId/$messageId',
                encryptedFile,
              );
          log('File uploaded successfully on attempt $attempt, URL: $fileUrl');
          break;
        } catch (e) {
          log('Upload attempt $attempt failed: $e');
          if (attempt == maxUploadRetries) {
            throw Exception('Failed to upload file after $maxUploadRetries attempts: $e');
          }
          await Future.delayed(Duration(seconds: attempt));
        }
      }

      if (!Uri.parse(fileUrl).isAbsolute) {
        log('Invalid file URL: $fileUrl');
        throw Exception('Invalid file URL');
      }

      UserModel? recieverUserData;
      if (!isGroupChat) {
        var userDataMap = await firestore.collection('users').doc(recieverUserId).get();
        if (!userDataMap.exists) {
          log('Receiver user document does not exist: $recieverUserId');
          throw Exception('Receiver user does not exist');
        }
        recieverUserData = UserModel.fromMap(userDataMap.data()!);
        log('Receiver user data retrieved: ${recieverUserData.name}');
      }

      String contactMsg;
      switch (messageType) {
        case MessageEnum.image:
          contactMsg = '📷 Photo';
          break;
        case MessageEnum.video:
          contactMsg = '📸 Video';
          break;
        case MessageEnum.audio:
          contactMsg = '🎵 Audio';
          break;
        case MessageEnum.gif:
          contactMsg = 'GIF';
          break;
        default:
          contactMsg = 'File';
      }
      log('Contact message: $contactMsg');

      _saveDataToContactsSubcollection(
        senderUserData,
        recieverUserData,
        contactMsg,
        timeSent,
        recieverUserId,
        isGroupChat,
      );

      String textToSave = '$fileUrl:$ivBase64';
      log('Message text to save: $textToSave');

      _saveMessageToMessageSubcollection(
        recieverUserId: recieverUserId,
        text: textToSave,
        timeSent: timeSent,
        messageId: messageId,
        username: senderUserData.name,
        messageType: messageType,
        messageReply: messageReply,
        recieverUserName: recieverUserData?.name,
        senderUsername: senderUserData.name,
        isGroupChat: isGroupChat,
        iv: ivBase64,
      );
      log('File message sent successfully to $recieverUserId, Type=${messageType.name}');
      log('File message sent with ECC');
      log('File encryption and upload process completed successfully');
    } catch (e) {
      log('Error sending file message to $recieverUserId: $e');
      showSnackBar(context: context, content: e.toString());
    } finally {
      if (encryptedFile != null && encryptedFile.existsSync()) {
        await encryptedFile.delete();
        log('Cleaned up encrypted file after upload: ${encryptedFile.path}');
      }
    }
  }

  void sendGIFMessage({
    required BuildContext context,
    required String gifUrl,
    required String recieverUserId,
    required UserModel senderUser,
    required MessageReply? messageReply,
    required bool isGroupChat,
  }) async {
    try {
      var timeSent = DateTime.now();
      UserModel? recieverUserData;

      if (!isGroupChat) {
        var userDataMap = await firestore.collection('users').doc(recieverUserId).get();
        if (!userDataMap.exists) {
          log('Receiver user document does not exist: $recieverUserId');
          throw Exception('Receiver user does not exist');
        }
        recieverUserData = UserModel.fromMap(userDataMap.data()!);
      }

      var messageId = const Uuid().v1();

      _saveDataToContactsSubcollection(
        senderUser,
        recieverUserData,
        'GIF',
        timeSent,
        recieverUserId,
        isGroupChat,
      );

      _saveMessageToMessageSubcollection(
        recieverUserId: recieverUserId,
        text: gifUrl,
        timeSent: timeSent,
        messageType: MessageEnum.gif,
        messageId: messageId,
        username: senderUser.name,
        messageReply: messageReply,
        recieverUserName: recieverUserData?.name,
        senderUsername: senderUser.name,
        isGroupChat: isGroupChat,
        iv: '',
      );
      log('GIF message sent successfully to $recieverUserId');
    } catch (e) {
      log('Send GIF message error to $recieverUserId: $e');
      showSnackBar(context: context, content: e.toString());
    }
  }

  Future<void> setChatMessageSeen(
    BuildContext context,
    String recieverUserId,
    String messageId,
  ) async {
    try {
      final now = DateTime.now().millisecondsSinceEpoch;
      final expiryTime = now + (2 * 60 * 1000);

      await firestore
          .collection('users')
          .doc(auth.currentUser!.uid)
          .collection('chats')
          .doc(recieverUserId)
          .collection('messages')
          .doc(messageId)
          .update({
        'isSeen': true,
        'seenTime': now,
        'expiryTime': expiryTime,
      });

      await firestore
          .collection('users')
          .doc(recieverUserId)
          .collection('chats')
          .doc(auth.currentUser!.uid)
          .collection('messages')
          .doc(messageId)
          .update({
        'isSeen': true,
        'seenTime': now,
        'expiryTime': expiryTime,
      });
      log('Message marked as seen: MessageId=$messageId, Receiver=$recieverUserId');
    } catch (e) {
      log('Set message seen error: MessageId=$messageId, Receiver=$recieverUserId, Error=$e');
      showSnackBar(context: context, content: e.toString());
    }
  }
}