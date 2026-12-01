# BizApp – Master Specification (single source of truth)

> HOW TO USE THIS FILE: Put it in the project root (name it `AGENTS.md` or
> keep it as `BIZAPP_MASTER_SPEC.md` and tell the AI to read it first).
> Build ONE module at a time. Never rewrite working code just to restyle it.

---------------------------------------------------------------------------
## 0. Instructions for the AI agent (read first)

- The owner is NOT a developer. Explain what you did in plain language,
  in a short summary after every task.
- Before coding any module: show a short plan, wait for approval.
- After coding: run `flutter analyze` and `flutter test`; fix all issues.
- Never weaken security (section 7). Never change the design tokens (section 4)
  without being asked. Never invent new colours, fonts or radii.
- Money is ALWAYS an integer in minor units (cents). Never `double`.
- Every write that touches more than one table uses ONE database transaction.
- Every user-facing error is friendly, never blames the user, and says how to
  recover. No raw exceptions on screen.
- Every list has loading, empty (with a call-to-action) and error states.
- Commit-sized work: one module per task, with unit tests for business rules.

---------------------------------------------------------------------------
## 1. Product

**BizApp** is a commercial, mobile-first ERP for small and mid-sized business
owners (shops, distributors, service businesses). Goal: an owner can run
sales, stock, purchasing, money and staff from a phone, offline-first,
safely, in minutes without training.

Target users: Owner (full access), Manager, Cashier, Accountant.
Platforms: Android first, then iOS. Portrait only. Phones 360–430 dp wide;
tablets get a centred max-width 600 dp column.

---------------------------------------------------------------------------
## 2. Tech stack (fixed)

| Concern | Choice |
|---|---|
| Framework | Flutter (stable), Dart 3 |
| State | flutter_riverpod 2.x (no code-gen providers) |
| Navigation | go_router with StatefulShellRoute (4 tabs) |
| Database | Drift on SQLCipher (AES-256 encrypted SQLite) |
| Secrets | flutter_secure_storage (Keystore / Keychain) |
| Auth | PIN (PBKDF2-SHA256) + local_auth biometrics |
| Charts | fl_chart |
| Font | Space Grotesk (google_fonts now; bundle assets before release) |
| i18n | intl (English first; structure for Sinhala/Tamil later) |

Later phases: PDF (`pdf`, `printing`), barcode (`mobile_scanner`), Bluetooth
printer (ESC/POS), backend sync (Supabase or custom REST), push notifications.

---------------------------------------------------------------------------
## 3. Architecture

Feature-first folders. UI never talks to SQL directly.

```
lib/
  main.dart            bootstrap (secure key → open DB → lock state)
  app.dart             router, lifecycle auto-lock, privacy cover
  core/
    theme/  widgets/  database/  security/  utils/
  features/<name>/
    <name>_screen.dart       UI
    <name>_logic.dart        pure Dart business rules (unit-testable)
    (providers live next to the screen that uses them)
```

Rules: business rules go in `*_logic.dart` or in `AppDatabase` methods, not in
widgets. Providers are `StreamProvider` over Drift `watch()` queries so every
screen updates live. Dispose every controller. Use `const` wherever possible.

---------------------------------------------------------------------------
## 4. Design system (match the reference screenshot exactly)

Mood: clean, modern, confident. White canvas, soft grey tiles, near-black
hero cards, one lime accent. Lots of whitespace. Large rounded corners.

### 4.1 Colour tokens (`core/theme/app_colors.dart`)
| Token | Hex | Use |
|---|---|---|
| bg | #FFFFFF | screen background |
| tile | #F1F2F4 | KPI tiles, list rows, inputs |
| line | #E3E6EA | borders, dividers, inactive switch track |
| ink | #0E0E10 | primary text, dark cards, primary buttons, nav bar |
| inkSoft | #1D1E22 | inputs/surfaces on dark cards |
| lime | #8DE63C | accent: progress, positive highlight on dark, primary CTA on dark |
| limeDeep | #3F7A2B | lime on light backgrounds |
| positive | #2FA34F | success, "+9%" deltas, "Paid" |
| negative | #E5484D | errors, "-5%" deltas, overdue |
| warning | #E59A1B | low stock, part paid |
| muted | #7D838D | secondary text, captions |

