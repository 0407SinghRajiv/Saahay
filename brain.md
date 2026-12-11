# 🧠 SAHAAY — Comprehensive Project Architecture & Component Blueprint

> **SAHAAY (सहाय)** is an AI-powered, real-time River Flood Early Warning, Hydrological Telemetry, and Disaster Management Command System engineered specifically for the 9 vulnerable talukas of **Ratnagiri District, Maharashtra, India** (*Chiplun, Khed, Sangameshwar, Ratnagiri, Lanja, Rajapur, Guhagar, Dapoli, Mandangad*).
>
> This document provides an **exhaustive, module-by-module breakdown** of all backend systems, frontend applications, shared components, ML models, GIS layers, database schemas, and integration points for long-term development, auditing, and maintenance.

---

## 🏛️ 1. Global System Topology

SAHAAY operates on a **Decoupled Dual-Portal Architecture** connected to a unified FastAPI REST Engine, Live Hydrological Telemetry Streams, Machine Learning Inference Models, and Supabase Cloud Auth/Database:

```mermaid
graph TD
    subgraph External Telemetry & Ingestion
        A[ECMWF GloFAS API] -->|Streamflow & River Discharge Q| B[river_flood_service.py]
        C[Open-Meteo IMD Grid] -->|Precipitation, Temp, Humidity, Wind| D[main.py Weather Gateway]
    end

    subgraph Backend Core :8000
        B --> E[FastAPI Application]
        D --> E
        E -->|Feature Vector: Rain, Saturation, Flow| F[ml_service.py]
        F -->|Risk Classification & Probability| E
        E -->|In-Memory & Supabase Stores| G[(Alerts, Shelters, Teams, SOS, Damage)]
    end

    subgraph Dual Portals
        E -->|Port 5173| H[Citizen Portal :5173]
        E -->|Port 5174| I[Authority Command Portal :5174]
        J[Supabase Cloud] <-->|Auth, Profiles, Directory| H
        J <-->|Officer RBAC & Citizen Directory| I
    end

    subgraph Emergency Action Channels
        I -->|Protected Approval Gate| E
        E -->|Broadcast Triggers| K[SMS Blast / WhatsApp / Citizen Banner]
    end
```

---

## 📁 2. Repository Layout & File Mapping

