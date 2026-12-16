# Five-minute demo script

Timed for 5:00 in front of the class. Every number here is what the app actually
does; nothing needs to be staged except the two sample messages, which are in
`docs/samples/`.

## 0:00 - 0:40 The problem, in one sentence

"An analyst gets a forwarded suspicious message twenty times a day. The question
is always the same: is this link hostile, and can I prove it? PhishGuard answers
that in about thirty seconds and keeps the evidence."

Show the sign-in screen. Sign in with the demo account.

- Point at the animation: "the form swaps with an AnimatedSize and a fade, not a
  new page, so the user does not lose their place."
- Wrong password once: "Firebase returns `invalid-credential`, and I translate
  that into English rather than showing the code."

## 0:40 - 1:40 The queue

- The list is a live Firestore stream, newest first, and it says so when the data
  is cached.
- Turn on aeroplane mode: the offline banner appears and the queue still opens.
  "That is Firestore offline persistence, not a local copy I maintain."
- Turn the network back on and pull to refresh.

## 1:40 - 3:20 File a case

- Tap **New case**, then **Camera** on a screenshot of the fake bank SMS.
- "ML Kit read that text on the phone. The image never leaves the device for
  recognition; it is only uploaded afterwards as evidence."
- Point at the extraction: the URL, the address, the notes about the defanged
  link.
- Tap **Analyse indicators**.
- Walk the verdict: the score, the badge, then each reason line. Read one aloud:
  "registered 2 days ago, plus 35."
- Tap a domain that failed on purpose (use the `.zz` sample) to show the retry
  and its typed error.
- Tap **File this case**.

## 3:20 - 4:10 The case, the thread, the call

- The detail screen: risk meter animates to the score, the screenshot comes back
  from Storage, the registry evidence lists the registrar and the registration
  date.
- Add a comment. Open the same case in a second signed-in session (or the same
  account on the web) and show the comment arriving live.
- Tap the video icon: Jitsi opens the case room, named from the case id.

## 4:10 - 4:50 The architecture, in one breath

- "Four screens, `models`, `services`, `screens`, `widgets`. Widgets never talk to
  Firebase; three providers do, and the services are the only place that knows
  about Firestore, Storage or HTTP."
- "The RDAP lookup is two requests: the IANA bootstrap file, then the registry
  that owns the TLD. That is why the app knows the difference between a domain
  that does not exist and a TLD nobody publishes."
- "Rules are in the repo: a case is readable only by its owner, a comment only
  while the parent case is yours, a screenshot only under your own uid, 5 MB and
  images only."

## 4:50 - 5:00 Close

"The score is deliberately not a model. Every point is a sentence an analyst can
argue with, and the report explains each weight."

## Questions to expect

- **Why not a machine-learned classifier?** Because a verdict an analyst cannot
  explain is not usable in a ticket, and a small rule set is auditable. The
  weights are a starting point; the architecture leaves room for a model later
  behind the same `RiskScorer` interface.
- **What happens if the registry is down?** Typed failure, message, retry, and the
  case can still be filed with the rest of the evidence. `RdapFailure` has five
  cases and each is tested.
- **Why is the video call not in-app?** It is: the native Jitsi SDK opens inside
  the app. A WebView would not get camera and microphone from Android without
  extra native permission plumbing.
- **Is the API key in the repo?** No. `google-services.json` is gitignored and
  arrives as a CI secret. There is no key literal anywhere in the source.