Colour rule (60-30-10): ~60% white, ~30% grey tile + ink, ~10% lime.
Never use gradients except the chart bar fade (lime → ink) inside dark cards.
No glassmorphism, no rainbow buttons, no drop-shadow clutter (use borders).

### 4.2 Typography – Space Grotesk
| Style | Size / weight |
|---|---|
| Screen title | 18 / 600 (centred in header) |
| Hero heading (onboarding) | 32 / 600, tight line height |
| Big number (KPI in chart card) | 28–32 / 600 |
| Tile value | 20 / 600 |
| Section title | 18 / 600 |
| Body | 14–16 / 400–500 |
| Caption / labels | 12 / 400, colour muted |
Max two weights per screen (400/500 and 600).

### 4.3 Shape, spacing, sizing
- Spacing scale: 4 · 8 · 12 · 16 · 20 · 24 · 32. Screen side padding = 20.
- Radii: KPI tile 18 · list tile 20 · dark card 24 · input 16 ·
  bottom sheet 28 (top) · buttons & pills fully rounded (stadium) · avatars circle.
- Buttons: height 56, stadium. Primary = ink bg / white text.
  On dark surfaces the primary becomes lime bg / ink text.
  Secondary = outlined (line border).
- Touch targets ≥ 48 dp. Icon buttons are 48 dp circles, white with a `line` border.
- Bottom space of scrolling screens = 120 (floating nav bar clearance).

### 4.4 Core components (already in `core/widgets/`)
`DarkCard`, `TileCard`, `StatTile` (value + delta % + label), `PillTabs`
(Today/Week/Month/Year; black selected pill; white-pill variant on dark),
`FloatingNavBar` (floating black capsule, 4 icons, selected icon sits in a
lighter circle), `ScreenHeader` (circle back button · centred title · optional
circle action), `Avatar` (initials, stable pastel colour), `StatusChip`,
`LimeProgress`, `SectionHeader` (title + "View all"), `EmptyState`.
Reuse these. Add a new shared widget only if used on 2+ screens.

### 4.5 Motion
Tone: quick, calm, never decorative.
| Event | Spec |
|---|---|
| Tap feedback | ink ripple, 100 ms |
| Tab/pill switch | selected pill slides/fades, 200 ms, easeOutCubic |
| Chart | bars grow from 0 on first load, 500 ms, staggered 30 ms each, easeOutCubic; tap a bar → tooltip label (e.g. "$760") |
| Numbers | KPI values count up once on first appearance, 600 ms |
| Page push | standard platform slide, 300 ms |
| Bottom sheets | slide up 250 ms |
| List items | fade + 8 px slide-up on first load, 40 ms stagger, max 8 items |
| Progress bars | animate to value, 400 ms |
| Lock screen | PIN dots fill instantly; wrong PIN = 2 quick horizontal shakes (250 ms) |
| Loading | skeleton tiles after 300 ms, spinner only for inline actions |
Respect reduced-motion: if `MediaQuery.disableAnimations`, use instant changes.

### 4.6 Accessibility
Contrast ≥ 4.5:1 for text, semantic labels on icon buttons, dynamic text size
up to 130% without overflow, never colour as the only status signal
(chips always carry a word).

---------------------------------------------------------------------------
## 5. Screens and navigation

Bottom tabs (floating nav bar): **Home · Customers · Analytics · More**.

| # | Screen | Layout (top → bottom) | Status |
|---|---|---|---|
| 1 | Onboarding | full-bleed abstract colourful artwork, white rounded sheet at bottom: heading "Turn ideas into progress", subtitle, black "Get started" button; 3 pages max | TO BUILD |
| 2 | Lock / PIN setup | logo, PIN dots, keypad, biometric button, lockout message | built |
| 3 | Home | greeting + settings button · pill tabs (period) · 3 KPI tiles (Revenue, Orders, Unpaid) · "Open invoices" horizontal dark cards (customer, number, progress, due date) · "Stock alerts" list | built |
| 4 | Customers | header + add · list tiles (avatar, name, phone, balance owed/Settled) · add sheet | built; add detail page, statement, search |
| 5 | Analytics | dark chart card (period pills inside, big total + delta, bars Mon–Sun, highlighted bar) · "Top customers" / "Employee activity"-style list with % chips | built |
| 6 | More | 2-column grid of module tiles | built |
| 7 | Sales | header + add · All/Unpaid pills · invoice tiles with status chip | built; add invoice detail, share PDF |
| 8 | New sale | customer dropdown · product search · stepper rows · dark footer with total, amount received, lime "Complete sale" | built; add barcode, discounts, tax |
| 9 | Inventory | search · product tiles (SKU, price, margin, stock chip) · adjust-stock sheet · add-product sheet | built; add categories, batches, barcode |
| 10 | Settings, Activity log | switch tiles | built |
| 11 | Purchases | suppliers, purchase orders, receive stock, pay supplier | TO BUILD |
| 12 | Expenses | categories, add expense, monthly total chart | TO BUILD |
| 13 | Team | staff list with performance %, attendance, payroll | TO BUILD |
| 14 | Reports | P&L, sales by product/customer, stock valuation, aged receivables; export PDF/CSV | TO BUILD |