```
d:/Saahay Website/
├── backend/                                   # Python FastAPI Backend & Hydrology Engine
│   ├── main.py                                # API gateway, route handlers, data stores & broadcast logic
│   ├── river_flood_service.py                 # ECMWF GloFAS live telemetry integration & 9 taluka river calibrations
│   ├── ml_service.py                          # Random Forest & LSTM Risk Classifiers + Feature extraction
│   └── requirements.txt                       # Python dependencies (fastapi, uvicorn, httpx, scikit-learn, etc.)
│
├── frontend/                                  # React + Vite Dual-Portal Application
│   ├── index.html                             # Citizen Portal entry HTML (:5173)
│   ├── authority.html                         # Authority Command Portal entry HTML (:5174)
│   ├── vite.config.js                         # Vite dev/build config for Citizen Portal
│   ├── vite.authority.config.js               # Vite dev/build config for Authority Portal
│   ├── package.json                           # NPM dependencies and dual dev scripts
│   │
│   └── src/
│       ├── citizenMain.jsx                    # Citizen Portal bootstrap entry point
│       ├── authorityMain.jsx                  # Authority Portal bootstrap entry point
│       ├── index.css                          # Global Design System, Glassmorphism, CSS Grid & animations
│       │
│       ├── apps/                              # Distinct Portal Sub-Applications
│       │   ├── citizen/                       # Citizen & Merchant Portal
│       │   │   ├── CitizenApp.jsx             # Main Citizen page orchestrator & tab controller
│       │   │   ├── CitizenNav.jsx             # Citizen top header, live alert ticker & Auth toggle
│       │   │   └── components/                # Citizen-Specific Feature Components
│       │   │       ├── CitizenLandingPage.jsx # Disaster history, news archive, river list & hero
│       │   │       ├── AuthModal.jsx          # Supabase Sign Up / Sign In modal (Residents & Merchants)
│       │   │       ├── CitizenSimulation.jsx  # AI Flood Spread Simulation timeline slider (T+0, +3h, +6h)
│       │   │       ├── SafeZoneList.jsx       # Multi-column safe relief shelter cards & occupancy indicators
│       │   │       ├── EmergencySOSModal.jsx  # High-priority citizen distress beacon generator with GPS
│       │   │       ├── EvacuationGuidanceModal.jsx # Turn-by-turn safe high ground evacuation navigator
│       │   │       └── LostAndFoundNearby.jsx # Community missing persons & recovery report feed
│       │   │
│       │   └── authority/                     # Authority Incident Command Portal
│       │       ├── AuthorityApp.jsx           # Command center orchestrator & taluka jurisdiction router
│       │       ├── AuthorityNav.jsx           # Tactical command navigation bar (10 tab controllers)
│       │       └── components/                # Authority-Specific Feature Components
│       │           ├── AuthorityLogin.jsx     # Government officer login & Tehsildar authentication
│       │           ├── AuthorityKPIBar.jsx    # Real-time operational KPI strip (Active alerts, SOS, beds, NDRF)
│       │           ├── AuthorityRiverTelemetry.jsx # Respective taluka river telemetry & district-wide 9-basin matrix
│       │           ├── AlertApprovalQueue.jsx # Early warning approval gateway, SMS/WhatsApp dispatcher
│       │           ├── CitizenDirectory.jsx   # Live Supabase registered citizen/merchant roster & filters
│       │           ├── SafePlaceManager.jsx   # Full CRUD shelter management, bed occupancy adjuster
│       │           ├── ResourceAllocation.jsx # NDRF / SDRF boat and rescue unit mobilization matrix
│       │           ├── AuthoritySOSQueue.jsx  # Citizen distress beacon triage, map zoom & dispatch
│       │           ├── AuthorityLostFound.jsx # Missing person investigation & reunion coordination
│       │           ├── DamagePhotoAudit.jsx   # Infrastructure damage photo review & audit ledger
│       │           ├── AuthoritySimulationEngine.jsx # What-if hydro inundation scenario engine & parameters
│       │           └── ModelAnalytics.jsx     # AI model accuracy, confusion matrix & feature importance
│       │
│       ├── components/                        # Shared Cross-Portal UI Components
│       │   ├── RiverTelemetryWidget.jsx       # Live ECMWF GloFAS gauge meters, discharge curves & 7-day forecast
│       │   ├── MapView.jsx                    # Leaflet GIS engine (Rivers, Gauges, Polygons, Shelters, Pins)
│       │   ├── RiskCard.jsx                   # AI Flood Risk probability card with IMD trigger breakdown
│       │   ├── WeatherPanel.jsx               # Compact 2x2 grid (Rainfall 24h, Humidity, Temp, Wind)
│       │   ├── TrendChart.jsx                 # Recharts 72-hour precipitation forecast timeline
│       │   ├── AlertBanner.jsx                # High-visibility critical emergency advisory banner
│       │   ├── Header.jsx                     # Universal header component
│       │   └── Footer.jsx                     # Footer with helpline numbers and emergency cell contact
│       │
│       ├── context/                           # React State Contexts
│       │   └── AuthorityContext.jsx           # Officer session, role validation, and jurisdiction RBAC
│       │
│       ├── services/                          # Network Gateways & Data Connectors
│       │   ├── api.js                         # Axios API connector to FastAPI backend endpoints
│       │   ├── supabaseClient.js              # Supabase Client (Auth + public.profiles queries)
│       │   └── mockData.js                    # Reference data, Talukas config, Shelters, Teams, Presets
│       │
│       ├── utils/                             # Math, Geodesic & GIS Utilities
│       │   ├── riverCoordinates.js            # River basin vector geometries & hydrological gauge stations
│       │   ├── haversine.js                   # Great-circle distance calculation for nearest shelter routing
│       │   └── townMap.js                     # Taluka boundary mappings and reference coordinates
│       │
│       └── hooks/                             # Custom React Hooks
│           └── useGeolocation.js              # High-accuracy GPS geolocation hook with watchPosition
│
└── brain.md                                   # Comprehensive Project Architecture & Component Manual
```

