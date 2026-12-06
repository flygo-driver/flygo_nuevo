import 'dart:async';

import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

class EvidenciaSeguridadReproductor extends StatefulWidget {
  const EvidenciaSeguridadReproductor({
    super.key,
    required this.urlVideo,
    this.storagePath,
  });

  final String urlVideo;
  final String? storagePath;

  @override
  State<EvidenciaSeguridadReproductor> createState() =>
      _EvidenciaSeguridadReproductorState();
}

class _EvidenciaSeguridadReproductorState
    extends State<EvidenciaSeguridadReproductor> {
  VideoPlayerController? _controller;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_init());
  }

  Future<void> _init() async {
    try {
      String url = widget.urlVideo.trim();
      if (url.isEmpty) {
        final path = (widget.storagePath ?? '').trim();
        if (path.isNotEmpty) {
          url = await FirebaseStorage.instance.ref(path).getDownloadURL();
        }
      }
      if (url.isEmpty) {
        throw Exception('Sin URL de video.');
      }
      final c = VideoPlayerController.networkUrl(Uri.parse(url));
      await c.initialize();
      if (!mounted) {
        await c.dispose();
        return;
      }
      setState(() => _controller = c..setLooping(false));
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Text('No se pudo reproducir: $_error'),
      );
    }
    final c = _controller;
    if (c == null || !c.value.isInitialized) {
      return const SizedBox(
        height: 200,
        child: Center(child: CircularProgressIndicator()),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AspectRatio(
          aspectRatio: c.value.aspectRatio,
          child: VideoPlayer(c),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton(
              onPressed: () {
                c.value.isPlaying ? c.pause() : c.play();
                setState(() {});
              },
              icon: Icon(
                c.value.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
