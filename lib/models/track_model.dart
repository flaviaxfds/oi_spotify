class Track {
  final String id;
  final String name;
  final String artist;
  final String uri;
  final String? imageUrl;
  final String? albumName;

  Track({
    required this.id,
    required this.name,
    required this.artist,
    required this.uri,
    this.imageUrl,
    this.albumName,
  });

  factory Track.fromJson(Map<String, dynamic> json) {
    return Track(
      id: json['id'] as String,
      name: json['name'] as String,
      artist: (json['artists'] as List).first['name'] as String,
      uri: json['uri'] as String,
      imageUrl: (json['album']?['images'] as List?)?.isNotEmpty == true
          ? (json['album']['images'] as List).first['url'] as String
          : null,
      albumName: json['album']?['name'] as String?,
    );
  }
}
