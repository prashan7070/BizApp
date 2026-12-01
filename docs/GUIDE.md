# BizApp – Complete Guide (for non-developers)

BizApp is a mobile ERP for small and mid-sized businesses: sales, stock,
customers, analytics, with bank-grade local security. It is written in
**Flutter** (one codebase → Android + iOS) using the **Dart** language.

---------------------------------------------------------------------------
## 1. Run it on your computer (one-time setup)

1. Install Flutter: https://docs.flutter.dev/get-started/install
   (follow the page for your OS; it also installs Dart). Install Android
   Studio too, for the Android emulator.
2. Open a terminal in this folder (`bizapp/`) and run:

```bash
flutter create . --org com.yourcompany --project-name bizapp   # makes android/ios folders
flutter pub get
dart run build_runner build --delete-conflicting-outputs       # generates database code
flutter run                                                    # starts on emulator/phone
```

`flutter create .` will not overwrite the `lib/` code already here.

3. **Android settings** (required for the fingerprint unlock + encrypted storage):
   * `android/app/build.gradle(.kts)` → set `minSdk = 23`.
   * `android/app/src/main/kotlin/.../MainActivity.kt` → change
     `FlutterActivity` to `FlutterFragmentActivity` (import
     `io.flutter.embedding.android.FlutterFragmentActivity`).
   * `android/app/src/main/AndroidManifest.xml` → add inside `<manifest>`:
     `<uses-permission android:name="android.permission.USE_BIOMETRIC"/>`
     and inside `<application>`: `android:allowBackup="false"` (stops
     the encrypted database being copied by cloud backup without its key).
4. **iPhone settings**: in `ios/Runner/Info.plist` add
   `NSFaceIDUsageDescription` = "Unlock BizApp with Face ID".

In debug mode the app fills itself with **demo data** so every screen has
content. This never happens in release builds.

Build for the stores: `flutter build appbundle` (Android) / `flutter build ipa` (iOS).

---------------------------------------------------------------------------
## 2. Project map

```
lib/
  main.dart                 start-up: open encrypted DB, decide lock state
  app.dart                  routes, auto-lock on background, privacy cover
  core/
    theme/                  colours + fonts copied from your design
    widgets/                reusable pieces: dark card, grey tile, pill tabs,
                            floating black nav bar, avatars, empty states
    database/               tables.dart (schema) + app_database.dart (rules)
    security/               PIN, biometrics, key storage, lockout
    utils/money.dart        money handling (integers, never decimals)
  features/
    auth/      PIN set-up & unlock screen
    home/      dashboard: KPIs, open invoices, stock alerts
    sales/     invoice list, new sale (stock-checked, credit sales)
    inventory/ products, stock in/out, margins
    customers/ customer list with balances owed
    analytics/ weekly/monthly/yearly revenue chart
    settings/  biometrics, lock now, activity log
```

Why this layout: each business area ("feature") lives in its own folder, so
you can add Purchases, Payroll, etc. later without touching the rest.

---------------------------------------------------------------------------
## 3. Database design

Local, **encrypted SQLite** (SQLCipher, AES-256) managed through *Drift*.
All money is stored as **integers in cents** (1250.50 → 125050) so totals
never drift by rounding errors.

```
customers ─┐                       suppliers ─┐
           ├─< sales_orders >─< sales_order_items >─ products >─< stock_movements
users ─────┘        │                                  │
                    └─< payments            purchase_orders >─< purchase_order_items
employees   expenses   audit_logs
```

| Table | Purpose |
|---|---|
| products | SKU, cost, price, current stock, reorder level |
| stock_movements | **Append-only ledger** of every stock change (who/why/when) |
| sales_orders / items | Invoices; item cost is copied at sale time so profit stays correct if costs change |
| payments | Money received, supports part-payment and credit sales |
| customers / suppliers | Contacts; customer balance = Σ(total − paid) |
| purchase_orders / items, expenses, employees | Schema ready; screens in next phase |
| audit_logs | Tamper-evident trail of important actions |

Key safety rules implemented in `app_database.dart`:
* A sale, its stock deduction, payment and audit entry happen in **one
  transaction** – all succeed or none do.
* Stock can never go below zero (`UPDATE … WHERE stock_qty >= ?`).
* Foreign keys are enforced; SKUs and document numbers are unique.
* Schema is versioned (`schemaVersion`) so future updates migrate user data
  instead of wiping it.

---------------------------------------------------------------------------
## 4. Security design

| Threat | Protection |
|---|---|
| Phone stolen / file copied | Database encrypted with a random 256-bit key held in Android Keystore / iOS Keychain |
| Someone opens the app | PIN required (stored only as salted PBKDF2-SHA256 hash, 150k iterations) |
| PIN guessing | Lockout after 5 tries with growing delays; constant-time comparison |
| Shoulder surfing / app switcher | Screen is blanked when app is not in focus |
| Phone left unlocked | App re-locks as soon as it goes to background |
| Convenience | Optional fingerprint/face unlock (PIN remains the fallback) |
| Disputes / fraud | Activity log of sales, stock changes, new records |
| Cloud backup leaking data | Android auto-backup disabled; key never leaves device |

Not yet covered (see roadmap): multi-user logins with roles, remote wipe,
encrypted cloud sync, certificate pinning (needs a server).

---------------------------------------------------------------------------
## 5. Design match

Taken from your screenshot: white canvas, light-grey rounded KPI tiles
(`#F1F2F4`), near-black cards (`#0E0E10`) with a lime progress/accent
(`#8DE63C`), black pill period tabs (Today/Week/Month/Year), a floating black
bottom navigation pill, circular outlined back/action buttons and the
**Space Grotesk** typeface. Edit `core/theme/app_colors.dart` to rebrand.

For store release, download Space Grotesk, put it in `assets/fonts/`,
register it in `pubspec.yaml` and switch off runtime download in
`app_theme.dart` (so the first launch works offline).

---------------------------------------------------------------------------
## 6. Roadmap to "commercial-grade"

Be realistic: a full ERP is months of work. Suggested order:

**Phase 1 (this code, working):** security, sales, inventory, customers,
analytics, audit log, demo data.

**Phase 2 – complete the core:** purchases & supplier bills, expenses, profit
& loss, returns/credit notes, customer payments against old invoices, PDF
invoices + share via WhatsApp, barcode scanning (`mobile_scanner`), CSV/Excel
export, encrypted backup/restore file, multiple currencies & tax (VAT/GST).

**Phase 3 – teams & cloud:** backend (e.g. Supabase/Firebase/own API),
user accounts with roles (Owner / Manager / Cashier / Accountant – the
`UserRole` enum already exists), multi-device sync with conflict handling,
multi-branch stock transfers, push notifications (low stock, overdue).

**Phase 4 – advanced:** offline-first POS with receipt printer (Bluetooth
ESC/POS), demand forecasting & reorder suggestions, payroll & attendance,
bank reconciliation, e-invoicing integrations, AI assistant for questions
like "who owes me the most?".

**Before you sell it:** hire/consult for a security review & penetration
test, privacy policy + terms, local tax-law check for invoices, Google Play
and App Store developer accounts, automated tests & crash reporting.
