import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import '/components/speed_selector.dart';
import '/services/analytics_service.dart';
import '/flutter_flow/flutter_flow_audio_player.dart'
    show PositionSeekWidget, durationToString;
import '/flutter_flow/flutter_flow_util.dart' show routeObserver;

// video_player no evita que se apague la pantalla.
const screenChannel = MethodChannel('merakitales/screen');

VideoPlayerController networkVideoController(Uri url) =>
    VideoPlayerController.networkUrl(url);

/// Vídeo de un cuento. No descarga nada hasta pulsar Reproducir.
class TaleVideoPlayer extends StatefulWidget {
  const TaleVideoPlayer({
    super.key,
    required this.url,
    required this.posterUrl,
    required this.isSpanish,
    this.createController = networkVideoController,
    this.taleId,
  });

  final String url;
  final String posterUrl;
  final bool isSpanish;
  final VideoPlayerController Function(Uri) createController;

  /// Para la analítica: con él se apuntan la reproducción y el final.
  final int? taleId;

  @override
  State<TaleVideoPlayer> createState() => _TaleVideoPlayerState();
}

class _TaleVideoPlayerState extends State<TaleVideoPlayer>
    with WidgetsBindingObserver, RouteAware {
  VideoPlayerController? _controller;
  Route<void>? _fullscreen;
  Timer? _stallTimer;
  Duration _position = Duration.zero;
  double _speed = 1.0;
  bool _failed = false;
  bool _playWhenReady = false;
  bool _screenOn = false;
  bool _finishLogged = false;

  String _t(String es, String en) => widget.isSpanish ? es : en;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route != null) routeObserver.subscribe(this, route);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    routeObserver.unsubscribe(this);
    // Aquí no se puede tocar el navegador: se cierra al acabar el fotograma.
    final route = _fullscreen;
    _fullscreen = null;
    if (route != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _remove(route));
    }
    _release();
    super.dispose();
  }

  // `hidden` llega antes que `paused`. Así, video_player ya lo encuentra
  // pausado y no lo reanuda al volver.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused) {
      _pause();
    }
  }

  @override
  void didPushNext() {
    if (_fullscreen == null) _pause();
  }

  void _pause() {
    _playWhenReady = false;
    _stopStallTimer();
    final c = _controller;
    if (c != null && c.value.isInitialized) c.pause();
  }

  Future<void> _start() async {
    if (_controller != null) return;
    final id = widget.taleId;
    if (id != null) AnalyticsService.log('video_play', {'id': id});
    final c = widget.createController(Uri.parse(widget.url));
    setState(() {
      _controller = c;
      _failed = false;
      _playWhenReady = true;
    });
    _startStallTimer(c);
    try {
      await c.initialize();
      if (!mounted || c != _controller) return;
      await c.setPlaybackSpeed(_speed);
      if (_position > Duration.zero) await c.seekTo(_position);
      if (!mounted || c != _controller) return;
      c.addListener(_onValue);
      _onValue();
      if (_playWhenReady && !c.value.hasError) await c.play();
    } catch (_) {
      _fail(c);
    }
  }

  void _onValue() {
    final c = _controller;
    if (c == null) return;
    if (c.value.hasError) {
      // No se puede liberar mientras está avisando a sus oyentes.
      scheduleMicrotask(() => _fail(c));
      return;
    }
    _position = c.value.position;
    _keepScreenOn(c.value.isPlaying);
    final id = widget.taleId;
    if (c.value.isCompleted && !_finishLogged && id != null) {
      _finishLogged = true;
      AnalyticsService.log('tale_finish', {'id': id, 'media': 'video'});
    }
    if (!c.value.isBuffering || c.value.isCompleted) {
      _stopStallTimer();
    } else if (c.value.isPlaying) {
      _startStallTimer(c);
    }
  }

  // En iOS, video_player no avisa si la conexión se queda parada.
  void _startStallTimer(VideoPlayerController c) =>
      _stallTimer ??= Timer(const Duration(seconds: 20), () => _fail(c));

  void _stopStallTimer() {
    _stallTimer?.cancel();
    _stallTimer = null;
  }

  void _fail(VideoPlayerController c) {
    if (!mounted || c != _controller) return;
    final route = _fullscreen;
    _fullscreen = null;
    if (route != null) _remove(route);
    _release();
    setState(() => _failed = true);
  }

  void _release() {
    final c = _controller;
    _controller = null;
    _stopStallTimer();
    _keepScreenOn(false);
    c?.removeListener(_onValue);
    c?.dispose();
  }

  static void _remove(Route<void> route) {
    if (route.isActive) route.navigator?.removeRoute(route);
  }

  void _keepScreenOn(bool on) {
    if (on == _screenOn) return;
    _screenOn = on;
    screenChannel.invokeMethod<void>('keepOn', on).ignore();
  }

  void _setSpeed(double speed) {
    setState(() => _speed = speed);
    final c = _controller;
    if (c != null && c.value.isInitialized) c.setPlaybackSpeed(speed);
  }

  Future<void> _openFullscreen() async {
    final c = _controller;
    if (c == null || _fullscreen != null) return;
    final wasPortrait =
        MediaQuery.orientationOf(context) == Orientation.portrait;
    final route = PageRouteBuilder<void>(
      transitionDuration: Duration.zero,
      reverseTransitionDuration: Duration.zero,
      pageBuilder: (_, __, ___) => _FullscreenVideo(
        controller: c,
        isSpanish: widget.isSpanish,
        wasPortrait: wasPortrait,
      ),
    );
    _fullscreen = route; // antes de abrirla, para que didPushNext no pause
    await Navigator.of(context).push(route);
    if (_fullscreen == route) _fullscreen = null;
  }

  Widget _cover() => Stack(
        fit: StackFit.expand,
        children: [
          if (widget.posterUrl.isNotEmpty)
            CachedNetworkImage(
              imageUrl: widget.posterUrl,
              fit: BoxFit.cover,
              errorWidget: (_, __, ___) => const SizedBox.shrink(),
            ),
          const ColoredBox(color: Colors.black38),
          Center(
            child: _controller != null
                ? const CircularProgressIndicator(color: Colors.white)
                // La app usa Material 2, que ignora IconButton.filled.
                : Material(
                    color: const Color(0xFF2D5A3D),
                    shape: const CircleBorder(),
                    clipBehavior: Clip.antiAlias,
                    child: IconButton(
                      tooltip: _t('Reproducir', 'Play'),
                      iconSize: 48,
                      color: Colors.white,
                      onPressed: _start,
                      icon: const Icon(Icons.play_arrow_rounded),
                    ),
                  ),
          ),
        ],
      );

  Widget _error() => Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Text(
              _t('No se ha podido cargar el vídeo.',
                  'The video could not be loaded.'),
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white),
            ),
            const SizedBox(height: 8),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF2D5A3D),
                foregroundColor: Colors.white,
              ),
              onPressed: _start,
              child: Text(_t('Reintentar', 'Try again')),
            ),
          ],
        ),
      );

  Widget _player(VideoPlayerController c) =>
      ValueListenableBuilder<VideoPlayerValue>(
        valueListenable: c,
        builder: (_, value, __) => !value.isInitialized
            ? AspectRatio(aspectRatio: 16 / 9, child: _cover())
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _Picture(controller: c),
                  _Controls(
                    controller: c,
                    isSpanish: widget.isSpanish,
                    fullscreen: false,
                    onFullscreen: _openFullscreen,
                  ),
                ],
              ),
      );

  @override
  Widget build(BuildContext context) {
    final c = _controller;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Material(
          color: Colors.black,
          borderRadius: BorderRadius.circular(10),
          clipBehavior: Clip.antiAlias,
          child: SizedBox(
            width: double.infinity,
            child: c != null
                ? _player(c)
                : _failed
                    ? _error()
                    : AspectRatio(aspectRatio: 16 / 9, child: _cover()),
          ),
        ),
        const SizedBox(height: 8),
        SpeedSelector(
          value: _speed,
          onChanged: _setSpeed,
          isSpanish: widget.isSpanish,
        ),
      ],
    );
  }
}

