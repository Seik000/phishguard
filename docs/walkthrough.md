# Walkthrough: how to defend this code line by line

Read this once before the demo, then open the files in this order. If you can
explain these seven things, you can answer anything the examiner asks.

## 1. The shape of the app (`lib/main.dart`, `lib/app.dart`)

`main()` does four things: initialises Firebase, turns on Firestore offline
persistence, registers the background push handler, and starts the app. If
Firebase cannot start (no `google-services.json`), it shows a setup screen
instead of crashing, which is the first thing anyone cloning the repo would hit.

`app.dart` puts three providers above `MaterialApp` and then a gate:

```
AuthStatus.unknown  -> splash
AuthStatus.signedOut -> AuthScreen
AuthStatus.signedIn  -> QueueScreen
```

That is the whole navigation model at the top level. Everything else is
`Navigator.push`.

## 2. Why services and providers are separate

Widgets never import Firebase, `dio`, ML Kit or Jitsi. They read a provider and
call methods on it. Providers hold state and call services. Services are the only
code that knows about an external system.

The payoff is testability: `test/rdap_service_test.dart` swaps Dio's transport for
a fake and tests the timeout, 404 and offline paths without a network, and
`test/widgets_test.dart` tests the UI without Firebase.

## 3. The interesting service: `lib/services/rdap_service.dart`

Read it in this order:

1. `lookup()` normalises the host, asks `_bootstrap()` for the registry that owns
   the TLD, builds `{base}/domain/{host}`, and parses the answer.
2. `_bootstrap()` fetches `https://data.iana.org/rdap/dns.json` once, builds a
   map from TLD to registry base URL, and keeps it. The test asserts the second
   lookup does not fetch it again.
3. `_mapDioError()` turns transport failures into five typed failures:
   `unsupportedTld`, `notFound`, `timeout`, `network`, `badResponse`.
4. `RdapOutcome` is either an intel object or an error, so `lookupAll()` can
   return five domains where two failed and three succeeded.

If asked "why not just catch everything and show an error": because the app has
to tell an analyst *which* thing went wrong. "No public registry for this TLD" is
a finding. "The registry timed out" is a retry.

## 4. The parser: `DomainIntel.fromRdap`

RDAP gives dates in `events[]` with an `eventAction` of `registration` or
`expiration`, and the registrar inside `entities[]` where `roles` contains
`registrar`, with the name in the vCard array under the `fn` property. The
parser walks both, tolerates a missing registrar, and accepts `status` as either a
string or a list, because RFC 9083 allows both and real registries do both.

## 5. The scoring engine: `lib/utils/risk_scorer.dart`

One pure function, no I/O, no clock beyond `DomainIntel.ageDays`. It takes the
text, the indicators and the registry evidence, and returns a score, a verdict
and one sentence per rule. The weights are constants at the top of the file.

The line to memorise: *the score is a rule set, not a model, because a verdict an
analyst cannot explain is not usable in a ticket.*

If asked about the combination rule: a young domain alone is weak (new
businesses exist) and credential wording alone is weak (real banks write it). A
domain under 90 days old asking for a credential is the shape that matters, so it
gets its own 10 points.

## 6. Extraction: `lib/utils/indicator_extractor.dart`

Order matters: re-arm defanged text, then e-mails (recording their spans), then
URLs, then bare domains with claimed spans skipped, then drop file extensions.
That ordering is why `alerts@bank.example.com` produces one e-mail and not an
extra domain, and why `invoice.pdf` produces nothing.

## 7. The rules (`firestore.rules`, `storage.rules`)

Say this: a case is readable only when `resource.data.ownerId == request.auth.uid`.
Creation is bounded field by field (score 0-100, verdict in a fixed set, title
length). Update can only touch `commentCount`, `lastCommentBy`, `lastCommentAt`,
`updatedAt`, so a filed verdict cannot be rewritten. Comments require the parent
case to be yours and cannot be edited or deleted. Storage is
`screenshots/<uid>/...`, under 5 MB, images only. Everything else is denied.

## How to run it on your machine

```bash
flutter pub get
flutter analyze          # expect no errors
flutter test             # expect 46 passing
flutter build apk --release
```

To run it with a working backend you need `android/app/google-services.json` from
the Firebase project (I will hand you the file; it is gitignored on purpose).

## The questions you will probably get

1. **"Show me the API call."** Open `rdap_service.dart`, `lookup()`, and point at
   the two requests: bootstrap, then the registry.
2. **"What happens with no internet?"** The queue still opens from the Firestore
   cache and the banner appears; a new analysis fails at the registry step with a
   typed `network` failure and a retry button.
3. **"Where is the state management?"** `lib/providers/`. Three
   `ChangeNotifier`s; `context.watch` in widgets, `context.read` in callbacks.
4. **"Why Provider and not Bloc?"** Fewer moving parts for four screens, and the
   examiner can follow one class per concern.
5. **"How do you stop a reporter reading someone else's case?"** Show the two
   clauses in `firestore.rules`: `allow read: if isAnalyst() || (isKnownUser() &&
   ownedByCaller())`, and the role coming from `get()`, not from the request.
6. **"Is anything secret in the repo?"** No. Show `.gitignore`, then show that
   `google-services.json` is absent and the CI workflow restores it from a secret.
