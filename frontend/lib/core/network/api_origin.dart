Uri? parseApiOrigin(String value, {required bool allowHttp}) {
  final uri = Uri.tryParse(value);
  if (uri == null ||
      !uri.hasAuthority ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty ||
      uri.hasQuery ||
      uri.hasFragment ||
      (uri.path.isNotEmpty && uri.path != '/') ||
      (uri.scheme != 'https' && !(allowHttp && uri.scheme == 'http'))) {
    return null;
  }
  return uri;
}
