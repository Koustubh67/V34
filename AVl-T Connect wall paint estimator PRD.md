# Product Requirements Document (PRD): AVl-T Connect – Wall Paint Estimator

| Field | Details |
| :--- | :--- |
| **Product Name** | AVl-T Connect – Wall Paint Estimator |
| **Document Version** | 3.0 (Final) |
| **Product Type** | 100% User-Side / Consumer App (Homeowners, DIYers, Freelance Painters) |
| **Target Platform** | Native iOS (iOS 17.0+) |
| **Tech Stack** | Swift, SwiftUI, CoreImage/Vision, Firebase (Firestore & Anonymous Auth) |
| **Architecture** | Strict MVVM (Model-View-ViewModel) |
| **Authentication** | Zero-Login (Silent Firebase Anonymous Auth) |

---

## 1. Product Vision & User-Side Positioning

### 1.1 Who Is This App For?
**AVl-T Connect** is a **100% consumer/user-side planning tool** built for homeowners, tenants, DIY enthusiasts, and independent painters preparing for a room makeover before visiting a paint store. There is **no merchant portal, vendor login, or checkout marketplace**, ensuring zero friction from the moment the app opens.

### 1.2 Problem Statement & Objective
Planning a painting project involves two major pain points:
1. **Visual Uncertainty:** Users struggle to imagine how a paint shade and finish will look on their actual walls under their room's lighting before spending money.
2. **Quantity & Budget Miscalculations:** Manual math leads to **under-buying** (causing mid-wall delays and color-batch mismatches) or **over-buying** (wasting money on unused cans).

**AVl-T Connect** solves both in one seamless workflow: users **upload a photo of their room to visualize colors on their walls first**, then immediately calculate exact paintable area, optimal retail can sizes, coat counts, and total project costs—with all projects saved automatically without requiring an account or login.

---

## 2. Technical Architecture & Stack Requirements

### 2.1 Core Tech Stack
* **Language:** Swift 5.9+ / Swift 6
* **UI Framework:** SwiftUI (Declarative UI, native Dark Mode, `PhotosPicker`, `ImageRenderer`)
* **On-Device Image & Color Processing:** Apple `CoreImage` + `Vision` + `Metal` (for real-time, shadow-preserving wall color visualization with zero cloud AI latency or server cost)
* **Local Media & Cache:** Local App `Documents` directory for saved room visualization images + `UserDefaults` / `@AppStorage` for unit & currency preferences
* **Backend & Cloud Sync:** Firebase Firestore (with offline persistence enabled)
* **Zero-Login Authentication:** Firebase Anonymous Authentication (`Auth.auth().signInAnonymously()`) — silently generates a device-bound `uid` on first launch so projects persist and sync automatically without email, password, or OAuth sign-in.

### 2.2 Strict MVVM Architectural Guidelines
The codebase must strictly enforce unidirectional data flow and separation of concerns:

```text
AVl-T Connect/
├── App/
│   └── AVlTConnectApp.swift                  # App entry point, Firebase config, silent Anonymous Auth bootstrap
├── Models/                                 # Pure Swift Codable structs (Zero SwiftUI/Firebase imports)
│   ├── Project.swift
│   ├── Room.swift
│   ├── Wall.swift
│   ├── Opening.swift
│   ├── WallVisualization.swift
│   └── PaintEstimateResult.swift
├── Services/                               # Deterministic engines, CoreImage pipelines, Firebase wrappers
│   ├── AuthService.swift                   # Manages silent Firebase Anonymous Auth & UID lifecycle
│   ├── FirestoreRepository.swift           # CRUD & offline-first listeners scoped to anonymous UID
│   ├── WallVisualizerService.swift         # On-device CoreImage/Vision wall masking & realistic color blending
│   ├── PaintCalculatorEngine.swift         # Surface area math, coat advisor & can-size bin-packing logic
│   └── ExportService.swift                 # Native PDF & ShareSheet generator
├── ViewModels/                             # @MainActor @Observable classes driving View state
│   ├── ProjectListViewModel.swift
│   ├── VisualizerViewModel.swift
│   ├── RoomDetailViewModel.swift
│   └── EstimateSummaryViewModel.swift
└── Views/                                  # Pure SwiftUI Views; zero math logic or direct Firebase calls
    ├── ProjectListView.swift
    ├── RoomVisualizerView.swift
    ├── RoomEditorView.swift
    ├── DeductionSheetView.swift
    └── EstimateBreakdownView.swift
```

* **Model Layer:** Immutable `Identifiable`, `Codable`, `Equatable` structs representing domain entities.
* **View Layer:** Lightweight SwiftUI views bound strictly to ViewModels. Views must **never** import `FirebaseFirestore`, perform `CoreImage` filtering, or compute paint math.
* **ViewModel Layer:** `@MainActor` classes exposing state, handling user intents, coordinating `WallVisualizerService` and `PaintCalculatorEngine`, and persisting via `FirestoreRepository`.
* **Service Layer:** Protocol-oriented services (`ProjectRepositoryProtocol`, `WallVisualizingProtocol`) enabling isolated unit testing with mock implementations.

