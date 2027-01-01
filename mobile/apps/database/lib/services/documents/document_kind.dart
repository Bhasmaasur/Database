import 'package:path/path.dart' as p;

/// What the app can show by itself. Other formats open in File Studio.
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
    'htm',
    'xhtml',
    'markdown',
    'mdx',
    'rst',
    'tex',
    'bib',
    'jsonl',
    'ndjson',
    'geojson',
    'toml',
    'properties',
    'cfg',
    'env',
    'gradle',
    'dart',
    'kts',
    'swift',
    'go',
    'rs',
    'rb',
    'lua',
    'php',
    'scala',
    'pl',
    'r',
    'cs',
    'hpp',
    'cc',
    'mjs',
    'cjs',
    'jsx',
    'tsx',
    'bash',
    'zsh',
    'ps1',
    'bat',
    'cmd',
    'scss',
    'less',
    'vue',
    'svelte',
    'graphql',
    'proto',
    'diff',
    'patch',
    'gitignore',
    'dockerfile',
    'ics',
    'vcf',
    'ass',
    'lrc',
    'm3u',
    'm3u8',
    'url',
    'webloc',
    'gpx',
    'kml',
    'xsd',
    'xsl',
  }),
  other({});

  final Set<String> _extensions;

  const DocumentKind(this._extensions);

  Set<String> get suffixes => {for (final ext in _extensions) '.$ext'};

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
