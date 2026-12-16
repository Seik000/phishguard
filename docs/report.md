# PhishGuard - Technical Project Report

Course project: multi-screen Flutter application with Firebase and a live
external API. Author: Sayed Wahby. Repository: `Seik000/phishguard`, live at
https://seik000.github.io/phishguard/.

---

## 1. What was built

PhishGuard is a phishing triage tool for a security analyst. The analyst
photographs a suspicious message, the application reads the text on the device,
extracts the observables, checks every domain against the public registration
registry, scores the message and files a case with the evidence attached. Cases
are shared through Firestore in real time, evidence lives in Cloud Storage, and
each case carries a comment thread and a video call.

### 1.1 Implemented features

| Requirement | Implementation |
| --- | --- |
| Multi-screen UI with navigation and animation | Four screens: sign-in, queue, new case, case detail. Shared-element-free but animated: `FadeTransition` on the auth form, `AnimatedSize` when the sign-up fields appear, `AnimatedSwitcher` in every async state, `TweenAnimationBuilder` for the risk score. |
| Modular folder structure | `lib/models`, `lib/services`, `lib/screens`, `lib/widgets`, plus `lib/providers`, `lib/theme`, `lib/utils`. |
| Firebase Authentication | E-mail/password sign-up and sign-in, display name stored on the user, error codes translated, session restored on relaunch by `authStateChanges`. |
| Cloud Firestore | `cases/{caseId}` documents and a `comments` subcollection, consumed as live streams, with offline persistence enabled. |
| Firebase Storage | Screenshots at `screenshots/<uid>/<caseId>.jpg`, 5 MB ceiling, image content types only. |
| Live external API | RDAP over Dio: IANA bootstrap, then the registry that owns the TLD. Typed models, typed failures. |
| Typed models with `fromJson` | `DomainIntel.fromRdap`, `CaseFile.fromMap`, `CaseComment.fromMap`, `Indicator.fromMap`. |
| Loading / empty / timeout / offline + retry | `AsyncStateView` for the queue, per-domain retry on the case screen, offline banner driven by Firestore's cache flag. |
| State management | `provider`, three `ChangeNotifier`s, no business logic in widgets. |
| Responsive layout | `LayoutBuilder` with width-dependent padding and constrained content; a widget test renders at 320 dp and asserts no overflow. |
| README and .gitignore | Both present. `google-services.json`, keystores, `build/` and `.dart_tool/` are excluded. No key literal exists in the source. |
| APK | Built by the included GitHub Actions workflow; the artifact is attached to the repository's Actions run. |

### 1.2 Bonus features

1. **Real-time chat** - the per-case comment thread, streamed from Firestore;
   comments are append-only by rule.
2. **Video calling** - Jitsi Meet through the native Flutter SDK, one room per
   case derived from the case id.
3. **Advanced Firebase** - FCM token registration per user, strict Firestore and
   Storage rules, offline persistence. Cloud Functions were deliberately not
   used: they require the Blaze billing plan, and this project does not put a
   card on the account.
4. **On-device ML** - ML Kit text recognition reads the screenshot on the phone.
5. **Original hard feature** - the scoring engine, documented in section 5.

---

## 2. Application flow and navigation

```
        +------------------+
        |   AuthScreen     |  sign in / sign up
        +---------+--------+
                  | authStateChanges emits a user
                  v
        +------------------+        +-------------------+
        |   QueueScreen    | -----> |  NewCaseScreen    |
        | live case list   |        | camera, OCR,      |
        +---------+--------+        | analysis, file    |
                  |                 +---------+---------+
                  | tap a case                | case filed
                  v                           |
        +------------------+ <----------------+
        | CaseDetailScreen |
        | evidence, thread,|
        | video call       |
        +------------------+
```

`AuthProvider` is the gate: `AuthStatus.unknown` shows a splash, `signedOut`
shows the auth screen, `signedIn` shows the queue. Navigation after that is
imperative (`Navigator.push`), and the queue is refreshed by the same provider
when the new-case screen returns a filed case.

---

## 3. Architecture and folder structure

