import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:spotify_sdk/spotify_sdk.dart';
import '../config/spotify_config.dart';
import '../models/track_model.dart';

enum SpotifyStatus { disconnected, connecting, connected, playing, paused, error }

class SpotifyService extends ChangeNotifier {
  SpotifyStatus _status = SpotifyStatus.disconnected;
  String? _accessToken;
  Track? _currentTrack;
  String _statusMessage = 'Desconectado do Spotify';

  SpotifyStatus get status => _status;
  Track? get currentTrack => _currentTrack;
  String get statusMessage => _statusMessage;
  bool get isConnected => _status != SpotifyStatus.disconnected && _status != SpotifyStatus.error;
  bool get isPlaying => _status == SpotifyStatus.playing;

  Future<bool> connect() async {
    _set(SpotifyStatus.connecting, 'Conectando ao Spotify...');
    try {
      final token = await SpotifySdk.getAccessToken(
        clientId: SpotifyConfig.clientId,
        redirectUrl: SpotifyConfig.redirectUrl,
        scope: 'app-remote-control,user-modify-playback-state,user-read-playback-state,streaming',
      );
      _accessToken = token;

      // Conecta ao App Remote para habilitar play/pause/skip por voz
      await SpotifySdk.connectToSpotifyRemote(
        clientId: SpotifyConfig.clientId,
        redirectUrl: SpotifyConfig.redirectUrl,
      );

      _set(SpotifyStatus.connected, 'Conectado! Diga "Oi, Spotify"');
      return true;
    } catch (e) {
      final msg = e.toString();
      if (msg.contains('redirect') || msg.contains('uri') || msg.contains('REDIRECT')) {
        _set(SpotifyStatus.error, 'Redirect URI nao registrado no Spotify Dashboard.');
      } else if (msg.contains('notInstalled') || msg.contains('not installed')) {
        _set(SpotifyStatus.error, 'Instale o app do Spotify no celular.');
      } else {
        _set(SpotifyStatus.error, 'Erro: $msg');
      }
      return false;
    }
  }

  Future<Track?> _search(String query) async {
    if (_accessToken == null) return null;
    final uri = Uri.https('api.spotify.com', '/v1/search', {
      'q': query,
      'type': 'track',
      'limit': '1',
      'market': 'BR',
    });
    try {
      final response = await http.get(
        uri,
        headers: {'Authorization': 'Bearer $_accessToken'},
      );
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final items = data['tracks']['items'] as List;
        if (items.isNotEmpty) return Track.fromJson(items.first as Map<String, dynamic>);
      }
    } catch (_) {}
    return null;
  }

  Future<bool> searchAndPlay(String songName) async {
    _set(SpotifyStatus.connected, 'Buscando "$songName"...');
    final track = await _search(songName);
    if (track == null) {
      _set(SpotifyStatus.connected, 'Musica nao encontrada: "$songName"');
      return false;
    }
    try {
      await SpotifySdk.play(spotifyUri: track.uri);
      _currentTrack = track;
      _set(SpotifyStatus.playing, 'Tocando: ${track.name}');
      return true;
    } catch (_) {
      _set(SpotifyStatus.error, 'Erro ao reproduzir. Spotify Premium necessario.');
      return false;
    }
  }

  Future<void> pause() async {
    try {
      await SpotifySdk.pause();
      _set(SpotifyStatus.paused, 'Pausado');
    } catch (_) {}
  }

  Future<void> resume() async {
    try {
      await SpotifySdk.resume();
      _set(SpotifyStatus.playing, 'Tocando: ${_currentTrack?.name ?? ""}');
    } catch (_) {}
  }

  Future<void> skipNext() async {
    try {
      await SpotifySdk.skipNext();
      _set(SpotifyStatus.playing, 'Pulando...');
    } catch (_) {}
  }

  void _set(SpotifyStatus status, String message) {
    _status = status;
    _statusMessage = message;
    notifyListeners();
  }
}
