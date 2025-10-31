import 'package:cached_video_player_plus/cached_video_player_plus.dart';
import 'package:flutter/material.dart';

class VideoPlayerItem extends StatefulWidget {
  final String videoUrl;
  const VideoPlayerItem({
    super.key,
    required this.videoUrl,
  });

  @override
  State<VideoPlayerItem> createState() => _VideoPlayerItemState();
}

class _VideoPlayerItemState extends State<VideoPlayerItem> {
  late CachedVideoPlayerPlusController videoPlayerController;
  bool isPlay = false;

  @override
  void initState() {
    super.initState();
    videoPlayerController = CachedVideoPlayerPlusController.network(widget.videoUrl)
      ..initialize().then((_) {
        setState(() {}); // Refresh UI after initialization
        videoPlayerController.setVolume(1);
        debugPrint('[${DateTime.now()}] VideoPlayerItem - Initialized for URL: ${widget.videoUrl}');
      }).catchError((e) {
        debugPrint('[${DateTime.now()}] VideoPlayerItem - Error initializing video: $e');
      });
  }

  @override
  void dispose() {
    videoPlayerController.dispose();
    debugPrint('[${DateTime.now()}] VideoPlayerItem - Disposed for URL: ${widget.videoUrl}');
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: videoPlayerController.value.aspectRatio,
      child: Stack(
        children: [
          videoPlayerController.value.isInitialized
              ? CachedVideoPlayerPlus(videoPlayerController) // Corrected typo and illegal character
              : const Center(child: CircularProgressIndicator()),

          // Play/Pause Button
          Align(
            alignment: Alignment.center,
            child: IconButton(
              onPressed: () {
                setState(() {
                  if (videoPlayerController.value.isPlaying) {
                    videoPlayerController.pause();
                    debugPrint('[${DateTime.now()}] VideoPlayerItem - Paused video: ${widget.videoUrl}');
                  } else {
                    videoPlayerController.play();
                    debugPrint('[${DateTime.now()}] VideoPlayerItem - Playing video: ${widget.videoUrl}');
                  }
                  isPlay = videoPlayerController.value.isPlaying;
                });
              },
              icon: Icon(
                isPlay ? Icons.pause_circle : Icons.play_circle,
                size: 50,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }
}