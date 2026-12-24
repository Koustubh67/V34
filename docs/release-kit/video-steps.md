# AVl-T Connect: video steps (max 1 minute)

Record with the **Debug** folder only. The demo projects (**Home Repaint** with four rooms, **Studio Refresh** with one) load by themselves in dark mode, and the splash and introduction are skipped, so there's nothing to set up in the app. Nothing you change is saved: press Run again to start clean.

## Setup (about 5 minutes, once)

1. Open `Debug/AVl-T Connect.xcodeproj` in Xcode 16.4 or later. Wait for the Swift packages to finish downloading.
2. Top bar: pick the **AVl-T Connect Demo** scheme and an **iPhone 16 Pro Max** or **iPhone 17 Pro Max** simulator (6.9", the App Store size).
3. Press **Run** (⌘R). The app opens straight on **Projects**. There is no sign-in, privacy page or tracking prompt in this app.
4. Simulator menu **Features → Toggle Appearance** until the Home Screen is dark, so system sheets match the app. Keep dark mode for the whole video.

## Record

- Simulator: **File → Record Screen** (⌥⌘R) to start, the same again to stop. It saves a `.mov` to the Desktop.
- Record each shot as its own clip, then join them in any editor. Tap slowly and pause 1 second after each change.
- If a shot goes wrong, press Run again: the demo data comes back as new.

## Shot list (60 s)

| Time | Scheme | Shot | Caption |
|---|---|---|---|
| 0–5 s | Demo | **Projects**: hold on the two project cards and their totals | Plan your paint job in minutes |
| 5–12 s | Demo | Tap **Home Repaint**. Hold on the total, then scroll slowly past the room cards | Every room, one total |
| 12–24 s | Demo | Tap the **Living Room** card. Scroll slowly past the color and **Room size**. Under **Doors & windows**, tap **+** next to **Windows**: the estimate bar at the bottom updates | Measure once, see the cost |
| 24–32 s | Demo | Tap **Details** on the estimate bar: the math and the cans to buy. Tap **Done** | The cheapest mix of cans |
| 32–40 s | Demo | Tap **Save Room**, then **Shopping List**. Scroll slowly, then tap **Done** | A shopping list for the store |
| 40–50 s | Demo | **Colors** tab: tap **Bedroom**, then three **Popular colors** one by one. The wall changes each time | Try colors before you buy |
| 50–57 s | Demo | Tap **Get color ideas**, then **Get Color Ideas**. If asked, tap **Built-in ideas only**. Hold on the ideas, tap one | Color ideas for your room |
| 57–60 s | Demo | **Projects** tab, the two projects | AVl-T Connect |

Optional, **Try on My Wall** (the app's photo preview): drag a photo of a room you have the rights to onto the simulator window to add it to Photos. In **Living Room**, tap **Try on My Wall**, **Choose Photo**, pick it, then tap a wall. Tap **Compare** and drag the divider. Tap **Use Sage Green** to take the color back to the room.

Optional onboarding shot: the **AVl-T Connect Fresh start** scheme starts as a first install, with the splash, then the introduction (tap **Continue**, **Continue**, **Get Started**) and an empty **Projects**. It keeps nothing, so switch back to **AVl-T Connect Demo** and press Run again afterwards.

## Export

- Promo video: 60 s max, 1080×1920 or the simulator's native size, H.264 `.mp4`.
- App Store app preview: use 0–24 s (it must be 15–30 s) at 886×1920 (6.9" portrait), with no device frame and no music rights issues.
- Show only real app screens; captions go above or below them.
