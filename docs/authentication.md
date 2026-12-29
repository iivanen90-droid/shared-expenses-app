# Google and GitHub authentication

Task [Trello #31](https://trello.com/c/4kkCz6jm).

Authentication is optional. Profile opens the independent typed `/auth` route.
Home, the group form, and local ObjectBox groups remain available without an account.
Each provider button starts the browser OAuth flow. Supabase creates an Auth user on the
first successful sign-in and restores the existing account on later sign-ins.
The sign-in page returns to Home after confirmed authentication. Profile owns normal sign-out.
A storage error with an active SDK session keeps an Account action for cleanup in Profile.
Profile displays the signed-in user's name and email through the read-only account source.
Home assigns unowned guest groups to the first signed-in account that opens the list.
See [database setup](supabase-database.md) for visibility and upload rules.

Apple authentication is deferred by the project owner. Email/password authentication
and full server group synchronization remain outside the authentication scope.
Database tables and initial group uploads are documented in the separate database stage.

## Supabase project

Use the Free project. Paid features are unnecessary for this flow. Current Free allowances
include 50,000 monthly active users, a 500 MB database, and 1 GB file storage.
Check [Supabase pricing](https://supabase.com/pricing) before changing project usage.
Auth works independently of the Data API toggle. This feature performs no table or storage requests.

Enable Google in Authentication → Sign In / Providers and save the Google Web OAuth
Client ID and Client Secret there. In Google Auth Platform, register the exact Supabase
callback URL from the provider page as an authorized redirect URI.
Keep the consent screen in Testing and add the Google accounts used for testing.
Configure only the identity scopes required by Supabase.

For GitHub, create a GitHub OAuth App and copy the HTTPS callback shown for GitHub
in Supabase Authentication > Sign In / Providers. Use that exact URL as the GitHub
redirect URI and leave wildcard matching and Device Flow disabled. Enable GitHub
in the Supabase dev project and enter its OAuth Client ID and Client Secret there.
The client uses the same app callback and does not request repository access scopes.
See the [GitHub provider setup](https://supabase.com/docs/guides/auth/social-sign-in/auth-github).

In Supabase Authentication → URL Configuration, allow:

- Dev `sharedexpenses-dev://auth-callback`
- Prod `sharedexpenses-prod://auth-callback` in the separate production project when used

The provider redirects to the HTTPS Supabase callback. Supabase exchanges the provider result
and returns a PKCE code to the application callback. The app exchanges that code using
its saved verifier. Callback processing accepts only the current flavor's scheme,
the exact `auth-callback` host, an empty path, and a code or error query parameter.
Flutter's built-in deep link handler is disabled so the router does not interpret OAuth URLs.

## Native callback settings and environments

AndroidManifest.xml registers a VIEW/BROWSABLE intent filter for the flavor callback
scheme and exact auth-callback host. iOS Info.plist registers the corresponding URL
scheme. Both disable Flutter's built-in deep-link routing: app_links forwards these
OAuth callbacks to the core SDK adapter instead of treating them as application pages.
These settings are necessary for browser sign-in to return to the application.

The repository supports dev/prod build flavors; this does not provision two hosted
Supabase projects. The development setup and Android Google sign-in have been
confirmed. Verify GitHub sign-in separately with the configured provider. Production Supabase provisioning and credentials are not verified or supplied.
Keep production setup separate; never reuse live user data in development tests.

## Local configuration and launch

Copy `envs/supabase.dev.example.json` to ignored `envs/supabase.dev.json`.
Fill `SUPABASE_URL` with the HTTPS project URL and `SUPABASE_PUBLISHABLE_KEY` with the
`sb_publishable_...` key. Only public publishable keys are accepted.

From `mobile/` run:

```sh
fvm flutter run --flavor dev --dart-define-from-file=../envs/dev.example.json --dart-define-from-file=../envs/supabase.dev.json
```

In IntelliJ's Flutter run configuration, use `mobile/lib/main.dart`, the `mobile/`
working directory, and the same arguments. Rebuild after changing dart-defines.
The app can also start without Supabase configuration. It displays an unavailable notice
on the authentication page and continues to support local groups.

Keep the Google and GitHub Client Secrets, database password, secret/service-role keys, and Apple
credentials in the provider dashboard or password manager. They do not belong in
dart-defines, source code, PR descriptions, screenshots, or logs. Project URLs and
publishable keys are client configuration, not server authorization boundaries.

## Ownership and screen lifecycle

AuthCubit uses initial/loading/cancelling/error/authenticated states without a stream
subscription or independent busy flag. It calls `AuthInteractor.signIn(source: ...)`
and awaits one final result. Interactor delegates only `signIn` and `signOut`.
The command Repository exposes exactly those two methods. Its implementation subscribes
before opening the browser, combines launch and confirmation into one Future, and cancels
its temporary subscription when that operation finishes. Account reads use a separate
`AuthSessionSource` -> `AuthSessionRepository` -> `AuthSessionInteractor` path.
Profile observes the shared read-only account state independently and owns normal logout.

`AuthSessionStore` publishes one atomic `(session, failure)` snapshot per update.
Consumers read `current` when opening, then observe future changes; stale errors are not
replayed into new sign-in attempts. A persistence error includes the actual session, so
an already authenticated account remains available for cleanup.

`SecureStorageImpl` owns encryption delegation, ordered writes, sanitized failures, and
per-key failure tracking. `flush()` waits for SDK fire-and-forget writes and reports failed
keys until those keys are successfully rewritten or deleted. `SupabaseStorageAdapter`
only maps the SDK-required LocalStorage/GotrueAsyncStorage methods onto this interface
and adds project/environment key prefixes. Existing key names remain unchanged.

## Session lifecycle and privacy

ApplicationInitializer awaits the core Supabase wrapper before marking startup ready.
Supabase restores and refreshes the saved session. The session and PKCE verifier use
flutter_secure_storage with separate namespaces for each flavor and project host.
Android uses encrypted storage and disables application backup. iOS uses this-device
Keychain accessibility and separate flavor URL schemes.

The page waits for an actual authentication event after launching the browser. If the
browser was dismissed, Cancel sign-in stops accepting callbacks and waits for an already
running code exchange to finish before removing its session. Its late authentication event
is suppressed while cancellation is pending. A new attempt is available after cleanup.
Callbacks received after cancellation are ignored until a new attempt starts.
Signing out removes the saved session before reporting success and
uses local sign-out scope, preserving sessions on other devices. It also works offline.

The http dev dependency is used only by SDK integration tests to inject delayed/failing
HTTP responses through MockClient; it is not a second application networking layer.

SDK debug output is disabled. Failures contain only a safe kind, and Cubit state contains
no email, provider response, token, or raw exception. An authentication identity does not
change access to device-local groups. Server uploads use explicit ownership and
RLS policies described in [database setup](supabase-database.md).

## Manual verification

Use the development build from this PR with its ignored public-client configuration
and repeat the steps for both providers. Use a Google account already listed as a
test user for Google, and a GitHub account for GitHub. Never copy tokens, email addresses,
provider responses or private configuration into screenshots, logs or the PR report.

1. Open Profile -> Account and select a provider. Confirm that its browser page opens.
2. Complete provider consent. The callback must return to the app and navigate to Home;
   the auth page does not remain open to display a persistent signed-in notice.
3. Open Profile and verify Sign out is available. Fully stop and relaunch the app,
   then open Profile again: Sign out must remain available without signing in again.
4. Sign out from Profile. The auth route must offer both sign-in buttons. Fully
   stop and relaunch the app; Profile -> Account must still offer both providers.
5. Start a new sign-in, return from the browser before completing consent, and choose
   Cancel sign-in. Verify the cancelled notice and that a new attempt can start.
6. Start sign-in again and leave the auth page while it is pending. Reopen Account;
   a fresh attempt must be available. A cancelled late callback must not sign the user in.
7. Verify that Home and previously saved local groups remain usable after these steps.

A live test confirms the normal browser/callback flow. Precisely delayed PKCE responses,
early signed-in events and failed persistence are covered by deterministic SDK/Repository
tests; do not report them as manually reproduced unless they were actually observed.
Record the tested commit, device/OS, each scenario and its result. Keep unexecuted checks
marked as pending. Automated fake sessions alone do not prove provider-backed login.

iOS callback and Keychain changes still require a macOS/Xcode build and a device check.
An iOS check and independent collaborator approval are separate remaining requirements;
a successful Android run or Codex Review does not replace either one.

Sources [Supabase Google setup](https://supabase.com/docs/guides/auth/social-sign-in/auth-google),
[Flutter OAuth](https://supabase.com/docs/reference/dart/auth-signinwithoauth),
[auth stream errors](https://supabase.com/docs/reference/dart/auth-onauthstatechange),
[secure storage](https://pub.dev/packages/flutter_secure_storage).

## Review simplification and cancellation boundary (2026-11-28)

The locked SDK (`supabase_flutter` 2.18.3) launches OAuth with a `Future<bool>`;
it reports the confirmed session separately through `onAuthStateChange`.
A successful browser launch is therefore not a final sign-in result.
`AuthService.launchSignIn(source: ...)` explicitly names that technical SDK action.
Feature callers use `AuthRepository.signIn(source: ...)`, which waits for confirmation.
The source parameter selects Google or GitHub. Apple sign-in is deferred.

The Interactor has no attempt object, subscription, cancellation state, or disposal logic.
There is no `_PendingSignIn` class. The Repository tracks one active operation, its browser
launch, confirmation, and cleanup. Repeated callers share the same operation Future.
Cancellation waits for launch and cleanup even if a successful SDK event arrived earlier;
a cleanup failure takes precedence over success. Closing a busy Cubit calls the same
signOut command and prevents late UI emissions.

Core retains transport-specific callback serialization because an in-flight PKCE exchange
can install a session after sign-out. Cleanup drains that exchange before removing its
session and reporting success. This is separate from coordinating the screen command.
The SDK storage adapter remains because the SDK invokes its session/verifier hooks itself;
it contains no separate encrypted-storage engine or write queue.

Regression tests cover early signed-in events followed by cancellation or actual Cubit
closure, duplicate callers, failed cleanup, atomic session/storage-error delivery, encrypted
key compatibility, delayed writes, session restoration, and offline cleanup.

## Service responsibility audit (2026-11-30)

The current command path is Page -> AuthCubit -> AuthInteractor -> AuthRepository ->
AuthService. The Interactor delegates commands. The command Repository combines browser
launch and SDK confirmation into a final Future and coordinates cancellation. Account
reads use the separate AuthSessionSource/Repository/Interactor path. Historical review
replies describing attempt ownership in Interactor refer to the older implementation.

The remaining SupabaseAuthService fields have these transport/lifecycle responsibilities:

| Mechanism | Reason it remains |
|---|---|
| SDK instance and configuration | Initialize and call the configured project without exposing SDK details to the page |
| SDK and app-link subscriptions | Receive token/session updates and browser callbacks, and detach them during disposal |
| Session notification queue | Wait for SDK-triggered secure writes before reporting their outcome |
| Callback queue and acceptance flag | Drain an already-started PKCE exchange and reject later callbacks during cancellation |
| Shared sign-out Future | Concurrent cleanup callers wait for the same SDK cleanup |
| Initialization Future and disposed flag | Avoid repeated SDK initialization and repeated disposal |

AuthSessionStore owns the observable account state. SecureStorageImpl owns ordered writes
and sanitized persistence failures; SupabaseStorageAdapter only maps SDK storage methods.
No UI states, navigation, per-screen attempt objects or generic storage write queues remain
inside SupabaseAuthService. Removing callback draining would reintroduce the late-session
regression covered by the SDK tests. Further extraction solely to shorten the file would
add indirection without eliminating that required protocol.
