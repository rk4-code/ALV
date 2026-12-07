# ZSD_CIM_STATUS_REPORT – version 2.0

Commercial Invoice Manifest Status Report (T-code `ZSD_CIM_STATUS`).
Version 1.0 is still in the repository root, unchanged. This folder has the refactored version.

## Compatibility

| Item | Value |
|---|---|
| Target | SAP ECC 6.0 **EHP8** (SAP_BASIS **7.50**, any SP), any database (AnyDB) |
| Lowest ABAP level used | 7.40 SP08 (comma-separated Open SQL, `@` host variables, `INTO` at the end) |
| Not used | CDS views, AMDP, `ENUM`, CTEs, `SELECT FROM @itab` (all need 7.51 or later, or HANA) |
| MSEG | Read directly. That's correct on ECC. S/4HANA would need `MATDOC` / `NSDM_V_MSEG` instead. |

## Includes

| Include | Content |
|---|---|
| `ZSD_CIM_STATUS_REPORT` | Main program. Each event block only calls `LCL_REPORT`. |
| `ZSD_CIM_STATUS_REPORT_TOP` | Selection screen |
| `ZSD_CIM_STATUS_REPORT_CLS` | Types, interfaces, classes |
| `ZSD_CIM_STATUS_REPORT_TST` | ABAP Unit tests (new include, create it in SE38/ADT) |

## Design

```
LCL_REPORT (UI adapter: the only class that reads screen globals)
 ├─ LCL_ALV_VIEW              SALV output, layout variants
 └─ LCL_CIM_STATUS_SERVICE    business rules, no SQL, no UI
     ├─ LIF_CIM_REPOSITORY    ◄─ LCL_CIM_REPOSITORY   (Open SQL)
     └─ LIF_AUTHORITY_CHECKER ◄─ LCL_PLANT_AUTHORITY  (AUTHORITY-CHECK)
LCL_SELECTION   immutable value object for the selection criteria
LCX_CIM_REPORT  exception class with a user text and a severity (E/W)
LIF_CIM_TYPES   the shared data model
```

* **Single responsibility:** v1 had one singleton class that did screen handling, SQL, authority checks, calculation and ALV. Those are now five classes.
* **Dependency inversion:** the service depends only on interfaces. Its constructor accepts the repository and authority checker as optional parameters and uses the production classes when they're omitted. That's what makes ABAP Unit possible without touching the database.
* **No hidden state:** v1 kept data in singleton buffers and had to clear them between runs. v2 creates a new service for each run, and the data moves between methods as parameters.
* **Errors as exceptions:** business code raises `LCX_CIM_REPORT`. Only the UI adapter turns it into a `MESSAGE`, so the same code works in dialog, background and `SUBMIT` runs.
* **Table-driven ALV columns:** the text, unit and currency settings come from one table instead of repeated calls.

## Performance changes

| Area | v1 | v2 |
|---|---|---|
| CIL + EKPO + EKKO + MARA | 4 statements (3 with FOR ALL ENTRIES) | **1 statement** with `LEFT OUTER JOIN` on full primary keys (1:1, so rows can't multiply) |
| HBOL → CI | FOR ALL ENTRIES packets | **Subquery (semi-join)** that the database runs in one statement |
| ZMM_TR_REC driver | A separate key table was built and sorted | Uses the CI line table directly, which is already unique on `CI_NO`/`CI_LNO` |
| MSEG | Filtered by `MBLNR` + `so_matnr` | Filtered by the exact `MBLNR`+`EBELN`+`EBELP`+`MATNR`, so fewer rows come back |
| Received quantity | Binary search and an inner loop for each transport record | Totalled once (`COLLECT`) into a **hashed** table, so each lookup is O(1) |
| Lookups | `STANDARD` tables + `SORT` + `BINARY SEARCH` | `SORTED`/`HASHED` table keys. No manual `SORT`, and the order can't silently break. |
| Counting each document once | Sorted "done" table per CI line | Comparing with the previous `MBLNR` (rows are already in key order) |
| Authority filter | Read the EKPO buffer and checked `line_exists` for each CI line | Distinct plants → a range of denied plants → one `DELETE … WHERE` |
| Filter order | Authority filter ran after the EKPO/EKKO reads | Runs right after the first read, so every later read has fewer keys |

FOR ALL ENTRIES never runs with an empty driver table. It's guarded in every method that uses it.

### Index prerequisites (same as v1)

* `ZSD_CIL`: secondary index on `MATNR`
* `ZSD_MANIFEST_L`: secondary index on `HBOL`, and `CI` as a key or index field
* `ZMM_TR_REC`: `CI_NO`, `CI_LNO` as leading key or index fields

## Text elements to maintain (SE38 → Goto → Text elements)

Selection texts: `SO_MATNR`, `SO_HBOL`, `P_VARI` (tick "Dictionary ref.").

| ID | Text | ID | Text |
|---|---|---|---|
| 001 | Selection Criteria | c05 | Received QTY |
| 002 | Layout | c06 | Received QTY |
| e01 | Please enter either Material Number or House Bill of Lading. | c07 | Pend. Qty |
| w01 | No records found for the given selection criteria. | c08 | Pending Rec QTY |
| w02 | No authorization to display the selected data. | c09 | Pending Received QTY |
| t01 | Commercial Invoice Manifest Status Report | c10 | Inv. Val |
| c01 | PO Qty | c11 | Invoice Value |
| c02 | PO Quantity | c12 | Invoice Value |
| c03 | Purchase Order QTY | c13 | Tot InvRec |
| c04 | Rec. Qty | c14 | Tot Inv Val Rec |
| | | c15 | Total Invoice Value Received |

Each literal in the source has a text symbol, such as `'PO Qty'(c01)`. If a symbol hasn't been created yet, the literal is shown and the extended check warns about it.

## Unit tests

Run them in SE80 or ADT (`Ctrl+Shift+F10`). They are `RISK LEVEL HARMLESS`, `DURATION SHORT` and don't touch the database. They cover:

* an empty selection is rejected, and "no data" is a warning
* received quantity subtracts reversals (`SHKZG = 'H'`) and ignores other PO items in the same material document
* a material document is counted only once per CI line
* lines in unauthorized plants are removed, and an error is raised when no lines remain
* PO quantity is converted from order unit to base unit (`UMREZ`/`UMREN`)
* manifest and vendor data are mapped to the output

## Behaviour compared with v1

The results are the same, with two deliberate changes:

1. Output rows are sorted by `CI_NO`, `CI_LNO`. v1 used whatever order the database returned.
2. `TRANSPORTID` is the first transport record when sorted by `MBLNR`. v1 effectively did the same thing.

These business rules are carried over from v1 and need functional sign-off (they're also marked `NOTE` in the code):

* When one PO item is split over several CI lines, the pending quantity is calculated against the full PO quantity for each CI line.
* `ZMM_TR_REC` has no `MJAHR`, so if the same `MBLNR` exists in two fiscal years for the same PO item, both are counted.
* The currency comes from `EKKO-WAERS`.
* Lines without a PO item have no plant, so they aren't authority-checked.
