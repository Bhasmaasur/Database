import 'package:path/path.dart' as p;

/// What the app can show by itself. Everything else opens in another app.
enum DocumentKind {
  image({'jpg', 'jpeg', 'png', 'webp', 'gif', 'bmp', 'heic', 'heif'}),
  pdf({'pdf'}),
  video({'mp4', 'm4v', 'mov', 'mkv', 'webm', '3gp', 'ts', 'avi'}),
  audio({'mp3', 'm4a', 'aac', 'wav', 'ogg', 'oga', 'opus', 'flac', 'amr'}),
  text({
    'txt',
    'md',
    'csv',
    'tsv',
    'json',
    'log',
    'xml',
    'yaml',
    'yml',
    'ini',
    'conf',
    'srt',
    'vtt',
    'sql',
    'py',
    'js',
    'java',
    'kt',
    'c',
    'cpp',
    'h',
    'sh',
    'css',
    'html',
  }),
  other({});

  final Set<String> _extensions;

  const DocumentKind(this._extensions);

  static DocumentKind of(String name) {
    final extension = p.extension(name).replaceFirst('.', '').toLowerCase();
    return values.firstWhere(
      (kind) => kind._extensions.contains(extension),
      orElse: () => other,
    );
  }

  /// Whether a picture can be made of it.
  bool get hasPreview => switch (this) {
    image || pdf || video || audio => true,
    text || other => false,
  };
}
