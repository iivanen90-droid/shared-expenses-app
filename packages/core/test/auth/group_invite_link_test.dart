import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const links = GroupInviteLink(
    AuthConfiguration(
      url: 'https://project.supabase.co',
      publishableKey: 'sb_publishable_test',
      environment: EnvironmentType.dev,
    ),
  );
  final token = 'a' * 64;

  test('invitation links keep their token in the fragment and round-trip', () {
    final link = links.build(token);
    expect(link.host, 'project.supabase.co');
    expect(link.path, '/functions/v1/group-invite');
    expect(link.queryParameters, {'env': 'dev'});
    expect(link.fragment, token);
    expect(links.parse(link.toString()), token);
    expect(links.parse('sharedexpenses-dev://join#$token'), token);
  });

  test('wrong project, wrong flavor and malformed invitations are rejected', () {
    final invalidLinks = [
      'https://different.supabase.co/functions/v1/group-invite?env=dev#$token',
      'https://project.supabase.co/functions/v1/group-invite?env=prod#$token',
      'sharedexpenses-prod://join#$token',
      'sharedexpenses-dev://auth-callback#$token',
      'sharedexpenses-dev://join#too-short',
      'sharedexpenses-dev://join?token=$token',
    ];
    for (final link in invalidLinks) {
      expect(links.parse(link), isNull, reason: link.split('#').first);
    }
  });
}
