import 'package:material_ui/material_ui.dart';

bool isWebDestination(Uri url) {
  final host = url.host.toLowerCase();
  return (url.isScheme('https') || url.isScheme('http')) &&
      url.hasAuthority &&
      url.userInfo.isEmpty &&
      !url.authority.contains('@') &&
      host.contains('.') &&
      !host.endsWith('.') &&
      !host.endsWith('.localhost') &&
      RegExp(r'^[a-z0-9.-]+$').hasMatch(host) &&
      !RegExp(r'^[0-9.]+$').hasMatch(host) &&
      !host
          .split('.')
          .any(
            (part) =>
                part.isEmpty || part.startsWith('-') || part.endsWith('-'),
          );
}

/// Invalid addresses must never become a query to the search provider.
Uri? webAddress(String text) {
  final words = text.trim();
  if (words.isEmpty ||
      words.contains('\\') ||
      words.contains(RegExp(r'[\x00-\x1f]'))) {
    return null;
  }
  final explicit = RegExp(r'^[A-Za-z][A-Za-z0-9+.-]*:').hasMatch(words);
  final address = Uri.tryParse(explicit ? words : 'https://$words');
  if (address != null && isWebDestination(address)) return address;
  if (explicit ||
      words.contains('://') ||
      words.contains('@') ||
      words.contains('/') ||
      words.contains('?') ||
      words.contains('#') ||
      (words.contains('.') && !words.contains(' '))) {
    return null;
  }
  return Uri.https('duckduckgo.com', '/', {'q': words});
}

Future<Uri?> confirmSecureLink(BuildContext context, Uri url) async {
  if (!isWebDestination(url)) return null;
  if (url.isScheme('https')) return url;
  final upgrade = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('This link uses HTTP'),
      content: Text(
        'An HTTP connection is not private. Try opening ${url.host} over HTTPS instead?',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Use HTTPS'),
        ),
      ],
    ),
  );
  return upgrade == true ? url.replace(scheme: 'https') : null;
}