---

## ⚙️ 3. Backend Modules & Endpoint Matrix

### 3.1 [`backend/river_flood_service.py`](file:///d:/Saahay%20Website/backend/river_flood_service.py)
* **Purpose**: Communicates with the **European Centre for Medium-Range Weather Forecasts (ECMWF) GloFAS model** via Open-Meteo Flood API. Fetches real-time river stream flow discharge ($Q$ in $\text{m}^3/\text{s}$), converts to Liters/second, and extracts 7-day hydrograph forecasts.
* **Calibrated River Basins**:
  1. `Chiplun` $\to$ **Vashishti River Basin** (Normal: $<30\text{ m}^3/\text{s}$, Warning: $50\text{ m}^3/\text{s}$, Danger: $120\text{ m}^3/\text{s}$)
  2. `Khed` $\to$ **Jagbudi River Basin** (Normal: $<25\text{ m}^3/\text{s}$, Warning: $45\text{ m}^3/\text{s}$, Danger: $100\text{ m}^3/\text{s}$)
  3. `Sangameshwar` $\to$ **Shastri / Sonvi Basin** (Normal: $<25\text{ m}^3/\text{s}$, Warning: $45\text{ m}^3/\text{s}$, Danger: $110\text{ m}^3/\text{s}$)
  4. `Ratnagiri` $\to$ **Bhatye / Kajali Basin** (Normal: $<20\text{ m}^3/\text{s}$, Warning: $40\text{ m}^3/\text{s}$, Danger: $95\text{ m}^3/\text{s}$)
  5. `Lanja` $\to$ **Muchkundi Basin** (Normal: $<15\text{ m}^3/\text{s}$, Warning: $35\text{ m}^3/\text{s}$, Danger: $80\text{ m}^3/\text{s}$)
  6. `Rajapur` $\to$ **Kodavali Basin** (Normal: $<20\text{ m}^3/\text{s}$, Warning: $40\text{ m}^3/\text{s}$, Danger: $90\text{ m}^3/\text{s}$)
  7. `Guhagar` $\to$ **Coastal Lowlands** (Normal: $<15\text{ m}^3/\text{s}$, Warning: $35\text{ m}^3/\text{s}$, Danger: $75\text{ m}^3/\text{s}$)
  8. `Dapoli` $\to$ **Jog River Basin** (Normal: $<15\text{ m}^3/\text{s}$, Warning: $35\text{ m}^3/\text{s}$, Danger: $75\text{ m}^3/\text{s}$)
  9. `Mandangad` $\to$ **Savitri Estuary** (Normal: $<20\text{ m}^3/\text{s}$, Warning: $40\text{ m}^3/\text{s}$, Danger: $85\text{ m}^3/\text{s}$)
* **Key Functions**:
  * `fetch_river_flood_forecast(lat, lon, taluka)`: Returns current discharge, status (`NORMAL`/`WARNING`/`DANGER`), warning/danger marks, and 7-day array.
  * `fetch_all_river_flood_forecasts()`: Concurrently queries telemetry across all 9 talukas using `asyncio.gather`.

---

### 3.2 [`backend/ml_service.py`](file:///d:/Saahay%20Website/backend/ml_service.py)
* **Purpose**: Dual AI Inference Engine for localized flood risk assessment.
* **Architecture**:
  * **Random Forest Risk Classifier**: Evaluates 24h rainfall ($mm$), 3-day antecedent precipitation index (API), relative humidity ($\%$), temperature ($^\circ\text{C}$), soil moisture saturation, and river streamflow volume. Outputs `Low`, `Medium`, or `High` risk classification with probability confidence ($0.0 - 1.0$).
  * **LSTM Sequential Runoff Model**: Analyzes continuous 72-hour rainfall series to predict hydrograph peak arrival time ($T_{\text{peak}}$).
