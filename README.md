# PhishGuard

A phishing triage app with two roles. A reporter photographs a suspicious
message, the phone reads the text on the device, PhishGuard pulls every link and
address out of it, checks each domain against the public domain registry, scores
the message and files a case with the evidence attached. An analyst sees the
whole queue, comments on any case, claims it, moves its status and opens the
war-room video call. Cases live in Firestore, screenshots in Cloud Storage.

Built as the course project for the Flutter + Firebase assignment.

### Roles

Two roles, stored on `users/{uid}`:

| role | who | can do |
| --- | --- | --- |
| `user` | a reporter, the default at sign-up | file a case, read and comment on their own cases |
| `analyst` | triage | read every case, comment on any case, claim it, change its status, open the call |

The role is read by the security rules with `get()`, so a client cannot assert
its own. A client may only ever create its own profile as `user`; promotion to
analyst is a console action. To seed an analyst, open the profile document in
the Firestore console and set `role` to `analyst`.

### Firestore index

The reporter's queue query filters on `ownerId` and orders by `createdAt`, which
Firestore will not serve without a composite index. The analyst's query has no
filter. Create the index once per project:

```
firebase firestore:indexes        # or paste firestore.indexes.json in the console
```

The definition is in `firestore.indexes.json`. Without it the queue fails with
`failed-precondition` and shows the error state with a Retry button.

## Web build

The same codebase builds for the browser:

```
flutter build web --release --base-href /phishguard/ \
  --dart-define=FIREBASE_WEB_API_KEY=... \
  --dart-define=FIREBASE_WEB_APP_ID=... \
  --dart-define=FIREBASE_WEB_MESSAGING_SENDER_ID=... \
  --dart-define=FIREBASE_WEB_PROJECT_ID=... \
  --dart-define=FIREBASE_WEB_AUTH_DOMAIN=... \
  --dart-define=FIREBASE_WEB_STORAGE_BUCKET=...
```

Text recognition (ML Kit) has no browser implementation, so on the web the
photo buttons are replaced by the paste box: paste the message and press
Analyse indicators. The video call opens the same Jitsi room in a new tab.

A Firebase web config is not a secret: it identifies the project and ships
inside the JavaScript of every Firebase web app, by design. What protects the
project is the Firestore rules and the Auth authorised-domain list, not the key.
The key is still never committed as source - it is injected at build time with
`--dart-define` - and the deployed bundle in the `gh-pages` branch is the only
place it appears.

## What it does, screen by screen

| Screen | What happens |
| --- | --- |
| **Sign in / sign up** | Firebase Authentication with e-mail and password. Animated switch between the two forms, field validation, Firebase error codes translated into plain English. |
| **Queue** | Live Firestore stream, newest first: every case for an analyst, only their own for a reporter. Loading, empty, error-with-retry and an offline banner driven by Firestore's own cache flag. |
| **New case** | Camera or gallery screenshot, on-device OCR (ML Kit), editable message text, indicator extraction, RDAP lookups per domain, verdict with a per-rule breakdown, then file the case. |
| **Case detail** | Risk meter, every scoring reason, the screenshot from Cloud Storage, indicators, registry evidence, the message as received, a real-time comment thread, and a per-case Jitsi video call. |

## How the requirements are met

- **Multi-screen UI, modular code**: four screens, `lib/models`, `lib/services`,
  `lib/screens`, `lib/widgets`, plus `lib/providers`, `lib/theme`, `lib/utils`.
  Navigation with `MaterialPageRoute`; animation via `AnimatedSwitcher`,
  `AnimatedSize`, `TweenAnimationBuilder` and `FadeTransition`.
- **Firebase Auth**: `AuthService` wraps `FirebaseAuth`; the UI never imports
  Firebase.
- **Cloud Firestore**: `cases/{caseId}` with a `comments` subcollection, live
  streams, offline persistence enabled at start-up, and security rules in
  `firestore.rules`.
- **Firebase Storage**: screenshots at `screenshots/<uid>/<caseId>.jpg`, rules in
  `storage.rules`.
- **Live external API**: RDAP, the registry protocol that replaced WHOIS. The app
  fetches the IANA bootstrap file once, finds the registry that owns the domain's
  TLD, then asks that registry for the domain object. Parsed into typed models
  (`DomainIntel.fromRdap`) and every failure is typed: unsupported TLD, no record,
  timeout, network, unreadable answer. Each has its own message and a retry.
- **State management**: `provider` with four `ChangeNotifier`s (`AuthProvider`,
  `CasesProvider`, `ScanProvider`) and no business logic in the widgets.
- **Responsive layout**: `LayoutBuilder` plus constrained content widths; a widget
  test lays a card out at 320 dp to prove it does not overflow.

### Bonus items

- **Real-time chat**: the per-case comment thread, streamed from Firestore.
- **Advanced Firebase**: FCM push tokens stored per user, strict security rules
  for both Firestore and Storage, and offline persistence.
- **On-device ML**: ML Kit text recognition reads the screenshot on the phone; the
  image is only uploaded as evidence, never for recognition.
- **Video calling**: Jitsi Meet, one room per case, via the native Jitsi Flutter
  SDK.