---------------------------------------------------------------------------
## 6. Data model (Drift tables, all money in cents)

users, customers, suppliers, employees, products, stock_movements (append-only),
sales_orders, sales_order_items (copies unit cost at sale time), payments,
purchase_orders, purchase_order_items, expenses, audit_logs. (Already defined in
`core/database/tables.dart` – extend, never rename existing columns without a
migration.)

Planned additions: product_categories, tax_rates, sales_returns, supplier_payments,
attendance, payroll_runs, business_settings (name, currency, tax id, logo),
devices & sync_queue (for cloud phase), roles_permissions.

Rules: foreign keys ON; unique SKU and document numbers; stock never < 0;
increase `schemaVersion` and write a migration for every schema change;
soft-delete (`isArchived`) instead of deleting rows that have history.

---------------------------------------------------------------------------
## 7. Security requirements (non-negotiable)

1. DB encrypted with SQLCipher; 256-bit random key in Keystore/Keychain.
2. PIN stored only as salted PBKDF2-SHA256 hash (≥150k iterations), constant-time compare.
3. Lockout after 5 wrong PINs with growing delay; biometrics optional, PIN fallback.
4. Auto-lock when app goes to background; blank screen in app switcher.
5. No sensitive data in logs, no `print`, no analytics of business data.
6. Android auto-backup disabled; screenshots blocked on lock + sensitive screens (FLAG_SECURE).
7. Role-based permissions (Owner/Manager/Cashier/Accountant): cashier cannot see
   cost/profit or delete; accountant cannot change stock. Enforced in the data
   layer, not just hidden in UI.
8. Audit log for: sale, payment, stock change, price change, deletion, login failures.
9. Cloud phase: TLS, certificate pinning, per-device tokens, server-side
   authorisation, encrypted backups, remote wipe.
10. Before launch: independent security review and privacy policy.

---------------------------------------------------------------------------
## 8. Advanced feature backlog (priority order)

**Phase 2 – complete core:** purchases & supplier bills · expenses · P&L ·
sales returns/credit notes · payments against old invoices · PDF invoice
+ share to WhatsApp · barcode scan · CSV/Excel export · encrypted
backup/restore · tax (VAT/GST) and discounts · multi-currency formatting.

**Phase 3 – teams & cloud:** multi-user login with roles · multi-device sync
(offline-first, conflict-safe) · multi-branch stock + transfers · push alerts
(low stock, overdue invoices) · customer/supplier statements.

**Phase 4 – advanced:** Bluetooth receipt printing · demand forecast &
auto reorder suggestions · payroll & attendance · bank reconciliation ·
e-invoicing integrations · natural-language assistant ("Who owes me the
most?") · dark mode · Sinhala/Tamil localisation.

---------------------------------------------------------------------------
## 9. Definition of done (per module)

- Matches design tokens and uses shared components.
- Loading / empty / error states present; works with large text.
- Business rules in testable code, with unit tests, passing `flutter test`.
- `flutter analyze` clean.
- Writes are transactional and audited; permissions respected.
- Demo-seed data extended (debug only) so the screen is never empty in dev.
- Short plain-language summary of what changed and how to try it.

---------------------------------------------------------------------------
## 10. Working order (give the agent ONE of these at a time)

1. Get project running (setup, fix analyzer errors).
2. Onboarding + animations polish (section 4.5).
3. Purchases → Expenses → P&L reports.
4. PDF invoices + WhatsApp share + barcode.
5. Roles & permissions + secure backup.
6. Cloud sync.
7. Printing, forecasting, payroll.
