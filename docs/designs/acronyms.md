# Database Acronym Bridge for `compounds` (`acronyms-acro` and Internal Adapter SPI)

*   **Author:** Jan Haase
*   **Status:** Implemented
*   **Date:** 2026-12-29

--------------------------------------------------------------------------------

## Overview

Chemistry theses, dissertations, and journal manuscripts store chemical names (in one or more languages), formulas, identifiers, and abbreviations (`DCM`, `DMF`, `THF`, `EtOAc`, `NaBH4`) in a `compounds` database (`.bib` or LuaLaTeX TOML), while managing non-chemical abbreviations (`NMR`, `HPLC`, `DFT`, `IR`) in a dedicated acronym package such as `acro` v3. Currently, `compounds` prints chemical abbreviations directly from its registry via `\cname[style=acronym]{dmf}` (inline name only) or `\cmpd[style=acronym]{...}` (compound number plus name) without registering them in `acro`. As a result, authors must duplicate every chemical abbreviation in manual `\DeclareAcronym` blocks to include chemicals in the document's unified List of Abbreviations or to use native `\ac{dmf}` commands in prose.

This design introduces a backend-agnostic internal acronym adapter Service Provider Interface (SPI) (`compounds-acronyms.def`) paired with mutually exclusive opt-in backend modules, starting with `acronyms-acro` (`compounds-acronyms-acro.def`) for `acro` v3. For `acronyms-acro`, `acro`'s own `\printacronyms` produces the unified List of Abbreviations containing both chemical and non-chemical entries, without mutating any `\acsetup` settings. Backend registration stays internal to `compounds-acronyms.def` in v1 (keeping `compounds.sty` free of unloaded-module stubs per [docs/designs/compounds.md §2](./compounds.md#2-module-loading-api--compatibility-hooks)) while decoupling domain logic from `acro` v3 internals so a future `acronyms-glossaries` module or independent multilingual LaTeX acronym package can reuse the adapter when a second backend is added.

## The Problem

Authors writing chemistry documents with `compounds` and `acro` v3 face four recurring failures:

1.  **Duplicate definitions and drift:** Every chemical abbreviation used in prose or reaction tables must be maintained twice—once in `compounds.bib`/TOML (for `\cname[style=acronym]` and `\cmpd[style=acronym]`) and again in `\DeclareAcronym` (for `\ac` and `\printacronyms`). Multilingual names (`Dichlormethan` / `dichloromethane`) drift out of sync across the two definitions.
2.  **Broken bilingual abbreviation lists and prose:** Chemistry theses frequently mix German narrative chapters with an English Methods chapter while printing a unified *Abkürzungsverzeichnis* (`\printacronyms`). `acro` v3 stores one static `short` and `long` string per entry, so a static German declaration expands to German text inside an English chapter. Using `acro`'s built-in `foreign` / `foreign-babel` keys leaks foreign names into inline prose, requires mutating global `\acsetup` (altering non-chemical acronyms), and raises an error in single-language `babel` documents when the secondary language is not loaded.
3.  **Scaling and collision hazards on shared lab databases:** Research groups share 500–1,000+ compound `.bib` files. Eagerly calling `\DeclareAcronym` for every database entry triggers $O(N^2)$–$O(N^3)$ auxlist deduplication inside `acro` v3, allocates thousands of counters and sequences, breaks `loader-toml/freeze-data=true` (pruned `<jobname>.compounds.bib` export of only used compounds), and causes unused lab database entries (such as `ms` for molecular sieves) to collide with author-defined acronyms (`ms` for mass spectrometry).
4.  **Disconnected usage tracking and trial-pass corruption:** Using `\cname[style=acronym]{dmf}` in a reaction table or procedure does not mark `dmf` as used in `acro`, leaving `DMF` missing from `\printacronyms`. Conversely, unguarded integration into `acro` corrupts usage counts during `tabularray` or `amsmath` measuring passes, TOCs, and running headers, or emits nested PDF hyperlinks when `make-links=true` is enabled.

## Goals

