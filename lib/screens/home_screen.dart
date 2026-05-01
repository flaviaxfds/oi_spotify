import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/spotify_service.dart';
import '../services/voice_service.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with TickerProviderStateMixin {
  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;
  bool _autoConnectDone = false;

  static const _green = Color(0xFF1DB954);
  static const _card = Color(0xFF282828);

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    )..repeat(reverse: true);
    _pulseAnimation = Tween<double>(begin: 1.0, end: 1.15).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    WidgetsBinding.instance.addPostFrameCallback((_) => _setup());
  }

  Future<void> _setup() async {
    final voice = context.read<VoiceService>();
    final spotify = context.read<SpotifyService>();

    voice.onSongRequested = (song) async {
      voice.speak('Procurando $song...');
      final ok = await spotify.searchAndPlay(song);
      if (ok) {
        voice.speak('Tocando ${spotify.currentTrack?.name ?? song}.');
      } else {
        voice.speak('Desculpe, nao encontrei essa musica.');
      }
    };

    voice.onPauseRequested = () => spotify.pause();
    voice.onSkipRequested = () => spotify.skipNext();
    voice.onResumeRequested = () => spotify.resume();

    await voice.initialize();

    // Conecta automaticamente ao abrir o app
    if (!_autoConnectDone) {
      _autoConnectDone = true;
      final ok = await spotify.connect();
      if (ok) {
        await voice.startContinuousListening();
      }
    }
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            _header(),
            Expanded(child: _content()),
            _micSection(),
            _commandsHelp(),
          ],
        ),
      ),
    );
  }

  Widget _header() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 8),
      child: Row(
        children: [
          const Icon(Icons.music_note_rounded, color: _green, size: 32),
          const SizedBox(width: 10),
          const Text(
            'Oi, Spotify!',
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          const Spacer(),
          _connectButton(),
        ],
      ),
    );
  }

  Widget _connectButton() {
    return Consumer<SpotifyService>(
      builder: (context, spotify, _) {
        final connecting = spotify.status == SpotifyStatus.connecting;
        return ElevatedButton.icon(
          onPressed: connecting
              ? null
              : () async {
                  final voice = context.read<VoiceService>();
                  if (spotify.isConnected) {
                    // Desconectar: para o microfone
                    await voice.stopContinuousListening();
                  } else {
                    final ok = await spotify.connect();
                    if (ok) await voice.startContinuousListening();
                  }
                },
          icon: connecting
              ? const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                )
              : Icon(spotify.isConnected ? Icons.check_circle_outline : Icons.link),
          label: Text(
            connecting
                ? 'Conectando...'
                : spotify.isConnected
                    ? 'Conectado'
                    : 'Conectar',
          ),
          style: ElevatedButton.styleFrom(
            backgroundColor: spotify.isConnected ? _green : const Color(0xFF404040),
            foregroundColor: Colors.white,
            textStyle: const TextStyle(fontSize: 13),
          ),
        );
      },
    );
  }

  Widget _content() {
    return Consumer2<SpotifyService, VoiceService>(
      builder: (context, spotify, voice, _) {
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _nowPlayingCard(spotify),
              const SizedBox(height: 24),
              _voiceIndicator(voice),
            ],
          ),
        );
      },
    );
  }

  Widget _nowPlayingCard(SpotifyService spotify) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          if (spotify.currentTrack?.imageUrl != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.network(
                spotify.currentTrack!.imageUrl!,
                height: 140,
                width: 140,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stack) => const Icon(
                  Icons.album_rounded,
                  size: 140,
                  color: Colors.white24,
                ),
              ),
            )
          else
            const Icon(Icons.album_rounded, size: 100, color: Colors.white12),
          const SizedBox(height: 16),
          if (spotify.currentTrack != null) ...[
            Text(
              spotify.currentTrack!.name,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 4),
            Text(
              spotify.currentTrack!.artist,
              style: const TextStyle(fontSize: 14, color: Colors.white54),
            ),
            const SizedBox(height: 16),
          ],
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _statusDot(spotify),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  spotify.statusMessage,
                  style: const TextStyle(color: Colors.white70, fontSize: 13),
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ),
          if (spotify.isConnected && spotify.currentTrack != null)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _controlButton(
                    icon: Icons.pause_rounded,
                    onPressed: () => context.read<SpotifyService>().pause(),
                  ),
                  const SizedBox(width: 16),
                  _controlButton(
                    icon: Icons.play_arrow_rounded,
                    onPressed: () => context.read<SpotifyService>().resume(),
                  ),
                  const SizedBox(width: 16),
                  _controlButton(
                    icon: Icons.skip_next_rounded,
                    onPressed: () => context.read<SpotifyService>().skipNext(),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _statusDot(SpotifyService spotify) {
    Color color;
    switch (spotify.status) {
      case SpotifyStatus.playing:
        color = _green;
      case SpotifyStatus.paused:
        color = Colors.orange;
      case SpotifyStatus.error:
        color = Colors.red;
      case SpotifyStatus.connecting:
        color = Colors.yellow;
      default:
        color = Colors.white24;
    }
    return Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }

  Widget _controlButton({required IconData icon, required VoidCallback onPressed}) {
    return IconButton(
      onPressed: onPressed,
      icon: Icon(icon, color: Colors.white70, size: 28),
      style: IconButton.styleFrom(
        backgroundColor: const Color(0xFF404040),
      ),
    );
  }

  Widget _voiceIndicator(VoiceService voice) {
    String label;
    Color color;

    if (voice.isWaitingForSong) {
      label = 'Qual musica?';
      color = _green;
    } else if (voice.isListening) {
      label = voice.isContinuous ? 'Aguardando "Oi, Spotify"...' : 'Ouvindo...';
      color = voice.isContinuous ? Colors.white38 : _green;
    } else {
      return const SizedBox.shrink();
    }

    return Column(
      children: [
        Text(
          label,
          style: TextStyle(color: color, fontSize: 15, fontWeight: FontWeight.w500),
        ),
        if (voice.recognizedText.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              '"${voice.recognizedText}"',
              style: const TextStyle(color: Colors.white54, fontSize: 13),
            ),
          ),
      ],
    );
  }

  Widget _micSection() {
    return Consumer2<VoiceService, SpotifyService>(
      builder: (context, voice, spotify, _) {
        final active = voice.isListening || voice.isContinuous;
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 20),
          child: Column(
            children: [
              GestureDetector(
                onTap: () {
                  if (!spotify.isConnected) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Conecte ao Spotify primeiro!'),
                        backgroundColor: Color(0xFF282828),
                      ),
                    );
                    return;
                  }
                  if (voice.isContinuous) {
                    voice.stopContinuousListening();
                  } else {
                    voice.startContinuousListening();
                  }
                },
                child: AnimatedBuilder(
                  animation: _pulseAnimation,
                  builder: (context, _) {
                    return Transform.scale(
                      scale: voice.isListening ? _pulseAnimation.value : 1.0,
                      child: Container(
                        width: 80,
                        height: 80,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: active ? _green : _card,
                          border: Border.all(color: _green, width: 2),
                          boxShadow: active
                              ? [
                                  BoxShadow(
                                    color: _green.withValues(alpha: 0.4),
                                    blurRadius: 20,
                                    spreadRadius: 4,
                                  ),
                                ]
                              : [],
                        ),
                        child: Icon(
                          active ? Icons.mic_rounded : Icons.mic_none_rounded,
                          color: Colors.white,
                          size: 36,
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 8),
              Text(
                voice.isContinuous ? 'Microfone sempre ativo — toque para pausar' : 'Toque para ativar o microfone',
                style: const TextStyle(color: Colors.white38, fontSize: 12),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _commandsHelp() {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Comandos de voz:',
            style: TextStyle(
              color: Colors.white54,
              fontSize: 11,
              fontWeight: FontWeight.bold,
              letterSpacing: 1,
            ),
          ),
          const SizedBox(height: 10),
          _cmd(Icons.music_note, '"Oi, Spotify" — pedir uma musica'),
          _cmd(Icons.pause, '"Oi, Spotify, pausar"'),
          _cmd(Icons.skip_next, '"Oi, Spotify, pular"'),
          _cmd(Icons.play_arrow, '"Oi, Spotify, continuar"'),
        ],
      ),
    );
  }

  Widget _cmd(IconData icon, String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Icon(icon, color: _green, size: 16),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              text,
              style: const TextStyle(color: Colors.white54, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}