Three layers, one direction of dependency:

```
widgets / screens      know about providers and models only
        |
providers              hold UI state, call services, expose ChangeNotifier
        |
services               the only code that touches Firebase, HTTP, ML Kit, Jitsi
        |
models                 pure Dart data classes, no Flutter, no Firebase
```

Why this shape: the widgets stay testable and readable, the services stay
replaceable (the RDAP tests inject a fake transport, the widget tests never touch
Firebase), and the models stay unit-testable without a device.

| File | Responsibility |
| --- | --- |
| `main.dart` | Firebase start-up, Firestore persistence settings, FCM background handler, and a readable error screen when `google-services.json` is missing. |
| `app.dart` | Providers and the auth gate. |
| `services/auth_service.dart` | Sign-in, sign-up, sign-out, error translation. |
| `services/case_repository.dart` | Case and comment reads/writes, timestamp conversion, cache flag. |
| `services/rdap_service.dart` | Bootstrap cache, per-domain lookup, typed failures, batch lookup. |
| `services/storage_service.dart` | Screenshot upload with a size check. |
| `services/ocr_service.dart` | ML Kit text recognition. |
| `services/meeting_service.dart` | Jitsi room name and join. |
| `services/notification_service.dart` | FCM permission, token, token refresh, foreground stream. |
| `providers/auth_provider.dart` | Session state and auth actions. |
| `providers/cases_provider.dart` | Queue stream, offline flag, retry. |
| `providers/scan_provider.dart` | Capture, OCR, extraction, lookups, verdict, save. |
| `utils/indicator_extractor.dart` | Defang reversal, URL/e-mail/domain extraction, dedupe. |
| `utils/risk_scorer.dart` | The scoring engine. |

---

## 4. Key logic explained

### 4.1 Indicator extraction

The message text is first *re-armed*: `hxxp` becomes `http` and `[.]`, `(.)` and
`[dot]` become `.`. Hostile messages are usually pasted defanged, and a matcher
that only understands live links would miss them. E-mail addresses are matched
first and their spans recorded, then URLs, then bare domains with any span
already claimed skipped, so `alerts@bank.example.com` yields one e-mail and no
duplicate domain. File names such as `invoice.pdf` are filtered by extension so
they are not reported as domains.

### 4.2 Registry lookup (RDAP)

```
lookup(domain)
  -> bootstrap()            GET https://data.iana.org/rdap/dns.json  (cached)
       builds { tld -> registry base url }
  -> base = bootstrap[tld]  absent => RdapFailure.unsupportedTld
  -> GET {base}/domain/{domain}  Accept: application/rdap+json
  -> DomainIntel.fromRdap() events[registration|expiration], entities[registrar]
```

Every branch is typed: `unsupportedTld`, `notFound`, `timeout`, `network`,
`badResponse`. `RdapOutcome` carries either an `intel` or an error, so one bad
domain in a batch of five does not sink the other four, and each failing row gets
its own retry button.

### 4.3 Filing a case

`ScanProvider.save()` uploads the screenshot (if any) with a deterministic path,
builds a `CaseFile`, and lets the repository write it with server timestamps and
a meeting room derived from the new document id. The queue picks the case up from
the same stream the analyst is already watching, so there is no refresh call.

### 4.4 Comments and counters

A comment is a subcollection document plus a transaction-free counter update
(`FieldValue.increment(1)`) on the parent, which the rules restrict to the four
bookkeeping fields. Comments cannot be edited or deleted by rule, which makes the
thread an audit trail rather than a chat.

---

## 5. The scoring engine

`RiskScorer.assess()` returns a score, a verdict and a list of sentences, one per
rule that fired. Weights:

| Signal | Points |
| --- | --- |
| Domain registered < 30 days ago | 35 |
| 30-90 days | 22 |
| 90-365 days | 12 |
| No registration date published | 8 |
| Registration date in the future | 20 |
| Registry status `client hold` | 10 |
| Bare IP literal host | 18 |
| Punycode (`xn--`) host | 15 |
| Known link shortener | 15 |
| Defanged indicator | 6 |
| Credential-pressure phrase | 8 each, cap 24 |
| Young domain **and** credential wording | 10 |