- **The hard original part**: the scoring engine. It is a small, fully explained
  rule set, not a model, and every point on screen names the rule that produced
  it.

## The scoring engine

`lib/utils/risk_scorer.dart`. Each rule adds a fixed weight and writes a sentence:

| Signal | Weight |
| --- | --- |
| Domain registered under 30 days ago | +35 |
| Registered 30-90 days ago | +22 |
| Registered 90-365 days ago | +12 |
| Registry publishes no registration date | +8 |
| Registration date in the future | +20 |
| Registry status is `client hold` | +10 |
| Bare IP address instead of a host name | +18 |
| Punycode (`xn--`) host, a homograph risk | +15 |
| Known link shortener | +15 |
| Indicator pasted defanged (`hxxp`, `[.]`) | +6 |
| Credential-pressure wording, per phrase | +8, capped at +24 |
| Young domain **and** credential wording together | +10 |

Verdict: 60 and above is **Malicious**, 30-59 is **Suspicious**, below 30 is
**Likely benign**, and a message with no indicators at all is **Not analysed**
rather than benign, because there is nothing to judge.

The combination rule exists because either signal alone is weak: plenty of
legitimate businesses have new domains, and plenty of marketing e-mail says
"verify your account". A domain too young to have a reputation, in a message
asking for a credential, is the shape that matters.

## Project layout

```
lib/
  main.dart              Firebase start-up, offline persistence, FCM handler
  app.dart               providers and the auth gate
  models/                CaseFile, CaseComment, DomainIntel, Indicator
  services/              Auth, CaseRepository, Storage, Rdap, Ocr, Meeting, Notifications
  providers/             AuthProvider, CasesProvider, ScanProvider
  screens/               auth, queue, new case, case detail
  widgets/               case card, verdict badge, risk meter, async states, banners
  utils/                 indicator extraction, risk scoring, relative time
  theme/                 one dark palette
test/                    41 unit and widget tests
firestore.rules          case and comment access rules
storage.rules            screenshot access rules
.github/workflows/       analyze, test, build the APK
docs/                    technical report and the demo script
```

## Data model

```
cases/{caseId}
  ownerId, title, rawText, verdict, riskScore, riskReasons[]
  indicators[]   { type, value, wasDefanged }
  intel[]        { domain, registrar, registeredAt, expiresAt, statuses[] }
  screenshotPath, screenshotUrl, meetingRoom
  createdAt, updatedAt, commentCount, lastCommentBy, lastCommentAt

cases/{caseId}/comments/{commentId}
  authorId, authorName, text, createdAt

users/{uid}
  fcmTokens[], displayName, email, updatedAt
```

## Setup

The Firebase config file is deliberately **not** in this repository.

1. Create a Firebase project at <https://console.firebase.google.com>.
2. Add an Android app with the package name `com.sayedwahby.phishguard`.
3. Download `google-services.json` and put it at `android/app/google-services.json`.
4. In the console, enable **Authentication > Email/Password**, **Firestore** and
   **Storage**.
5. Paste `firestore.rules` and `storage.rules` into their Rules tabs and publish.
6. Build:

```bash
flutter pub get
flutter test
flutter build apk --release
```

The APK lands in `build/app/outputs/flutter-apk/app-release.apk`.

For CI, store the file as a base64 secret named `GOOGLE_SERVICES_JSON`; the
workflow restores it at build time. Nothing secret is committed, and there is no
API key anywhere in the source.

## Tests

```bash
flutter analyze   # no errors, no warnings
flutter test      # 41 tests
```

What they cover: indicator extraction (defanged links, e-mail versus domain,
file-name false positives, deduplication, punctuation), the scoring engine
(young domain, old domain, shortener, IP literal, punycode, empty message,
score ceiling), the RDAP service against a fake transport (parse, bootstrap
caching, 404, timeout, connection error, unsupported TLD, mixed batch),
model round-trips and tolerance of missing fields, and the widget states
(loading, empty, error with retry, narrow-screen layout).

## Known limits, stated plainly

- **Cloud Storage needs the Blaze plan on a new Firebase project.** The console
  refuses to create a bucket on the free plan ("Storage requires a billing
  account (Blaze)"). This project does not put a card on the account, so the app
  keeps the full Cloud Storage path (`StorageService`, `storage.rules`, a
  `screenshots/<uid>/<caseId>.jpg` layout) and falls back to a capped base64
  image on the case document when the bucket is missing. Flip
  `StorageUnavailable` off by enabling Blaze and the same code uploads to the
  bucket with no other change.

- **Push notifications** are demonstrated by sending a message from the Firebase
  console's Cloud Messaging composer. Cloud Functions would need the Blaze plan
  and a card on the project, which this project does not use.
- **Video calls** need network and a Jitsi server; the room name is derived from
  the case id, so anyone with the same case id joins the same room. That is fine
  for a demo and wrong for production, where the room needs a token.
- **RDAP** covers most TLDs but not all, and a few registries answer slowly. Both
  are handled as first-class states rather than errors to hide.
- The scoring engine is a starting point, not a verdict: it exists to be argued
  with, which is why every reason is on screen.
