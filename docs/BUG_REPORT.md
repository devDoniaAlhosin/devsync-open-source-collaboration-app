# DevSync bug / issue log

Session notes for later formal bug reports.  
Updated: 27 Nov 2026

| Status | Meaning |
|---|---|
| **Open** | Still happens / not fixed in code |
| **Fixed** | Fix landed in repo (may need redeploy / hot restart / Console step) |
| **Won’t fix / Expected** | By design or environment, not an app defect |
| **Partial** | Improved; leftover gap remains |

---

## BUG-001 — Duplicate GitHub profile on two DevSync accounts

| | |
|---|---|
| **Status** | **Fixed** |
| **Severity** | High |
| **Area** | Profile / Auth identity |
| **Description** | Signing in with **GitHub** and separately with **Google** creates two Firebase UIDs. Both could Connect the same public GitHub username (`devDoniaAlhosin`). App treated them as two users with the same GitHub stats. |
| **Repro** | 1) Sign in with GitHub → connect username. 2) Sign out. 3) Sign in with Google. 4) Connect the same GitHub username → succeeds. |
| **Expected** | One GitHub login maps to at most one DevSync user. Second account should be blocked with a clear error. |
| **Fix** | `githubClaims/{loginLower}` reservation (source of truth). Scan/save reject with: *“This GitHub account is already connected to another DevSync user”*. Loading a profile that already has GitHub backfills the claim. Claim docs deleted on account wipe. Firestore rules added for `githubClaims`. |
| **Follow-up** | Deploy updated `firestore.rules`. Open the **original** account once so its claim is backfilled before testing the second account. Existing duplicate UIDs may need manual cleanup. Prefer **linking** Google + GitHub on one account. |

---

## BUG-002 — Heatmap “0 active days” after Connect GitHub (Google session)

| | |
|---|---|
| **Status** | **Fixed** (improved) |
| **Severity** | Medium |
| **Area** | Profile Connect GitHub / Insights activity / Repos list |
| **Description** | After connecting GitHub, profile showed e.g. **66 repos / 181 commits** but **Repos** and **Commits** detail screens were empty, and heatmap showed **0 active days**. |
| **Cause** | Scan saved **counts** only. Repo **names** were never written to `topRepositories`. Day calendar needs GraphQL + OAuth; without a token, activity was `[]`. |
| **Fix** | Scan now saves top public repo names and builds a best-effort activity grid from public events when GraphQL isn’t available. Full GitHub contribution calendar still needs a GitHub OAuth token. |
| **Workaround** | Re-scan GitHub from Connect / Edit profile after updating the app. For the richest heatmap, sign in with GitHub on that account. |

---

## BUG-003 — “Profile 0% complete” always

| | |
|---|---|
| **Status** | **Fixed** |
| **Severity** | Low |
| **Area** | Profile UI |
| **Description** | Badge always showed **Profile 0% complete** even with GitHub connected, bio, and languages. |
| **Cause** | `Profile.completion` was never computed when loading/saving Firestore maps (always default `0`). |
| **Fix** | Derived getter `Profile.completionScore` (name / GitHub / bio / skills / languages) used on the profile screen. |

---

## BUG-004 — GitHub scan `401` (“GitHub request failed (401)”)

| | |
|---|---|
| **Status** | **Fixed** |
| **Severity** | High |
| **Area** | Connect GitHub |
| **Description** | Scan for a valid public username failed with **GitHub request failed (401)**. |
| **Cause** | Stale / invalid OAuth token in secure storage was sent as `Authorization: Bearer …`. GitHub returns 401 even on public endpoints. |
| **Fix** | On 401 with a non-empty token, clear `GithubTokenStore` and retry the request unauthenticated. |

---

## BUG-005 — Google Sign-In appears to do nothing

| | |
|---|---|
| **Status** | **Fixed** |
| **Severity** | High (when repro’d) |
| **Area** | Auth |
| **Description** | Tapping Google on login/register dismissed or failed with no error toast. |
| **Observed logs** | `CredManProvService: GetCredentialResponse error`; Firestore `Unable to resolve host firestore.googleapis.com`; device `Active default network: none`. |
| **Causes** | 1) Phone had **no working internet** (IMS-only / no default network). 2) Cancelled / CredMan failures map to `CancelledFailure`, which resets UI to idle **without a message**. 3) Missing Web client ID for ID tokens (mitigated). |
| **Fix in repo** | Default `AppOAuthConfig.googleServerClientId` from Firebase Web client; Google init uses it. Social Google/GitHub sign-in probes reachability first and returns `NetworkFailure` with a clear toast; mapper treats socket/timeout/interrupted Google errors as network (true cancel still silent). |
| **Run tip** | Optional override: `--dart-define=GOOGLE_SERVER_CLIENT_ID=…` |

