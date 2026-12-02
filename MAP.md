# App map — Renault Egypt After-Sales Performance Studio

> Read-only reference (does not change app behaviour). Line numbers refer to `src/lib/app.js` at the time of writing and shift with every edit — search by **function name**.

## 1) How to read a number such as 17.1
- **The number before the dot is the tab position in `PAGES` (starting at 1).** So 2 = Overview, 17 = Focus, 18 = History.
- **The number after the dot is the order of the chart or table inside the tab.** It is computed when the page renders and is not written in the code.
- The app has a **Chart finder**: type a number (9.6) or words and it opens that item directly.
- Three tables show the same set of figures: **2.1** (cards in `pageOverview`), **17.1** (`extKeyFigures`) and **18.1** (`histYearSec`). They share `wideVals()` and `extraVals()`.

## 2) The 22 tabs

| # | Tab | Function | Lines | Contains |
|---|---|---|---|---|
| 1 | Comparison | `pageCompareAll` | 3831–3847 | Compare periods / branches / months (comparison engine) |
| 2 | Overview | `pageOverview` | 644–711 | 2.1 period cards, revenue vs budget, revenue by payer, EM/BS/PDI performance, insights |
| 3 | Operations search | `pageOps` | 3876–3940 | Search a job description, then months, models, branches, advisors, km milestones |
| 4 | Customer shows – VTP | `pageVtp` | 2552–2582 | Customers who visited, vehicles shared between branches, Excel export |
| 5 | Forecast & alerts | `pageAlerts` | 2416–2438 | Month-end forecast per unit and the alerts list |
| 6 | Revenue & discount trends | `pageTrends` | 796–822 | Monthly revenue and discount trends, discount by branch |
| 7 | Branch performance | `pageBranches` | 888–928 | Target achievement, EM/BS/cash/warranty per branch, branch calendar |
| 8 | Revenue / work bay & technician | `pageBays` | 3608–3659 | Revenue per bay and technician, unit capacity |
| 9 | Parts | `pageParts` | 3402–3509 | Part categories, cash/warranty, top part numbers, engine oil (litres/kg) |
| 10 | Labour & appointments | `pageLabour` | 2298–2346 | Labour revenue and hours, appointment rate, RO types, advisors |
| 11 | Vehicle models | `pageModels` | 1007–1056 | Top models overall, per branch and per month |
| 12 | Service advisors | `pageAdvisors` | 1057–1084 | Advisor ranking and cards (IDs mapped to names on the Data page) |
| 13 | Customers & accounts | `pageCustomers` | 2347–2403 | Lapsed vehicles, call list, vehicle age, insurance and corporate accounts |
| 14 | PDI & retention | `pagePdi` | 823–867 | Return rate of PDI vehicles by cohort |
| 15 | Service follow-up | `pageFollowup` | 1572–1590 | Follow-up candidates and CSV export |
| 16 | Cash & warranty detail | `pageCwDetail` | 1560–1571 | EM and BS separately: parts and labour (every line) |
| 17 | Focus | `pageFocus` | 1326–1359 | 17.1 key-figures table (extKeyFigures) and top parts |
| 18 | History | `pageHistory` | 1515–1559 | Month x year tables from 2022, and 18.1 (histYearSec) |
| 19 | Output (PPT & PDF) | `pageOutput` | 4234–4273 | Pick tables/charts to export, fast report, saved views |
| 20 | Data & imports | `pageData` | 1604–1623 | DSR uploads, coverage, targets, name mappings, audit log |
| 21 | Team access | `pageTeam` | 1777–1802 | Members and their branch scopes |
| 22 | Service prices | `pagePrices` | 1780–1815 | Price of every service per model (spare parts, labour, other, total LE) read from the service workbooks; works without transaction data |

## 3) Code blocks (the `=====` banners, in order)

| Line | Block | Note |
|---|---|---|
| 63 | state | Global state object A |
| 78 | small UI helpers | toast, busy indicator |
| 94 | local cache (IndexedDB) | Local file cache |
| 103 | cloud | Supabase connection, permissions, audit |
| 352 | data build | rebuild(): builds the data from imported files |
| 428 | filters | Period, branch and activity filters |
| 488 | charts | Shared charts and tables (lineChart, hbars, table, cards) |
| 571 | page: overview |  |
| 795 | page: trends |  |
| 822 | page: PDI & retention |  |
| 857 | shared: revenue rows (revenue · ROs · VTP) |  |
| 881 | page: branches |  |
| 949 | page: models |  |
| 1056 | page: advisors |  |
| 1084 | trends: discount by branch |  |
| 1093 | page: comparison |  |
| 1225 | page: follow-up |  |
| 1226 | page: cash & warranty detail |  |
| 1320 | page: Focus |  |
| 1357 | page: history (month × year tables) |  |
| 1603 | page: data & imports |  |
| 1776 | page: team |  |
| 1789 | render | Page rendering and toolbar |
| 1855 | import workflow | Excel files read in workers and saved |
| 2080 | exports | PPTX / PDF / CSV export |
| 2266 | V2: shared helpers |  |
| 2285 | page: parts |  |
| 2297 | page: labour & appointments |  |
| 2346 | page: customers & accounts |  |
| 2403 | page: forecast & alerts |  |
| 2473 | advisor scorecard |  |
| 2503 | saved views (Output tab) |  |
| 2518 | page: Customer shows – VTP analysis |  |
| 2597 | After-sales fast report (12 slides, PPTX + PDF from one layout) |  |
| 3225 | additions: status groups, revenue lines, daily billing, operating indi |  |
| 3306 | page: parts (categories · cash and warranty) |  |
| 3526 | engine oil consumed (litres and kg) |  |
| 3606 | page: revenue per work bay |  |
| 3655 | comparison engine |  |
| 3810 | page: comparison |  |
| 3844 | page: operations — search & analysis |  |
| 4014 | extra insights (overview, models, PDI & retention, labour, trends) |  |
| 4113 | numbering registry | Numbering of charts and tables (NUM, sec()) |
| 4216 | page: output |  |
| 4291 | chart finder (the app map) | Quick search for any chart or table |
| 4341 | official template export | Excel / PPT export in the Renault template |
| 4825 | events | All click and change handlers (data-act) |
| 5106 | boot | App start-up |

## 4) Large sections that are not tabs
- **Fast report (`fr*`)**: `frSlides`, `frSlidesBudget`, `exportFastReport` — 12-slide PPTX/PDF.
- **Comparison engine**: the `comparison engine` block, then `pageCompareAll`.
- **Engine oil**: `oilCalc`, `oilSections`, `oilSettings`.
- **Drive import**: `driveList`, `driveFetch`.
- **Storage (separate file)**: `src/lib/supashim.js` — implements `window.claude` (db, assets, user) on top of Supabase.

## 5) Other files

| File | Role |
|---|---|
| `src/lib/core.js` | Calculation engine (CORE): summarize, parts, dates |
| `src/lib/supashim.js` | Storage adapter on Supabase |
| `src/lib/style.css`, `shell.html` | Styling and page shell |
| `src/lib/frbg.json`, `spnames.json` | Report background and part names |
| `scripts/build-studio.mjs` | Builds `public/studio.html` |
| `app/api/blob/[id]/route.ts` | Closed (404) — files load from the protected Supabase bucket |
| `supabase/hardening.sql` | Locks down the storage bucket |