*   **Unified List of Abbreviations via `\printacronyms`:** Every used chemical abbreviation from `.bib` or TOML databases appears alongside author-declared non-chemical acronyms inside `acro` v3's `\printacronyms`, with no new list-printing macro in `compounds`.
*   **Zero `\acsetup` mutation:** `compounds` never modifies `acro` settings (`foreign/display`, `locale/display`, list styles, etc.), leaving non-chemical `\DeclareAcronym` entries unaffected.
*   **Dual command support (`compounds` + `acro` commands):**
    *   `\cname[style=acronym]{id}` and `\cmpd[style=acronym]{id}` always print the short form (never expanding on first use) and mark the acronym used in `acro` so it enters `\printacronyms` and subsequent `\ac{id}` calls print the short form.
    *   Non-acronym calls (`\cname{id}`, `\cmpd{id}` without `style=acronym`) do not mark the acronym used and leave it out of `\printacronyms`.
    *   Native `acro` commands (`\ac`, `\Ac`, `\acs`, `\acl`, `\Acl`, `\acf`, `\acuse`, `\acresetall`, `\acshow`) work directly on bridged compound IDs (all user-facing `acro` display commands route through `acro`'s definition check).
*   **Bilingual inline expansion and list formatting:**
    *   Localized `acronym-<lang>` takes precedence over bare `acronym` (bare `acronym` is fallback only).
    *   First-use tracking is global across languages.
    *   Inline `\ac` / `\Ac` resolves dynamically against the active `babel`/`polyglossia` language with chemistry-safe capitalization (`name-cap<suffix>`—an optional pre-capitalized display name field—selected via LaTeX2e's native `\text_case_switch:nnnn`).
    *   `\printacronyms` renders `<short> <long-local> (<foreign-lang> <long-foreign>)` (e.g., `DCM  Dichlormethan (engl. dichloromethane)`), appends `, <short-foreign>` when localized short forms differ (e.g., `EE  Essigester (engl. ethyl acetate, EtOAc)`), renders `(<foreign-lang> <short-foreign>)` when `<long-local>` and `<long-foreign>` match case-insensitively (or `<long-foreign>` is absent) while short forms differ, and omits the parenthesized foreign gloss when both match (or `<long-foreign>` is absent and short forms match).
*   **$O(K)$ scaling and `freeze-data` fidelity:** Only the $K$ used bridged acronyms materialize into `acro` v3 (via two-tier `.aux`-manifest pre-materialization on Pass 2+ and Pass-1 JIT materialization), avoiding `acro`'s $O(N^2)$–$O(N^3)$ eager-declaration overhead and unused-entry collision errors. Entries referenced solely via `\ac{id}` (including across `\acresetall` or float scopes, and including parent-fallback ancestor entries) are preserved by `loader-toml/freeze-data=true` while unused entries remain pruned.
*   **Deterministic IDs, prefixing, and diagnostic errors:** Deterministic sanitization of canonical DB keys (`+`, `:`, `@` to `-`, preserving `[A-Za-z0-9_.-]+` and case), configurable `acronyms/id-prefix` (default empty), optional per-entry `acronym-id`, `acronym-sort`, `acronym-pdfstring`, and `acronym-tag` fields, optional `acronyms/tag` pass-through, hard errors on materialized ID collisions (honoring `acro`'s `case-insensitive` mode) and on materialized acronym entries missing `name`/`name-<lang>`.
*   **Side-effect safety & standalone modularity:** Safe inside `tabularray` and `amsmath` measuring passes, `\printcompoundsoverview` (the `compounds` overview table), TOCs, `@outputpage` running headers, starred/`ref-only` calls, and PDF bookmarks; zero nested PDF hyperlinks; works standalone (`[loader-bib, acronyms-acro]`) without loading `names`; cleanly separates domain logic (`compounds-acronyms.def`) from `acro` v3 internals (`compounds-acronyms-acro.def`).

## Non-Goals

*   Implementing `acronyms-glossaries` (`\newacronym` / `makeglossaries` / `bib2gls`) in this initial release (deferred to a follow-up backend module reusing `compounds-acronyms.def`).
*   Building a custom standalone multilingual LaTeX acronym package inside `compounds` or exposing a public registration macro in `compounds.sty` before a second backend exists (tracked in [Future Improvements](#future-improvements)).
*   Adding a new `compounds` command to print an abbreviation list (list rendering stays with `\printacronyms`).
*   Supporting `acro` v2 (`\usepackage{acro}[=v2]` / `acro2`).
*   Adding database schema fields for custom plural forms (`\acp` uses `acro` v3 defaults).
*   Registering `\DeclareCompoundAlias` aliases as duplicate `acro` entries (aliases resolve to their canonical DB key inside `\cname`/`\cmpd`).
*   Materializing unreferenced database entries for `\acuseall`, `\printacronyms[display=all]`, or `\printacronyms[add=<tag>]` (keeping $O(K)$ scaling unconditional; unused database entries can be explicitly included via `\acuse{<id>}`, while `\printacronyms[include=<tag>]` / `exclude=<tag>` on used entries works out of the box).

## Open Questions

None.

## Critical User Journeys (CUJs)

### CUJ 1: Bilingual Thesis Unified List of Abbreviations via `\printacronyms`

*   **Given:** A KOMA-Script `scrbook` thesis loads `babel` (`[english,ngerman]`), `acro` v3, and `\usepackage[loader-bib,names,acronyms-acro]{compounds}` with `\cmpdsetup{acronyms/foreign-lang=en}` and a `.bib` containing `dcm` (`Dichlormethan` / `dichloromethane`, `DCM`), `etoh` (`Ethanol` / `ethanol`, `EtOH`), and `etoac` (`Essigester` / `ethyl acetate`, `acronym-de={EE}`, `acronym={EtOAc}`), plus manual `\DeclareAcronym{nmr}{short=NMR, long=Kernspinresonanzspektroskopie}`.
*   **When:** The author writes `\ac{dcm}` and `\ac{etoac}` in German Chapter 3, switches to `\selectlanguage{english}` in Chapter 4 (Methods) and writes `\ac{dcm}`, `\Ac{etoh}`, and `\ac{etoac}`, and prints `\printacronyms` in the German front/back matter.
*   **Then:**
    *   In Chapter 3 (German), `\ac{dcm}` prints `Dichlormethan (DCM)` and `\ac{etoac}` prints `Essigester (EE)`.
    *   In Chapter 4 (English), `\ac{dcm}` prints `DCM` (global first-use already consumed), `\Ac{etoh}` prints `Ethanol (EtOH)` (first use, English capitalization), and `\ac{etoac}` prints `EtOAc` (dynamic localized short).
    *   `\printacronyms` prints a single alphabetically sorted list combining `DCM`, `EE`, `EtOH`, and `NMR`, showing `DCM  Dichlormethan (engl. dichloromethane)`, `EE  Essigester (engl. ethyl acetate, EtOAc)`, `EtOH  Ethanol` (identical foreign gloss suppressed), and `NMR` formatted by the author's `\acsetup` without modification by `compounds`.

### CUJ 2: Reaction Tables (`tabularray`) and `compounds` Acronym Calls

*   **Given:** A document uses `tabularray` (`longtblr`) with `\usepackage{acro}` (`make-links=true`), `hyperref`, and `\usepackage[loader-bib,names,quantities,acronyms-acro]{compounds}`.
*   **When:** The author uses `\cname[style=acronym]{dmf}` inside a `longtblr` screening table cell, `\cname{thf}` (full name, no `style=acronym`) in prose, `\cname*[style=acronym]{nmp}` in a caption/starred reference, and later writes `\ac{dmf}` in running prose.
*   **Then:**
    *   `\cname[style=acronym]{dmf}` always prints `DMF` (with no nested PDF `\hyperlink` error), does not corrupt `acro` usage counts during `tabularray` measuring passes, records its page number via `acro` and includes `DMF` in `\printacronyms`, and causes the later `\ac{dmf}` in prose to emit `DMF`.
    *   `\cname{thf}` prints `tetrahydrofuran` and leaves `THF` out of `\printacronyms`.
    *   `\cname*[style=acronym]{nmp}` prints `NMP` directly from `compounds` without materializing `nmp` into `acro` or marking it used.

### CUJ 3: Large Shared Lab Database (1,000 Entries) and `loader-toml/freeze-data=true`

*   **Given:** A manuscript loads a 1,000-entry shared lab `chemicals.toml` under LuaLaTeX with `loader-toml/freeze-data=true` and `acronyms-acro`. The shared database contains an unused entry `ms` (`acronym={MS}`, `name={molecular sieves}`), while the author declares `\DeclareAcronym{ms}{short=MS, long=mass spectrometry}`. The document uses only 15 chemical acronyms, including 3 referenced solely via `\ac{...}` (never via `\cmpd`, `\cname`, or `\cnr`, the compound-number command).
*   **When:** The author compiles the document (Pass 1 and Pass 2).
*   **Then:**
    *   Pass 1 succeeds with no `ms` collision error (direct `\ac{ms}` resolves to the user's `\DeclareAcronym{ms}`, and unused `chemicals.toml` entry `ms` is never materialized) and materializes only the 15 used entries into `acro` via JIT.
    *   Pass 2 pre-materializes the 15 `.aux`-manifest entries before replaying buffered `acro` `.aux` lines and converges with zero rerun warnings.
    *   `<jobname>.compounds.bib` written by `freeze-data=true` contains the 3 `\ac`-only compounds (and all other used compounds) while excluding the 985 unused lab entries.

### CUJ 4: Standalone Usage Without `names` and Error Diagnostics

*   **Given:** A manuscript loads `\usepackage{acro}` and `\usepackage[loader-bib,acronyms-acro]{compounds}` (without `names`), using `\cnr{...}` for compound numbers and `\ac{...}` for solvent abbreviations.
*   **When:** (a) The author compiles with valid entries; (b) two database keys map to the same materialized folded ID (including under `case-insensitive=true`), or (when `names` is loaded) `\cname[style=acronym]`/`\cmpd[style=acronym]` invokes a bridged compound key that collides with a user `\DeclareAcronym`; (c) a materialized database entry defines `acronym` without any `name`/`name-<lang>`; or (d) the user loads `acro` v2 (`[=v2]`) or omits `\usepackage{acro}`.
*   **Then:**
    *   Case (a) compiles with zero errors and no dependency on `compounds-names.def`.
    *   Cases (b), (c), and (d) each fail with a single `compounds` error naming the exact colliding canonical key(s) and folded acronym ID (with active `id-prefix` / `case-insensitive` state), the nameless compound key, or the missing/unsupported `acro` version.

## Technical Plan (Architecture)

### 1. Module Dependency DAG & Separation of Concerns

The feature introduces one internal domain adapter (`compounds-acronyms.def`) and one opt-in backend module (`compounds-acronyms-acro.def`, loaded via `\usepackage[acronyms-acro]{compounds}` or `\usecompoundsmodule{acronyms-acro}`). Both depend downward on `compounds-registry.def` and `compounds-compat-babel.def`, with zero circular dependencies and no hard dependency on `compounds-names.def`.

Arrows point from dependent module to prerequisite (`A ◀── B` means `B` depends on `A`).

```text
compounds.sty  (core-id, core-slots [template slot engine], core-state [lifecycle/aux], compat-hyperref)
  ├── compounds-registry.def  ◀────────────┬── loader-bib  (begindocument/before)
  │    (+ non-marking acronym index,       ├── loader-toml (begindocument/before)
  │     raw getter, resolved-canon str,    │
  │     4 whitelisted acronym-* fields)    │
  ├── compounds-compat-babel.def ◀─────┬───┼── compounds-names.def
  │    (+ expandable BCP/lang helpers) │   │    (optional hook to
  │                                    │   │     compounds-acronyms on style=acronym)
  └── compounds-acronyms.def (internal)◀───┴──┬── compounds-acronyms-acro.def       [opt-in, v1]
       (ID sanitization, O(N) map,            ├── (future) compounds-acronyms-glossaries.def
        expandable short/long/list,           └── (future) external multilingual acronym pkg
        internal SPI, touched tracking,           [mutually exclusive; 2nd registration errors]
        freeze-data sync)
```

*   **Standalone usage without `names`:** Loading `\usepackage[loader-bib,acronyms-acro]{compounds}` auto-loads `registry`, `compat-babel`, and `acronyms`, without loading `names`. `compounds-acronyms.def` never reads private `names` state.
*   **Direct internal driver boundary (no unloaded-module stubs):** `compounds-acronyms-acro.def` loads `compounds-acronyms.def` and defines the 6 internal driver functions (`\__compounds_ac_driver_*`) directly—avoiding keyval registration ceremony or unreachable conflict checks while only one acronym backend ships in v1. `compounds.sty` registers `acronyms-acro` in its opt-in module dispatcher and `unknown-module` list, carrying zero unloaded-module acronym stubs.
*   **User-loaded `acro` + strict v3 guard and shared deactivation:** `compounds-acronyms-acro.def` never calls `\RequirePackage{acro}` (preventing `Option clash for package acro` when `\usepackage[...]{acro}` appears later in the preamble). Instead, during `begindocument/before`, it checks whether `acro` is loaded (`acro-not-loaded` if absent) and verifies `acro` v3 via the major-version constant ($\ge 3$) together with all coupled v3-exclusive internal symbols (rejecting `\usepackage{acro}[=v2]` / `acro2.sty` with `acro-v3-required`). If either check fails, the driver deactivates `compounds-acronyms.def` through a shared deactivation flag so database indexing, `compounds-names.def` hooks, and end-of-document hooks all short-circuit and fall back to plain `compounds` output without halting compilation or causing cascading TeX errors.

### 2. Core Promotions & Module Additions

Five additions to existing modules eliminate code duplication, fix overview gating, and preserve `loader-toml/freeze-data=true`:

1.  **Canonical-to-DB-key serializer (`compounds-core-id.def`):** Promote canonical-to-DB-key serialization (converting internal canonical tuples `main|sub|comps|anns` into database key syntax `main[.sub][+role:key...][@ann...]`) from `compounds-loader-toml.def` to a shared core helper consumed by both `loader-toml` and `acronyms`.
2.  **Non-marking acronym index, unified tokenization & field whitelist (`compounds-registry.def`):**
    *   Extend the field domain table—where `verbatim` fields stay raw catcode-12 strings and `display` fields are retokenized for typesetting—with four optional reserved metadata fields: `acronym-id` (`verbatim`), `acronym-sort` (`verbatim`), `acronym-pdfstring` (`display`), and `acronym-tag` (`verbatim`). All four are excluded from `registry/parent-fallback` (automatic inheritance of missing fields from a compound's parent entry) and round-trip automatically through `loader-toml/freeze-data=true`.
    *   Record every compound that defines a non-blank `display`-domain `acronym` or `acronym-<lang>` field (explicitly excluding the four reserved metadata keys—preventing `acronym-id` / `acronym-tag` from matching Indonesian `id` or Tagoi `tag`—and validating BCP-47 language-tag shape so unrelated fields such as `acronym-notes` are ignored) in a deduplicated acronym-entry sequence without marking entries as accessed.
    *   Unify display-field tokenization into one shared non-marking helper using a fixed document catcode table across all registry callers (preventing active `babel` shorthands from causing Pass-1/Pass-2 cache divergence), and keep non-marking `registry/parent-fallback` ancestor resolution inside `compounds-registry.def`.
    *   Record the exact canonical key that satisfied each `compounds-registry` lookup (either the queried variant or its inherited parent under `registry/parent-fallback=true`) so variant calls resolve to the owning acronym entry.
3.  **Expandable active-language helpers (`compounds-compat-babel.def`):** Reuse `compat-babel`'s existing expandable language-package-loaded predicate (no new `begindocument/before` hook), expose an expandable primary-subtag extractor (`de-AT` $\to$ `de`), and expose expandable active-language helpers returning the normalized exact tag and primary subtag—or empty string when no language package is loaded and no call-site override is set, so callers consistently apply `compounds`'s bare $\to$ `-en` fallback.
4.  **Overview non-recording depth scope (`compounds-overview-list.def`):** Wrap `\printcompoundsoverview` in `core-state`'s existing non-recording depth gate (`\__compounds_norecord_enter:` / `_leave:`) rather than setting only the local flag shared with `\cname`, so overview table rendering is unambiguously distinguishable from normal `\cname[style=acronym]` calls.
5.  **Optional acronym hook & PDF bookmark localization (`compounds-names.def`):**
    *   When `style=acronym` resolves an acronym field (never on `missing-style-field`—the fallback to `name` when a requested style field is absent), pass the winning canonical key, effective language, and already-resolved localized short token list to `compounds-acronyms.def`'s deferred emitter.
    *   In PDF bookmark generation (`regpdf`—the in-memory expandable PDF-string cache populated at `begindocument` for headings), probe `acronym-pdfstring` $\to$ `acronym-<exact>` $\to$ `acronym-<primary>` $\to$ bare `acronym` using the configured or active language.

### 3. Document Lifecycle & Two-Tier `.aux`-Manifest + Pass-1 JIT Materialization

Moving database ingestion (`loader-bib` and `loader-toml`) to `begindocument/before` (ordered after `compounds/state`, the core hook that seals preamble-only commands and aliases) guarantees the registry is populated before LaTeX reads `\jobname.aux`, while two-tier `.aux`-manifest pre-materialization + Pass-1 JIT keeps `acro` registration strictly $O(K)$ (where $K$ is the count of used bridged acronyms) instead of $O(N^2)$–$O(N^3)$ over the entire database.

**Preamble-only configuration requirement:** `\acsetup{case-insensitive}`, user `\DeclareAcronym` declarations, `\LoadCompoundsBib`/`\LoadCompoundsToml`, `registry/parent-fallback`, `acronyms/id-prefix`, and `acronyms/tag` must appear in the preamble (before `begindocument/before`).

```text
Preamble
  \usepackage{acro}                                 (user-loaded; user \DeclareAcronym & \acsetup)
  \usepackage[loader-bib,acronyms-acro]{compounds}  (loads internal adapter & registers acro driver)
  \LoadCompoundsBib{chemicals.bib}                  (queued)
  \cmpdsetup{acronyms/foreign-lang=en, ...}
      │
      ▼
begindocument/before  (BEFORE LaTeX reads \jobname.aux)
  1. [compounds/state]   Seal preamble-only commands & aliases
  2. [loader-bib|toml]   Ingest .bib/TOML databases -> populate registry & acronym-entry index
  3. [acronyms-init/sync] Verify acro v3 (or set shared deactivation flag); O(N) scan of index:
       - compute sanitized & prefixed ID per entry (respecting acro case-folding)
       - build O(1) lookup maps: folded_id -> canon (or deferred collision sentinel)
       - zero acro objects created yet
       - install tag-aware temporary \ACRO replay buffer for \jobname.aux
      │
      ▼
LaTeX reads \jobname.aux  (Pass 2+)
  - \compounds@aux@vI@acused{<folded-id>} records bridged IDs touched in previous pass
  - Incoming \ACRO{...} records are buffered by tag (1-arg global `total-barriers`,
    4-arg `recordpage`, 1-arg `<id>=={<val>}` static properties)
      │
      ▼
begindocument  (after \jobname.aux read; ordered after compounds/core, before acro)
  1. Emit \providecommand\compounds@aux@vI@acused[1]{} rollback guard to \@mainaux
  2. Unwrap \ACRO buffer, declare all still-indexed manifest IDs via acro's declaration path
     (while acro is still in its preamble phase, before acro's own begindocument hook),
     and replay buffered \ACRO records:
       - `total-barriers` replays unconditionally (before acro allocates barrier arrays)
       - `recordpage` (4 args) and `<id>=={<val>}` static records replay iff <id> is declared
         in acro (silently dropping stale records for removed/renamed bridged IDs)
  3. acro freezes recorded usage/pages and allocates per-acronym barrier arrays
  4. Populate in-memory regpdf bookmark cache
      │
      ▼
Document Body
  - Pass 1 & Pass 2+:
      \ac / \Ac / \acs / \acl / \acf / \acuse / \acshow / \cname[style=acronym] / \cmpd[style=acronym]
      -> Pass 1 JIT materializes bridged entry on demand & allocates its barrier array
         (needed when acro's `barriers`—scoped usage-reset regions—are active)
      -> Unguarded Pass-1 AND Pass-2+ references mark the bridged entry `touched`
      -> Guarded calls (tabularray/amsmath measuring, headers, TOC, overview, starred)
         suppress usage/links (and guarded compounds-names calls bypass acro completely)
  - \printacronyms:
      acro sorts and renders unified list (chemical + user acronyms); bridged entries
      render via per-entry expandable dispatchers; zero \acsetup mutation
      │
      ▼
enddocument/afterlastpage  (after \clearpage flushes deferred floats)
  - Write \compounds@aux@vI@acused{<folded-id>} for every entry in the touched list
      │
      ▼
enddocument/afteraux  (ordered BEFORE loader-toml freeze export; .aux re-read ignored)
  - Diff previous-pass manifest vs current touched set -> emit compounds rerun warning on
    mismatch (compensating for acro v3.8 running its rerun check before afterlastpage)
  - For every entry in the touched list, mark the entry (and any parent-fallback ancestor
    that supplied its acronym/name fields) accessed in the registry
  - loader-toml exports pruned <jobname>.compounds.bib (includes \ac-only entries even
    after \acresetall or float-only usage; excludes unused DB entries)
```

*   **Two-flag state model (`materialized` vs. `touched`):** Tracking `materialized` (owned and declared in `acro` by `compounds`) separately from `touched` (referenced in unguarded body execution on Pass 1 or Pass 2+) decouples `.aux` persistence, rerun detection, and `freeze-data` survival from `acro`'s runtime usage counter:
    *   Removing an acronym from the document drops it from `\compounds@aux@vI@acused` on the next pass, so buffered stale `\ACRO` lines are discarded rather than resurrecting deleted entries.
    *   Calling `\acresetall` (which resets `acro`'s usage counter to `0`) or referencing an acronym only inside floats (`\acswitchoff`) still marks it `touched`, preserving it in `loader-toml/freeze-data=true` and preventing Pass-2/Pass-3 `.aux` oscillation. (Starred `\cname*[style=acronym]` calls already mark registry access directly via `compounds-registry` without touching `acro`.)
    *   Entries pre-materialized from Pass 1's `.aux` manifest stay `materialized=true`, `touched=false` until referenced again on Pass 2, so deleting an acronym from the document cleanly drops it from `\compounds@aux@vI@acused` on the very next pass.
*   **Expandable `\acroifusedTF` note:** Because `\acroifusedTF` is expandable, it cannot trigger protected JIT materialization and is intentionally left unhooked; on Pass 1 before an entry is materialized, `\acroifusedTF` returns its false branch safely (and on Pass 2+ evaluates against the pre-materialized entry).

### 4. ID Mapping, Sanitization, Ownership, and Collision Contract

*   **Source key:** For each indexed entry `<canon>`:
    1.  If optional DB field `acronym-id` is present and non-blank after trimming, use its trimmed value as the base ID (must match `[A-Za-z0-9_.-]+`; otherwise raise `invalid-acronym-id`).
    2.  Otherwise, serialize `<canon>` to `main[.sub][+role:key...][@ann...]` and map every `+`, `:`, and `@` character to `-` (preserving `[A-Za-z0-9_.-]+` and original case).
*   **Prefix:** Prepend `acronyms/id-prefix` (default empty; empty value allowed to reset, non-empty validated against `[A-Za-z0-9_-]+`, preamble-only).
*   **Ownership & collision rules (case-aware via `acro`'s active `case-insensitive` setting):**
    *   **Idempotency:** Re-materializing an already bridged ID (`materialized=true`) is an $O(1)$ no-op.
    *   **Intra-DB collisions (deferred sentinel):** During the $O(N)$ index pass, if two DB entries map to the same folded ID, store a collision sentinel recording both canonical keys (and map both canonical hashes to that folded ID) rather than erroring eagerly. If that ID is never materialized (e.g., unused `co` and `Co` in a shared lab `.bib` under `case-insensitive=true`), compilation succeeds unaffected; if materialized, raise `acronym-id-collision` naming both canonical keys, the folded ID, active prefix, and `case-insensitive` state.
    *   **User-declaration ownership & collisions:**
        *   A manual `\DeclareAcronym{ms}` in the preamble owns `ms` (`materialized=false` in `compounds`). Direct `\ac{ms}` resolves to the user's declaration and never enters `compounds` JIT (preserving CUJ 3).
        *   If the author explicitly invokes `\cname[style=acronym]{ms}` or `\cmpd[style=acronym]{ms}` for a bridged DB entry whose folded ID is already declared in `acro` with `materialized=false`, raise `acronym-user-collision` naming the compound's canonical key, the colliding ID, active prefix, and `case-insensitive` state, suggesting `acronym-id` or `acronyms/id-prefix` (satisfying CUJ 4b).
*   **Mandatory `name` check:** At materialization time, verify that the entry has at least one non-blank `name` or `name-<lang>` field (merging `registry/parent-fallback=true` bottom-up across parent keys inside `compounds-registry.def`). If none exists, raise `acronym-missing-name` naming `<canon>` and the acronym ID.

### 5. Expandable Bilingual Engine & `acro` Property Mapping

Materializing an entry pre-populates its tokenized display fields (reusing `compounds-registry.def`'s unified tokenized cache under a fixed document catcode table and aliasing parent-fallback fields under the entry's hash) and pre-computes purified plain-text and Unicode-lowercased comparison strings at protected materialization time using `\text_purify:n` (with local `\ch`/`\ce` optional-argument passthrough, without mutating global `l3text` tables). This preserves `\Ac`/`\Acl` capitalization, alphabetical sorting, `hyperref` PDF bookmarks, `accsupp`, `\printacronyms` list columns, and `\acshow{<id>}` without mutating `\acsetup`. Because `acro` v3 defaults unset alias properties by `e`-expanding their source properties at declaration time (which would freeze the preamble language), `compounds-acronyms-acro.def` supplies both base properties and all 8 alias properties explicitly via purely expandable dispatchers—wrapping resolved display token lists in `\exp_not:v` so `\acshow`'s raw `\iow_term:x` expansion never breaks on formatting or formula macros:

| `acro` Property | Dispatcher Strategy | Behavior |
| :--- | :--- | :--- |
| `short` | Expandable short dispatcher | Uses active `babel`/`polyglossia` language (`acronym-<exact>` $\to$ `acronym-<primary>` $\to$ `acronym`, bare $\to$ `-en` when no language package is loaded, never reading reserved `acronym-id`/`acronym-tag` for `lang=id`/`tag`, and falling back to the sanitized/prefixed `acro` ID if bare `acronym` is absent). |
| `long`, `first-long` | Shared expandable long dispatcher | Resolves `name-<exact>` $\to$ `name-<primary>` $\to$ `name` against active language (bare $\to$ `-en` when no language package is loaded). When `name-cap<resolved-suffix>` exists, emits LaTeX2e's native expandable `\text_case_switch:nnnn` (normal `<name>`, upper, lower, titlecase `<name-cap>`), preserving chemical locants (e.g., `\textit{N},\textit{N}-Dimethylformamide` / `\textit{tert}-Butyl`) across `\Ac`, `\Acp`, `\section{\Acl{...}}` bookmarks, `uppercase/all`, and `uppercase/none` without leaking titlecasing into trailing suffixes or coupling to `acro`'s private uppercase flags. With `iupac` loaded, both properties hold `\compounds_acronyms_long_noexp:n` instead, and bookmarks use `\compounds_acronyms_long_pdf_exp:n` ([iupac.md](./iupac.md), item 13). |
| `list` | Expandable bilingual list dispatcher | Resolves `<long-local>` against the active `babel`/`polyglossia` language at `\printacronyms` (authors switch language via standard `\selectlanguage{...}` before `\printacronyms` so heading, hyphenation, and entries match), using `\text_case_switch:nnnn` for `name-cap<suffix>` when `list/uppercase/first` is active. Normalizes both active and foreign tags to `(exact, primary)` pairs. When `acronyms/foreign-lang` is set and `<foreign-primary>` $\neq$ `<list-primary>`, resolves `<long-foreign>` strictly (`name-<foreign-exact>` $\to$ `name-<foreign-primary>`, plus bare `name` fallback only when `<foreign-primary>` is `en` and `<list-primary>` $\neq$ `en`) and `<short-foreign>` (`acronym-<foreign-exact>` $\to$ `acronym-<foreign-primary>` $\to$ bare `acronym`). Compares pre-purified Unicode-lowercased strings: (1) `<long-foreign>` non-empty & differs, `<short>` matches $\to$ ` (<label> <long-foreign>)`; (2) `<long-foreign>` non-empty & differs, `<short-foreign>` non-empty & differs $\to$ ` (<label> <long-foreign>, <short-foreign>)`; (3) `<long-foreign>` empty or matches, `<short-foreign>` non-empty & differs $\to$ ` (<label> <short-foreign>)`; (4) otherwise omit parenthesized gloss. |
| `sort`, `index-sort` | Expandable sort dispatcher | Prefers explicit `acronym-sort`, else pre-purified plain `short` in the active language at `\printacronyms` (preventing `polyglossia` late-activation freezes). |
| `pdfstring`, `short-acc` | Expandable PDF/accessibility short dispatcher | Prefers purified `acronym-pdfstring`, else pre-purified plain `short` in the active language. |
| `long-acc`, `list-acc` | Expandable plain-long dispatcher | Resolves pre-purified plain long text so `acro`'s alias expansion never freezes preamble language into accessibility attributes. *(Note: when `accsupp` is loaded, `list-acc` emits the local long name without the parenthesized foreign gloss.)* |
| `tag` | Braced `<acronym-tag>` or `acronyms/tag` | Optional; omitted if both are empty. Supports comma-separated `acro` tags (`solvent,polar`), validated for balanced braces and no `#`, always passed braced (`tag = {...}`). |
| `foreign`, `foreign-babel` | **Unset** | Guarantees zero inline foreign leakage, zero `babel` unloaded-language errors, zero empty `()` on suppression, and zero `\acsetup` mutation. |

*   **Bilingual front-matter abstracts:** Because first-use tracking is global across languages, authors writing an English front-matter abstract before a German Chapter 1 should place `\acresetall` after the abstract if Chapter 1 should introduce the German full names on first use.

### 6. Configuration Keys (`\cmpdsetup`)

All configuration keys live under the backend-agnostic `acronyms/...` namespace in `compounds-acronyms.def`:

| Key | Scope | Default | Behavior |
| :--- | :--- | :--- | :--- |
| `acronyms/id-prefix` | Preamble-only (global) | *(empty)* | Prefix prepended to all bridged acronym IDs (`[A-Za-z0-9_-]*`; empty resets). |
| `acronyms/foreign-lang` | Local/document | *(empty)* | Normalized lowercase secondary BCP-47 language tag (e.g., `en`, `en-us`, `de`) for the parenthesized gloss in `\printacronyms`; when empty, foreign glosses are disabled. |
| `acronyms/foreign-label` | Local/document | *(localized map)* | Override prefix inside the foreign gloss (e.g., `engl.`, `English`, or `{}` to omit the label and trailing space). Tracked with an explicit-set boolean so `{}` is distinct from unset. When unset, looks up `(active-primary, foreign-primary)` (`de`+`en` $\to$ `engl.`, `de`+`fr` $\to$ `frz.`, `en`+`de` $\to$ `Ger.`, `en`+`fr` $\to$ `Fr.`, fallback `<foreign-primary>.` including when no language package is loaded). |
| `acronyms/tag` | Preamble-only (global) | *(empty)* | Default `acro` `tag` (or comma-separated tag list) assigned to bridged entries lacking a per-entry `acronym-tag`; validated for balanced braces and no `#` (`invalid-acronym-tag`). |

### 7. `compounds` Call-Site Integration & Single-Gate Side-Effect Matrix

In `compounds`, `\cname` renders only the compound name (wrapped in a compound hyperlink when an anchor exists), whereas `\cmpd` renders a compound number plus a `{name}` template slot where only the number is wrapped in the compound hyperlink. When `compounds-names.def` resolves `\cname[style=acronym]{...}` or `\cmpd[style=acronym]{...}` (and an acronym field is found—never on `missing-style-field` fallback to `name`), it stores a deferred emitter retaining the winning canonical key, the effective language (`names/lang` or call-site `[lang=...]`), and the already-resolved localized short token list.

At typeset time, a single shared context-guard predicate detects trial passes (`tabularray` measuring, `amsmath` `\ifmeasuring@`), TOC/LOF/LOT/`@outputpage` headers, and `\printcompoundsoverview` (via the non-recording depth counter). For guarded `compounds-names.def` calls (including starred/`[ref-only]` and `acro` `\acswitchoff` scopes), the emitter outputs the already-resolved `compounds` short token list directly—never touching `acro`, never materializing starred-only entries, and never writing zero-usage `.aux` records. For active calls, the emitter binds the effective language locally, checks whether `compounds` is inside an outer compound hyperlink (via `compat-hyperref`'s in-hyperlink flag, so `\cmpd[style=acronym]` preserves `acro`'s link when `make-links=true`), and delegates to `acro`'s `\acs` with local `use-only-first=false` (so `\acsetup{use-only-first=true}` does not silence usage recording). Direct raw `\ac{...}` calls on bridged entries are likewise protected against `tabularray`/`amsmath`/header/overview side effects inside `acro`'s definition-check hook (leaving manual user `\DeclareAcronym` entries untouched).

| Execution Context | Condition Checked | Output / `acro` Action | Usage / Page Recorded? | Hyperlink Behavior |
| :--- | :--- | :--- | :--- | :--- |
| Active `\cname[style=acronym]` inside an active compound hyperlink | Inside `compounds` hyperlink; no guard active | `\acs[use-only-first=false, make-links=false]{<id>}` | **Yes** (`used=true`, `usage+1`, shipout `recordpage`) | Outer `compounds` link only (no nested `\hyperlink`) |
| Active `\cname[style=acronym]` (no compound anchor) or `\cmpd[style=acronym]` | Not inside a `compounds` hyperlink; no guard active | `\acs[use-only-first=false]{<id>}` (honors user's `make-links` setting) | **Yes** | `acro` link if `make-links=true` |
| TOC / LOF / LOT / `@outputpage` running header | `compounds` no-link context active | Direct `compounds` short token list (raw `\ac` disables local use & link flags) | **No** | None |
| Starred `\cname*[style=acronym]`, `\cmpd*[style=acronym]`, or `[ref-only]` | Call-site `ref-only` flag active | Direct `compounds` short token list (zero `acro` touch) | **No** | None |
| Inside `\printcompoundsoverview` | `compounds` non-recording depth $> 0$ | Direct `compounds` short token list (raw `\ac` disables local use flag) | **No** | None |
| `tabularray` measuring pass | `tabularray` measuring flag active (if loaded) | Direct `compounds` short token list (raw `\ac` disables local use flag) | **No** | None |
| `amsmath` alignment measuring pass (`align`, `gather`, `multline`) | `amsmath` `\ifmeasuring@` true (if loaded) | Direct `compounds` short token list (raw `\ac` disables local use flag) | **No** | None |
| Inside `acro` `\acswitchoff` scope (floats, `tabularx`, `caption`) | `acro` usage switch off | Direct `compounds` short token list | **No** | None |
| PDF bookmark (`\pdfstringdef`) | Intercepted by `compounds` PDF-string handler | Expandable `regpdf` lookup (`acronym-pdfstring` $\to$ `acronym-<lang>` $\to$ `acronym`) | **No** | Plain PDF string |

*   **Bare `tblr` `measure=hbox` / `measure=vbox` caveat:** In `tabularray`, unset-width `l`/`c`/`r` columns perform a second box evaluation after the measuring flag becomes false under both default `measure=hbox` and `varwidth`'s default `measure=vbox`. Documentation will advise using `\UseTblrLibrary{varwidth}` with `measure=vstore`, `\UseTblrLibrary{hook}`, or fixed-width/`X` columns when combining `acro`'s `single=true` (omitting acronyms used only once) with unset-width `tblr` columns.

### 8. Internal Driver Interface (`compounds-acronyms.def` $\leftrightarrow$ `compounds-acronyms-acro.def`)

`compounds-acronyms.def` keeps the internal driver boundary minimal (6 direct internal functions with zero keyval registration overhead or unused getters) so `acronyms-acro` isolates all `acro` v3 internals while future backends (`acronyms-glossaries` or a standalone multilingual acronym package) can reuse the domain adapter:

*   **Direct internal driver functions (defined by `compounds-acronyms-acro.def`):**
    *   `fold-id`: case-folding helper storing the folded ID into a string variable.
    *   `exists`: predicate checking whether a folded ID is already declared in the backend.
    *   `declare`: materializes one entry (`<orig-id>`, `<canon>`) into the backend.
    *   `use-short`: emits the active short form for `compounds-names.def` given `<orig-id>`, `<canon>`, and `<in-link-bool>`.
    *   `use-disabled`: conditional reporting backend-specific usage suppression (for `acro`: true when `\l__acro_use_bool` is false, e.g., after `\acswitchoff`).
    *   `case-state`: expands to `true` or `false`, the backend's case-insensitivity setting, which error messages show (`\__compounds_ac_driver_case_state:`).
*   **Expandable metadata dispatchers exported by `compounds-acronyms.def`:**
    *   Single-argument expandable active-language dispatchers (`short`, `long`, `sort`, `pdfstring`, `plain-long`) plus the composed bilingual `list` dispatcher (implementing `acronyms/foreign-lang`, `acronyms/foreign-label`, strict foreign lookup, differing foreign short forms, and Unicode case-insensitive duplicate suppression) and tag accessor.

## Alternatives Considered

### Alternative A: Direct `acro`-Only Module Without an Internal Adapter SPI

*   **Pros:** Fewer files in v1 (one `compounds-acronyms-acro.def` plus a hook in `compounds-names.def`) and zero internal adapter boundary.
*   **Cons:** Mixes `acro` v3 private internals with reusable domain logic—non-marking registry scanning, deterministic ID sanitization, `acronyms/*` key handling, bilingual deduplication, and `compounds-names.def` usage hooks—forcing duplication across future `acronyms-glossaries` and any independent acronym package.
*   **Reason for Rejection:** Splitting domain logic (`compounds-acronyms.def`) from `acro` v3 internals (`compounds-acronyms-acro.def`) behind a minimal internal SPI isolates `acro` v3 glue without adding unloaded-module stubs to `compounds.sty`, and allows promoting the internal registration entry point to a public API when a second backend is implemented.

### Alternative B: Populating `acro` v3's Native `foreign` / `foreign-babel` Properties + Global `\acsetup`

*   **Pros:** Reuses `acro`'s built-in `foreign` and `foreign-locale` properties directly.
*   **Cons:** Fails on five independent counts verified against `acro.sty` v3.8: (1) `foreign/display` defaults to `true`, leaking foreign names into inline `\ac`; (2) `list/locale/display` defaults to `false`, hiding `engl.` in `\printacronyms`; (3) `acro`'s built-in locale formatting hardcodes `{\em Engl.}:~` rather than `(engl. ...)`; (4) setting `foreign-babel=english` invokes `\foreignlanguage{english}{...}` and throws a hard `babel` error in single-language German documents; (5) `acro` list templates guard `(...)` on property existence rather than expanded emptiness, printing `Ethanol ()` when duplicate foreign glosses are suppressed. Fixing (1)–(3) via `\acsetup` would mutate global state and alter non-chemical user acronyms.
*   **Reason for Rejection:** Violates the requirement of staying side-effect-free on `\acsetup`, fails in single-language `babel` documents, and leaks foreign glosses into inline prose. Using `acro`'s per-entry `list` property avoids all five defects.

### Alternative C: Eager Registration of All Acronym-Bearing Database Entries (Like `chemmacros`)

*   **Pros:** Simple implementation with zero `acro` v3 internal hooks; Pass-1 `\ac{dmf}` works automatically for every entry in the database.
*   **Cons:** Calling `\DeclareAcronym` inside `begindocument` errors on Pass-2 `.aux` replay and resets `usage` to `0`. Even when moved to `begindocument/before`, eagerly declaring 1,000 shared-DB entries triggers `acro` v3's $O(N^2)$–$O(N^3)$ auxlist deduplication (~35–45 property sets per entry), allocates 1,000 counters + 2,000 sequences + ~45,000 csnames, increases TeX hash-table and memory footprint, and causes unused lab database entries (such as `ms` for molecular sieves) to raise hard collision errors against manual user acronyms.
*   **Reason for Rejection:** Fails the $O(K)$ scaling goal and introduces unused-entry collision errors on shared lab databases.

### Alternative D: `.aux`-Lazy for `compounds` Calls + Explicit `\RegisterCompoundAcronyms{...}` for Direct `\ac`

*   **Pros:** Achieves $O(K)$ compile time and avoids hooking `acro` v3 internal commands.
*   **Cons:** Forces authors to manually list every compound ID they intend to invoke directly via `\ac{...}` in the preamble, reintroducing partial duplication with `.bib`/TOML databases and producing Pass-1 undefined-acronym errors whenever an author forgets to add a new solvent to the allowlist.
*   **Reason for Rejection:** Two-tier `.aux`-manifest + Pass-1 JIT achieves the same $O(K)$ scaling while letting `\ac{dmf}` work automatically on Pass 1 behind a strict `acro` v3 version guard.

### Alternative E: Static Single-Language `acro` Declarations (Dropping Dynamic Active-`babel` Expansion and Bilingual Lists)

*   **Pros:** Avoids expandable dispatchers, capitalization bridging, and case-insensitive foreign deduplication.
*   **Cons:** Fails the bilingual thesis workflow (German narrative chapters + English Methods chapter): `\ac{dcm}` expands to German inside English prose, and `\printacronyms` cannot display `DCM  Dichlormethan (engl. dichloromethane)` or differing foreign short forms (`EE  Essigester (engl. ethyl acetate, EtOAc)`).
*   **Reason for Rejection:** Bilingual active-`babel` inline expansion and bilingual list glosses are core requirements of the feature.

### Alternative F: Module Naming `compat-acro` or Bare `acro`

*   **Pros:** Bare `acro` is 4 characters long and avoids `"acronyms-acro"` repetition.
*   **Cons:** `compat-*` in `compounds` is strictly reserved for internal, non-opt-in adapters (`compat-hyperref`, `compat-babel`). Bare `acro` breaks the `<domain>-<backend>` family naming pattern (`loader-bib`/`loader-toml`, `overview-list`/`overview-tabularray`), obscures mutual exclusivity with future `acronyms-glossaries`, and disconnects the module name from the `acronyms/...` `\cmpdsetup` namespace.
*   **Reason for Rejection:** `acronyms-acro` (`compounds-acronyms-acro.def`) maintains `<domain>-<backend>` naming symmetry.

### Alternative G: Implementing `glossaries` / `bib2gls` or a New Standalone Multilingual Acronym Package in v1

*   **Pros:** Avoids `acro` v3's static single-language design and internal JIT hooks (in the case of a custom package) or covers `glossaries` users immediately.
*   **Cons:** Expanding v1 scope to `glossaries` (`makeglossaries`/`bib2gls` external toolchain) or authoring a standalone LaTeX acronym package delays `acro` v3 integration and mixes independent package boundaries into `compounds`.
*   **Reason for Rejection:** `acronyms-acro` ships first; `acronyms-glossaries` is deferred as a second backend module on the same internal adapter, and a dedicated independent multilingual LaTeX acronym package is tracked as a separate future project.

## Non-Functional Requirements

*   **Performance & Scaling:**
    *   $O(N)$ non-marking index pass over acronym-bearing database entries in `begindocument/before` (one hash-table csname per eligible entry; zero TeX counters, zero sequences, zero display rescanning on unused entries).
    *   $O(K)$ `acro` materialization where $K$ is the count of used bridged acronyms (avoiding `acro` v3's $O(N^2)$–$O(N^3)$ auxlist deduplication overhead on 1,000-entry databases). Target: 1,000-entry `.bib` with 20 used acronyms adds $< 0.75\,\text{s/pass}$ over baseline `compounds` + `acro` (raised from 0.5 s on 2027-01-01: `acro`'s own processing of 20 acronyms takes about 0.31 s of that).
*   **Cross-Engine & Baseline Compatibility:**
    *   Must pass across `pdfLaTeX`, `XeLaTeX`, and `LuaLaTeX` on LaTeX2e `2023-11-01`+ (TeX Live 2024+) using non-regex `expl3` only (`l3regex` remains forbidden across `src/*.sty` and `src/*.def`).
    *   Requires `acro` v3 (major version $\ge 3$ with all coupled v3-exclusive internals present); rejects `acro` v2 (`[=v2]`) and missing `acro` with diagnostic errors and deactivates via a shared flag without halting compilation or causing cascading TeX errors.
*   **Backward Compatibility & Isolation:**
    *   Zero impact on existing documents that do not load `acronyms-acro`: moving `loader-bib` and `loader-toml` from `begindocument` to `begindocument/before` must preserve all existing preamble alias, `.aux` replay, `regpdf` bookmark, and `freeze-data` invariants and pass all 15 existing `l3build check` suites.
    *   Zero `\acsetup` calls anywhere in `src/`; non-chemical user `\DeclareAcronym` entries behave identically with or without `acronyms-acro` loaded.
    *   Disabling `acronyms-acro` on a subsequent run without deleting `.aux` must never error (via `\providecommand` `.aux` guard).
*   **Observability & Debuggability:**
    *   All hard errors (`acronym-id-collision`, `acronym-user-collision`, `acronym-missing-name`, `invalid-acronym-id`, `invalid-acronym-tag`, `acro-not-loaded`, `acro-v3-required`, `key-preamble-only`) report exact canonical DB key(s), computed/folded ID, and active configuration state.
    *   `\acshow{<id>}` expands `short`, `long`, and `list` without TeX errors or stray tokens for bridged entries.

## Risks & Mitigations

| Risk | Failure Mode | Mitigation |
| :--- | :--- | :--- |
| **`acro` v3 internal coupling** | A future `acro` v4 (or minor v3.x) release could rename private internals (`\acro_check_definition:nT`, `\__acro_use:n`, `\__acro_aux_recordpage:`, barrier/use variables). | Isolate all `acro` internals inside `compounds-acronyms-acro.def`; verify major version $\ge 3$ and every coupled internal csname (10 symbols and 2 runtime hooks are checked) during `begindocument/before`, invoking shared deactivation on mismatch. The adapter also uses `\ACRO`, writes `acro`'s attribute storage `____acro_attribute_<prop>::<id>:` for `sort`, `index-sort`, `pdfstring`, `short-acc`, `long-acc` and `list-acc` (with `iupac` also `long` and `first-long`), and replaces `\__acro_pdfstring_upper:n` inside bookmarks. These are not in the guard: if `\__acro_pdfstring_upper:n` is missing, bookmarks use `acro`'s own output. |
| **Keyval injection from raw DB fields** | Unbalanced braces or `#` inside `acronym-tag` or `acronyms/tag` could corrupt `\acro_declare_acronym:nn`'s keyval payload. | Validate `acronyms/tag` and `acronym-tag` for balanced braces and no `#` (`invalid-acronym-tag`), and always pass braced `tag = {#1}` into `\acro_declare_acronym:nn` (which safely neutralizes commas and `=`). |
| **`\printacronyms[display=all]` / `add=<tag>` expectation** | Authors expecting `\printacronyms[display=all]` or `add=<tag>` to pull in unreferenced database entries will see only referenced bridged entries alongside manual declarations. | Keep $O(K)$ scaling unconditional (preventing accidental 1,000-entry dumps and unused-entry collisions); document `\acuse{<id>}` for forcing specific unused database entries and note that `include=<tag>` / `exclude=<tag>` on used entries works out of the box. |
| **Bare `tblr` `measure=hbox` / `measure=vbox` double evaluation** | Unset-width `l`/`c`/`r` columns evaluate cells twice after the measuring flag becomes false, incrementing `acro` usage twice (affecting `single=true`). | Guard `tabularray` measuring in the shared context gate and document `\UseTblrLibrary{varwidth}` with `measure=vstore`, `\UseTblrLibrary{hook}`, or fixed-width/`X` columns when combining `single=true` with `tblr`. |
| **Raw `\ac` inside `tabularray`, `amsmath`, or `\MakeUppercase`** | Manual non-bridged `\ac{nmr}` relies on `acro`'s native patches (which do not patch `tabularray`/`amsmath`); `\MakeUppercase{\ac{...}}` alters argument keys or breaks unguarded `acro` macros in all-caps contexts (such as running headers). | Protect bridged `\ac{dmf}` automatically via the shared context gate in `acro`'s definition-check hook; document the bridged-vs-manual asymmetry, using `\Ac` for sentence-initial capitalization, and `\NoCaseChange` / `acro`'s case-change controls for all-caps contexts. |
| **Fixed document catcode table for `.bib`/TOML display fields** | Rescanning display fields under a fixed document catcode table prevents Pass-1/Pass-2 divergence on active `babel` shorthands, but means active `babel` shorthands (e.g., `"-`, `"a`) inside `.bib`/TOML fields are not activated. | Document that `.bib`/TOML display fields should use standard LaTeX commands or UTF-8 characters rather than active `babel` shorthands. |
| **Loader relocation to `begindocument/before`** | Moving `loader-bib` and `loader-toml` before `.aux` reading could break preamble aliases, `regpdf` ordering, or `compounds-registry.def` hook rules. | Order both loaders `after compounds/state` in `begindocument/before`, update `begindocument` hook rules in `compounds-registry.def` and the loaders, and gate the loader-relocation change on passing all 15 existing 3-engine + LuaLaTeX `l3build check` suites before implementing `acronyms-acro`. |

## Additional Resources

*   **Core `compounds` design specification:** [docs/designs/compounds.md](./compounds.md)
*   **Existing `compounds` runtime modules:** `src/compounds.sty`, `src/compounds-core-id.def`, `src/compounds-core-state.def`, `src/compounds-registry.def`, `src/compounds-compat-babel.def`, `src/compounds-compat-hyperref.def`, `src/compounds-loader-bib.def`, `src/compounds-loader-toml.def`, `src/compounds-names.def`, `src/compounds-overview-list.def`
*   **Reference external package sources inspected:** TeX Live 2026 `acro.sty` (v3.8), `acro2.sty` (v2.11d), `tabularray.sty` (2025C), and `l3text-case.dtx`

## Future Improvements

*   **`acronyms-glossaries` module (`compounds-acronyms-glossaries.def`):** Second opt-in backend implementing the same adapter via `\newacronym` (adding eager `lazy=false` or `docdefs=restricted` support once a real consumer validates the contract) for `glossaries` / `glossaries-extra` + `makeglossaries` workflows.
*   **Public SPI promotion & independent multilingual LaTeX acronym package:** Once a second acronym backend or standalone multilingual LaTeX acronym package is implemented, add mutual-exclusivity registration (`acronyms-backend-conflict`) and promote a versioned public entry point (`\compounds_acronyms_register_backend:nn` with `api-version`) in `compounds.sty` alongside structured per-language getters so external packages can plug in directly—eliminating reliance on `acro` v3's internal JIT hooks.
*   **Optional `tabularray` `hook` integration:** If `tabularray` adds stable public measuring guards for bare `measure=hbox` `l`/`c`/`r` columns, extend the shared context gate automatically.

--------------------------------------------------------------------------------

## Detailed Implementation Plan

Implementation is organized into four sequential phases with explicit `l3build check` checkpoints after Phases 1 and 3 and a final verification plan in Phase 4. (Test file prefix `m5-` denotes Milestone 5: Acronym Bridge.)

### Phase 1: Core Infrastructure, Registry, Language Helpers, Overview Gate & Loader Hook Migration

#### 1. `src/compounds-core-id.def` (Modify)
*   **Type / Scope:** Core canonical ID parser & serializer.
*   **Proposed Changes:**
    *   Promote canonical-to-DB-key serialization from `compounds-loader-toml.def` to public core SPI `\compounds_id_canon_to_db_key:nN {<canon>} <str-var>`, deterministically producing `main[.sub][+role:key...][@ann...]` from `main|sub|comps|anns` without `l3regex`. Explicitly declare any local scratch sequence used.

#### 2. `src/compounds-registry.def` (Modify)
*   **Type / Scope:** Internal variant-aware chemical metadata registry.
*   **Proposed Changes:**
    *   Whitelist four new fields in `c__compounds_dom_*_str`: `acronym-id` (`verbatim`), `acronym-sort` (`verbatim`), `acronym-pdfstring` (`display`), and `acronym-tag` (`verbatim`).
    *   Exclude `acronym-id`, `acronym-sort`, `acronym-pdfstring`, and `acronym-tag` in `\__compounds_reg_can_fallback:n` so variant entries do not inherit another entry's override ID or metadata.
    *   Add `\g__compounds_reg_acronym_canons_seq` (plus per-hash deduplication bool) populated inside `\__compounds_reg_put_fast:nnnn` and `\__compounds_reg_store_raw:nnn` whenever a non-blank field satisfies: `\str_if_eq:VnT \l__compounds_reg_domain_str { display }`, NOT in `{acronym-id, acronym-sort, acronym-pdfstring, acronym-tag}`, and equals `acronym` or `acronym-<lang>` where `<lang>` matches BCP-47 language-tag shape (2–3 ASCII letters, optionally followed by `-<alnum>` subtags, validated without `l3regex`).
    *   Expose non-marking SPIs:
        *   `\compounds_registry_map_acronym_entries:n {<code with #1=canon>}` (iterates `\g__compounds_reg_acronym_canons_seq` without calling `\__compounds_reg_mark_accessed:n`).
        *   `\compounds_registry_get_raw:nnNTF {<canon>} {<field>} <str-var> {<T>} {<F>}` (promoted from `\__compounds_reg_get_raw:nnNTF`; reads raw catcode-12 strings without retokenizing or marking accessed). The adapter ended up not needing it; the function stays as public registry API.
        *   `\compounds_registry_ensure_tokenized_nomark:nn {<canon>} {<field>}` (unified internal rescanning helper using `\tl_gset_rescan:cnv { g__compounds_reg_<hash>_t_<field>_tl } { \cctab_select:N \c_document_cctab } { g__compounds_reg_<hash>_f_<field>_str }`, creating `_t_<field>_tl` if absent and no-oping if `_f_<field>_str` is absent; refactor `\__compounds_reg_get_exact:nnNTF` and `\__compounds_reg_prep_pdf_val:nnN` to call this same helper so all callers share one catcode regime).
        *   `\compounds_registry_collect_fallback_chain:nN {<canon>} <seq-var>` (when `\g__compounds_reg_parent_fallback_bool` is true, populates `<seq-var>` bottom-up `main|||` $\to$ `main|sub||` $\to$ `<canon>` without marking accessed; otherwise populates only `<canon>`).
    *   Expose `\l_compounds_reg_resolved_canon_str` populated by `\compounds_registry_get:nnNTF` with the winning canonical key (exact `<canon>` or parent key under `registry/parent-fallback=true`).
    *   Remove the obsolete `\DeclareHookRule { begindocument } { compounds/registry-pdf } { after } { compounds/loader-bib }` and `{ compounds/loader-toml }` rules (keeping `{ after } { compounds/core }`) since loaders now run in `begindocument/before`.

#### 3. `src/compounds-compat-babel.def` (Modify)
*   **Type / Scope:** Internal `babel`/`polyglossia` language adapter.
*   **Proposed Changes:**
    *   Reuse existing expandable `\__compounds_lang_pkg_loaded_p:` (no new `begindocument/before` hook).
    *   Add purely expandable (`\cs_new:Npn`) helpers:
        *   `\compounds_lang_bcp_primary_exp:n {<tag>}` using an expandable delimited `-` splitter (never `\seq_set_split`), also reused by existing `\__compounds_bcp_primary:nN`.
        *   `\compounds_lang_current_bcp_exp:` and `\compounds_lang_current_primary_exp:` returning the normalized lowercase exact tag and primary subtag when `\l_compounds_call_lang_str` is non-empty or `\__compounds_lang_pkg_loaded_p:` is true (checking `\BCPdata{tag}`/`\BCPdata{language}` and filtering blank/`und`/`und-*` before falling back to `\languagename`), and returning empty `""` when `\l_compounds_call_lang_str` is empty and no language package is loaded (so callers consistently apply bare $\to$ `-en` lookup).

#### 4. `src/compounds-overview-list.def` (Modify)
*   **Type / Scope:** Opt-in compound overview table module.
*   **Proposed Changes:**
    *   In `\printcompoundsoverview`, replace `\bool_set_true:N \l__compounds_local_norecord_bool` with balanced `\__compounds_norecord_enter:` / `\__compounds_norecord_leave:` calls (incrementing/decrementing `\g__compounds_norecord_depth_int`) so overview rendering is cleanly distinguished from normal `\cname` calls.

#### 5. `src/compounds-loader-bib.def` & `src/compounds-loader-toml.def` (Modify)
*   **Type / Scope:** Cross-engine `.bib` loader and LuaLaTeX-only TOML loader & `.bib` freeze exporter.
*   **Proposed Changes:**
    *   Move `\AddToHook { begindocument } [ compounds/loader-bib ]` and `[ compounds/loader-toml ]` to `\AddToHook { begindocument / before }` ordered `after compounds/state` (removing their old `\DeclareHookRule { begindocument } ... { after } { compounds/core }` rules) so database ingestion completes before LaTeX reads `\jobname.aux`.
    *   In `compounds-loader-toml.def`, remove duplicate private `\__compounds_canon_to_db_key:nN` and call promoted `\compounds_id_canon_to_db_key:nN`.

*   **Phase 1 Checkpoint:** Run `TEXMFVAR=/tmp/texmf-var l3build check` and `TEXMFVAR=/tmp/texmf-var l3build check -c config-luatex`; all 15 existing test suites must pass with 0 `.tlg` diffs before proceeding to Phase 2.

---

### Phase 2: Package Entry Point, Internal Acronym Adapter & `names` Integration

#### 6. `src/compounds.sty` (Modify)
*   **Type / Scope:** Core LaTeX3 package entry point & module loader.
*   **Proposed Changes:**
    *   Register opt-in module `acronyms-acro` in `\__compounds_load_optin_module:n` (`compounds/pkg-opts` and `\usecompoundsmodule{...}` both delegate to it), mapping to `compounds-acronyms-acro.def`, and update `\msg_new:nnn { compounds } { unknown-module }` to list `acronyms-acro`. Keep `compounds.sty` free of unloaded-module acronym stubs.

#### 7. `src/compounds-names.def` (Modify)
*   **Type / Scope:** Opt-in localized inline naming module (`\cmpd`, `\Cmpd`, `\cname`, `\Cname`).
*   **Proposed Changes:**
    *   In `\__compounds_resolve_display_text:nNn`'s `{ acronym }` branch, on successful resolution (never on `missing-style-field` fallback to `name`), call `\cs_if_exist:NT \compounds_acronyms_emit_from_names:VVN` passing `\l_compounds_reg_resolved_canon_str`, `\l__compounds_eff_lang_str`, and `#2` (`\l__compounds_tpl_name_tl`, which already holds the resolved localized acronym token list). When active, the hook wraps `#2` into a deferred protected emitter retaining the original `#2` fallback.
    *   In `\__compounds_pdf_lookup_name:nn` for `acronym`, probe `acronym-pdfstring` $\to$ `acronym-<exact>` $\to$ `acronym-<primary>` $\to$ bare `acronym` (or bare $\to$ `-en` when resolved language is empty), extracting `<primary>` via `\compounds_lang_bcp_primary_exp:n` on `\l__compounds_names_lang_str` when non-empty and otherwise using `\compounds_lang_current_bcp_exp:` / `\compounds_lang_current_primary_exp:`.

#### 8. `src/compounds-acronyms.def` (Create)
*   **Type / Scope:** Internal backend-agnostic acronym bridge & SPI provider.
*   **Proposed Changes:**
    *   Auto-load `registry` and `compat-babel` via `\__compounds_load_module_file:n` (never auto-load `names`).
    *   Own shared deactivation state `\g__compounds_ac_active_bool` (initial `true`) and `\compounds_acronyms_deactivate:`; when `false`, `compounds/acronyms-sync`, `\compounds_acronyms_emit_from_names:nnN` (leaving `#2` untouched as plain `compounds` output), and all `.aux` / `enddocument` hooks short-circuit immediately.
    *   Define `\cmpdsetup` keys (with `key-preamble-only` message for preamble-only keys checked via `\g__compounds_in_document_bool`):
        *   `acronyms/id-prefix` (preamble-only global, default empty; when non-empty, guard `\str_if_empty:NF` before `\__compounds_id_validate_ident:nV`).
        *   `acronyms/foreign-lang` (local, default empty; detokenized, trimmed, and lowercased on set).
        *   `acronyms/foreign-label` (local, paired with an explicit-set boolean so `{}` suppresses label and space; when unset, resolves `(active-primary, foreign-primary)` map `de`+`en` $\to$ `engl.`, `de`+`fr` $\to$ `frz.`, `en`+`de` $\to$ `Ger.`, `en`+`fr` $\to$ `Fr.`, fallback `<foreign-primary>.` including when `active-primary` is empty).
        *   `acronyms/tag` (preamble-only global, default empty; validated via one shared helper rejecting unbalanced braces and `#`, raising `invalid-acronym-tag`; commas allowed for multi-tag lists).
    *   Define one shared context-guard predicate `\compounds_acronyms_context_guarded_p:` checking `\compounds_if_no_link_p: || (\g__compounds_norecord_depth_int > 0) || (\cs_if_exist_p:N \lTblrMeasuringBool && \lTblrMeasuringBool) || (\cs_if_exist_p:N \ifmeasuring@ && \legacy_if_p:n { measuring@ })` (never `\compounds_if_read_only_p:`, which is always true for `\cname`).
    *   Define default no-op stubs for the 6 direct internal driver hooks overridden by `compounds-acronyms-acro.def`: `\__compounds_ac_driver_fold_id:nN {<raw-id>} <str-var>`, `\__compounds_ac_driver_exists:nTF {<folded-id>}`, `\__compounds_ac_driver_declare:nn {<orig-id>} {<canon>}`, `\__compounds_ac_driver_use_short:nnN {<orig-id>} {<canon>} <in-link-bool-var>`, the conditional `\__compounds_ac_driver_use_disabled:` (`p`, `T`, `F`, `TF`), and `\__compounds_ac_driver_case_state:` (expands to `false` by default).
    *   Implement `begindocument/before` `[compounds/acronyms-sync]` (ordered `after compounds/loader-bib`, `after compounds/loader-toml`, `after compounds/acronyms-acro-init`):
        *   Return immediately if `!\g__compounds_ac_active_bool`.
        *   Iterate `\compounds_registry_map_acronym_entries:n` without marking entries accessed.
        *   Compute `<orig-id>` from trimmed non-blank `acronym-id` (validated `[A-Za-z0-9_.-]+`, else `invalid-acronym-id`; blank falls back to canonical key) or sanitized `\compounds_id_canon_to_db_key:nN` (`+`, `:`, `@` $\to$ `-`), prepending `acronyms/id-prefix`.
        *   Fold `<orig-id>` via `\__compounds_ac_driver_fold_id:nN`, storing $O(1)$ maps `folded_id -> canon`, `folded_id -> orig_id`, and `canon_hash -> folded_id`. On intra-DB folded-ID clash, store a deferred collision sentinel recording both canonical keys AND keep `canon_hash -> folded_id` mapped for both colliding entries.
    *   Implement `\compounds_acronyms_materialize:n {<folded-id>}`:
        *   Fast-return if `\g__compounds_ac_mat_<folded>_bool` is already true (idempotency guard).
        *   If the map entry is a collision sentinel, raise `acronym-id-collision` naming both canonical keys, folded ID, active prefix, and `case-insensitive` state.
        *   Call `\__compounds_ac_driver_exists:nTF {<folded-id>}`: if the ID is already declared while `\g__compounds_ac_mat_<folded>_bool` is false, raise `acronym-user-collision` naming the canonical key, folded ID, active prefix, and `case-insensitive` state.
        *   Call `\compounds_registry_collect_fallback_chain:nN {<canon>} \l_tmpa_seq` to resolve eligible fields bottom-up (recording any ancestor canonical keys that supplied `acronym*`/`name*` fields for `freeze-data`), and verify at least one non-blank `name` or `name-<lang>` exists (else raise `acronym-missing-name`).
        *   Validate per-entry `acronym-tag` when present using the shared tag validator (`invalid-acronym-tag`).
        *   Populate tokenized fields via `\compounds_registry_ensure_tokenized_nomark:nn` and copy/alias each resolved field under `<canon-hash>` (`g__compounds_ac_tok_<hash>_<field>_tl`), then pre-compute purified plain-text (`g__compounds_ac_plain_<hash>_<field>_str`) and Unicode-lowercased (`g__compounds_ac_fold_<hash>_<field>_str`) caches using `\text_purify:n` (with local `\ch`/`\ce` optional-argument passthrough) and `\text_lowercase:e` (never deprecated `\str_foldcase:e`), including purified `acronym-pdfstring` and raw `acronym-sort`.
        *   Set `\g__compounds_ac_mat_<folded>_bool = true` and call `\__compounds_ac_driver_declare:nn {<orig-id>} {<canon>}`.
    *   Implement touched tracking `\compounds_acronyms_mark_touched:n {<folded-id>}` (deduplicated via `\g__compounds_ac_touched_<folded>_bool`, appending to `\g__compounds_ac_touched_seq`).
    *   Implement single-argument expandable metadata dispatchers (`\cs_new:Npn`, wrapping resolved display `tl`s in `\exp_not:v` so `\acshow` never breaks, excluding reserved `acronym-id`/`acronym-tag` from localized short lookups, and applying bare $\to$ `-en` when active lang is `""`) plus `\compounds_acronyms_tag:nN {<canon>} <str-var>`:
        *   `\compounds_acronyms_short_exp:n {<hash>}` (falls back expandably to `<orig-id>` if bare `acronym` is absent).
        *   `\compounds_acronyms_long_exp:n {<hash>}` (emits `\exp_not:N \text_case_switch:nnnn { \exp_not:v <name_tl> } { \exp_not:N \text_uppercase:n { \exp_not:v <name_tl> } } { \exp_not:N \text_lowercase:n { \exp_not:v <name_tl> } } { \exp_not:v <cap_tl> }` when `name-cap<suffix>` exists, else `\exp_not:v <name_tl>`).
        *   `\compounds_acronyms_sort_exp:n {<hash>}` (`acronym-sort` $\to$ purified `short`).
        *   `\compounds_acronyms_pdfstring_exp:n {<hash>}` (purified `acronym-pdfstring` $\to$ purified `short`).
        *   `\compounds_acronyms_plain_long_exp:n {<hash>}` (purified `long`).
        *   `\compounds_acronyms_list_exp:n {<hash>}` (uses `\text_case_switch:nnnn` on `<long-local>`, normalizes active & foreign tags to `(exact, primary)` pairs via `\compounds_lang_bcp_primary_exp:n`, guards non-empty `<long-foreign>`, and implements all 4 foreign-gloss cases using pre-folded caches).
    *   Implement `\compounds_acronyms_emit_from_names:nnN {<resolved-canon>} {<lang>} <tl-var>` (plus `:VVN` variant): if `!\g__compounds_ac_active_bool`, no-op (preserving `#3`). Otherwise capture `#3` as fallback and replace `#3` with a deferred protected emitter: at typeset time, if `\l__compounds_call_refonly_bool || \compounds_acronyms_context_guarded_p: || \__compounds_ac_driver_use_disabled_p:` (the `p` form of the conditional), emit the captured plain `#3` directly (zero `acro` touch). Otherwise, inside a local group bind `\l_compounds_call_lang_str` to `#2` and call `\__compounds_ac_driver_use_short:nnN {<orig-id>} {<canon>} <in-link-bool-var>` (passing `\l__compounds_in_hyperlink_bool`).
    *   Implement `.aux` lifecycle hooks (all gated on `\g__compounds_ac_active_bool`):
        *   `begindocument`: emit `\immediate\write\@mainaux{\string\providecommand\string\compounds@aux@vI@acused[1]{}}` (guarded by `\if@filesw`).
        *   `\compounds@aux@vI@acused`: when `!\g__compounds_aux_curr_mode_bool`, collect `<folded-id>` into `\g__compounds_ac_prev_used_seq` / prop; during end-of-document `.aux` re-read (`\g__compounds_aux_curr_mode_bool` true), no-op.
        *   `enddocument/afterlastpage`: write `\compounds@aux@vI@acused{<folded-id>}` via `\immediate\write\@mainaux` for every entry in `\g__compounds_ac_touched_seq` (guarded by `\if@filesw`).
        *   `enddocument/afteraux` `[compounds/acronyms-freeze-sync]` (ordered `before compounds/loader-toml-freeze`): diff `prev_used` vs current `touched` (emitting `\msg_warning:nn { compounds } { rerun }` on mismatch), and call `\__compounds_reg_mark_accessed:n` on every touched entry and its recorded `parent-fallback` ancestors.

---

### Phase 3: `acro` v3 Backend Driver & Automated Test Suites

#### 9. `src/compounds-acronyms-acro.def` (Create)
*   **Type / Scope:** Opt-in `acro` v3 backend module.
*   **Proposed Changes:**
    *   Do **not** call `\RequirePackage{acro}`. Load internal `compounds-acronyms.def` via `\__compounds_load_module_file:n { acronyms }` and define the 6 direct internal driver functions (`\__compounds_ac_driver_fold_id:nN`, `_exists:nTF`, `_declare:nn`, `_use_short:nnN`, `_use_disabled:`, `_case_state:`).
    *   Add `\AddToHook { begindocument / before } [ compounds/acronyms-acro-init ]` ordered `after compounds/state` and `before compounds/acronyms-sync`: verify `\IfPackageLoadedTF{acro}` (raising `acro-not-loaded` if missing) and guard `acro` v3 by checking `\cs_if_exist_p:N \c_acro_version_major_number_tl`, `\int_compare_p:n { \c_acro_version_major_number_tl >= 3 }`, and existence of all 10 coupled v3 internals (`\acro_declare_acronym:nn`, `\acro_if_defined:nTF`, `\acro_case_insensitive:n`, `\acro_if_preamble:F`, `\acro_check_definition:nT`, `\__acro_use:n`, `\__acro_aux_recordpage:`, `\g_acro_barrier_total_int`, `\l__acro_use_bool`, `\l__acro_hyperref_use_bool`), rejecting `[=v2]`/`acro2.sty` with `acro-v3-required`. On failure, call `\compounds_acronyms_deactivate:` so all hooks and `compounds-names.def` fall back to plain `compounds` output without halting document compilation.
    *   When active, save original `\ACRO` via `\cs_new_eq:NN` in `begindocument/before` and install a 3-branch `#1`-dispatched temporary `\ACRO` buffer for `\jobname.aux`:
        *   `total-barriers`: capture 1 arg (`#2`) for unconditional replay.
        *   `recordpage`: capture 4 args (`#2..#5`) for ID-filtered replay (`\acro_if_defined:nTF {#2}`).
        *   All other `#1`: capture 1 arg (`#2`); if `#2` contains `==`, extract `<id>` before `==` for ID-filtered replay (`\acro_if_defined:nTF {<id>}`), else replay unconditionally.
    *   In `\AddToHook { begindocument } [ compounds/acronyms-postaux ]` (ordered `after compounds/core` and `before acro`): restore original `\ACRO`, materialize every still-indexed manifest ID in `\g__compounds_ac_prev_used_seq` via `\compounds_acronyms_materialize:n`, and replay buffered `\ACRO` records (replaying `total-barriers` unconditionally before `acro` allocates barrier arrays, and silently dropping stale per-ID records for deleted or renamed bridged IDs).
    *   Install Pass-1/Pass-2+ hooks in `begindocument/before` (when active) using explicit save-and-wrap (`\cs_new_eq:NN` + `\cs_gset_protected:Npn`):
        *   `\acro_check_definition:nT`: fold `#1` via `\acro_case_insensitive:n`. If user-declared (`\acro_if_defined_p:n` and `!\g__compounds_ac_mat_<folded>_bool`), forward untouched. If indexed by `compounds` (`!\acro_if_defined_p:n` on Pass 1 OR `\g__compounds_ac_mat_<folded>_bool` on Pass 2+): when `\compounds_acronyms_context_guarded_p:` is true, set local `\l__acro_use_bool = false` and `\l__acro_hyperref_use_bool = false`; materialize if unmaterialized; mark `touched` when `!\compounds_acronyms_context_guarded_p:`; forward to original `\acro_check_definition:nT`. (Unknown non-bridged IDs pass through to `acro`'s normal error path.)
        *   `\__acro_use:n` (receives single item `#1`, since `\acro_use:n` already splits clists): fold `#1` via `\acro_case_insensitive:n`; if indexed by `compounds` (Pass 1 unmaterialized OR Pass 2+ bridged), materialize if needed, mark `touched` when `!\compounds_acronyms_context_guarded_p:`, and forward the folded ID to original `\__acro_use:n` (preventing `barriers_intarray` lookup failure under `case-insensitive=true`).
        *   Do **not** hook `\acro_list_choose_set:` (keeping $O(K)$ unconditional), `\__acro_reset:n` (no-op for unmaterialized IDs in `acro` v3), or expandable `\acroifusedTF`.
    *   Implement `\__compounds_ac_driver_declare:nn`: call `\acro_declare_acronym:nn {<orig-id>} { ... }` inside `\group_begin: ... \group_end:`, explicitly passing the 2 base properties (`short`, `long`) and all 8 alias properties (`first-long`, `list`, `sort`, `index-sort`, `pdfstring`, `short-acc`, `long-acc`, `list-acc`)—using `\exp_not:N` protection when expanding `<hash>`—plus braced `tag = {...}` when non-empty. Leave `foreign`/`foreign-babel` unset and never call `\acsetup`. When `\acro_if_preamble:F` is true (body-time JIT), allocate `\intarray_new:cn {g__acro_<folded>_barriers_intarray} { \g_acro_barrier_total_int }` guarded by `\cs_if_exist:cF`.
    *   Implement `\__compounds_ac_driver_use_short:nnN {<orig-id>} {<canon>} <in-link-bool-var>`: materialize `<folded-id>` (triggering `acronym-user-collision` if user-owned), and emit `\acs[use-only-first=false, make-links=false]{<orig-id>}` when `<in-link-bool>` is true, else `\acs[use-only-first=false]{<orig-id>}`.
    *   Implement `\__compounds_ac_driver_fold_id:nN` (`\str_set:Ne #2 { \acro_case_insensitive:n {#1} }`), `\__compounds_ac_driver_exists:nTF` (`\acro_if_defined:nTF`), the conditional `\__compounds_ac_driver_use_disabled:` (`p`, `T`, `F`, `TF`; true when `\l__acro_use_bool` is false), and `\__compounds_ac_driver_case_state:` (`true` if `\acro_case_insensitive:n` folds `A` to `a`).

#### 10. `testfiles/support/compounds-acronyms.bib`, `compounds-acronyms-errors.bib` & `compounds-acronyms.toml` (Create)
*   **Type / Scope:** Test fixtures for `.bib` and LuaLaTeX TOML regression tests (using a passthrough `\ch` test stub instead of loading `chemformula`).
*   **Proposed Changes:**
    *   `compounds-acronyms.bib` & `compounds-acronyms.toml` (functional fixtures): bilingual entries for `dcm` (`Dichlormethan`/`dichloromethane`, `DCM`), `dmf`, `thf` (`Tetrahydrofuran`/`tetrahydrofuran`, `THF`), `etoh` (`Ethanol`/`ethanol`, `EtOH`), `etoac` (`Essigester`/`ethyl acetate`, `acronym-de={EE}`, `acronym={EtOAc}`), a long-match / short-differ entry, a German-only entry (missing `<long-foreign>`), `tbu` (`\textit{tert}-butyl` + `name-cap` for `\Ac`/`\Acp`/`\Acl` bookmark tests), `nabh4` (`\ch{NaBH4}` + `acronym-sort={NaBH4}` + `acronym-pdfstring={NaBH4}`), two distinct composite entries (`tellurazole.Ph+counterion:BArF4` without `acronym-id` for default sanitization, and `tellurazole.Me+counterion:OTf` with `acronym-id={tel-otf}`), parent-fallback `cat` / `cat.a`, comma-tagged `acronym-tag={solvent,polar}` entry, and unused `ms` entry (verifying zero collision with manual `\DeclareAcronym{ms}`).
    *   `compounds-acronyms-errors.bib` (negative/diagnostic fixture): nameless acronym entry, colliding `co`/`Co` entries, invalid `acronym-id` entry, and invalid `acronym-tag` entry.

#### 11. `testfiles/m5-acronyms-acro.lvt` & `.tlg` (Create)
*   **Type / Scope:** 3-engine (`pdftex`, `xetex`, `luatex`) `l3build` functional regression test.
*   **Proposed Changes:**
    *   Verify bilingual German/English inline `\ac`, `\Ac`, `\Acp`, `\acl`, `\acs`, multi-item `\acuse{dmf, dcm}` with global first-use, dynamic active-`babel` switching, and `\text_case_switch:nnnn` locant preservation (`\Ac{tbu}`, `\Acp{tbu}`, `\section{\Acl{tbu}}` bookmark).
    *   Verify `\printacronyms` output (including front-matter `\printacronyms` convergence with manual `nmr`) for `dcm`, `etoac` (`, EtOAc`), long-match/short-differ, German-only entry (missing `<long-foreign>`), `etoh` (foreign gloss suppressed), `nabh4` (alphabetical sort), language-scoped `\selectlanguage{english}\printacronyms`, `acronyms/foreign-label` custom and explicit `{}`, `acronyms/tag` / `include=<tag>` / `exclude=<tag>` filtering, and composite sanitization + `acronym-id`.
    *   Verify `\cname[style=acronym]{dmf}` / `\cmpd[style=acronym]` usage marking (including under `use-only-first=true`), `\cname{thf}` leaving `thf` unused, `registry/parent-fallback=true`, `\cname*`/`[ref-only]`/TOC/`@outputpage` header/`\printcompoundsoverview`/`tabularray` measuring/`amsmath` `\ifmeasuring@` suppression (for both `\cname[style=acronym]` and raw `\ac`), zero nested `\hyperlink`s under `make-links=true`, localized PDF bookmarks (`acronym-pdfstring` $\to$ `acronym-<lang>`), and `\acshow{dcm}` / `\acshow{nabh4}` expansion.

#### 12. Diagnostic, Prefix & Per-Load-State Test Suites (Create)
*   **Type / Scope:** 3-engine `l3build` negative, standalone, prefix, and edge-case regression tests split by `acro` load state.
*   **Proposed Changes:**
    *   `testfiles/m5-acronyms-prefix.lvt` & `.tlg`: verify non-empty `acronyms/id-prefix` (and empty `{}` reset in preamble) with prefixed `\ac`, `\cname[style=acronym]`, composite sanitization, and `acronym-id`.
    *   `testfiles/m5-acronyms-errors.lvt` & `.tlg`: standalone `[loader-bib, acronyms-acro]` without `names`; verify hard errors for `acronym-id-collision` (deferred until materialization), `acronym-missing-name`, `invalid-acronym-id`, `invalid-acronym-tag`, and `key-preamble-only`.
    *   `testfiles/m5-acronyms-names-errors.lvt` & `.tlg`: `[loader-bib, names, acronyms-acro]` verifying `acronym-user-collision` triggered via `\cname[style=acronym]` and `\cmpd[style=acronym]`.
    *   `testfiles/m5-acronyms-no-acro.lvt` & `.tlg`: verify `acro-not-loaded` error, clean deactivation, and that `\cname[style=acronym]{dmf}` still renders `DMF` without halting compilation.
    *   `testfiles/m5-acronyms-acro-v2.lvt` & `.tlg`: verify `\usepackage{acro}[=v2]` triggers `acro-v3-required`, clean deactivation, and `\cname[style=acronym]{dmf}` fallback to `DMF`.
    *   `testfiles/m5-acronyms-case-insensitive.lvt` & `.tlg`: verify `\acsetup{case-insensitive=true}` collision handling (unused `co`/`Co` passes; materialized `co`/`Co` errors), `\acuse{DMF}` under `barriers/use=true`, and `\acresetall` re-expansion.
    *   `testfiles-xetex-luatex/m5-acronyms-polyglossia.lvt` & `.tlg`: verify bilingual dynamic inline expansion and `\printacronyms` sorting under `polyglossia` (`XeLaTeX` / `LuaLaTeX`).

#### 13. `testfiles-luatex/m5-acronyms-toml-freeze.lvt` & `.tlg` (Create)
*   **Type / Scope:** `config-luatex` `l3build` regression test.
*   **Proposed Changes:**
    *   Verify `loader-toml` + `freeze-data=true` + `acronyms-acro`: `\ac`-only entries (on Pass 2+ and after `\acresetall`), `parent-fallback` ancestor entries, and `acronym-id`/`acronym-sort`/`acronym-pdfstring`/`acronym-tag` round-trip into `<jobname>.compounds.bib`, while unused entries (including an unused `ms` key whose ID matches a user `\DeclareAcronym{ms}`) are pruned without triggering any collision error.

*   **Phase 3 Checkpoint:** Run `TEXMFVAR=/tmp/texmf-var l3build check` (3-engine: `pdftex`, `xetex`, `luatex`), `TEXMFVAR=/tmp/texmf-var l3build check -c config-xetex-luatex`, and `TEXMFVAR=/tmp/texmf-var l3build check -c config-luatex`; all 15 existing suites and all 9 new `m5-*` suites must pass with 0 `.tlg` diffs (0 TeX errors and 0 rerun warnings on pass 3 for functional suites; expected error transcripts matched for negative diagnostic suites).

---

### Phase 4: Documentation, Packaging, Benchmark & Visual Check

#### 14. `docs/ctan/compounds.tex` & `README.md` (Modify)
*   **Type / Scope:** User documentation and package overview.
*   **Proposed Changes:**
    *   Document `acronyms-acro` in the module table, preamble-only timing requirements (including `registry/parent-fallback`), `\cmpdsetup{acronyms/...}` keys, optional DB fields (`acronym-id`, `acronym-sort`, `acronym-pdfstring`, `acronym-tag`), bilingual list formatting (and `\selectlanguage` around `\printacronyms`), `tabularray` `\UseTblrLibrary{varwidth}` + `measure=vstore` / `hook` / fixed-width `X`-column guidance, `\acresetall` guidance for bilingual abstracts, `\acuseall` / `babel`-shorthand / `accsupp` `list-acc` / `\MakeUppercase` notes, and that `display=all` / `add=<tag>` apply only to materialized/used bridged entries (documenting `\acuse{<id>}` for forcing specific unused database entries and `include=<tag>` / `exclude=<tag>` on used entries).

### Verification Plan

*   **3-Engine Regression Suite:** `TEXMFVAR=/tmp/texmf-var l3build check` (runs `pdftex`, `xetex`, `luatex`, `checkruns = 3`) — all existing suites plus `m5-acronyms-acro`, `m5-acronyms-prefix`, `m5-acronyms-errors`, `m5-acronyms-names-errors`, `m5-acronyms-no-acro`, `m5-acronyms-acro-v2`, and `m5-acronyms-case-insensitive` must pass with 0 `.tlg` diffs (0 TeX errors and 0 rerun warnings on pass 3 for functional suites; expected error transcripts matched for negative diagnostic suites).
*   **XeLaTeX / LuaLaTeX Suites:** `TEXMFVAR=/tmp/texmf-var l3build check -c config-xetex-luatex` (verifying `m5-acronyms-polyglossia`) and `TEXMFVAR=/tmp/texmf-var l3build check -c config-luatex` (verifying `m5-acronyms-toml-freeze`) must pass with 0 `.tlg` diffs, 0 TeX errors, and 0 rerun warnings on pass 3.
*   **Documentation & Packaging:** `TEXMFVAR=/tmp/texmf-var l3build doc` and `TEXMFVAR=/tmp/texmf-var l3build ctan` — `build/doc/compounds.pdf` (from `docs/ctan/compounds.tex`) must compile with 0 errors and 0 overfull hboxes, and both `compounds-acronyms.def` and `compounds-acronyms-acro.def` must appear in `compounds-ctan.zip` and `compounds.tds.zip`.
*   **Static Code Hygiene:** Verify zero `l3regex` occurrences and zero `\acsetup` calls across all `src/*.sty` and `src/*.def` files.
*   **Scaling Benchmark:** Run a 1,000-entry `.bib` benchmark (20 used bridged acronyms, 980 unused) inside `/tmp` (outside the repository) comparing baseline `compounds` + `acro` vs. `acronyms-acro` enabled; verify per-pass compile delta $< 0.75\,\text{s}$ and 0 TeX capacity errors on `pdftex`. Measured on 2027-01-01 (Apple M2, TeX Live 2026, mean of 5 passes; baseline: the same document with 20 `\cmpd` calls instead of `\ac`): +0.54 s (+0.585 s with `\printacronyms`), no capacity errors. Against 20 acronyms declared by hand in `acro`, the bridge adds 0.23 s.
*   **Visual End-to-End Check:** Enable `acronyms-acro`, `\usepackage{acro}`, and `\printacronyms` in an out-of-repo bilingual German/English demo thesis (`scrbook`, `tabularray`, `hyperref`), verify 0 errors, 0 rerun warnings, and 0 overfull hboxes, visually inspect rendered PDF pages for bilingual list layout, and verify clickable link targets and localized PDF bookmarks in a PDF viewer.
