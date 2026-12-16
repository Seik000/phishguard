# Defence drill

Read the question, answer it out loud in your own words, then check the answer
underneath. The answers are short on purpose. If you can say the short version,
the long version takes care of itself.

## 1. Fifteen questions, most likely first

**1. What does PhishGuard do?**
The analyst pastes a suspicious message, or photographs it. The app pulls out
every link, address and domain, asks the public domain registry how old each
domain is, and gives the message a risk score with the reasons written out. Then
it files the case so the same evidence can be looked at again.

**2. Walk me through what happens when I press Analyse indicators.**
Three steps. The extractor re-arms defanged text like `hxxp` and `[.]` and pulls
out URLs, addresses and bare domains. Then RDAP: IANA's bootstrap file tells me
which registry owns the domain's ending, and I ask that registry for the
registration date and status. Then the scorer adds fixed points for each rule
that fires and caps the total at 100. Sixty is Malicious, thirty is Suspicious.

**3. Why does that sample message come out at 100?**
Six rules fired and I can name each one. The registry has no record of the
domain (+25). The name carries HBL but is not hbl.com (+20). `.top` is a
high-abuse ending (+10). Credential-pressure wording (+24, capped). A deadline
(+20, capped). And the combination rule, a domain with no history asking for a
credential (+10). That adds to 109 and the cap is 100. The number matters less
than the fact that every point has a sentence next to it.

**4. Why hand-written rules instead of a model or a paid threat feed?**
Because I have to defend the number. A model gives me a probability with nothing
to argue with, and a feed needs a key and a subscription. The rules live in one
file with a weight each, so an analyst can disagree with one rule instead of
with a black box. It also runs with no API key at all.

**5. Why Firestore instead of your own server?**
Because the part that needs a server is small and Firebase already does it:
sign-in, per-user documents, roles enforced in security rules, an offline cache
and live updates over a stream. With my own server I would have spent the time
on login, tokens and deployment instead of on triage. The trade-off is that
scoring runs on the client, so a modified client could score differently.

**6. What happens if the registry is down or slow?**
Each lookup has an 8 second connect and 12 second receive timeout, and a failure
is recorded per domain, not for the whole batch. The case still saves with the
message and the indicators, the registry panel says what went wrong, and there
is a Retry this domain button. A dead registry lowers the score, it never fakes
a verdict. The message differs for timeout, no connection, an ending with no
public registry, and a domain the registry has no record of.

**7. Why is the screenshot stored as base64 inside the document?**
Cloud Storage on a new Firebase project needs the Blaze plan, and I was not
going to put billing on a student project. So the app tries Storage first, and
when there is no bucket it writes a capped base64 JPEG, 600 KB, into the case
document, which stays under Firestore's 1 MB limit, and the case screen renders
it from memory. It is the fallback, not the design I would ship. With a bucket
it uploads the file and keeps only a path and a URL.

**8. How is the data protected?**
Two roles on a users document, read by the rules with get(), so a client cannot
claim a role it does not have. A case is readable by an analyst, or by the
reporter who owns it, and nobody else. A case can be updated only in the
workflow fields, status, assignee and the comment counters, and the verdict,
score, indicators and original message are compared explicitly on every update,
so evidence cannot be rewritten by anyone, including an analyst. Comments can be
created and never edited or deleted. Everything not named in the rules is
closed.

**9. How do you know the score is right?**
One test pins the sample bank SMS at Malicious with those exact reasons, so the
behaviour cannot drift without a red test. Others cover old domains staying
benign, shorteners, punycode and bare IP addresses. What I do not have is a
labelled corpus, so the weights are a starting point I set by hand, and the
report says that in writing.

**10. What do your tests actually cover?**
Forty-three tests. The extractor, the RDAP parser against a real registry
payload, every scoring rule, the model's Firestore round trip including absent
fields, and widget tests for the loading, empty and error states plus a narrow
phone layout. They do not touch the live registry, real sign-in or the camera,
so those are checked by hand on the device.

**11. How does it work with no connection?**
Firestore persistence is on, so the queue opens from the local cache and the
screen shows a banner saying the data is cached, with a retry. A new case needs
the registry, so with no connection you get the per-domain error instead of a
score. I tested the cached queue state; a full airplane-mode run is on the list.

**12. Why Provider rather than Bloc or Riverpod?**
Four screens and four small pieces of state, so ChangeNotifier with Provider is
the smallest thing that stays readable. Auth, the queue stream, the scan flow
and the theme each own their state and the screens listen. Bloc would have added
events and states without changing anything the app does.

**13. How does the photo path work?**
On Android the photo is read on the device by ML Kit, so the text never leaves
the phone, and it lands in the same text field the analyst can edit. The web
build has no on-device recogniser, so it hides the camera row and asks for
pasted text. Same screen, one platform check.

**14. Why a video call inside a case?**
Triage is a conversation: two analysts looking at the same message. The room
name comes from the case id, so both land in the same room with no server of
mine, no account and no key. Jitsi's native SDK is used because Android's WebView
does not give WebRTC camera access without extra native plumbing.

**15. What would you do next?**
Fit the weights against a labelled set instead of my own judgement, then add a
server-side path so scoring and validation do not run only on the client. After
that, an admin screen for roles and an audit trail of who worked which case,
because today promotion is a console edit.

## 2. Three places the honest answer is a known limitation

**1. The weights are my judgement.**
Say: "The weights are my judgement, not fitted against a labelled corpus. The
report says so, and the fix is a labelled set and a calibration pass, not a
different model."

**2. No backend, one analyst per case.**
Say: "Scoring runs in the app and a case belongs to one account, so there is no
shared reputation across users, and a modified client could score differently.
Fixing that means a backend, which I left out of scope on purpose."

**3. The web build and the APK have delivery limits.**
Say: "The web build cannot read photos and has no push, and the APK is
debug-signed and about 185 MB, so it is for sideloading, not the Play Store.
Both are written in the README rather than hidden."

If a fourth comes up: the base64 evidence cap. Say: "Without Cloud Storage the
evidence is a 600 KB inline copy, so a very large screenshot is dropped with a
note instead of saved. With a bucket that limit disappears."

## 3. The screens, one line each

- **Sign in / create account.** Gives the analyst an identity the database rules
  can check; nothing in the app is readable without it.
- **Queue.** The worklist, and it changes with the role: an analyst sees every
  case with who reported it, a reporter sees only their own submissions. Same
  screen, one query difference, enforced by the rules as well.
- **New case.** One place to bring the evidence in, photo on Android or pasted
  text on web, run the lookups and read the verdict with its reasons before
  filing.
- **Case detail.** The filed case as evidence: risk with reasons, indicators,
  the message as received, who reported it, and for an analyst the status
  control, the claim button and the war room thread with its video call.
- **Account sheet.** Who is signed in, and the sign-out that also demonstrates
  the rules.

## 4. Numbers worth remembering

Thresholds 60 and 30. Score capped at 100. Timeouts 8 s connect, 12 s receive.
Inline evidence cap 600 KB, screenshot upload cap 5 MB. Forty-three tests, four
screens, one scoring file.