---

## BUG-006 — App opens on Matches without showing sign-in

| | |
|---|---|
| **Status** | **Won’t fix / Expected** |
| **Severity** | N/A (confusion) |
| **Area** | AuthGate / session |
| **Description** | Cold start went straight to **Matches** (home shell tab 0). Felt like sign-in was skipped. |
| **Cause** | Firebase Auth **persists** the previous session. `AuthGate` → `AuthAuthenticated` → `HomeShellScreen(initialIndex: 0)` = Matches. |
| **Workaround** | Sign out in Settings, or `adb shell pm clear com.example.devsync_open_source_collaboration_app`. |

---

## BUG-007 — `flutter run` fails: Gradle built APK but tool can’t find it

| | |
|---|---|
| **Status** | **Won’t fix / Expected** (usage) |
| **Severity** | Medium for DX |
| **Area** | Android flavors |
| **Description** | `flutter run` without flavor: *Gradle build failed to produce an .apk file*. APKs exist under `free/debug` and `pro/debug`. |
| **Cause** | Product flavors `free` / `pro` are required; plain `assembleDebug` is not what Flutter looks for. |
| **Correct command** | `flutter run --flavor free --dart-define=FLAVOR=free` |

---

## BUG-008 — Disk full during Flutter compile

| | |
|---|---|
| **Status** | **Won’t fix / Environment** |
| **Severity** | Blocker when it happens |
| **Area** | Local machine |
| **Description** | `FileSystemException: … app.dill … There is not enough space on the disk (errno = 112)`. |
| **Cause** | C: drive ~full (~10 MB free). |
| **Mitigation** | Cleared Gradle/Pub/project build caches (~8 GB). Keep headroom on C: or move caches to D:. |

---

## BUG-009 — Firestore / matching offline while signed in

| | |
|---|---|
| **Status** | **Open** (device network) |
| **Severity** | High when offline |
| **Area** | Network |
| **Description** | Repeated `Unable to resolve host firestore.googleapis.com` while using the app. |
| **Cause** | Device DNS / no default internet route. |
| **Expected app behavior** | Clear offline banner / NetworkFailure toasts (partially present in some flows). |

---

## BUG-011 — Old ProjectsShell nav showed stub Profile (“Build your signal”)

| | |
|---|---|
| **Status** | **Fixed** |
| **Severity** | High (UX / navigation) |
| **Area** | Shell / routes |
| **Description** | Opening Profile/Projects/Discover via named routes landed on standalone `ProjectsShell` with an old 4-tab bar. “Profile” was a placeholder (“Build your signal”), not real `ProfileScreen`. Drawer/links from the real home shell were missing. |
| **Expected** | Always use `HomeShellScreen` (drawer + `DsBottomNav` + real Profile/Requests). |
| **Fix** | `/profile`, `/projects`, `/discover`, `/feed` → `HomeShellScreen`. Deleted `DevSyncBottomNav` and removed `showBottomNav` / stub panes from `ProjectsShell` (Discover/My projects pane only). |

---

## BUG-010 — Insights was GitHub-only (no app analytics)

| | |
|---|---|
| **Status** | **Fixed** |
| **Severity** | Medium (product / UX) |
| **Area** | Profile → Insights |
| **Description** | Insights showed only GitHub contribution stats. Users could not see requests sent/received, projects owned, or connections — and the page failed if GitHub was not connected. |
| **Expected** | One Insights screen with **DevSync activity** plus **GitHub** when linked. |
| **Fix** | Redesigned Insights: app stats from requests/projects; optional GitHub section + connect CTA; milestones cover both. |

---

## Summary table

| ID | Title | Status |
|---|---|---|
| BUG-001 | Two users connect same GitHub | **Fixed** |
| BUG-002 | Heatmap 0 active days without GitHub OAuth | **Fixed** (improved) |
| BUG-003 | Profile always 0% complete | **Fixed** |
| BUG-004 | GitHub scan 401 stale token | **Fixed** |
| BUG-005 | Google Sign-In silent fail | **Fixed** |
| BUG-006 | Starts on Matches when session exists | **Expected** |
| BUG-007 | `flutter run` needs `--flavor` | **Expected** |
| BUG-008 | Disk full compile failure | **Environment** |
| BUG-009 | Firestore host resolve failures | **Open** (network) |
| BUG-010 | Insights GitHub-only / no app analytics | **Fixed** |
| BUG-011 | Old ProjectsShell stub Profile / nav | **Fixed** |

---

## Notes for examiners / team

- Prefer **one** DevSync account; link Google + GitHub under the same Firebase UID when both providers are needed.
- After pulling BUG-001, deploy **Firestore rules** so `githubClaims` is enforceable.
- Rebuild/hot restart after profile completion, GitHub claim, and Insights redesign fixes.
