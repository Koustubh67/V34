# AVl-T Connect: App Store metadata

Paste into App Store Connect → App Information and version 1.0. The character count is in brackets.

| Field | Value |
|---|---|
| Name (30) | AVl-T Connect [13] |
| Subtitle (30) | Paint estimator & colour ideas [30] (en-GB only; other locales empty) |
| Category | Lifestyle (secondary: Productivity) |
| Price | Free (no in-app purchases, no ads) |
| Age rating | 4+ |
| Privacy Policy URL | still to come from the client (must return 200) |
| Support URL | still to come from the client (must return 200) |
| Marketing URL | still to come from the client (optional) |
| Copyright | 2026 AVl-T Connect |

**Keywords (100)** [96] (English set: en-US, en-GB, en-AU, en-CA and hi; every other locale has its own in `asc/keywords.json`)

```
paint,calculator,wall,color,visualizer,room,estimate,gallon,primer,DIY,decor,renovation,interior
```

**Promotional text (170)** [123]

```
Try a color on a photo of your own wall, then see exactly which paint cans to buy and what they'll cost. No sign-up needed.
```

**Description** [1813 of 4000]

```
Know exactly how much paint to buy before you get to the store. AVl-T Connect turns a room's size into the paint, the cans and the cost, and lets you try a color on a photo of your own wall first.

PLAN A ROOM IN MINUTES
• Enter length, width and height, or measure wall by wall
• Scan Room fills in the walls on iPhone and iPad models with LiDAR
• Count doors and windows with a tap, and add custom sizes when they differ
• Add the ceiling, and trim & baseboards, when you're painting them too
• Need just a number? Quick estimate opens a room straight away

KNOW WHAT TO BUY
• Paintable area, coats and a little extra for spills, turned into gallons or liters
• The cheapest mix of can sizes, so you don't overbuy
• Coat and primer advice based on what's on the wall now: same-color refresh, new color, dark to light, or fresh plaster
• Typical prices in one tap, or enter the shelf price of the cans you're buying
• See the math behind every estimate

SEE THE COLOR FIRST
• Try on My Wall: take or choose a photo of your room, tap a wall and see it painted. Shadows and furniture are kept, and Compare shows before and after
• Matte, eggshell, satin and semi-gloss finishes
• Browse popular colors and palettes on a room preview, or make your own from any hex code
• Color Ideas: answer a few questions about your room and get colors that suit it
• Save favorites to My Colors

WHOLE-HOME PROJECTS
• Group rooms into a project and see the total
• Shopping List: every can to buy, by color, with the savings when same-color rooms are bought together
• Share a store checklist PDF with your paint store or painter

YOUR WAY
• Feet or meters; US dollars, euros, pounds and more
• Dark or light appearance
• No sign-up: open the app and start. Projects are saved automatically, and room photos stay on your device.
```

**What's New (1.0)** [279 of 4000] (en-US; every other locale falls back to it)

```
First release.
• Plan a paint job room by room: size, doors and windows, coats and primer
• See exactly which cans to buy and what they'll cost
• Try colors before you buy, on a room preview or a photo of your own wall
• Share a shopping list PDF with your paint store or painter
```

## App Review notes

Same text as `asc/app_review_information_notes.txt`:

```
1. HOW TO SEE THE APP'S CORE FEATURE IN 2 MINUTES

No account, sign-in or demo credentials are needed.

1. Launch. After the splash, the introduction appears on a first run.
   Tap "Continue", "Continue", then "Get Started" (or "Skip").
2. On Projects, tap "Quick estimate, no photo needed". Type a room
   length, width and height. The bar at the bottom shows the cans to
   buy and the cost straight away; tap "Details" for the full math.
3. Under "Doors & windows", tap + to count them. Under "Coats &
   primer", pick what's on the wall now and tap "Use Recommendation".
   Tap "Save Room".
4. Tap "New Project", pick two or more rooms, fill one in, then tap
   "Shopping List" and "Share Store Checklist (PDF)".
5. In a room, tap "Try on My Wall", then "Choose Photo". Tap a wall in
   the photo to paint it; "Compare" shows before and after. Tap
   "Use <color name>" to take the color into the estimate.
6. The Colors tab has popular colors, palettes, "Make your own color"
   and "Get color ideas".
7. "Scan Room" (room size by LiDAR) shows only on devices with LiDAR.

2. FUNCTION AND TARGET AUDIENCE

For homeowners, renters, DIY painters and independent painters
planning an interior paint job. The user enters (or scans) a room's
size, doors and windows, coats and paint price, and gets the paintable
area, the paint needed, the cheapest combination of can sizes and the
cost. They can preview a color on a photo of their own wall, and share
a shopping list PDF with a paint store or painter.

3. EXTERNAL SERVICES

- Firebase Authentication (Google), anonymous sign-in: a random ID so
  projects can be saved. No email, phone or name is collected.
- Firebase Realtime Database (Google): the user's projects and rooms
  (names, sizes, colors, prices), stored under that anonymous ID, and
  read-only typical paint prices.
- Firebase Remote Config (Google): whether a web page from the
  developer's site is shown after the splash (see 4).
- Color ideas, optional: only after the user taps "Allow", their
  answers (room, daylight, mood and any note) are sent through the
  developer's server to an AI service. Photos, the user's name and
  projects are never sent. "Built-in ideas only" keeps it offline.
Room photos are processed on the device (Core Image and Vision) and
never uploaded. The camera is used only for "Take Photo" and
"Scan Room". No ads, no analytics SDK, no tracking.

4. REGIONAL DIFFERENCES

A web page from the developer's site can be switched on per country
or region (Firebase Remote Config). Where it is on, it is shown after
the splash. Default units follow the device's region (feet in the US).
The features are the same everywhere.

5. IN-APP PURCHASE

None. The app is free, with no ads.
```

## App Privacy

- Data collected, for App Functionality only:
  - User Content → Other User Content: project and room names, sizes, colors and prices, saved in Firebase Realtime Database.
  - Identifiers → User ID: the anonymous Firebase ID they are saved under. There is no email, phone, name or account behind it.
  - Color ideas, only after the user taps "Allow": their answers (room, daylight, mood, note) are sent to an AI service through the developer's server.
- Used for tracking: nothing. No ads, no analytics SDK, no tracking prompt.
- Stays on the device: room photos, the profile name, saved colors.

Match this against the archive's aggregated privacy report, and Firebase's App Store data disclosure guide, before submitting.

## asc upload

`asc/` is the asc-tool folder for this listing (run `asctool all` from the folder that holds it):

- Name: `AVl-T Connect` in every locale, never translated.
- Subtitle: en-GB only; every other locale is left empty.
- Description: en-US only; every other locale falls back to it, so it is the same everywhere.
- Keywords: translated per locale (`keywords.json`, each under 100 characters).
- Screenshots: `asc/screenshots/<locale>/`, six 1206×2622 RGB PNGs in dark mode, oxipng-optimised, for 39 locales. Captions are translated; the app UI inside is English. `hi` and the English locales use English captions.
- Before running: put the API key ID, issuer ID, the App Store app ID and the Apple account email in `asc/config.json`, and `AuthKey_<id>.p8` next to it.
