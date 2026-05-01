import 'package:flutter_test/flutter_test.dart';
import 'package:oi_spotify/main.dart';
import 'package:provider/provider.dart';
import 'package:oi_spotify/services/spotify_service.dart';
import 'package:oi_spotify/services/voice_service.dart';

void main() {
  testWidgets('App smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => SpotifyService()),
          ChangeNotifierProvider(create: (_) => VoiceService()),
        ],
        child: const OiSpotifyApp(),
      ),
    );
    expect(find.text('Oi, Spotify!'), findsOneWidget);
  });
}