class _Picture extends StatelessWidget {
  const _Picture({required this.controller});

  final VideoPlayerController controller;

  @override
  Widget build(BuildContext context) => AspectRatio(
        aspectRatio: controller.value.aspectRatio,
        child: Stack(
          alignment: Alignment.center,
          children: [
            VideoPlayer(controller),
            // En Android, isPlaying es falso mientras carga.
            if (controller.value.isBuffering && !controller.value.isCompleted)
              const CircularProgressIndicator(color: Colors.white),
          ],
        ),
      );
}

class _Controls extends StatelessWidget {
  const _Controls({
    required this.controller,
    required this.isSpanish,
    required this.fullscreen,
    required this.onFullscreen,
  });

  final VideoPlayerController controller;
  final bool isSpanish;
  final bool fullscreen;
  final VoidCallback onFullscreen;

  @override
  Widget build(BuildContext context) {
    final value = controller.value;
    String t(String es, String en) => isSpanish ? es : en;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        PositionSeekWidget(
          currentPosition: value.position,
          duration: value.duration,
          seekTo: controller.seekTo,
          activeTrackColor: Colors.white,
          inactiveTrackColor: Colors.white30,
        ),
        Row(
          children: [
            IconButton(
              tooltip: value.isPlaying
                  ? t('Pausar', 'Pause')
                  : t('Reproducir', 'Play'),
              color: Colors.white,
              iconSize: 32,
              onPressed: () =>
                  value.isPlaying ? controller.pause() : controller.play(),
              icon: Icon(value.isPlaying
                  ? Icons.pause_rounded
                  : Icons.play_arrow_rounded),
            ),
            Expanded(
              child: Text(
                '${durationToString(value.position)} / '
                '${durationToString(value.duration)}',
                style: const TextStyle(color: Colors.white),
              ),
            ),
            IconButton(
              tooltip: fullscreen
                  ? t('Salir de pantalla completa', 'Exit full screen')
                  : t('Pantalla completa', 'Full screen'),
              color: Colors.white,
              iconSize: 32,
              onPressed: onFullscreen,
              icon: Icon(fullscreen
                  ? Icons.fullscreen_exit_rounded
                  : Icons.fullscreen_rounded),
            ),
          ],
        ),
      ],
    );
  }
}

