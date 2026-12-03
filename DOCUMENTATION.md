# Renault Egypt After-Sales Performance Studio — Full Documentation

Everything about the app in one place: what it is, how it is built, how every number is calculated, what every tab shows, every setting, every export, and how to run and change it.

> Written from the source code (`src/lib/app.js`, `core.js`, `supashim.js`, `style.css`, `shell.html`, the build script, the Next.js shell and the Supabase SQL). Where something is a judgement or a limitation rather than a fact in the code, it is marked **Note**. For a quick "where is it in the code" index see `MAP.md`.

---

## Contents

1. [What the app is](#1-what-the-app-is)
2. [Architecture and files](#2-architecture-and-files)
3. [Users, roles and security](#3-users-roles-and-security)
4. [The three kinds of input file](#4-the-three-kinds-of-input-file)
5. [How the data is stored and held in memory](#5-how-the-data-is-stored-and-held-in-memory)
6. [Business definitions and rules](#6-business-definitions-and-rules)
7. [Filters, state and what is remembered](#7-filters-state-and-what-is-remembered)
8. [Numbering, Chart finder and Compare](#8-numbering-chart-finder-and-compare)
9. [Tab-by-tab guide (all 22 tabs)](#9-tab-by-tab-guide-all-22-tabs)
10. [Settings and configuration reference](#10-settings-and-configuration-reference)
11. [Exports and reports](#11-exports-and-reports)
12. [Import workflow](#12-import-workflow)
13. [Cloud sync and caching](#13-cloud-sync-and-caching)
14. [Design system](#14-design-system)
15. [Running, building and deploying](#15-running-building-and-deploying)
16. [Known limitations and open items](#16-known-limitations-and-open-items)
17. [Glossary](#17-glossary)

---

## 1. What the app is

A browser-based analytics studio for **Renault Egypt after-sales** (Egyptian International Motors, EIM). It turns the monthly **DSR (Daily Sales Report) transaction exports** and the **monthly target reports** into dashboards, comparisons, alerts and ready-made PowerPoint / PDF / Excel reports for the whole branch network.

What it answers:

- How much did each branch / unit (EM, BS, PDI) bill against its target, month by month and year by year?
- How is revenue split between **labour, parts and other**, and between **cash (customer-pay) and warranty**?
- Which parts, models, service advisors, operations (job descriptions) and customers drive revenue?
- How many vehicles (VTP) and repair orders came in, how fast were they closed, how many discounts were given?
- Which customers have lapsed, which vehicles are due for service, how many PDI vehicles came back?
- What does each service cost per model (service price list, tab 22)?

It is one self-contained web page (`studio.html`) — all calculations run **in the user's browser**. The server side only stores files and documents and authenticates people.

Main users: the Service Manager (administrator — imports data, edits mappings and rules) and read-only members (managers who only look).

---

## 2. Architecture and files

### 2.1 Stack

| Layer | Technology |
|---|---|
| Studio (the real application) | One HTML page built from plain JavaScript, CSS and a shell: no framework. ~660 KB of app code + ~95 KB engine |
| Wrapper | **Next.js 14** (React 18, TypeScript): login page, config route, blob route, serves the built studio |
| Auth, database, file storage | **Supabase** (Auth, Postgres with Row Level Security, Storage) |
| Hosting | **Vercel**, connected to the GitHub repo `eagleaas/renault-performance-studio-supabase` (push to `main` → deploy) |
| Libraries loaded on demand from CDNs | SheetJS (xlsx), JSZip, html2canvas, PptxGenJS, jsPDF; the Supabase client is loaded in the page head |

### 2.2 Repository layout

```
app/                         Next.js shell
  page.tsx, layout.tsx       Redirect into the studio
  login/page.tsx             Supabase email + password sign-in
  supabase-config.js/route.ts  Serves the Supabase URL and anon key to the static page
  api/blob/[id]/route.ts     Closed on purpose (always 404) — files are now read from the private bucket
src/lib/                     The studio source (everything the user sees)
  app.js                     Application layer: state, 22 tabs, import, exports, events (≈5,200 lines)
  core.js                    Engine: parsing, analytics store, targets, retention, follow-up (≈1,150 lines)
  supashim.js                Storage adapter that implements window.claude on top of Supabase
  style.css                  All styling, light and dark themes
  shell.html                 Page skeleton (sidebar, toolbar, content area)
  inter.js                   Inter font data used when drawing exports
  spnames.json               Spare-part names (part number → name) bundled into the app
  frbg.json                  Background images for the "fast report" slides
scripts/build-studio.mjs     Assembles public/studio.html from src/lib/*
public/                      Built bundle (studio.html), static assets (logo, icons), public/lib/inter.js
supabase/schema.sql          Tables, policies and the storage bucket (run once)
supabase/hardening.sql       Makes the storage bucket private and restricts reads to signed-in users
MAP.md                       Index of tabs, functions and code blocks
DOCUMENTATION.md             This file
```

### 2.3 How the page is assembled

`node scripts/build-studio.mjs` (run automatically by `npm run dev` and `npm run build`):

1. Reads `shell.html`; injects `style.css`, `core.js`, `app.js` (with `spnames.json` and `frbg.json` inlined), and `supashim.js`.
2. Wraps it with a head that loads the Supabase client from jsDelivr and `/supabase-config.js`.
3. Writes `public/studio.html`. It checks that `<script>` open/close counts match.
4. Every `String.replace` uses a function replacement so `$1`/`$&` patterns inside the source are never reinterpreted.

### 2.4 Start-up sequence

1. The page loads the Supabase client and `/supabase-config.js`; `supashim.js` installs `window.claude`.
2. `app.js` boots: restores the last tab (`localStorage ps.page` or the URL hash), builds the sidebar from `PAGES`, calls `render()` and `initCloud()`.
3. `initCloud()` asks the shim for `db`, `assets`, `user`, `downloads`, `mcp`; reads `canEdit` / `isOwner` / `me` / `id`; subscribes to the collections (see §13).
4. When the `imports` and `config` collections arrive, `scheduleRebuild()` → `rebuild()`:
   - downloads the stored file assets (chunks) of every transaction import (cached in IndexedDB),
   - builds the analytics store `S` (`C.buildStore`) and the targets `T` (`C.buildTargets`),
   - computes coverage (which months have transaction files / target files),
   - sets the default filter to the newest month, then renders.

If the database capability is missing the app falls back to **"Local session only"** (`A.cloud = 'off'`), in which everything is editable but nothing is saved.

---

## 3. Users, roles and security

### 3.1 Roles

| Role | How it is decided | What they can do |
|---|---|---|
| **Administrator** | `profiles.role = 'admin'` in Supabase (`A.canEdit`) | Import / replace / delete data, edit mappings, rules, targets, advisor names, categories, alerts thresholds; manage member scopes and saved views; everything below |
| **Member** | Any other signed-in user | Read-only: all tabs, filters, comparisons, exports |
| **Viewer** | Signed in but not listed under *Members* | Same as a member with the full network |
| **Local preview** | No cloud database | Treated as admin, nothing persists |

`isAdmin()` = `A.canEdit || A.cloud === 'off'`. To make someone an administrator, run in the Supabase SQL editor:

```sql
update public.profiles set role = 'admin'
where id = (select id from auth.users where email = 'person@example.com');
```

### 3.2 What Supabase enforces (server side, Row Level Security)

- `profiles`: any signed-in user can read; a user can update only their own row.
- `documents` (collections `imports`, `config`, `audit`, `members`, `views`): any signed-in user can **read**; only admins can insert, update, delete.
- `blobs` metadata: readable by signed-in users; admin-only writes.
- Storage bucket `blobs` (the uploaded Excel data, as chunks): **private** after `hardening.sql`; readable only by signed-in users (`authenticated`).
- `/api/blob/[id]` returns 404 for everyone. The page reads the file chunks with the signed-in user's own session instead.
- Sign-ups should be **turned off** in Supabase (Authentication → Sign In / Providers → "Allow new users to sign up") so only users you create can enter.

### 3.3 Branch scope for members

Under **Team access**, an admin can limit a member to certain branches (`members` collection, field `scope`). `applyScope()` then restricts what that member sees: filters offer only "All assigned branches" and calculations use only those branches.

> **Note — important limitation.** Scope is applied **in the browser after all data is downloaded**. It is a convenience, not a security boundary: any signed-in user can technically read every saved import. The page's own text on the Team tab says the same. Real per-branch isolation would need database-level rules (not implemented).

### 3.4 Audit

Every administrative action calls `audit(action, detail)`, which writes to the `audit` collection (time, person, action, detail). The Data tab shows the latest entries (last 60 are subscribed).

---

## 4. The three kinds of input file

The importer inspects each workbook (`C.analyzeWorkbook`) and recognises it by its content, not by its name. Any Excel/CSV can be dropped; unknown files are rejected with a reason.

### 4.1 Transaction export — "DSR achieved" (`kind: txn`)

Recognised by a header row containing **Plant** and **Net price** (or Net value / Net amount) within the first 15 rows. Required columns: `plant`, `order`, `billing`, `net`. Column matching ignores case and punctuation.

| Field in the app | Accepted header names (normalised) |
|---|---|
| Material (part number) | material |
| LOP (line type) | lop — contains "lab" → labour, "part" → parts, anything else → other |
| Plant | plant |
| RO split (appointment / walk-in …) | ro split |
| Activity | EM/BS/PDI |
| VIN | vehicle identification number, vin, chassis no, chassis |
| Order (repair order) | order, ro, ro no, repair order, order no |
| Billed quantity | billed quantity |
| Created on | created on |
| Billing date | billing date, invoice date |
| Service adviser | service adviser/advisor, adviser, advisor |
| Job description | job description, job |
| Model | model, vehicle model |
| Net price | net price, net value, net amount |
| Payer | payer |
| Discount % / value | discount; discount value, discount amount |
| EM/BS, C/W, LV G | em bs, cw, lvg |
| Customer name | (not mapped yet — left empty until the real column heading is confirmed) |

What the parser does to each line:

- Skips completely empty rows; counts every other line; sums net and discount.
- Counts identical duplicate lines (reported, not removed).
- **Billing date repair:** if the billing date is in a later year than *Created On* and more than 180 days after it, the year is replaced by the creation year when that gives a date within 180 days after creation. Fixed lines are counted and listed in the file's review ("date fixes").
- Lines with an unreadable billing date are not imported and are listed as issues (up to 300).
- Groups lines into **one record per day + plant + activity + RO + VIN + model + adviser + C/W + LV G + RO split + payer** and accumulates net, discount, line counts, labour/parts/other net and discount, labour hours (billed quantity of labour lines), creation date, the periodic-maintenance job and its km.
- Keeps separate: part lines by month/plant/activity/payer/part number/model/job (`parts`), part lines linked to their RO (`plines`, for VIN-level part lists), operation lines (`ops`, one row per RO and job description), and lines whose material contains `EX_SRV` (`exsrv`, for the one-off-warranty rule).
- Detects **periodic-maintenance** candidate job descriptions (contain perio / maint / صيان / service / سنوي / سنه) and reads the **km** from text such as "30K Periodic" or "10,000 km".

Result stored per file: the packed groups (asset v5), statistics per month, issues, and the detected period (the month with most lines, plus the month read from the file name).

### 4.2 Target report — "DSR summary" (`kind: target`)

Recognised by a column starting with **Total Budget**. The sheet must give the **month** (cell next to "Month :", or from the file name), **working days** (cell next to "No of days in the month" / "working days", e.g. `12/26` = elapsed/total), and the report date.

Columns read per unit row: Total Budget, Total Actual, prior-year total, Labour/Other/Parts budget and actual, and the prior-year labour/other/parts. Sections after "1-" (numbered rows such as "4- Total Renault — Total Sales") are read as extra lines: counter sales, dealer sales, wholesale sales, sub-total external, grand total parts, total sales.

Smart handling:

- If a Total Budget/Actual cell has no stored result (formula without cached value), it is rebuilt as Labour + Other + Parts and a warning is added.
- If the report's own "Total W/S + B/S" row is a typed number that differs from the sum of the branch rows, the branch budgets are **scaled to that total** (warning shown). Use *Target adjustment by year* to undo or change it.
- Spare-parts and total-sales lines left as formulas are rebuilt the way the report adds them up.
- Unit names are mapped to `Branch EM` / `Branch BS` by rule (body/b-s → BS, otherwise EM). Rows for workshops that never opened ("New Cairo") are ignored; unknown rows are listed so an admin can map or ignore them.
- Values in the report are in thousands: `targetScale` (default 1000) multiplies them.

### 4.3 Service schedule / price workbook (`kind: schedule`)

One sheet per model, recognised by a header row with **Part Name** / **Parts Name**, or with both **Part Number** and **Part Price** (one sheet has a stray character in the first header cell). The file names used so far: `service 1st NOV 2026.xlsx` (older models, 19 sheets) and `new model service 1st NOV 2026.xlsx` (new models, 7 sheets).

Each sheet gives:

- the model name (title row above the header),
- the service milestones in the header (e.g. `10000, 190000`, `8,72,136,120` or packed `40104184` = 40K/104K/184K — the parser unpacks them),
- labour hours per milestone and the labour rate per hour (column "Part Price" of the hours row),
- every spare part with part number, unit price and the amount per milestone,
- the summary rows **Spare Parts, Labour, Other, Total LE**.

The parser stores both the old structure (milestones, interval, part numbers — used by Follow-up and the service-part list) and the new `svc` price block (per milestone: labour hours, parts, labour, other, total, and the part-by-part lines; plus the labour rate). If a workbook has no total row it computes parts + labour + other.

---

## 5. How the data is stored and held in memory

### 5.1 In Supabase

| Table / bucket | Content |
|---|---|
| `documents` collection `imports` | One document per imported file: `kind`, `period`, `fileName`, `hash`, statistics, review info, the list of stored chunk ids (for txn), targets entries (for target), models/schedules (for schedule) |
| `documents` `config` / `main` | The single configuration document (see §10) |
| `documents` `audit` | Administrative history |
| `documents` `members` | Member branch scopes |
| `documents` `views` | Saved Output views (named selections) |
| `blobs` bucket | The big transaction data, stored as gzip/JSON chunks referenced from the import document; read by the page with the signed-in session and cached in the browser's IndexedDB (`ps-cache`) |

### 5.2 In the browser — the analytics store `S`

`C.buildStore(assets, cfg, schedules)` turns all transaction files into column arrays (typed arrays) with one row per RO-group:

- `day`, `ym` (yyyymm), `br` (branch index), `unit` (branch + EM/BS), `act` (0 EM, 1 BS, 2 PDI), `cw` (0 cash, 1 warranty, 2 PDI), `ro`, `vin`, `model`, `adv`, `net`, `disc`, `netL` / `netP` / `netO` (labour / parts / other), `hours`, `discL` / `discP`, `split`, `payer`, `ow` (one-off warranty flag), `per` (periodic maintenance), `km`, `created`, `dl` (lines with discount), `lines`.
- Dictionaries: branches, units, models, advisors (with code/status), VINs, RO keys (branch + order), splits, payers, material codes, plants (with their mapping source).
- `S.P`: the parts table (month × unit × activity × payer × part number × model), each part assigned a **category** and a **service-part** flag.
- `S.O`: operation lines (RO × job description) with net, labour, parts and hours; job descriptions are normalised, grouped (operation groups) and given a km milestone.
- `S.PL`: part lines linked to ROs (VIN-level lists).
- Caches (`_sel`, `_sum`, `_memo`, `_visits`) are cleared on every rebuild.

`A.T` is the targets index: month → unit → budget, actual, prior-year, and labour/parts/other budget and actual.

Every selection (`C.select`) is a list of row indexes; `C.summarize` produces all headline metrics from such a list with stamp arrays (fast distinct counts).

---

## 6. Business definitions and rules

### 6.1 Branches, units, activity

- **Plant → branch.** The plant text is matched by rules: Mohandessin (also Zamalek, inferred), Amerya (amer[iy]a / le garage / marina), Kattamia, Abu Rawash, Smouha, Obour, Mokattam, CFC, Madinaty, Assiut, Zayed (also sheikh), Mobile Workshop, Sohag, and **ZEEKR service lines count under Abu Rawash** (decision of the service manager). An administrator can override any plant (`cfg.plants`). Unknown plants appear as "name (unmapped)" until mapped; "Inferred" mappings are flagged for confirmation.
- **Activity (`act`).** From the *EM/BS/PDI* column: contains PDI → PDI; BS or BODY → BS; EM → EM; otherwise from *LV G*.
- **Unit** = branch + scope (EM or BS). PDI revenue counts **toward the EM unit**, matching the target reports.
- **A.M. Foad rule (`foadRule`, on by default).** At Amerya, repair orders of the advisor A.M. Foad (code 3198) are body-shop work: EM becomes BS (also for their parts lines).
- Standard units with targets: Mokattam EM; Kattamia EM/BS; Abu Rawash EM/BS; Obour EM/BS; Mohandessin, Zayed, CFC, Madinaty, Smouha EM; Amerya EM/BS; Assiut EM.

### 6.2 Payer (cash / warranty)

From the *C/W* column: "warr" → warranty (1); PDI rows → PDI (2); everything else → **cash** (0), which therefore **includes insurance and fleet accounts billed as cash**.

### 6.3 Headline metrics (`C.summarize`)

| Metric | Definition |
|---|---|
| Revenue | Sum of net price of the selected lines |
| Discount | Sum of discount values (source discount values) |
| Gross | Revenue + discount |
| Discount rate | Discount ÷ gross |
| Repair orders (ROs) | **Distinct branch + RO number**, PDI included |
| Car entries | Distinct ROs **without PDI** |
| VTP (vehicles through plant) | **Distinct VINs** in the selection (blank/placeholder VINs excluded; network VTP is not the sum of branches) |
| PDI vehicles | Distinct VINs with PDI lines |
| Discounted ROs | Distinct ROs with at least one discounted line |
| Periodic-maintenance ROs | Distinct ROs flagged as periodic maintenance |
| Labour / parts / other | Net by line type (LOP column) |
| Billed hours | Billed quantity of labour lines |
| Revenue per RO / per vehicle / per working day | Revenue ÷ ROs / VTP / working days of the target reports |
| Appointment ROs / walk-in ROs | From the RO split text (appoint / walk) |
| Repeat vehicles | Vehicles that also came in the 12 months before the period |

### 6.4 Periodic maintenance

A job description counts as periodic maintenance if it matches `periodicInclude` (default: perio, maintenance variants, "service NN km", Arabic صيانة patterns) and not `periodicExclude` (لمبه, lamp, reset). The km (e.g. 30K) is read from the text. Both patterns are editable (regular expressions).

### 6.5 Targets and achievement

- `achievement(S, T, filter, component)` sums, for the selected months, branches and activity scope, the revenue of every unit that **has a target** and that unit's target; achievement = revenue ÷ target.
- Components: total (budget), labour, parts, other — each against its own budget from the target reports.
- Status uses achievement **rounded to 0.1 %**: ≥ 100 % **on target** (green), ≥ 90 % **within 10 %** (amber), below that **below** (red). So 99.96 % shows as 100.0 % and counts as on target.
- Targets are **not split by payer**; achievement covers cash + warranty. PDI has no target of its own.
- Missing target months are listed ("no target report"); units with revenue but no target are listed.
- **Target adjustment by year** (`targetAdj`): per year, mode *increase*, *decrease* or *remove an uplift* by a percentage, optionally only for chosen months. It changes **targets only, never actuals**. A detector flags target files that contain a built-in uplift (budgets typed as whole numbers × 1.1, 1.05 …).

### 6.6 One-off warranty

Lines whose material contains `EX_SRV` at or above a threshold (default EGP 50,000), or whose RO split / payer match the administrator's rules, can be removed from revenue with the filter **"Exclude one-off warranty"** (appears when a rule is defined). Settings: `owExSrv`, `owThreshold`, `owSplits`, `owPayerRe`.

### 6.7 Parts

- Each part number gets a **category** by the first matching rule in order (default: Tyres by size pattern, Batteries `CL-`, Paint materials `LOR-…` or paint job words) — a per-part override beats every rule. Anything else is *service part* (schedule part numbers, prefixes such as `LO-`, admin list, optionally any part on a periodic job) or *other (repair) part*.
- `RN-` numbers are genuine Renault parts; "other part numbers" (LO-, LOR-, CL-, no prefix) are listed separately where the tab distinguishes them.
- Part names come from `spnames.json` plus the schedule files.
- **Oil:** litres = units sold × can size; the oil list (`oils`) defines the codes and can sizes; an oil-change RO = an RO with a 4-L can (a 1-L can is usually a top-up).

### 6.8 Operations (job descriptions)

Every invoice line belongs to an operation (its job description). Descriptions are normalised, several wordings can be merged under one standard name (`opAlias`), each operation falls into an **operation group** by pattern (editable, `opGroups`; `opOverride` pins one operation to a group) and gets a km milestone. "Routine" add-ons recorded on every visit (`opRoutine`: lights check, electric service, general check, wash …) are not counted as extra work.

### 6.9 Days open (same-day closing)

From *Created On* to billing date, PDI excluded; ranked by the share billed the same day.

### 6.10 PDI retention

`C.retention`: for every PDI vehicle, the first PDI date is the start; the window is `quarters × 3` months (default 4 quarters). A return is a later visit of the chosen type within the window. Only vehicles whose window has fully passed (before the latest data date) are **eligible**; the rest are **pending**. Return types: scheduled-maintenance return, any mechanical-service return, warranty-only mechanical visit, body-shop visit. "Same-branch" returns are a subset of network returns. Cohorts are PDI quarters.

### 6.11 Customer retention (tab 13)

Per VIN (PDI events are not visits): **lapsed** = last visit 12–24 months before the latest data date; **at-risk** = last visit 9–12 months ago. Vehicles are counted at the branch of their last visit; the call list is sorted by lifetime spend; at least 12 months of history are needed. Age comes from the **model year coded in the VIN (10th character)**.

### 6.12 Maintenance follow-up (tab 15)

For each vehicle: base = last recognised periodic maintenance (or the PDI date as a delivery proxy). Due date = the earlier of **12 months** after the base, or the **next scheduled mileage** when the vehicle's own km readings give a usage rate (km per day from at least two readings ≥ 30 days apart). Status: **overdue** (due before the latest data date), **soon** (within one month after it), **upcoming**. The schedule per model is matched by name, generation (I–V), engine and automatic/manual; an administrator can pick the schedule per model (`modelSchedule`, `-` = none). Without schedules only the 12-month rule applies.

### 6.13 VTP analysis (tab 4)

Distinct vehicles per branch (or per chosen dimension: plant, model …), new vs accumulated within the period, **shared vehicles** that visited more than one branch (matrix, top combinations, list), with a downloadable Excel and an automatic written summary. Lines billed outside the selected months and date fixes are reported.

### 6.14 Alerts (tab 5)

Default thresholds (editable, `cfg.alerts`): achievement below 90 %, parts achievement below 90 %, branch discount rate above 3 %, advisor discount rate above 5 % (min. 20 ROs), revenue per RO down more than 15 % against the previous period of the same length. Plus data alerts: no transaction file or target report for the previous calendar month, unmapped plants, unknown target rows. Forecast = projected month-end revenue by unit against target from the rate so far.

---

## 7. Filters, state and what is remembered

### 7.1 The toolbar (every tab except Data, Team and Service prices)

| Filter | Options |
|---|---|
| From / To month | Months that have data |
| Group by | Month / Quarter / Year (Trends tab only) |
| Branch | All (or "All assigned branches" for a scoped member) or one branch |
| Activity | EM + BS + PDI, EM + BS, EM + PDI, EM, BS, PDI |
| Payer | Cash + warranty, Cash, Warranty |
| Exclude one-off warranty | Only when a rule exists |
| Reset | Newest month, all branches, all activities and payers |

Some tabs show a note under the toolbar saying which filters apply (for example Focus and Cash & warranty detail split EM/BS and cash/warranty themselves; Customers and Follow-up use the whole history and only the branch filter).

Each tab keeps **its own filters** (`A.fBy`), stored in the browser.

### 7.2 Remembered in the browser (`localStorage`)

`ps.page` (last tab), `ps.fBy` (filters per tab), `ps.topN` (how many items the top charts show), `ps.quick` (quick Output lists), `ps.partsSort`, `ps.cwSort` (sort modes), `ps.partSel` (selected part numbers), `ps.outText` (the Output number list). The URL hash (`#parts`) opens a tab directly. IndexedDB `ps-cache` keeps the downloaded data files.

---

## 8. Numbering, Chart finder and Compare

### 8.1 Numbered items

Every chart, table and key-figure block carries a number in a black badge: `tab.item` (for example `17.1`), sub-items `tab.item.n`. The tab number is the position in the `PAGES` list (1–22). The item number is computed while the tab draws, so it can change when a tab's content changes — always re-check after changing a tab. Some items open folded (`FOLD` list) with a "Show the chart / table" button.

### 8.2 Chart finder

`Ctrl+K` (or the button) opens a search over **every numbered chart and table of every tab**: type a number (`9.6`) or words (`same day`, `RN-`, `warranty labour`) or a tab name; Enter opens the tab, unfolds the item and scrolls to it.

### 8.3 Compare any tab (tab 1)

Pick a tab, then set **side A and side B** (any period, branch, activity, payer). Every numbered item of that tab is drawn twice and paired by number, showing A against B with the change. Presets for B: previous period, same period last year, same as A, swap. A "classic" mode compares branches side by side over months, quarters, halves and years.

### 8.4 Saved views and Output lists

The Output tab turns a typed list of numbers (`1.1, 5.1, 5.6.3, 6.4`) into a report. Lists can be saved as named **views** (shared with everyone, stored in the `views` collection).

---

## 9. Tab-by-tab guide (all 22 tabs)

The sidebar groups: **Summary** (1–2), **Analysis** (3–…), **Customers** (13–…), **Reports & settings** (19–21), **Reference** (22).

### Tab 1 — Comparison (`pageCompareAll`)
Compare any tab for two different selections (see §8.3).

### Tab 2 — Overview (`pageOverview`)
- **2.1 Period cards** — the full set of key figures of the selected period with comparison against last year: Revenue, Target, Achievement, Gap to target, Car entries, VTP, PDI vehicles, Repeat vehicles, Repair orders, Revenue per RO / vehicle / working day, Discount value and rate, Discounted ROs, parts and labour revenue (cash / warranty), parts and labour per RO and per VTP, labour/parts ratio, warranty/cash ratio, oil litres/kg/revenue, labour rate, other revenue — many with an **[EM … + BS …]** split line.
- Labour, parts and other against budget (DSR split) · Revenue by payer · EM, BS and PDI performance · Management insights (generated text: what changed, not why).
- Period comparisons (month, year to date, last year, previous period) · Unit scorecard (DSR) sorted by revenue with achievement and status · Working-day and calendar-day comparison · What drove revenue against last year.

### Tab 3 — Operations search (`pageOps`)
Search an operation (job description) with words, `-word` to exclude. Shows: revenue and ROs by month (last 24, with last year), compare months, top models, by branch, advisors selling it, by km milestone, the matching wordings. Overview of **operation groups**, "What moved against last year", top 30 operations, maintenance by schedule and milestone (8,000 km schedule for new models, 10,000 km for old), extra work sold on maintenance visits, diagnosis visits turned into repairs. Admins can edit groups and aliases at the bottom.

### Tab 4 — Customer shows – VTP (`pageVtp`)
VTP analysis text, VTP by branch / dimension (new vs accumulated), shared-vehicle matrix, share of vehicles seen at another branch, top 12 branch combinations, multi-branch vehicles list; **Excel download** (`vtpXlsx`).

### Tab 5 — Forecast & alerts (`pageAlerts`)
Month-end forecast by unit (▲ = running fast enough), the alert list (thresholds in §6.14), monthly checklist (due on the 2nd working day).

### Tab 6 — Revenue & discount trends (`pageTrends`)
Revenue and discount over time, grouped by month/quarter/year; discount by branch; daily billing of the "To" month against the month before; a **PDF** of the trends.

### Tab 7 — Branch performance (`pageBranches`)
Branch achievement (green ≥ 100 %, amber within 10 %, red below; black tick = target); EM/BS/PDI all branches; cash and warranty all branches; EM by branch; BS by branch; cash by branch; warranty by branch; one card per branch; branch table (ROs, VTP, …); achievement change and status against the previous period; revenue per working day (monthly trend and by branch); entries and calendar tables.

### Tab 8 — Revenue / work bay & technician (`pageBays`)
Revenue per bay by month, branches EM + BS together, bays/technicians/results by unit. Bays per unit come from the configured capacity (`capacity`, `capHours` 8 h); technicians are not provided yet.

### Tab 9 — Parts (`pageParts`)
Parts achievement by branch (cash + warranty) against the parts budget; parts by category (cash/warranty); category share; categories by branch and month; cash and warranty by month; top part numbers (revenue, quantity, RO lines, average unit price); top cash and top warranty part numbers; parts by model; part numbers by model; parts per RO and discount by branch; parts sold by advisor; **service-item price watch** (average unit price by month); **engine oil** by month (litres) and by branch; part numbers by branch (every part with revenue and units). Settings at the bottom: categories, service parts, oil list. Downloads: parts Excel/CSV.

### Tab 10 — Labour & appointments (`pageLabour`)
Labour, parts and other against budget; labour achievement by branch (cash/warranty); billed hours with effective labour rate and hours per car entry; appointment rate (appointment ÷ appointment + walk-in); RO types (RO split); advisors (labour, hours, appointments); labour revenue and hours by month; **days open / same-day closing** by branch; revenue lines against budget with external parts sales (counter, dealer) from the DSR.

### Tab 11 — Vehicle models (`pageModels`)
Top models by revenue and by car entries (top 5/10/15 selectable), top 5 models in each branch and each month, all models, full model table, rising and fading models (≥ 30 vehicles), car entries and VTP per branch (against previous period and last year, per working day and per calendar day).

### Tab 12 — Service advisors (`pageAdvisors`)
Top advisors EM and BS (PDI lines excluded), all advisors, advisors in each branch, advisor table (EM and BS on separate rows), monthly revenue, advisor scorecard cards. Advisor IDs map to names in **Data → Advisor IDs** (add/remove/upload).

### Tab 13 — Customers & accounts (`pageCustomers`)
Lapsed and at-risk vehicles by last branch, call list (CSV download), revenue by vehicle age (VIN model year), model-year detail, top insurance and corporate accounts (payers with ≥ 3 ROs plus every insurer recognised by name), accounts table.

### Tab 14 — PDI & retention (`pagePdi`)
Return rate by PDI cohort (quarter) and detail (PDI count, eligible, returned, same-branch, pending, no recorded return). Choose the window (quarters) and the return type.

### Tab 15 — Service follow-up (`pageFollowup`)
Follow-up candidates (overdue / due within 30 days / upcoming / all) with CSV export, and the maintenance schedules loaded plus the **model → schedule** mapping.

### Tab 16 — Cash & warranty detail (`pageCwDetail`)
For EM and BS separately and for cash and warranty: every RN- part number (chart shows top 15), other part numbers (not RN-), and every labour job description — each with revenue, quantity and sort modes.

### Tab 17 — Focus (`pageFocus`)
- **17.1 Key figures against last year** (`extKeyFigures`): the selected period, the same period last year and the whole of last year, each last-year cell showing its value and the change of the selected period (green better, red worse; for discounts lower is better). Shows: revenue, target, achievement, gap, entries, vehicles, PDI vehicles, repeat vehicles, revenue per RO/vehicle/working day, ROs, discount value/rate/ROs, periodic ROs, working days, oil litres/kg/revenue, parts and labour (cash / warranty), per-RO and per-VTP values with EM/BS split, ratios, other revenue, labour + other.
- Top parts charts: for EM and BS × cash and warranty × revenue and units; the same ranked inside each branch.

### Tab 18 — History (`pageHistory`)
- **18.1 Year by year** (`histYearSec`): each column is one full year from 2022 (and the year to date); in each cell the change against the year before and the value. Contains the same figure set as 2.1 and 17.1.
- Total Renault sales by month (from the target report's "4- Total Renault — Total Sales"), achieved/target/% by month, oil by month, parts, labour, other and labour + other by month against their own targets, and further month × year tables. They follow the branch filter, not the month range or EM/BS filter.

### Tab 19 — Output (PPT & PDF) (`pageOutput`)
Step 1 pick charts (quick lists or the numbered catalogue); step 2 chart options (how many items the top charts show); step 3 build — see §11. Also saved **views** and the **fast report**.

### Tab 20 — Data & imports (`pageData`)
Upload (files, folders, zips, or from Google Drive through the connector), coverage grid (● transactions, T target), saved files with replace/delete, reconciliation (source net vs stored net vs DSR actual), mappings and rules (see §10), target editor, audit history.

### Tab 21 — Team access (`pageTeam`)
Shows your role, scope and name. Admins add members and set their branch scope, remove members.

> **Note.** The explanatory text on this tab still describes access through the "artifact's Share button" (the original hosting model). In this Supabase edition roles come from `profiles.role` and sign-in is by email and password.

### Tab 22 — Service prices (`pagePrices`)
Needs only the service workbooks (no transaction data). **22.1 All models at a glance:** one line per model — interval, labour rate per hour, first service, first regular service, cheapest and most expensive service (heat-coloured green → red across the whole list), number of services. **22.2 onward:** one table per model — columns are the service milestones (1K, 10K · 190K …), rows are labour hours, spare parts, labour, other and a highlighted total with a comparison bar; a collapsible part-by-part table. A model dropdown shows one model. Identical models in both files are shown once. Saved schedules from before the price feature have no prices: upload the workbooks again (offered as "replace").

---

## 10. Settings and configuration reference

All configuration lives in one document, `config/main`, merged over `DEFAULT_CONFIG()`. Only administrators can change it; each change is audited.

| Key | Meaning | Default |
|---|---|---|
| `plants` | Plant text → branch overrides | `{}` |
| `advisers` | Advisor ID → name (editable under Data → Advisor IDs; a name in the source finds its ID the other way) | a built-in list |
| `targetRows` | Target-report row → unit (or `-` to ignore) | `{}` |
| `targetScale` | Multiplier for target values (thousands) | 1000 |
| `targetAdj` | Per-year target adjustment `{year: {mode, pct, months}}` | none |
| `periodicInclude` / `periodicExclude` | Regular expressions that mark periodic-maintenance jobs | see §6.4 |
| `foadRule` | A.M. Foad's Amerya ROs count as body shop | on |
| `modelSchedule` | Model → schedule override (`-` = none) | `{}` |
| `servicePartPrefixes`, `serviceParts`, `servicePartsFromSchedules`, `servicePartsOnPeriodic` | What counts as a service part | `LO-`, none, on, off |
| `partCats`, `partOverride` | Part categories (rules in order) and per-part choices | Tyres, Batteries, Paint |
| `opGroups`, `opAlias`, `opOverride`, `opRoutine` | Operation groups, merged wordings, per-operation group, routine add-ons | defaults |
| `partNames` | Extra part names (also uploadable) | `{}` |
| `oils` | Oil codes and can sizes | list |
| `capacity`, `capHours` | Bays per unit, hours per bay day | per unit values, 8 |
| `owSplits`, `owPayerRe`, `owExSrv`, `owThreshold` | One-off warranty rules | none, '', on, 50,000 |
| `alerts` | Alert thresholds | 0.9 / 0.03 / 0.05 / 0.15 / 0.9 |
| `drive` | Google Drive folder ids for targets, transactions, schedules | set |

Other editable lists: advisor names (add, delete, rename, upload a file), part names (upload a file), plant → branch map, target row map.

---

## 11. Exports and reports

All exports run in the browser and use the official Renault After-Sales template (Inter font, yellow header rows, bold titles, light striping, totals in a lighter yellow).

| Export | From | Content |
|---|---|---|
| **PowerPoint (.pptx)** | Output tab | Cover, optional contents and closing slide, one numbered slide per chart or table; "As in the studio" look (boxes exactly as on screen) or an editable look; optional values table beside bar charts. Wide tables keep the main figure of each cell in PPT/PDF; sub-lines stay in Excel and on screen |
| **PDF** | Output tab | The same slides as a PDF |
| **Excel (.xlsx)** | Output tab | A Contents sheet then one sheet per chart or table, numbers as numbers |
| **Fast report** | Output tab | 12-slide standard deck (agenda, headline figures, achievement & budget, revenue by payer, revenue per RO, change per day, discounts, models, advisors …) with a branch/period selector; a budget variant adds monthly revenue and achievement; PPTX and PDF |
| **Trends PDF** | Trends tab | Revenue and discount trends |
| **VTP Excel** | VTP tab | Branch analysis, shared vehicles, full multi-branch list |
| **Parts Excel / CSV** | Parts tab | Part numbers by branch, selected parts, year rows |
| **Follow-up CSV** | Follow-up tab | The due list |
| **Lapsed CSV** | Customers tab | Lapsed / at-risk call list |
| **Quick lists / views** | Output tab | Saved named selections reloadable by anyone |

Exports of a numbered item use the filters active at the time. Libraries (PptxGenJS, jsPDF, html2canvas, JSZip, SheetJS) are loaded on first use.

---

## 12. Import workflow

1. **Choose files** (Data tab, or the Upload button on any tab for admins): single files, a whole folder (sub-folders by year are fine), or the `.zip` Google Drive makes when downloading a folder. Files can also be pulled from **Google Drive** through the connector (folders configured in `drive`).
2. **Reading:** Excel files are read in background workers, several at once, so the page stays responsive. Each file is hashed (SHA-256) and classified (transaction / target / schedule).
3. **Review (staging):** every file is listed with its kind, period, rows, warnings and conflicts. The default action is chosen for you:
   - new → **import**;
   - same period already saved with a different hash → **replace**;
   - same hash → **skip** (except: a target file saved before "Total Sales" was read, or a schedule file saved before prices were read, is re-imported to add that data);
   - duplicate inside the same batch → skip.
4. **Confirm and save:** a tick-box confirmation, then the file chunks are uploaded to storage and the import document is written. Overlapping months are reported.
5. **Rebuild:** every device receives the change and rebuilds its store.
6. **Reconciliation:** compares the source total, the stored total and the DSR "Total Actual" of the target report for each month (small differences usually come from lines billed after the report date).
7. **Delete:** per file or "delete all of a kind", each behind a confirmation; recorded in the audit.

Months without a transaction file are treated as **missing, not zero**.

---

## 13. Cloud sync and caching

- `supashim.js` implements the interface the studio expects (`window.claude`): `db` (collections and documents with `onSnapshot`), `assets` (upload / read file chunks), `user` (`canEdit`, `isOwner`, `me`, `id`), `downloads`.
- **Change detection:** each collection is polled every **15 seconds** and also updated through **Supabase Realtime**. The app is notified only when the data really changed (the poll once re-rendered the page and wiped what the user was typing; it now compares the data first).
- **Files:** `assets.upload` returns the URL `/_blob/<id>`; the page's fetch wrapper turns that into an authenticated read from the private `blobs` bucket. Downloaded chunks are cached in IndexedDB so later visits are fast.
- **Subscriptions:** `imports`, `config/main`, `audit` (latest 60), `views`, `members`.
- **Performance notes:** typed arrays and stamp-based distinct counting keep summaries fast; selections and summaries are memoised until the next rebuild. First load after a data change is the slow one (downloading and unpacking all chunks); later loads use the cache.

---

## 14. Design system

- **Theme:** light and dark (`data-theme`). Colours are CSS variables: Renault yellow `--yellow #efdf00` and amber `--amber #ffcc33`, blue `#1e22aa`, magenta `#bb28bb`, a 13-colour branch palette (`--c1`…`--c13`), status colours (`--on` green, `--near` amber, `--below` red with their backgrounds).
- **Tables:** every table has a **Renault-yellow header** with dark bold text, a yellow tint on row hover, yellow-tinted total rows and group rows. Status tags (On target / Within 10 % / Below) keep their colours.
- **Service prices tab** adds heat-coloured price pills, coloured rows (parts blue, labour amber, other grey) and a highlighted total with a comparison bar.
- **Components:** KPI cards (`cards`), horizontal bar charts (`hbars`), line charts (`lineChart`), tables (`table`, with an export copy), section blocks (`sec`) with numbered badges, notices, chips, folded items.
- **Responsive:** sidebar collapses to a menu button on small screens; tables scroll horizontally; safe-area padding for phones.

---

## 15. Running, building and deploying

### 15.1 Local

```
npm install
cp .env.local.example .env.local      # NEXT_PUBLIC_SUPABASE_URL, NEXT_PUBLIC_SUPABASE_ANON_KEY
npm run dev                            # builds studio.html, then next dev on http://localhost:3000
```

### 15.2 Changing the app

1. Edit files in `src/lib/` (never edit `public/studio.html` — it is generated).
2. `npm run build:studio` (or `npm run dev`) regenerates it.
3. Commit and push to `main`; Vercel builds and deploys (it runs `build:studio` as part of `npm run build`).

### 15.3 Supabase set-up (once)

1. Create the project; copy the URL and anon key into the environment variables (locally and on Vercel).
2. Run `supabase/schema.sql`, then `supabase/hardening.sql`.
3. Turn off "Allow new users to sign up"; create users in Authentication → Users; promote admins with the SQL above.

### 15.4 Practical tips learned in this project

- GitHub Desktop changes (commit + push) are what trigger deployment; the live address is `…vercel.app/studio.html`.
- After changing parsers (for example adding service prices) existing saved imports keep their old shape; **re-upload the files** so the new data is read.
- Line endings: the repo files use CRLF on Windows; build and run work either way.

---

## 16. Known limitations and open items

| Item | Detail |
|---|---|
| Branch scope is not a security boundary | Applied in the browser; all signed-in users can read all data (§3.3). Database-level branch security would need `members` and the data to be shaped for it |
| Sign-up closed? | Must be confirmed in Supabase settings (not verified from the code) |
| Team tab wording | Still describes sharing through an artifact; should say email + password and `profiles.role` |
| First load time | Downloads and unpacks every saved transaction file; later loads use the IndexedDB cache. Ideas: batched loading with a progress bar, compression, lower memory use |
| Heavy tabs | Overview and History compute many figures; the new shared figure set adds some computation |
| Customer name | The DSR column name is not confirmed, so customer-level lists show VIN/RO only |
| Targets not split by payer | Achievement always covers cash + warranty |
| Numbers shift | Item numbers (e.g. 17.1) are computed at draw time; the Output list and any notes that quote numbers should be re-checked after changing a tab |
| Service prices | Come from the uploaded workbooks as typed; the app does not recalculate prices, it only reads and shows them |
| Local `studio-live.html` copies | Older saved copies of the live file are snapshots, not the source of truth — the GitHub repo is |

---

## 17. Glossary

| Term | Meaning |
|---|---|
| **DSR** | Daily Sales Report — the source of the transaction exports and the monthly target reports |
| **EM** | Mechanical workshop (Entretien Mécanique) |
| **BS** | Body shop |
| **PDI** | Pre-delivery inspection of new vehicles |
| **RO** | Repair order |
| **VTP** | Vehicles through plant — distinct vehicles (VINs) |
| **Car entries** | ROs without PDI |
| **Cash / C** | Customer-pay (includes insurance and fleet billed as cash) |
| **Warranty / W** | Warranty-paid |
| **LOP** | Line type: labour, parts, other |
| **RN-** | Renault genuine part number prefix |
| **LO- / LOR- / CL-** | Oil / paint materials / battery prefixes |
| **Unit** | Branch + EM or BS — the level at which targets exist |
| **Lapsed / at-risk** | Vehicles last seen 12–24 / 9–12 months ago |
| **Cohort** | PDI vehicles grouped by quarter of their PDI date |
| **Schedule** | A model's service plan: km milestones, parts, labour and prices |
| **Staging** | The review list shown before imported files are saved |
| **Scope** | The list of branches a member is allowed to see in the app |
| **RLS** | Row Level Security — Supabase's server-side access rules |