Verdict thresholds: `>= 60` malicious, `>= 30` suspicious, otherwise benign; a
message with no indicators is `unknown` rather than benign.

Design choice: a rule set, not a classifier. A verdict has to survive a
conversation with the person who received the message, and "the model said 0.87"
does not. Every point is attributable, the weights are in one file, and the
interface (`assess`) leaves room for a learned model later.

---

## 6. Security

- No key material in the repository. `google-services.json` is gitignored; CI
  restores it from a secret.
- Two roles on `users/{uid}`: `user` (reporter, the sign-up default) and
  `analyst`. The rules read the role with `get()` on that document, so a client
  cannot assert its own, and the only role a client may write is `user`, once,
  at profile creation.
- Firestore rules: a case is readable by an analyst, or by the reporter who owns
  it. Creation requires the caller's own uid as `ownerId` and bounds every field
  (title length, score range, verdict in an allowed set, indicator and intel
  counts, status in an allowed set). Update is analyst-only and limited to
  status, assignee and the comment counters, with verdict, score, indicators and
  the original message compared explicitly so nobody can rewrite evidence.
  Delete is limited to the reporter's own case. Comments can be created by an
  analyst on any case, or by the reporter on their own case; `authorId` is forced
  to the caller's uid and nothing in the thread can be edited or deleted.
- Storage rules: `screenshots/{uid}/...` readable and writable only by that uid,
  under 5 MB, `image/*` only; every other path denied.
- The default catch-all rule denies everything not named above.

---

## 7. Testing results

`flutter analyze`: no issues found, exit code 0.
`flutter test`: 46 tests, all passing.

| Area | Cases |
| --- | --- |
| Indicator extraction | plain URL, defanged link re-armed and flagged, e-mail not duplicated as a domain, file names ignored, duplicate suppression, trailing punctuation trimmed, bare domain without a scheme |
| Scoring engine | fresh domain with pressure wording is malicious, old domain with neutral text is benign, shortener adds weight, bare IP flagged, punycode flagged, empty message is unknown, score capped at 100 |
| RDAP service | parses a real registry payload, bootstrap fetched once and reused, 404 to notFound, receive timeout to timeout, connection error to network, unlisted TLD to unsupportedTld, IP literal rejected without a request, mixed batch keeps successes and failures apart |
| Models | map round trip, missing fields defaulted, unknown verdict tolerated, epoch-millis timestamps, screenshot flag |
| Widgets | error state calls retry, empty state text, loading spinner, case card content, risk meter animation, verdict badge for every verdict, 320 dp layout without overflow |

Error and offline cases are covered at the service boundary (typed failures and
retries) and at the widget boundary (error state with retry, offline banner). The
live offline path was exercised on the device by enabling aeroplane mode: the
queue renders from cache and the banner appears.

---

## 7.1 A note on Cloud Storage

Cloud Storage for Firebase now requires the Blaze billing plan on a new
project; the console will not create a bucket on the free plan. Rather than put a
card on the account, the app keeps the full Storage implementation and adds a
documented fallback: when no bucket exists, the screenshot is stored as a capped
base64 JPEG on the case document, and the case screen renders it the same way.
Enabling Blaze switches the upload path on with no other change.

## 8. Limitations, stated plainly

- Cloud Functions are not used, so push notifications are sent from the Firebase
  console for the demo.
- Cloud Storage is billing-gated on new projects; the inline fallback is
  described in 7.1.
- The Jitsi room is derived from the case id and is not token-protected; fine for
  a demo, not for production.
- RDAP has no entry for a few TLDs and some registries are slow; both are handled
  as first-class states rather than hidden.
- The scoring weights are a starting point and should be tuned against a labelled
  sample before anyone relies on them.
- Roles are a two-value model with no admin UI: promotion to analyst is a
  console edit, and there is no audit trail of who changed a status or claimed a
  case beyond the last-updated timestamp.
