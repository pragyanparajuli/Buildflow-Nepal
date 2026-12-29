# BuildFlow Nepal — Integrated ERP architecture

## Confirmed decisions
- One construction company per workspace in the first release.
- Multiple role-based users: owner, admin, project manager, engineer, accountant, storekeeper, procurement, HR and viewer.
- Nepal localization: NPR, Kathmandu default district, configurable fiscal years and district/fiscal-year rate books.
- DWG and PDF are priority drawing formats; DXF is an internal conversion/processing format.
- Responsive iPhone and desktop browser support.
- Open-source-first; no paid AI/CAD API dependency.

## Modules
1. Company, user access, project assignments and audit history.
2. Project register, WBS, schedules, progress, site diaries and photos.
3. Estimation, BOQ revisions, rate analysis, district rate books and costing.
4. CAD drawing upload/view, DWG conversion, PDF inspection, scale calibration, geometry takeoff and engineer review.
5. BBS, bar marks, cutting lengths, bends, laps, stock lengths and steel summaries.
6. Client contracts, running bills, variations, retention, receivables and payment tracking.
7. Double-entry accounting, chart of accounts, journals, cash/bank, payables and project cost centres.
8. Procurement, suppliers, quotations, purchase requests, purchase orders and receipts.
9. Store and inventory, material receipts/issues/transfers/returns, stock valuation and reorder alerts.
10. HR, employees, attendance, leave, wages and payroll.
11. Management reports: budget vs actual, cash flow, progress, material consumption and project profitability.

## Role matrix (initial)
| Role | Typical access |
|---|---|
| Owner | All modules, company settings, approvals |
| Admin | User and operational administration |
| Project manager | Assigned projects, schedules, site diaries, requests and progress |
| Engineer | Drawings, takeoff, estimates, BBS and technical approvals |
| Accountant | Journals, billing, payments and financial reports |
| Storekeeper | Stock receipts, issues, transfers and stock reports |
| Procurement | Suppliers, quotations, purchase requests and orders |
| HR | Employees, attendance and payroll |
| Viewer | Read-only access to assigned records |

## Connected workflows
- Drawing -> calibrated takeoff -> engineer review -> BOQ item -> estimate revision -> approved project budget.
- BOQ -> material demand -> purchase request -> supplier quotation -> purchase order -> goods receipt -> stock movement -> site issue -> project actual cost.
- Approved BOQ -> measured work progress -> engineer certification -> running bill -> retention/tax -> client receivable -> payment -> accounting journal.
- Attendance/time allocation -> payroll calculation -> approval -> salary journal -> labour cost allocated to project.

## Non-negotiable controls
- Every district rate stores issuing authority, district, fiscal year, publication/effective date and verification state. Do not label unverified values official.
- CAD-derived quantities retain drawing/page/layer/entity/geometry/formula provenance and require human review before BOQ approval.
- Posted journals must balance and should be immutable; corrections use reversing entries.
- Inventory on-hand is derived from append-only stock movements, not manually overwritten balances.
- Approved estimates and contracts are revisioned; prior revisions remain accessible.
- Database permissions enforce access; hiding UI buttons is not security.
- Nepal tax/statutory calculations require current accountant review before production use.

## Build sequence
Build the shared data model and access control, then the main CRUD/approval workflows for every module, then connect the cross-module transactions, then complete advanced CAD recognition and reporting. This develops all modules together without pretending incomplete features are production-ready.
