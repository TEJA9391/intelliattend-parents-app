# IntelliAttend Parent App — Client Demonstration Guide

A plain-language guide to demonstrate the Parent app to a school/client.
No technical setup is needed to follow the walkthrough. Everything shown is real
app behaviour — the demo never relies on invented trips, buses, receipts or links.

---

## What the app is for

IntelliAttend Parent gives a guardian one place to:

- See their child's **school day** (attendance, timetable, homework, report cards).
- Track the **school bus live** — where it is, its ETA and arrival status.
- Review **fees** and download paid receipts.
- Open a **Trip Timeline** — a clean, date-wise view of the child's trips.
- Get **notifications** about the child's bus and school activity.

The app uses the school's existing data. It does not create sample trips or
fake movement — if data is not available, the app says so honestly.

---

## Demo walkthrough (follow these steps)

### 1. Open the app
- Launch **IntelliAttend Parent** on the device.
- The app opens to the login/session gate, then the **Home** screen.
- Point out: in dark mode the screen background stays black while loading —
  no blue or white flash when reopening from recent apps.

### 2. Home tab
- Show the child card at the top.
- Show the **live bus card** with bus number, speed/distance and pickup status.
- Show the quick tiles: Apply Leave, Timetable, Report Card, Homework.
- Show the attendance summary lower down.

### 3. Live bus tracking (tap the bus card)
- Show the **map** with the route from pickup to the school campus/home.
- Point out the three markers: **green = pickup**, **red = destination**,
  **bus icon = live bus position** (only when a trip is active).
- The blue line is the **road route** — it shrinks as the bus approaches, it is
  not a guessed straight line.
- Show **ETA and status**: "On the way", "Reached school/home", etc.
- Show the **Android notification** (pull down the shade): the ETA card with the
  progress bar, driver and call button — it updates from the same live data.
- Tap **fullscreen map** to show the larger view and zoom controls.

### 4. Academics tab
- Show attendance, subjects, timetable, report cards and homework.
- Emphasise that these come from the school's records.

### 5. Fees & receipts
- Open Fees.
- Show that a **paid** row has a small **download icon**.
- Tap it: the app downloads a verified PDF receipt and opens it in the secure
  viewer. (If the school backend has not enabled PDF receipts yet, the app shows
  "receipt unavailable" — it will not show a fake or HTML-as-PDF receipt.)

### 6. Profile → Trip Timeline
- Go to the **Profile** tab and tap **Trip Timeline**.
- Show the header **Trip Timeline** and the compact title.
- Show the **Today / Yesterday / Last Week** selector and the calendar icon at
  top-right. Selected period is highlighted in the app's teal colour.
- Show the selected date/range label.
- When a trip exists for the day, show in order:
  1. Compact **summary** (trips, distance, duration, status).
  2. Large **map** with pickup → destination route.
  3. The **pickup place + distance** strip above the details.
  4. **Trip details** — pickup/destination, actual times, distance, duration,
     last GPS update, and the status pill ("In progress" / "Completed").
  5. **Live tracking** (only for an active trip) — status, movement, ETA,
     last update, stale-data warning.
  6. **Bus & driver details** (expandable) — bus number, route, driver, contact,
     with **Call Driver** and **School Transport** buttons.
  7. **Trip activity** — vertical timeline of recorded events.
  8. **Share Trip / Download Report / Report Issue** action row.
- Demonstrate the buttons:
  - **Call Driver** → confirmation → phone dialer.
  - **School Transport** → confirmation → dials the school's configured contact.
  - **Share Trip** → native Android share sheet with a real trip summary.
  - **Download Report** → generates and shares a PDF of the selected trip.
  - **Report Issue** → bottom sheet with categories and a description; it explains
    clearly that submission needs the backend and is not yet active.
  - Past dates with no records show an honest **"No trips recorded"** state.

### 7. Dark mode / light mode
- Switch between dark and light themes in Profile settings.
- Confirm text and cards remain readable in both.
- Background-and-resume in dark mode: no blue or white flash.

---

## Feature status — ready to show vs. needs backend

### Ready to demonstrate now
- Login/session, child list, guardian profile.
- Home dashboard, quick actions, attendance summary.
- Academics: attendance, timetable, report cards, homework, mentors, leaves.
- Live bus tracking: map, route, ETA, Android ETA notification, status.
- Notifications list (read/star/archive), notices, chat, support tickets/contacts.
- Fees list/verify/confirm; receipt download **only where the backend PDF exists**.
- Trip Timeline: date periods, map, pickup+distance, trip details, live tracking,
  bus & driver, activity, Share Trip (summary), Download Report (local PDF),
  Report Issue (form), dark/light theme.

### Honest "not yet active" items (backend dependency)
| Feature | What the client needs to provide |
|---|---|
| Yesterday / Last Week trip records | Date-wise trip history endpoint (multiple trips/day) |
| Real per-trip recorded route & events | Trip detail + timeline endpoints |
| Download receipt | Verified, parent-scoped PDF receipt endpoint |
| Secure Share Trip link | Server-generated token with expiry + revocation |
| Authorized trip report (server) | Report-generation/download endpoint |
| Report Issue submission | Issue-report endpoint returning a reference number |
| Journey statistics | History data (section intentionally removed for now) |
| Server ETA / exact campus & home coords | Fields in the transit payload |

These are shown in the app as unavailable or empty — never with made-up data.

---

## Talking points for the client

- **Real data only.** The app never fabricates buses, trips, receipts, links or
  statistics. If the backend has no data, the app says so.
- **Child safety & privacy.** Data is scoped to the logged-in guardian's children;
  phone numbers are shown only when authorised and calls need confirmation.
- **Battery-friendly live tracking.** Route is fetched once per trip, not every
  second; the map is not continuously rebuilt; subscriptions are cleaned up.
- **Professional UI.** Apple-inspired minimal cards, app teal accent, blue kept
  only inside the map route, readable in dark and light modes.
- **Delivery path.** The "not yet active" items are backend contracts, not UI gaps —
  the screens are ready and will light up once those endpoints exist.

---

## Setup notes (for the person running the demo)
- Use the configured API base URL in `.env` (development tunnel or production
  `https://api.intelliattend.app`). Do not paste API keys into chat or commit them.
- Debug APK is built to `build/app/outputs/flutter-apk/app-debug.apk`.
- Device used during development: `513eca4e` (install with `adb install -r`).
- Keep the development tunnel/PC running if using the tunnel URL.

For the technical contract behind the "needs backend" items, see
`PARENT_APP_WORKFLOW_AND_REQUIREMENTS.md` and `SERVER_CHANGES_NEEDED.md`.
