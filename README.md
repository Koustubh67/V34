# AVl-T Connect – Wall Paint Estimator (iOS)

Native SwiftUI app (iOS 17+, strict MVVM).
Visualize paint colors on a photo of your own wall, then get net area, coats, retail can
combinations and costs. No login: Firebase Anonymous Auth + Realtime Database with offline persistence.

> **Database:** uses **Firebase Realtime Database** instead of Firestore (the
> project was provisioned with RTDB). Same data tree: `users/{uid}/projects/{id}/rooms/{id}`.

## Run

```sh
xcodegen generate              # project.yml is the source of truth for "AVl-T Connect.xcodeproj"
open "AVl-T Connect.xcodeproj"  # scheme: "AVl-T Connect"
```

Requirements: Xcode 16.4+, iOS 17+. Firebase iOS SDK is pinned to 12.x (13.x needs Xcode 26).

Two configurations that differ only in `APP_BUNDLE_ID` (`project.yml`): **Debug** is the dev build (dev
bundle ID, dev Firebase app), **Release** the product build. Each has its own Firebase plist in
`Config/<Configuration>/GoogleService-Info.plist` (gitignored), copied into the app at build time; its
`BUNDLE_ID` must equal that configuration's `APP_BUNDLE_ID`. Signing is manual everywhere.

## Firebase

- `firebase/database.rules.json` – each anonymous user can read/write only `users/{uid}`;
  `appConfig` is read-only. Deploy: `firebase deploy --only database --project avl-t-connect`
- `firebase/appConfig.seed.json` – market-average price tiers per currency. Seed:
  `firebase database:set /appConfig firebase/appConfig.seed.json --project avl-t-connect`
  (the app falls back to the same presets bundled in `Catalogs.swift`).
- Anonymous sign-in must be enabled under Authentication → Sign-in method.

## Company page after the splash

Launch: **splash** (at least 3.5 s) → **company web page** with **Continue** (only when switched on) →
onboarding on a first run → the app. Code: `LaunchGateModel` (sequence and timing),
`FirebaseShowcaseLookup` (Firebase), `ShowcaseBrowserModel` + `ShowcaseView` (the page), `Models/Showcase.swift`
(address and link rules).

| Where | Key | Type | Meaning |
| --- | --- | --- | --- |
| Remote Config | `showcase` | Boolean | `true` shows the page, `false` hides it. Default `false`; set per country with **Country/Region** conditions |
| Realtime Database | `showcase/link` | String | The page, `https://…` only. Change it any time (e.g. if the site is down) — no app update |
| Realtime Database | `showcase/live` | Boolean, optional | `false` hides the page in every country, whatever Remote Config says |

Every launch fetches the latest values, so switching on or off applies the next time the app is opened
(offline, the last fetched values apply).

- Deploy the rules once so the app can read `/showcase`: `firebase deploy --only database --project avl-t-connect`.
- The page loads under the splash. If Firebase doesn't answer within 6 s, or the page can't load (offline, unknown
  host, 404/410, 5xx), the app just opens. A page still loading at 9 s shows with its own spinner.
- Links on the same site (and subdomains) stay in the page; tapped links to other sites, `mailto:`, `tel:` and
  other apps open outside. Back/Forward/Home, Reload/Stop, pull to refresh, Continue.
- Debug: `-showcaseLink https://…` shows that page without Firebase (add `-demo -showIntro` for no Firebase at
  all). Logs: Console.app, category `Showcase`. `-skipOnboarding` and `-demo` skip splash and page.

## Color advisor (AI suggestions)

The Colors tab has "Get color ideas". It calls a Cloudflare Worker (`worker/`) that holds the Gemini key as a secret,
so **no key is ever in the app**. Only the user's form answers are sent (never photos), authenticated with their
anonymous Firebase ID token. If the Worker is not deployed or unreachable, built-in offline ideas are shown.
Deploy:

```sh
cd worker && npm install && npx wrangler login
npx wrangler kv namespace create RATE_KV    # optional 30/day per-user limit: paste the id into wrangler.toml
npx wrangler secret put GEMINI_API_KEY      # prompted, not echoed; run again to rotate the key (no app update)
npx wrangler deploy
npm test                                    # offline checks; GEMINI_API_KEY=... npm test adds one live call
```

