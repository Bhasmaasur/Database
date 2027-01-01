/// Never send an explicit, unsupported URL (possibly containing a secret)
/// to the search provider. Only ordinary search words become a search.
Uri? webDestination(String text) {
  final words = text.trim();
  if (words.isEmpty) return null;
  final explicit = words.contains('://');
  final uri = Uri.tryParse(explicit ? words : 'https://$words');
  if (uri != null &&
      safeWebLink(uri) &&
      !words.contains(RegExp(r'\s')) &&
      (explicit || uri.host.contains('.'))) {
    return uri;
  }
  if (explicit ||
      words.startsWith('//') ||
      RegExp(r'^[a-zA-Z][\w+.-]*:').hasMatch(words) ||
      (!words.contains(' ') && words.contains('@'))) {
    return null;
  }
  return Uri.https('duckduckgo.com', '/', {'q': words});
}

bool safeWebLink(Uri uri) =>
    uri.isScheme('https') &&
    uri.host.isNotEmpty &&
    uri.userInfo.isEmpty &&
    !uri.host.endsWith('.');

const insecureNotice =
    'This link is not secure. Use an HTTPS address to continue.';
