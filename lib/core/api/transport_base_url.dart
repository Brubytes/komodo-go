/// Normalizes a user-entered Komodo base URL for network transports.
///
/// Base URLs may be saved without a scheme (e.g. `komodo.example.com:9120`).
/// HTTPS is assumed in that case. Surrounding whitespace is trimmed; the port
/// and any base path prefix are kept unchanged.
String normalizeTransportBaseUrl(String baseUrl) {
  final normalized = baseUrl.trim();
  if (normalized.isEmpty ||
      normalized.startsWith('http://') ||
      normalized.startsWith('https://')) {
    return normalized;
  }
  return 'https://$normalized';
}
