import 'dart:io';
import 'package:emoji_picker_flutter/emoji_picker_flutter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_sound/public/flutter_sound_recorder.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:zerotrace/common/message_enum.dart';
import 'package:zerotrace/common/message_reply_provider.dart';
import 'package:zerotrace/utils.dart';
import 'package:zerotrace/features/chats/chat_controller.dart';
import 'package:zerotrace/features/chats/widgets/message_reply_preview.dart';
import 'dart:math'; // Added for sine wave animation in recording UI

// Centralized logging function
void log(String message) => debugPrint('[${DateTime.now()}] $message');

const mobileChatBoxColor = Color.fromRGBO(31, 44, 52, 1);

class BottomChatField extends ConsumerStatefulWidget {
  final String recieverUserId;
  final bool isGroupChat;
  final String receiverName;

  const BottomChatField({
    super.key,
    required this.recieverUserId,
    required this.isGroupChat,
    required this.receiverName,
  });

  @override
  ConsumerState<BottomChatField> createState() => _BottomChatFieldState();
}

class _BottomChatFieldState extends ConsumerState<BottomChatField>
    with TickerProviderStateMixin {
  bool isShowSendButton = false;
  final TextEditingController _messageController = TextEditingController();
  FlutterSoundRecorder? _soundRecorder;
  bool isRecorderInit = false;
  bool isShowEmojiContainer = false;
  bool isRecording = false;
  bool isLockedRecording = false;
  bool isPaused = false;
  FocusNode focusNode = FocusNode();
  late AnimationController _micAnimationController;
  late Animation<double> _micScaleAnimation;
  late AnimationController _dialogAnimationController;
  late Animation<double> _dialogFadeAnimation;
  late Animation<Offset> _dialogSlideAnimation;
  String? _recordingPath;
  String? _lastSentMessage;

  @override
  void initState() {
    super.initState();
    _soundRecorder = FlutterSoundRecorder();
    openAudio();
    _micAnimationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    )..addStatusListener((status) {
      if (status == AnimationStatus.dismissed) {
        _micAnimationController.reset();
      }
    });
    _micScaleAnimation = Tween<double>(begin: 1.0, end: 1.2).animate(
      CurvedAnimation(parent: _micAnimationController, curve: Curves.easeInOut),
    );
    _dialogAnimationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
    )..addStatusListener((status) {
      if (status == AnimationStatus.dismissed) {
        _dialogAnimationController.reset();
      }
    });
    _dialogFadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _dialogAnimationController, curve: Curves.easeIn),
    );
    _dialogSlideAnimation = Tween<Offset>(
      begin: const Offset(0, 0.2),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(parent: _dialogAnimationController, curve: Curves.easeIn),
    );
    log('BottomChatField initialized for receiver: ${widget.recieverUserId}');
  }

  Future<bool> openAudio() async {
    try {
      final status = await Permission.microphone.request();
      if (status == PermissionStatus.denied) {
        log('Microphone permission denied');
        showSnackBar(
          context: context,
          content: 'Microphone permission denied. Please enable it in settings.',
        );
        return false;
      } else if (status == PermissionStatus.permanentlyDenied) {
        log('Microphone permission permanently denied');
        showSnackBar(
          context: context,
          content: 'Microphone permission permanently denied. Please enable it in app settings.',
        );
        await openAppSettings();
        return await openAudio();
      }

      await _soundRecorder!.openRecorder();
      if (mounted) {
        setState(() {
          isRecorderInit = true;
        });
      }
      log('Audio recorder initialized successfully');
      return true;
    } catch (e) {
      log('Failed to initialize audio recorder: $e');
      showSnackBar(
        context: context,
        content: 'Failed to initialize audio recorder: $e',
      );
      return false;
    }
  }

  void sendTextMessage() {
    if (isShowSendButton && _messageController.text.trim().isNotEmpty) {
      setState(() => _lastSentMessage = _messageController.text.trim());
      ref.read(chatControllerProvider).sendTextMessage(
        context,
        _messageController.text.trim(),
        widget.recieverUserId,
        widget.isGroupChat,
      );
      if (mounted) {
        setState(() {
          _messageController.clear();
          isShowSendButton = false;
        });
      }
      log('Text message sent: $_lastSentMessage');
    }
  }

  void sendFileMessage(File file, MessageEnum messageEnum) {
    try {
      if (!file.existsSync()) {
        log('Audio file not found');
        showSnackBar(context: context, content: 'Audio file not found!');
        return;
      }
      setState(() => _lastSentMessage = messageEnum == MessageEnum.audio ? '🎵 Audio' : null);
      ref.read(chatControllerProvider).sendFileMessage(
        context,
        file,
        widget.recieverUserId,
        messageEnum,
        widget.isGroupChat,
      );
      log('File message sent: Type=${messageEnum.name}, Path=${file.path}');
    } catch (e) {
      log('Failed to send file message: $e');
      showSnackBar(context: context, content: 'Failed to send audio: $e');
    }
  }

  void selectImage() async {
    File? image = await pickImageFromGallery(context);
    if (image != null) {
      setState(() => _lastSentMessage = '📷 Photo');
      sendFileMessage(image, MessageEnum.image);
    }
  }

  void selectVideo() async {
    File? video = await pickVideoFromGallery(context);
    if (video != null) {
      setState(() => _lastSentMessage = '📸 Video');
      sendFileMessage(video, MessageEnum.video);
    }
  }

  Future<String?> startRecording() async {
    if (!isRecorderInit || !mounted) {
      log('Recorder not initialized or widget unmounted');
      showSnackBar(context: context, content: 'Recorder not initialized or widget unmounted!');
      return null;
    }
    try {
      var tempDir = await getTemporaryDirectory();
      var path = '${tempDir.path}/flutter_sound.aac';
      await _soundRecorder!.startRecorder(toFile: path);
      if (mounted) {
        setState(() {
          isRecording = true;
          _recordingPath = path;
        });
        _micAnimationController.repeat(reverse: true);
      }
      _dialogAnimationController.forward();
      log('Recording started: Path=$path');
      return path;
    } catch (e) {
      log('Failed to start recording: $e');
      showSnackBar(context: context, content: 'Failed to start recording: $e');
      if (mounted) {
        setState(() {
          isRecording = false;
        });
        _micAnimationController.stop();
        _micAnimationController.reset();
      }
      _dialogAnimationController.reverse();
      return null;
    }
  }

  void stopRecording(String path) async {
    try {
      await _soundRecorder!.stopRecorder();
      File audioFile = File(path);
      if (_recordingPath != null && audioFile.existsSync()) {
        sendFileMessage(audioFile, MessageEnum.audio);
      } else {
        log('Audio file not created: Path=$_recordingPath');
        showSnackBar(context: context, content: 'Audio file not created!');
      }
    } catch (e) {
      log('Failed to stop recording: $e');
      showSnackBar(context: context, content: 'Failed to stop recording: $e');
    } finally {
      if (mounted) {
        setState(() {
          isRecording = false;
          isLockedRecording = false;
          isPaused = false;
          _recordingPath = null;
        });
        _micAnimationController.stop();
        _micAnimationController.reset();
        _dialogAnimationController.reverse();
      }
      log('Recording stopped');
    }
  }

  void pauseRecording() async {
    if (!mounted) return;
    try {
      await _soundRecorder!.pauseRecorder();
      if (mounted) {
        setState(() {
          isPaused = true;
        });
      }
      log('Recording paused');
    } catch (e) {
      log('Failed to pause recording: $e');
      showSnackBar(context: context, content: 'Failed to pause recording: $e');
    }
  }

  void resumeRecording() async {
    if (!mounted) return;
    try {
      await _soundRecorder!.resumeRecorder();
      if (mounted) {
        setState(() {
          isPaused = false;
        });
      }
      log('Recording resumed');
    } catch (e) {
      log('Failed to resume recording: $e');
      showSnackBar(context: context, content: 'Failed to resume recording: $e');
    }
  }

  void cancelRecording() async {
    if (!mounted) return;
    try {
      await _soundRecorder!.stopRecorder();
      if (_recordingPath != null) {
        File(_recordingPath!).delete();
      }
      log('Recording cancelled: Path=$_recordingPath');
    } catch (e) {
      log('Error cancelling recording: $e');
      showSnackBar(context: context, content: 'Error cancelling recording: $e');
    } finally {
      if (mounted) {
        setState(() {
          isRecording = false;
          isLockedRecording = false;
          isPaused = false;
          _recordingPath = null;
        });
        _micAnimationController.stop();
        _micAnimationController.reset();
        _dialogAnimationController.reverse();
      }
    }
  }

  Widget _buildRecordingControls() {
    return Container(
      decoration: BoxDecoration(
        color: mobileChatBoxColor,
        borderRadius: BorderRadius.circular(20.0),
      ),
      padding: const EdgeInsets.all(10),
      child: Row(
        children: [
          IconButton(
            onPressed: () {
              if (mounted) {
                setState(() {
                  isPaused ? resumeRecording() : pauseRecording();
                });
              }
            },
            icon: Icon(
              isPaused ? Icons.play_arrow : Icons.pause,
              color: Colors.white,
              size: 20,
            ),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
          ),
          Expanded(
            child: AnimatedBuilder(
              animation: _micAnimationController,
              builder: (context, child) {
                const numBars = 10;
                const offset = 2 * pi / numBars;
                return Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: List.generate(numBars, (index) {
                    double height;
                    if (!isPaused && mounted) {
                      double value = _micAnimationController.value;
                      double angle = value * 2 * pi + index * offset;
                      height = 8 + 10 * (1 + sin(angle)) / 2;
                    } else {
                      height = 8;
                    }
                    return Container(
                      width: 4,
                      height: height,
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      decoration: BoxDecoration(
                        color: Colors.blueAccent,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    );
                  }),
                );
              },
            ),
          ),
          IconButton(
            onPressed: () {
              if (mounted && _recordingPath != null) {
                stopRecording(_recordingPath!);
              }
            },
            icon: const Icon(
              Icons.send,
              color: Colors.red,
              size: 20,
            ),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
          ),
        ],
      ),
    );
  }

  void hideEmojiContainer() {
    if (mounted) {
      setState(() {
        isShowEmojiContainer = false;
      });
    }
  }

  void showEmojiContainer() {
    if (mounted) {
      setState(() {
        isShowEmojiContainer = true;
      });
    }
  }

  void showKeyboard() => focusNode.requestFocus();
  void hideKeyboard() => focusNode.unfocus();

  void toggleEmojiKeyboardContainer() {
    if (mounted) {
      if (isShowEmojiContainer) {
        showKeyboard();
        hideEmojiContainer();
      } else {
        hideKeyboard();
        showEmojiContainer();
      }
    }
  }

  @override
  void dispose() {
    _messageController.dispose();
    _soundRecorder?.closeRecorder();
    _micAnimationController.dispose();
    _dialogAnimationController.dispose();
    isRecorderInit = false;
    log('BottomChatField disposed for receiver: ${widget.recieverUserId}');
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!ModalRoute.of(context)!.isCurrent && mounted) {
      _micAnimationController.stop();
      _micAnimationController.reset();
      _dialogAnimationController.stop();
      _dialogAnimationController.reset();
    } else if (isRecording && mounted) {
      _micAnimationController.repeat(reverse: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final messageReply = ref.watch(messageReplyProvider);
    final isShowMessageReply = messageReply != null;

    return Container(
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.3),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isShowMessageReply)
            MessageReplyPreview(
              receiverName: widget.receiverName,
              receiverUserId: widget.recieverUserId, // Added receiverUserId
            ),
          Row(
            children: [
              if (!isRecording)
                Expanded(
                  child: TextFormField(
                    focusNode: focusNode,
                    controller: _messageController,
                    onChanged: (val) {
                      if (mounted) {
                        setState(() {
                          isShowSendButton = val.trim().isNotEmpty;
                        });
                      }
                    },
                    decoration: InputDecoration(
                      filled: true,
                      fillColor: mobileChatBoxColor,
                      prefixIcon: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20.0),
                        child: SizedBox(
                          width: 50,
                          child: Row(
                            children: [
                              IconButton(
                                onPressed: toggleEmojiKeyboardContainer,
                                icon: const Icon(
                                  Icons.emoji_emotions,
                                  color: Colors.grey,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      suffixIcon: SizedBox(
                        width: 100,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            IconButton(
                              onPressed: selectImage,
                              icon: const Icon(
                                Icons.camera_alt,
                                color: Colors.grey,
                              ),
                            ),
                            IconButton(
                              onPressed: selectVideo,
                              icon: const Icon(
                                Icons.attach_file,
                                color: Colors.grey,
                              ),
                            ),
                          ],
                        ),
                      ),
                      hintText: 'Type a message!',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(20.0),
                        borderSide: const BorderSide(
                          width: 0,
                          style: BorderStyle.none,
                        ),
                      ),
                      contentPadding: const EdgeInsets.all(10),
                    ),
                  ),
                )
              else
                Expanded(
                  child: _buildRecordingControls(),
                ),
              Padding(
                padding: const EdgeInsets.only(bottom: 8, right: 2, left: 2),
                child: GestureDetector(
                  onTap: isRecording ? cancelRecording : sendTextMessage,
                  onLongPress: () async {
                    if (!isRecording && !isShowSendButton && mounted) {
                      final path = await startRecording();
                      if (path == null) {
                        _dialogAnimationController.reverse();
                      }
                    }
                  },
                  onPanUpdate: (details) {
                    if (isRecording && !isLockedRecording && mounted && details.delta.dy < -20) {
                      setState(() {
                        isLockedRecording = true;
                      });
                    }
                  },
                  onLongPressEnd: (details) {
                    if (isRecording && !isLockedRecording && mounted && _recordingPath != null) {
                      stopRecording(_recordingPath!);
                    }
                  },
                  child: AnimatedBuilder(
                    animation: _micAnimationController,
                    builder: (context, child) => Transform.scale(
                      scale: _micScaleAnimation.value,
                      child: CircleAvatar(
                        backgroundColor: isRecording
                            ? Colors.red
                            : const Color.fromARGB(255, 5, 71, 202),
                        radius: 25,
                        child: Icon(
                          isRecording
                              ? Icons.cancel
                              : (isShowSendButton ? Icons.send : Icons.mic),
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (isShowEmojiContainer && !isRecording && mounted)
            SizedBox(
              height: 310,
              child: EmojiPicker(
                onEmojiSelected: ((category, emoji) {
                  if (mounted) {
                    setState(() {
                      _messageController.text = _messageController.text + emoji.emoji;
                      isShowSendButton = true;
                    });
                  }
                }),
              ),
            ),
        ],
      ),
    );
  }
}