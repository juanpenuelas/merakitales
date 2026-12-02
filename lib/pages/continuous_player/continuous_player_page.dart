import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import '/backend/backend.dart';
import '/components/tale_video_player.dart'
    show networkVideoController, screenChannel;
import '/services/play_queue.dart';
import '/services/play_session.dart';

/// Cuentos en vídeo uno detrás de otro hasta cumplir [limit].
/// [tales] llega filtrada: 2 o más, todos con vídeo.
class ContinuousPlayerPage extends StatefulWidget {
  const ContinuousPlayerPage({
    super.key,
    required this.tales,
    required this.limit,
    required this.isSpanish,
    this.createController = networkVideoController,
    this.now = DateTime.now,
    this.random,
  });

  final List<TalesRecord> tales;
  final Duration limit;
  final bool isSpanish;
  final VideoPlayerController Function(Uri) createController;
  final DateTime Function() now;
  final Random? random;

  @override
  State<ContinuousPlayerPage> createState() => _ContinuousPlayerPageState();
}

class _ContinuousPlayerPageState extends State<ContinuousPlayerPage>
    with WidgetsBindingObserver {
  late final _queue = PlayQueue(widget.tales, random: widget.random);
  late final _session = PlaySession(widget.limit, now: widget.now);
  VideoPlayerController? _controller;
  // Como mucho uno preparado, el de _queue.upcoming.
  VideoPlayerController? _next;
  TalesRecord? _nextTale;
  Future<void>? _nextInit;
  Timer? _stallTimer;
  Timer? _hideTimer;
  Duration _resumeAt = Duration.zero; // si se liberó en segundo plano
  late final bool _wasPortrait;
  int _failures = 0;
  bool _playWhenReady = true;
  bool _screenOn = false;
  bool _showControls = true;
  bool _ended = false;
  bool _failed = false;

  String _t(String es, String en) => widget.isSpanish ? es : en;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Sin dependencia: no hace falta reconstruir al girar.
    _wasPortrait =
        context.getInheritedWidgetOfExactType<MediaQuery>()?.data.orientation ==
            Orientation.portrait;
    _lockPortrait();
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    _scheduleHide();
    _load();
  }

  // Se ejecuta siempre al salir: botón o gesto de volver.
  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _hideTimer?.cancel();
    _releaseCurrent();
    _releaseNext();
    _lockPortrait();
    SystemChrome.setPreferredOrientations([]);
    SystemChrome.setEnabledSystemUIMode(
      SystemUiMode.manual,
      overlays: SystemUiOverlay.values,
    );
    super.dispose();
  }

  // Como _FullscreenVideoState: sin fijar la vertical al entrar y al salir,
  // el iPhone se queda en horizontal.
  void _lockPortrait() {
    if (_wasPortrait) {
      SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    }
  }

  // `hidden` llega antes que `paused`: video_player ya lo encuentra pausado
  // y no lo reanuda al volver.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused) {
      _pause();
      // En segundo plano no se descarga nada (ExoPlayer sigue cargando
      // aunque esté en pausa): se libera todo y ▶ recarga desde aquí.
      _releaseNext();
      final c = _controller;
      if (c != null) {
        _resumeAt = c.value.position;
        setState(_releaseCurrent);
      }
    }
  }

  /// Carga y reproduce `_queue.current`; usa el preparado si es el suyo.
  Future<void> _load({Duration from = Duration.zero}) async {
    final tale = _queue.current;
    _resumeAt = Duration.zero; // `from` ya lo trae; no se arrastra
    _releaseCurrent();
    var c = _next;
    var init = _nextInit;
    if (c == null || init == null || _nextTale != tale) {
      _releaseNext();
      c = widget.createController(Uri.parse(tale.videoUrl));
      init = c.initialize();
    }
    _next = null;
    _nextTale = null;
    _nextInit = null;
    setState(() => _controller = c);
    _startStallTimer(c);
    try {
      await init;
      if (from > Duration.zero) await c.seekTo(from);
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
    final v = c.value;
    if (v.hasError) {
      // No se puede liberar mientras está avisando a sus oyentes.
      scheduleMicrotask(() => _fail(c));
      return;
    }
    final playing = v.isPlaying && !v.isCompleted;
    playing ? _session.resume() : _session.pause();
    _keepScreenOn(playing);
    if (playing && !v.isBuffering) _failures = 0;
    if (!v.isBuffering || v.isCompleted) {
      _stopStallTimer();
    } else if (v.isPlaying) {
      _startStallTimer(c);
    }
    if (v.isCompleted) {
      scheduleMicrotask(() => _completed(c));
    } else if (_next == null &&
        _playWhenReady &&
        v.isInitialized &&
        !_session.timeUp &&
        v.duration - v.position <= const Duration(seconds: 30)) {
      _prepare();
    }
  }

  void _prepare() {
    final tale = _queue.upcoming;
    final c = widget.createController(Uri.parse(tale.videoUrl));
    _next = c;
    _nextTale = tale;
    // Si falla, el error se ve al pasar a él; si se libera antes, no avisa.
    _nextInit = c.initialize()..ignore();
  }

  void _completed(VideoPlayerController c) {
    if (mounted && c == _controller) _goNext();
  }

  // Con el tiempo cumplido no empieza otro: pantalla final.
  bool _endIfTimeUp() {
    if (!_session.timeUp) return false;
    _releaseCurrent();
    _releaseNext();
    setState(() {
      _failed = false;
      _ended = true;
    });
    return true;
  }

  void _goNext() {
    if (_endIfTimeUp()) return;
    _queue.next();
    _load();
  }

  void _fail(VideoPlayerController c) {
    if (!mounted || c != _controller) return;
    if (++_failures >= 3) {
      _releaseCurrent();
      _releaseNext();
      setState(() => _failed = true);
      return;
    }
    _goNext();
  }

  // En iOS, video_player no avisa si la conexión se queda parada.
  void _startStallTimer(VideoPlayerController c) =>
      _stallTimer ??= Timer(const Duration(seconds: 20), () => _fail(c));

  void _stopStallTimer() {
    _stallTimer?.cancel();
    _stallTimer = null;
  }

  void _releaseCurrent() {
    final c = _controller;
    _controller = null;
    _stopStallTimer();
    _session.pause();
    _keepScreenOn(false);
    c?.removeListener(_onValue);
    c?.dispose();
  }

  void _releaseNext() {
    _next?.dispose();
    _next = null;
    _nextTale = null;
    _nextInit = null;
  }

  void _keepScreenOn(bool on) {
    if (on == _screenOn) return;
    _screenOn = on;
    screenChannel.invokeMethod<void>('keepOn', on).ignore();
  }

  void _pause() {
    setState(() => _playWhenReady = false);
    _stopStallTimer();
    _session.pause();
    final c = _controller;
    if (c != null && c.value.isInitialized) c.pause();
  }

  void _togglePlay() {
    final c = _controller;
    if (c == null) {
      // Se liberó en segundo plano: vuelve a cargar el mismo cuento.
      setState(() => _playWhenReady = true);
      _load(from: _resumeAt);
      return;
    }
    if (_playWhenReady) return _pause();
    setState(() => _playWhenReady = true);
    // Si aún carga, _load lo reproducirá al terminar.
    c.value.isInitialized ? c.play() : _startStallTimer(c);
  }

  void _skipNext() {
    setState(() => _playWhenReady = true);
    _goNext();
  }

  void _skipPrevious() {
    if (_endIfTimeUp()) return;
    if (_queue.previous() == null) {
      final c = _controller;
      if (c != null && c.value.isInitialized) c.seekTo(Duration.zero);
      if (c == null) {
        // Liberado en segundo plano: el actual, desde el principio.
        setState(() => _playWhenReady = true);
        _load();
      }
      return;
    }
    setState(() => _playWhenReady = true);
    _load();
  }

  void _retry() {
    if (_endIfTimeUp()) return;
    setState(() {
      _failed = false;
      _failures = 0;
      _playWhenReady = true;
    });
    _load();
  }

  void _exit() => Navigator.of(context).pop();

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
      _hideTimer?.cancel();
      setState(() => _showControls = false);
    } else {
      _scheduleHide();
    }
  }

  Widget _exitButton() => TextButton.icon(
        style: TextButton.styleFrom(foregroundColor: Colors.white),
        onPressed: _exit,
        icon: const Icon(Icons.close_rounded),
        label: Text(_t('Salir', 'Exit')),
      );

  Widget _message(String text, List<Widget> buttons) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                text,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontSize: 22),
              ),
              const SizedBox(height: 16),
              Wrap(spacing: 12, children: buttons),
            ],
          ),
        ),
      );

  Widget _picture(VideoPlayerController c) =>
      ValueListenableBuilder<VideoPlayerValue>(
        valueListenable: c,
        builder: (_, v, __) => Stack(
          alignment: Alignment.center,
          children: [
            if (v.isInitialized)
              AspectRatio(aspectRatio: v.aspectRatio, child: VideoPlayer(c)),
            // En Android, isPlaying es falso mientras carga.
            if (!v.isInitialized || (v.isBuffering && !v.isCompleted))
              const CircularProgressIndicator(color: Colors.white),
          ],
        ),
      );

  Widget _controls() {
    IconButton button(String tooltip, IconData icon, VoidCallback onPressed,
            {double size = 40}) =>
        IconButton(
          tooltip: tooltip,
          color: Colors.white,
          iconSize: size,
          onPressed: onPressed,
          icon: Icon(icon),
        );
    return ColoredBox(
      color: Colors.black45,
      child: SafeArea(
        // Con el dedo encima no se ocultan.
        child: Listener(
          onPointerDown: (_) => _hideTimer?.cancel(),
          onPointerUp: (_) => _scheduleHide(),
          onPointerCancel: (_) => _scheduleHide(),
          child: Stack(
            children: [
              Align(
                alignment: Alignment.topCenter,
                child: Row(
                  children: [
                    const SizedBox(width: 16),
                    Expanded(
                      child: Text(
                        _queue.current.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style:
                            const TextStyle(color: Colors.white, fontSize: 20),
                      ),
                    ),
                    _exitButton(),
                  ],
                ),
              ),
              Center(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    button(_t('Anterior', 'Previous'),
                        Icons.skip_previous_rounded, _skipPrevious),
                    const SizedBox(width: 24),
                    _playWhenReady
                        ? button(_t('Pausar', 'Pause'), Icons.pause_rounded,
                            _togglePlay, size: 64)
                        : button(_t('Reproducir', 'Play'),
                            Icons.play_arrow_rounded, _togglePlay,
                            size: 64),
                    const SizedBox(width: 24),
                    button(_t('Siguiente', 'Next'), Icons.skip_next_rounded,
                        _skipNext),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _body() {
    if (_ended) {
      return _message(
          _t('¡Hasta la próxima!', 'See you next time!'), [_exitButton()]);
    }
    if (_failed) {
      return _message(
        _t('No se pudieron cargar los cuentos', 'Could not load the tales'),
        [
          TextButton.icon(
            style: TextButton.styleFrom(foregroundColor: Colors.white),
            onPressed: _retry,
            icon: const Icon(Icons.refresh_rounded),
            label: Text(_t('Reintentar', 'Retry')),
          ),
          _exitButton(),
        ],
      );
    }
    final c = _controller;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _toggleControls,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Center(
            child: c != null
                ? _picture(c)
                : _playWhenReady
                    ? const CircularProgressIndicator(color: Colors.white)
                    : null,
          ),
          if (_showControls || !_playWhenReady) _controls(),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) =>
      Scaffold(backgroundColor: Colors.black, body: _body());
}