---

## 3. Core Functional Requirements

### 3.1 Zero-Login Project & Room Management
* **Instant Launch:** App opens directly into the **Projects Dashboard** with zero sign-up walls. `AuthService` silently authenticates in the background and scopes data under `/users/{anonymous_uid}/projects/{project_id}`.
* **Create Master Project:** Create a project (e.g., *"3BHK Apartment Repaint"*) with currency symbol (`₹`, `$`, `€`, `£`) and measurement system (`Feet` or `Meters`).
* **Room-Wise Organization:** Add, duplicate, rename, or delete rooms (*Living Room, Master Bedroom, Kitchen*) inside any project.
* **Offline-First Sync:** Firestore local disk persistence guarantees full functionality inside zero-reception construction sites, syncing automatically when online.

### 3.2 Upload & Visualize Wall Colors (Pre-Paint Preview)
Before calculating quantities, users can test colors directly on their own room photos:
* **Photo Upload & Camera Capture:** Import room photos via native `PhotosPicker` or capture live via camera.
* **Tap-to-Paint Wall Detection:** Users tap on a wall surface in their photo; `WallVisualizerService` segments the wall plane while preserving natural shadows, corners, lighting gradients, and foreground furniture using `CoreImage` blend pipelines (`CIColorBlendMode` / `CIMultiplyCompositing`).
* **Shade & Finish Selector:** Browse curated color palettes or enter a custom Hex/Brand shade code, and toggle finish types (*Matte, Eggshell, Satin, Semi-Gloss*).
* **Before / After Split Slider:** Interactive draggable divider comparing the original wall against the visualized color.
* **One-Tap Transfer to Calculator:** Tapping **"Use This Color in Calculator"** passes the selected shade, finish type, and automatically recommended coat count straight into `RoomDetailViewModel`.

### 3.3 Wall Area & Opening Deduction Calculator
* **Wall Dimensions:** Add multiple walls per room (`Width` × `Height`) or use a one-tap *"Standard 4-Wall Rectangular Room"* quick-fill.
* **Ceiling & Trim Toggle (Optional):** Option to include ceiling area ($Length \times Width$) or baseboards/trims separately.
* **Doors & Windows Subtraction:**
  * Add multiple deductions per room or wall.
  * One-tap standard presets (*Standard Door: 7ft × 3ft*, *Standard Window: 4ft × 3ft*) plus custom dimension inputs.
  * **Validation Rule:** Total deduction area cannot exceed gross wall area.

### 3.4 Paint Quantity, Coats & Wastage Engine
* **Coverage Rate:** Pre-filled coverage defaults based on selected finish/paint type (e.g., *Interior Emulsion: ~350–400 sq. ft./gallon* or *~10–12 sq. m./liter*) with manual override from paint can labels.
* **Coat & Primer Estimator:** Select number of finish coats (`1`, `2`, `3`, or `Custom`) and toggle a **Primer Coat**.
* **Wastage Buffer:** Adjustable safety margin (default `10%`) for roller absorption, spillage, and future touch-ups.

$$\text{Net Paintable Area} = \sum (\text{Wall Area}) - \sum (\text{Door/Window Area})$$

$$\text{Total Paint Required (Liters/Gallons)} = \left( \frac{\text{Net Paintable Area} \times \text{Number of Coats}}{\text{Coverage per Unit}} \right) \times (1 + \text{Wastage \%})$$

### 3.5 User-Controlled Pricing & Cost Estimation
* **Who Sets the Price?** Because retail paint prices vary by brand, tier (*Economy vs. Luxury Emulsion*), finish, and local dealer discounts, **the user enters the price per liter/gallon (or per can)** based on their chosen brand or store quote.
* **Smart Default Presets:** To ensure immediate usability even before visiting a store, the app includes optional editable market-average price presets (e.g., *Standard Matte*, *Washable Satin*, *Luxury Silk*) stored in a read-only Firestore config document so users can generate instant ballpark budgets with one tap.
* **Itemized Cost Summary:** Displays room-level subtotals and full-project grand totals separated into Primer Cost, Base Paint Cost, and Total Volume.

---

## 4. Differentiating & Unique Features

1. **End-to-End "Visualize $\rightarrow$ Calculate" Pipeline**
   * Bridges visual inspiration and practical math—users test shades on their real wall photo and convert their favorite look into an exact shopping list in seconds.
