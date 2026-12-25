import 'package:core/src/auth/auth_configuration.dart';

/// Only links for this application's configured project and flavor are accepted.
final class GroupInviteLink {
  const GroupInviteLink(this.configuration);

  final AuthConfiguration configuration;

  static final _tokenPattern = RegExp(r'^[0-9a-f]{64}$');

  Uri build(String token) {
    if (!_tokenPattern.hasMatch(token) || !configuration.isValid) {
      throw const FormatException('Invalid invitation configuration');
    }
    final base = Uri.parse(configuration.url);
    return base.replace(
      path: '/functions/v1/group-invite',
      queryParameters: {'env': configuration.environment.name},
      fragment: token,
    );
  }

  String? parse(String value) {
    final uri = Uri.tryParse(value.trim());
    if (uri == null) return null;
    if (uri.userInfo.isNotEmpty || uri.hasPort) return null;

    try {
      final appScheme = 'sharedexpenses-${configuration.environment.name}';
      final isJoinEndpoint = uri.host == 'join' && uri.path.isEmpty;
      final isAppLink = uri.scheme == appScheme && isJoinEndpoint;
      final base = Uri.tryParse(configuration.url);
      final environments = uri.queryParametersAll['env'];
      final isWebLink =
          configuration.isValid &&
          uri.scheme == 'https' &&
          uri.host == base?.host &&
          uri.path == '/functions/v1/group-invite' &&
          environments?.length == 1 &&
          environments?.single == configuration.environment.name;
      if (!isAppLink && !isWebLink) return null;

      final token = uri.fragment;
      return _tokenPattern.hasMatch(token) ? token : null;
    } on FormatException {
      return null;
    }
  }
}