* **Key Functions**:
  * `predict_flood_risk(features)`: Returns risk level, probability score, primary risk contributors, and suggested emergency protocols.

---

### 3.3 [`backend/main.py`](file:///d:/Saahay%20Website/backend/main.py) (API Matrix)

| Endpoint | Method | Role / Security | Description |
|---|---|---|---|
| `/talukas` | `GET` | Public | Returns the 9 Ratnagiri talukas with GPS coordinates & river basins. |
| `/weather/{taluka}` | `GET` | Public | Fetches 72-hour precipitation, temperature, humidity & wind from Open-Meteo. |
| `/predict` | `POST` | Public | Runs ML inference on weather features to output flood risk probability. |
| `/all-talukas` | `GET` | Public | High-performance batch endpoint returning weather + ML risk for all 9 talukas. |
| `/river-telemetry/{taluka}`| `GET` | Public / System | Fetches live GloFAS flow; auto-drafts alert row only if $Q \ge Q_{\text{warn}}$. |
| `/river-telemetry` | `GET` | Public | District-wide river telemetry overview for all basins. |
| `/alerts/active` | `GET` | Public | Returns alerts with `status: "broadcasted"` (visible on Citizen Portal). |
| `/alerts/pending` | `GET` | Authority | Returns alerts with `status: "pending_review"` for officer triage. |
| `/alerts/all` | `GET` | Authority | Returns all alerts across the lifecycle. |
| `/alerts/{alert_id}/verify`| `POST` | **Protected (Authority)** | Role check (`403 Forbidden` for citizens); changes `pending_review` $\to$ `broadcasted` or `dismissed`. |
| `/river-telemetry/dispatch-sms-whatsapp` | `POST` | **Protected (Authority)** | Dispatches emergency blast to registered citizens in the specified river basin. |
| `/shelters` | `GET`, `POST` | Public / Authority | Lists safe relief camps or creates a new shelter facility. |
| `/shelters/{id}/occupancy` | `PATCH` | Authority | Updates available/occupied bed counts with real-time clamping. |
| `/resources/teams` | `GET` | Authority | NDRF, SDRF, Coastal Police & Medical relief team deployment roster. |
| `/resources/assign` | `POST` | Authority | Reassigns rescue boats and personnel units to specific talukas. |
| `/sos` | `GET`, `POST` | Public / Authority | Citizens submit distress beacons; authorities view triage queue. |
| `/sos/{id}/status` | `PATCH` | Authority | Updates SOS status (`PENDING` $\to$ `DISPATCHED` $\to$ `RESCUED`). |
| `/lost-found` | `GET`, `POST` | Public / Authority | Community missing persons and found property registry. |
| `/damage/photos` | `GET`, `POST` | Public / Authority | Upload and review geotagged infrastructure flood damage photos. |
| `/simulation/flood` | `GET` | Public | Returns inundated polygon geometries for selected taluka at timestep 0, 3, 6h. |

---

## 💻 4. Frontend Application Modules & Portals