Put the printed `…workers.dev/suggest` URL in `AdvisorConfig.endpoint` (`Services/ColorAdvisor.swift`).

## Layout

```
AVl-T Connect/
  App/         AVlTConnectApp (Firebase bootstrap), AppDependencies (composition root)
  Models/      Pure Codable structs: Project, Room, Wall, Opening, WallVisualization, PaintEstimateResult
  Services/    PaintCalculatorEngine (area, coat advisor, can bin-packing), WallVisualizerService
               (CoreImage/Vision tap-to-paint), ProjectRepository (RTDB), AuthService, ProjectStore,
               ExportService (PDF), RoomScanService (RoomPlan/LiDAR), LocalImageStore
  ViewModels/  @MainActor @Observable view models
  Views/       SwiftUI only – no Firebase, CoreImage or paint math
    Components/DesignSystem.swift   Theme (canvas, cards, terracotta accent, serif display type),
                                    buttons, chips, step headers, measurement tiles, counters, fan deck
```

## UX flow

1. **New Project** – one sheet: tap the rooms you're painting, name is optional. Picking a single
   room opens it straight away.
2. **Room** – a guided page: color (one-tap swatches, "Try on My Wall", all colors) → **1 Room size**
   (length × width × height, or wall by wall / LiDAR) → **2 Doors & windows** (counters; custom sizes
   optional) → **3 Coats & primer** (pre-set from the coat advisor) → **4 Paint price** (one-tap market
   tiers). Coverage, extra % and exact can prices live under *Fine-tune*. The estimate bar at the
   bottom updates live and opens the full breakdown.
3. **Project** – total, room cards that say what's left ("Add room size"), and the **Shopping List**
   with the PDF to share.

## Demo mode & screenshots (Debug builds only)

Launch with `-demo` or `-demoData` for in-memory sample projects (no Firebase), `-demo empty` for no projects,
or `-resetData` for a fresh install (in memory, with the splash and introduction). `--ui-testing` (any build)
keeps everything in memory without Firebase. Add `-demoRoute project|room|newroom` and/or
`-demoSheet new|summary|breakdown|colors|visualizer|advanced|opening|advisor` to open a specific screen.
`-appearanceMode 2` forces dark mode. To capture every screen:

```sh
TEST_RUNNER_AVLTCONNECT_UI_SCREENSHOTS=/tmp/shots xcodebuild test -project "AVl-T Connect.xcodeproj" \
  -scheme "AVl-T Connect" -destination 'platform=iOS Simulator,name=iPhone 16 Pro' \
  -only-testing:"AVl-T ConnectUITests/AVlTConnectScreenshotTests"
```

## Release kit

`StoreShotsUITests` captures the App Store shots
(dark mode, demo data) into `docs/app-store/raw/` on an iPhone 16 Pro / iPhone 17 simulator (1206×2622);
`scripts/make-store-screenshots.swift` frames them with the captions in `docs/app-store/captions.json` into
`asc/screenshots/`; `python3 release-kit-tools/release_kit.py .` then builds `AVl-T-Connect-Release-Kit/`
(Debug, Production, asc, Metadata, Video steps) from `release-kit.json`. Edit the app or those inputs, never the kit.

## Tests

```sh
xcodebuild test -project "AVl-T Connect.xcodeproj" -scheme "AVl-T Connect" \
  -destination 'platform=iOS Simulator,name=iPhone 16'
```

- `AVl-T ConnectTests` – calculator math, can optimizer, coat advisor, RTDB decoding, wall visualizer
  (synthetic photo), PDF export, and the guided flow (room size → walls, door/window counters,
  reopening a room without rewriting it, creating a project straight into its room).
- `AVl-T ConnectUITests` – full journey against live Firebase (creates then deletes a "UI Test Bedroom"
  project). Set `TEST_RUNNER_AVLTCONNECT_UI_SCREENSHOTS=/some/folder` to save a screenshot per step.
  `AVlTConnectScreenshotTests` only runs when that variable is set. `ShowcaseUITests` checks splash →
  company page → Continue, and an unreachable page going straight to the app (loads example.com, needs internet).