class _FullscreenVideo extends StatefulWidget {
  const _FullscreenVideo({
    required this.controller,
    required this.isSpanish,
    required this.wasPortrait,
  });

  final VideoPlayerController controller;
  final bool isSpanish;
  final bool wasPortrait;

  @override
  State<_FullscreenVideo> createState() => _FullscreenVideoState();
}

class _FullscreenVideoState extends State<_FullscreenVideo> {
  bool _showControls = true;
  Timer? _hideTimer;

  @override
  void initState() {
    super.initState();
    _lockPortrait();
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    _scheduleHide();
  }

  // Se ejecuta siempre al salir: botón, gesto de volver o cierre automático.
  @override
  void dispose() {
    _hideTimer?.cancel();
    _lockPortrait();
    SystemChrome.setPreferredOrientations([]);
    // Las barras de siempre; edgeToEdge cambiaría el diseño en Android < 15.
    SystemChrome.setEnabledSystemUIMode(
      SystemUiMode.manual,
      overlays: SystemUiOverlay.values,
    );
    super.dispose();
  }

  // Se fija la vertical al entrar y al salir. Si falta una de las dos, al
  // permitir todas las posiciones el iPhone se queda en horizontal.
  void _lockPortrait() {
    if (widget.wasPortrait) {
      SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    }
  }

  void _scheduleHide() {
    _hideTimer?.cancel();
    if (!_showControls) setState(() => _showControls = true);
    _hideTimer = Timer(const Duration(seconds: 3), () {
      if (!mounted || MediaQuery.accessibleNavigationOf(context)) return;
      setState(() => _showControls = false); // en pausa se ven igualmente
    });
  }

  void _toggleControls() {
    if (_showControls) {
      setState(() => _showControls = false);
    } else {
      _scheduleHide();
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.black,
        body: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _toggleControls,
          child: ValueListenableBuilder<VideoPlayerValue>(
            valueListenable: widget.controller,
            builder: (context, value, _) => Stack(
              fit: StackFit.expand,
              children: [
                Center(child: _Picture(controller: widget.controller)),
                if (_showControls || !value.isPlaying)
                  Align(
                    alignment: Alignment.bottomCenter,
                    child: ColoredBox(
                      color: Colors.black54,
                      child: SafeArea(
                        top: false,
                        // Con el dedo encima no se ocultan: se perdería el
                        // salto al arrastrar la barra.
                        child: Listener(
                          onPointerDown: (_) => _hideTimer?.cancel(),
                          onPointerUp: (_) => _scheduleHide(),
                          onPointerCancel: (_) => _scheduleHide(),
                          child: _Controls(
                            controller: widget.controller,
                            isSpanish: widget.isSpanish,
                            fullscreen: true,
                            onFullscreen: () => Navigator.of(context).pop(),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
}