### 4.1 Citizen Portal (`:5173`)
* **Mounting Root**: [`frontend/src/citizenMain.jsx`](file:///d:/Saahay%20Website/frontend/src/citizenMain.jsx) $\to$ [`CitizenApp.jsx`](file:///d:/Saahay%20Website/frontend/src/apps/citizen/CitizenApp.jsx)
* **Key Components**:
  1. **[`CitizenNav.jsx`](file:///d:/Saahay%20Website/frontend/src/apps/citizen/CitizenNav.jsx)**: Top navigation, SOS quick button, live broadcast ticker, and Supabase login status.
  2. **[`CitizenLandingPage.jsx`](file:///d:/Saahay%20Website/frontend/src/apps/citizen/components/CitizenLandingPage.jsx)**: Hero section with Konkan flood news archive (BBC Marathi, Chiplun ST depot deluge), active river list, and rapid navigation shortcuts.
  3. **[`AuthModal.jsx`](file:///d:/Saahay%20Website/frontend/src/apps/citizen/components/AuthModal.jsx)**: Citizen authentication modal supporting both **Residential Families** and **Market Shopkeepers/Merchants** with Supabase Auth.
  4. **[`SafeZoneList.jsx`](file:///d:/Saahay%20Website/frontend/src/apps/citizen/components/SafeZoneList.jsx)**: Full-width multi-column listing of designated safe shelters showing elevation ($m$), open beds, facilities (Medical, Food, Power), and direct call buttons.
  5. **[`CitizenSimulation.jsx`](file:///d:/Saahay%20Website/frontend/src/apps/citizen/components/CitizenSimulation.jsx)**: Timeline selector ($T+0$, $T+3\text{h}$, $T+6\text{h}$) rendering dynamic water rise ($+2.4m$), inundation radius ($4.2km$), and affected wards.
  6. **[`EmergencySOSModal.jsx`](file:///d:/Saahay%20Website/frontend/src/apps/citizen/components/EmergencySOSModal.jsx)**: Emergency beacon submission interface capturing exact GPS coordinates, medical urgency, family member count, and water level.
  7. **[`EvacuationGuidanceModal.jsx`](file:///d:/Saahay%20Website/frontend/src/apps/citizen/components/EvacuationGuidanceModal.jsx)**: Calculates the nearest safe elevated shelter using the Haversine formula and provides routing directions.
  8. **[`LostAndFoundNearby.jsx`](file:///d:/Saahay%20Website/frontend/src/apps/citizen/components/LostAndFoundNearby.jsx)**: Community board allowing citizens to post missing family members or report found individuals.

---

### 4.2 Authority Incident Command Portal (`:5174`)
* **Mounting Root**: [`frontend/src/authorityMain.jsx`](file:///d:/Saahay%20Website/frontend/src/authorityMain.jsx) $\to$ [`AuthorityApp.jsx`](file:///d:/Saahay%20Website/frontend/src/apps/authority/AuthorityApp.jsx)
* **RBAC Context**: Managed by [`AuthorityContext.jsx`](file:///d:/Saahay%20Website/frontend/src/context/AuthorityContext.jsx). Supports `DISTRICT_AUTHORITY` (DDMO - all 9 talukas) and `TALUKA_AUTHORITY` (Tehsildar - locked to assigned taluka).
* **Key Components**:
  1. **[`AuthorityLogin.jsx`](file:///d:/Saahay%20Website/frontend/src/apps/authority/components/AuthorityLogin.jsx)**: Official login gate supporting 1-click Quick Launch for DDMO and all 9 Taluka Incident Commanders.
  2. **[`AuthorityNav.jsx`](file:///d:/Saahay%20Website/frontend/src/apps/authority/AuthorityNav.jsx)**: Tactical 10-tab navbar with badge indicators for pending alerts, SOS beacons, and quick taluka switching.
  3. **[`AuthorityKPIBar.jsx`](file:///d:/Saahay%20Website/frontend/src/apps/authority/components/AuthorityKPIBar.jsx)**: Real-time top metrics strip showing Active Alerts, Emergency SOS count, Free Shelter Beds, Deployed Boats, and Water Level Alerts.
  4. **[`AuthorityRiverTelemetry.jsx`](file:///d:/Saahay%20Website/frontend/src/apps/authority/components/AuthorityRiverTelemetry.jsx)**: Respective taluka river telemetry, ECMWF GloFAS discharge gauges, 7-day predictive hydrographs, and district-wide 9-basin matrix.
  5. **[`AlertApprovalQueue.jsx`](file:///d:/Saahay%20Website/frontend/src/apps/authority/components/AlertApprovalQueue.jsx)**: Primary early warning gate. Allows reviewing AI/GloFAS alerts, previewing the target registered citizens audience for that taluka, and executing SMS/WhatsApp emergency blasts.
  6. **[`CitizenDirectory.jsx`](file:///d:/Saahay%20Website/frontend/src/apps/authority/components/CitizenDirectory.jsx)**: Live Supabase registered citizen and merchant directory. Automatically filters to the officer's taluka, supports CSV export, search by phone/name/shop, and manual broadcast blasts.
  7. **[`SafePlaceManager.jsx`](file:///d:/Saahay%20Website/frontend/src/apps/authority/components/SafePlaceManager.jsx)**: Management tool for relief camps: add new shelters, update capacity, modify facilities, and adjust live occupancy.
  8. **[`ResourceAllocation.jsx`](file:///d:/Saahay%20Website/frontend/src/apps/authority/components/ResourceAllocation.jsx)**: Force mobilization interface for deploying NDRF battalions, inflatable motorized rescue boats, and SDRF teams.
  9. **[`AuthoritySOSQueue.jsx`](file:///d:/Saahay%20Website/frontend/src/apps/authority/components/AuthoritySOSQueue.jsx)**: Live triage desk for incoming citizen SOS distress beacons with status toggles and unit assignments.
  10. **[`AuthorityLostFound.jsx`](file:///d:/Saahay%20Website/frontend/src/apps/authority/components/AuthorityLostFound.jsx)**: Investigation and resolution hub for missing person reports.
  11. **[`DamagePhotoAudit.jsx`](file:///d:/Saahay%20Website/frontend/src/apps/authority/components/DamagePhotoAudit.jsx)**: Geotagged damage photo audit log for assessing road washouts, bridge damage, and building collapse.
  12. **[`AuthoritySimulationEngine.jsx`](file:///d:/Saahay%20Website/frontend/src/apps/authority/components/AuthoritySimulationEngine.jsx)**: Hydrodynamic simulation sandbox allowing authorities to test dam release scenarios (Koyna / Tillari) and tidal surge effects.
  13. **[`ModelAnalytics.jsx`](file:///d:/Saahay%20Website/frontend/src/apps/authority/components/ModelAnalytics.jsx)**: AI model performance dashboard displaying Confusion Matrix, Precision/Recall, and Feature Importance curves.

---

### 4.3 Shared Cross-Portal Component Library (`frontend/src/components/`)

1. **[`RiverTelemetryWidget.jsx`](file:///d:/Saahay%20Website/frontend/src/components/RiverTelemetryWidget.jsx)**:
   * Displays real-time ECMWF GloFAS river streamflow ($Q$), discharge fill meters with warning and danger ticks, and 7-day predictive hydrographs.
   * Includes authority-only dispatch controls when rendered in the command portal.
2. **[`MapView.jsx`](file:///d:/Saahay%20Website/frontend/src/components/MapView.jsx)**:
   * High-performance React Leaflet Satellite Hybrid map (Esri World Imagery + Boundaries/Labels overlay) displaying:
     * High-visibility glowing river polylines (`RATNAGIRI_RIVERS`)
     * Safe shelter badges (`createShelterPinIcon`) with occupancy tooltips
     * Distinct Taluka AI risk location pins with name pills (`createTalukaPinIcon`)
     * Dynamic inundation simulation hazard polygons
     * 1-Click layer switcher between Satellite Hybrid and Street map views
3. **[`RiskCard.jsx`](file:///d:/Saahay%20Website/frontend/src/components/RiskCard.jsx)**:
   * Color-coded AI risk assessment card showing probability score, IMD rainfall triggers, soil saturation levels, and recommended actions.
4. **[`WeatherPanel.jsx`](file:///d:/Saahay%20Website/frontend/src/components/WeatherPanel.jsx)**:
   * Compact 2x2 grid displaying 24h Rainfall ($mm$), Relative Humidity ($\%$), Temperature ($^\circ\text{C}$), and Wind Speed ($km/h$).
5. **[`TrendChart.jsx`](file:///d:/Saahay%20Website/frontend/src/components/TrendChart.jsx)**:
   * Recharts 72-hour precipitation forecast bar graph with custom tooltips.
6. **[`AlertBanner.jsx`](file:///d:/Saahay%20Website/frontend/src/components/AlertBanner.jsx)**:
   * Top alert banner displayed during critical or moderate flood conditions.

---

## 🗄️ 5. Supabase Database Schema & Auth Setup

SAHAAY connects to Supabase for real-time authentication and user directory management:
* **Project URL**: `https://xqjimzcjfbmlrlvglgov.supabase.co`
* **Client Connector**: [`frontend/src/services/supabaseClient.js`](file:///d:/Saahay%20Website/frontend/src/services/supabaseClient.js)

### `public.profiles` Table Definition:
```sql
CREATE TABLE public.profiles (
    id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
    full_name TEXT NOT NULL,
    phone TEXT NOT NULL,
    email TEXT,
    taluka TEXT NOT NULL,
    role TEXT NOT NULL CHECK (role IN ('resident', 'shopkeeper', 'volunteer', 'TALUKA_AUTHORITY', 'DISTRICT_AUTHORITY')),
    shop_name TEXT DEFAULT '',
    created_at TIMESTAMPTZ DEFAULT NOW()
);

-- Enable RLS
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;

-- Public can insert profile on registration
CREATE POLICY "Public profile insert" ON public.profiles FOR INSERT WITH CHECK (true);

-- Authenticated users and Authorities can view profiles
CREATE POLICY "Allow select for verified users" ON public.profiles FOR SELECT USING (true);
```

---

## 🔄 6. End-to-End Workflow Lifecycles

### 6.1 Early Warning & Multi-Channel Broadcast Lifecycle
```mermaid
sequenceDiagram
    autonumber
    participant ECMWF as ECMWF GloFAS / Open-Meteo
    participant Backend as FastAPI Backend
    participant AuthPortal as Authority Portal (:5174)
    participant Supabase as Supabase DB
    participant CitizenPortal as Citizen Portal (:5173)
    participant SMS as SMS & WhatsApp Gateway

    ECMWF->>Backend: Live streamflow Q >= Warning Threshold (50 m³/s)
    Backend->>Backend: Auto-drafts alert in ALERTS_STORE (status: "pending_review")
    Backend-->>CitizenPortal: NO ALERT SHOWN (Guarded)
    AuthPortal->>Backend: GET /alerts/pending
    Backend->>AuthPortal: Returns draft alert with risk confidence & river discharge
    AuthPortal->>Supabase: Queries registered citizens & shopkeepers for taluka
    Supabase->>AuthPortal: Returns audience list (e.g. Rajiv Singh - Chiplun)
    AuthPortal->>Backend: POST /alerts/{id}/verify (action: "broadcast", role: "TALUKA_AUTHORITY")
    Backend->>Backend: Updates alert status -> "broadcasted"
    Backend->>SMS: Dispatches SMS / WhatsApp alert to registered numbers
    Backend-->>CitizenPortal: Alert now visible on Live Map & Critical Banner
```

---

## 🚀 7. Developer Cheatsheet & Operations Manual

### Launching the Complete Local Stack

1. **Terminal 1: FastAPI Backend**
   ```powershell
   cd "d:\Saahay Website\backend"
   python -m uvicorn main:app --host 0.0.0.0 --port 8000 --reload
   ```

2. **Terminal 2: Citizen Portal**
   ```powershell
   cd "d:\Saahay Website\frontend"
   npm run dev
   ```
   * Access at: `http://localhost:5173`

3. **Terminal 3: Authority Command Portal**
   ```powershell
   cd "d:\Saahay Website\frontend"
   npm run dev:authority
   ```
   * Access at: `http://localhost:5174`

4. **Production Build Validation**
   ```powershell
   cd "d:\Saahay Website\frontend"
   npm run build
   ```