- A reporter can read their own case, so a hostile reporter can read the verdict
  their own message produced; they cannot edit it, and they cannot see anyone
  else's.

## 9. Build notes

- Flutter 3.50.3 / Dart 3.14.3, `provider` 6.1.6, `firebase_core` 5.3.0,
  `cloud_firestore` 7.3.0, `firebase_auth` 7.2.0, `firebase_storage` 14.2.0,
  `firebase_messaging` 17.2.0, `dio` 5.11.1, `google_mlkit_text_recognition`
  1.0.3, `jitsi_meet_flutter_sdk` 13.4.1.
- `flutter analyze` reports **no issues** and exits 0. This Flutter version
  deprecates `package:flutter/material.dart`, so the app imports
  `package:material_ui/material_ui.dart` and declares `material_ui` as a
  dependency; every other analyzer finding was cleared rather than suppressed.

## 10. Three failures worth reporting

The three problems below are the ones I would put in front of a marker, because
each of them looked like something else on the surface, and each of them changed
how the app reports a failure rather than only how it works.

**A refused read that rendered as an empty queue.** With the role model in place,
a reporter's queue went blank: no error, no cases, nothing to explain it. The
read was being refused by the security rules, and the widget that consumed the
snapshot had no case for "refused", so the refusal became an empty list. That is
the worst outcome available to a triage tool, because an empty queue is a normal
state and the user has no reason to doubt it. The fix was to stop letting the
stream swallow its own errors: the provider now keeps an error state with the
Firestore code in it, the queue renders that message instead of a blank list,
and the app prints the real error to the console so a developer sees the same
thing the user does. The same class of bug then showed up at sign-up. A fresh
account landed on "Your account is not allowed to read these cases" even though
the account was fine, and pressing Retry immediately worked. The profile document
is written at sign-up and the first queue read can reach the rules a moment
before that document is visible to them, so the read is refused for a real
reason and the app believed it. I captured the console while signing up a new
account, and this is what the app printed, verbatim:

    PhishGuard queue stream refused (attempt 1 of 3), retrying in 400ms:
    [cloud_firestore/permission-denied] Missing or insufficient permissions.
    PhishGuard queue stream refused (attempt 2 of 3), retrying in 1200ms:
    [cloud_firestore/permission-denied] Missing or insufficient permissions.

Both read paths now climb one short ladder, 400ms, 1.2s and 2.5s, and log every
refusal with its attempt number before the app will show that refusal to a user.

**A query that silently ran as the wrong one.** The analyst view was meant to
show every case; it showed none. The role resolved a moment after the screen was
built, and the subscription had already been created from `didChangeDependencies`,
which does not run again when the role arrives. So the analyst was subscribed to
the reporter query, `ownerId == uid`, which correctly returned nothing, and the
screen looked broken rather than wrong. The fix has two halves: the queue now
reconciles its subscription on every frame and re-subscribes when the uid or the
role changes, and the app bar states which query is running, "my cases" or "all
cases". The second half is the one I would defend in a viva: a queue that says
which query it ran turns the next bug of this kind from an afternoon into a
glance. It also taught me why the rules had to be two separate `allow read`
statements. A list query is allowed only if one single statement can prove it for
every result, so mixing a `get()`-based role check with an ownership check inside
one `||` makes the whole query unprovable, and Firestore drops every document
instead of raising an error. The two statements are there so the analyst clause
can stand on its own.

**An error that lied about a saved comment.** An analyst posted a note on a case
filed before the workflow fields existed and got "Comment failed:
[cloud_firestore/permission-denied] Missing or insufficient permissions." The
comment had in fact been saved. `addComment` writes the comment document and then
increments the counters on the case, and the case update was the part the rules
refused. The obvious reaction, pressing send again, posts the same note twice,
which is exactly what I did before I checked Firestore and found both copies. The
comment is the record and the counters are bookkeeping, so the counter write now
runs in its own `try`/`catch` and logs its failure instead of failing the comment.
The lesson is narrower than "handle errors": a write that reports failure for an
operation that succeeded is worse than a write that reports nothing, because it
turns a correct result into a user action that creates a second, wrong one.