2. **Smart Can-Size Optimizer (Bin-Packing Algorithm)**
   * Translates raw liquid volume (e.g., `6.4 Liters`) into the cheapest combination of standard retail container sizes (`1L`, `4L`, `10L`, `20L` or `1 Quart`, `1 Gallon`, `5 Gallon`).
   * *Example Output:* *"Buy 1 × 4L can + 3 × 1L cans (7L total) instead of 2 × 4L cans — saves ₹650 and reduces leftover waste by 1.0L."*
3. **Surface & Color-Shift Coat Advisor**
   * Automatically recommends coat counts and primer requirements based on wall condition and color transition detected during visualization:
     * *Dark-to-Light color change* $\rightarrow$ Recommends `1 Primer + 2–3 Finish Coats`.
     * *Fresh Plaster / Unpainted Drywall* $\rightarrow$ Reduces coverage estimate by `15–20%` for absorption and mandates a primer coat.
     * *Same-Color Refresh* $\rightarrow$ Recommends `1–2 Coats` with no primer.
4. **LiDAR / ARKit Wall & Opening Scanner**
   * On LiDAR-equipped iPhones/iPads, users can scan room walls and openings via camera to auto-populate dimensions without a physical tape measure.
5. **Shareable "Paint Store Checklist & Painter Brief" PDF**
   * Generates a clean document via iOS `ShareLink` containing:
     * **Store Shopping List:** Visualized color swatch, shade code, finish type, exact retail can breakdown, and primer quantity.
     * **Painter Scope Sheet:** Room-by-room net square footage, deduction breakdown, and coat instructions for accurate labor quotes.

---

## 5. User Journey (End-to-End Flow)

1. **Instant Open (No Login):** User launches AVl-T Connect and taps **"+ New Project"** (e.g., *"Bedroom Makeover"*).
2. **Upload & Visualize (Optional / Recommended):** User uploads a photo of their bedroom wall, taps the wall, tests *Sage Green (Eggshell Finish)* using the Before/After slider, and taps **"Estimate Paint for This Color"**.
3. **Measure & Deduct:** User enters wall widths and heights (or scans via AR) and taps presets to subtract `1 Door` and `2 Windows`.
4. **Review Smart Coat & Price Breakdown:** App recommends `2 Coats`, applies default or user-entered price per liter, and displays the optimal retail can combination and total cost.
5. **Save & Share:** User saves the room to their project, adds additional rooms, and exports the consolidated PDF shopping list via WhatsApp/AirDrop/Files.

---

## 6. Firestore Data Schema (No-Login Structure)

High-resolution visualization photos are stored locally in the iOS app's `Documents` directory to keep cloud sync fast and lightweight. Firestore stores structured project data under the user's anonymous UID:

```text
appConfig (collection - read-only market presets)
 └── pricingPresets (document)
      └── tiers: Array<Map> [{ tierName, finish, avgPricePerLiter, defaultCoverage }]

users (collection)
 └── {anonymous_uid} (document)
      ├── createdAt: Timestamp
      ├── preferredUnit: String ("ft" | "m")
      ├── currencySymbol: String
      └── projects (subcollection)
           └── {project_id} (document)
                ├── name: String
                ├── updatedAt: Timestamp
                └── rooms (subcollection)
                     └── {room_id} (document)
                          ├── name: String
                          ├── visualization: Map {
                          │     selectedHex: String,
                          │     shadeName: String,
                          │     finishType: String,
                          │     localBeforeImagePath: String?,
                          │     localAfterImagePath: String?
                          │   }
                          ├── walls: Array<Map> [{ id, width, height }]
                          ├── openings: Array<Map> [{ id, type, width, height, count }]
                          ├── surfaceCondition: String
                          ├── coats: Int
                          ├── includePrimer: Bool
                          ├── coverageRate: Double
                          ├── wastagePercent: Double
                          └── userPricePerUnit: Double
```

---

## 7. Non-Functional Requirements & Edge Cases

* **Privacy & On-Device Processing:** Room photos never leave the user's device; all segmentation and color blending happen locally via `CoreImage`/`Vision`.
* **Offline-First Operation:** All calculator functions, visualizations, and Firestore reads/writes work 100% offline.
* **Precision & Safe Rounding:** Intermediate areas use `Double` precision; final retail container counts always round **up** so users never run short mid-wall.
* **Device Persistence Notice:** Include a subtle Settings banner explaining that projects are saved automatically to the device without login (with an optional future upgrade to *Sign in with Apple* via Firebase `link(with:)` to preserve data across phone upgrades).

---

## 8. Success Metrics (KPIs)

* **Time-to-First-Value:** `< 30 seconds` from cold launch to visualizing a wall color or viewing a paint estimate.
* **Visualizer-to-Calculator Conversion:** `> 60%` of users who preview a wall photo proceed to calculate paint quantities for that room.
* **Calculation Completion Rate:** `> 75%` of created rooms reach the final retail can breakdown.
* **Export / Share Rate:** `> 30%` of saved projects exported as a shopping checklist or PDF.