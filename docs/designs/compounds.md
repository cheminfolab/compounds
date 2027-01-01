# compounds — Technical Design Document

*   **Author:** Jan Haase
*   **Status:** Implemented
*   **Date:** 2026-12-22

--------------------------------------------------------------------------------

## Overview

`compounds` is a single-bundle LaTeX3 (`expl3`) package for chemists writing theses, dissertations, journal manuscripts (`achemso`, `elsarticle`, `revtex`, KOMA-Script), and lab reports across `pdfLaTeX`, `XeLaTeX`, and `LuaLaTeX` (targeting LaTeX2e `2023-11-01`+ / TeX Live 2024+). It is designed from scratch without reusing the code or internal design of `chemnum` or `chemmacros`.

The package separates an always-loaded, minimal-dependency compound numbering core from opt-in feature modules delivered across four milestones:

*   **Milestone 1:** Composable compound numbering, exact-variant cross-referencing, shipout-safe state handling, and opt-in JSON manifest export.
*   **Milestone 2:** Variant-aware chemical metadata registry, cross-engine `.bib` and `LuaLaTeX` TOML loaders, and localized inline naming.
*   **Milestone 3:** `siunitx` v3 inline reagent quantity formatting.
*   **Milestone 4:** Nested compound overviews for lists and `tabularray` tables.

## The Problem

Chemists managing dozens to hundreds of numbered substances across long theses and journal manuscripts face six recurring failures in existing LaTeX chemistry packages (`chemnum`, `chemmacros`, and ad-hoc macros):

1.  **Fixed two-level numbering models:** Existing chemistry numbering packages such as `chemnum` assume every compound fits one main counter plus at most one optional sub-counter (`22`, `22b`). Inorganic, organometallic, and supramolecular manuscripts routinely attach reusable, non-counter-driven modifiers—such as counter-anions, ligands, substituents, and stereochemical tags—producing labels like `22b^{{BAr^{F}}_4}` and `5^{{BAr^{F}}_4}` that share parent counters, compress consecutive sub-labels (`5c–e^{{BAr^{F}}_4}`), and remain distinct compound identities.
2.  **Inaccurate hyperlink destinations:** When a compound variant appears repeatedly in a thesis or manuscript, `chemnum` links references to sub-labels back to the parent main label (`22`) rather than jumping to the first appearance of the exact variant (`22b^{{BAr^{F}}_4}`). Authors also need configurable link policies across document types.
3.  **State corruption in tables, captions, and moving arguments:** Compound numbering macros that mutate global state or execute immediate `.aux` writes during macro evaluation (as in `chemnum`) fail inside trial measuring boxes (`tabularray` `tblr`/`longtblr`, `amsmath`, `caption`, `tabularx`, `tcolorbox`): discarded trial boxes advance counters, duplicate `.aux` records, or claim `hyperref` anchors. Compound references inside `\section` titles or `\caption`s can also initialize counters in the Table of Contents or fail in `hyperref` PDF bookmarks.
4.  **Unconditional dependency loading and data-style coupling:** Chemistry bundles that load optional packages (`siunitx`, `tabularray`, formula/spectroscopy suites) unconditionally can clash with journal classes (`achemso`, `elsarticle`, `revtex`). Mixing formatting rules into chemical data files also prevents reusing one compound database across a German KOMA-Script thesis and an English journal paper.
5.  **Inconsistent inline reagent quantity formatting:** Experimental procedures repeatedly pair compound labels with formatted mass, volume, molar amount, concentration, purity, fraction, equivalent, and yield tuples that differ in punctuation, parentheses, and localized labels (`equiv` vs. `Äq.`) across theses and journal styles.
6.  **Engine lock-in and `--shell-escape` toolchains:** Requiring `LuaLaTeX` or `--shell-escape` (such as Python scripts rewriting temporary placeholder tags in PDF schemes) fails on `pdfLaTeX`-only journal servers and arXiv pipelines, while pure-TeX database inputs fail when tokenized under standard TeX catcodes on chemical identifiers containing TeX special characters (SMILES `#`, `%`, `\`; InChI `/`, `+`, `-`).

`compounds` addresses these issues by separating a shipout-safe numbering core and positional slot engine from opt-in data, naming, quantity, export, and overview modules, while keeping all formatting rules in LaTeX configuration rather than external data files.

## Goals

### Milestone 1 — Core Numbering & Export

*   **Cross-engine core execution:** Produce identical numbering output on `pdfLaTeX`, `XeLaTeX`, and `LuaLaTeX` under LaTeX2e `2023-11-01`+ (TeX Live 2024+, required for starred `\MakeLinkTarget*`).
*   **Composable multi-part labels:** Combine counter-driven main and sub-labels with reusable non-counter-driven modifiers through a positional slot engine shipping built-in preamble defaults for `counterion`, `ligand`, `substituent`, and `annotation` (`rac`, `meso`, `syn`, `anti`).
*   **Structured IDs with typo protection:** Support structured path IDs that auto-create counter-driven entries on first use (`auto`, `warn`, or `strict` mode) while validating static component and annotation keys against preamble registrations.
*   **Shipout-order numbering and no-output initialization:** Assign numbers in shipped-out first-appearance order (printed page order for floats) via package-owned deferred `.aux` writes, while supporting initialization without typesetting output in both preamble and document body.
*   **Measuring-pass and moving-argument safety:** Measure exact resolved label widths once `.aux` state converges (Pass 2+) inside `tabularray`, `amsmath`, `caption`, `tabularx`, and other trial boxes without double-counting, duplicate `.aux` entries, or lost anchors; block counter initialization and anchor emission in TOC/LOF/LOT, running headers (including `\MakeUppercase` headers), overview tables, and `hyperref` PDF bookmarks.
*   **Exact-variant hyperlinking:** Link repeated mentions by default to the first visible appearance of the exact compound variant (configurable), preserving surrounding `\label`/`\autoref` targets and emitting hidden anchors for interior elements of compressed ranges.
*   **Non-static sub-label range compression:** Compress consecutive ascending sub-labels sharing identical parent and modifiers when run length is at least `3` (`22a,b` uncompressed; `22a–c` and `5c–e^{{BAr^{F}}_4}` compressed; threshold configurable).
*   **LaTeX-only formatting rules:** Keep all styling, delimiters, numbering formats, and scoped switches (such as Supporting Information `S1` prefixes) in LaTeX configuration rather than external data files.
*   **Opt-in JSON manifest export (`export-json`):** Provide an opt-in module writing `<jobname>.compounds.json` after `.aux` re-read at document end, recording canonical IDs, rendered plain/TeX labels, and initialization vs. first-printed provenance in UTF-8 RFC 8259 JSON for auditing and external scheme synchronization.
*   **Load-order-independent compatibility hooks:** Activate `hyperref` integration only when `hyperref` is loaded, regardless of load order.

### Milestone 2 — Metadata Registry, Loaders & Inline Names

*   **Normalized variant-aware metadata registry:** Store multilingual names, acronyms, formulas, molar mass (`mw`), and verbatim identifiers (`CAS`, `InChI`, `InChIKey`, `SMILES`, `GHS`) per canonical compound address, using syntactic canonicalization so shared multi-manuscript databases do not require unused preamble component declarations.
*   **Cross-engine `.bib` loader (`loader-bib`):** Read `.bib` files directly in non-regex `expl3` (no Biber pass) using verbatim line-by-line scanning so SMILES/InChI characters never corrupt TeX tokenization, with filename/line/entry/field error diagnostics.
*   **`LuaLaTeX` TOML loader (`loader-toml`) + pruned `.bib` freeze export:** Load a documented `.bib`-equivalent TOML subset under `LuaLaTeX` using read-only `kpse`-verified file access, with a `freeze-data` option emitting a pruned `<jobname>.compounds.bib` file that `pdfLaTeX`/`XeLaTeX` manuscripts can load explicitly via `loader-bib`.
*   **Modular inline names (`names`):** Typeset `babel`/`polyglossia` localized compound names, acronyms, and formulas (delegating formula rendering to a preamble-configured hook such as `chemformula` or `mhchem`) without requiring `siunitx`.

### Milestone 3 — Inline Reagent Quantities

*   **Modular reagent quantity formatting (`quantities`):** Format user-supplied inline reagent quantities (mass, volume, molar amount, concentration, purity, fraction, equivalents, yield) using `siunitx` v3 with preamble-configurable punctuation and localized labels, independent of `names` and without overwriting global `siunitx` unit macros.

### Milestone 4 — Compound Overviews & Tables

*   **Decoupled overview architecture:** Provide a zero-dependency hierarchical list overview (`overview-list`, supporting standard classes and KOMA-Script heading/TOC options) that also owns shared tree aggregation, plus an opt-in `tabularray` renderer (`overview-tabularray`, auto-loading `overview-list` for automatic `twocolumn`/`multicol` fallback).
*   **Conditional phantom-parent grouping:** Nest variants hierarchically (`22` → `22b` → `22b^{{BAr^{F}}_4}`). A *phantom parent* is an ancestor `main` or `main.sub` compound that is never directly printed in the document. By default, synthesize unlinked phantom-parent header rows only when a parent has ≥ 2 direct rendered children (after bottom-up pruning) or its own database entry (configurable to `omit` or `always`).

## Non-Goals

### Out of Scope

*   **Drawing chemical structures:** Structure drawing remains delegated to external tools (`chemfig`, ChemDraw, etc.).
*   **Balancing chemical reactions:** Reaction stoichiometry and equation balancing are outside scope.
*   **Scheme placeholder replacement:** Replacing temporary text placeholder tags (such as `TMP1`, `TMP2`) inside PDF, EPS, or SVG reaction schemes—and any `--shell-escape` or Python/PyMuPDF integration—is excluded; external placeholder-replacement scripts may consume the opt-in `export-json` manifest instead.
*   **Yield and stoichiometry calculations:** `compounds` formats user-supplied quantities only and performs no arithmetic or unit conversions.
*   **Fixed synthesis procedure environments:** Predefined synthesis environments that conflict with journal or thesis sectioning commands are excluded.
*   **`all` module-loading shortcut:** Every feature module must be explicitly opted into so documents never load unexpected dependencies.

### Deferred Beyond v1

Analytical characterization blocks (NMR, IR, MS/HRMS, EA, mp, `R_f`, optical rotation) and IUPAC typographic preprocessing were deferred from v1 and have since shipped ([analytics.md](./analytics.md), [iupac.md](./iupac.md)). The profiled Lua `.bib` fast-path remains deferred; see [Future Improvements](#future-improvements).

## Open Questions

None.

## Critical User Journeys (CUJs)

### CUJ 1: Composable Variant Numbering, Range Compression & Exact-Variant Hyperlinking

*   **Given:** A thesis or manuscript loading `compounds` and `hyperref` with preamble registrations for `counterion` (`BArF4` → `{BAr^{F}}_4`) and `annotation` (`rac`), using default minimum range length `3` and default exact-variant hyperlinking.
*   **When:** The author cites `cat.a` (`22a`), `cat.b` (`22b`), `cat.b` with `counterion=BArF4` (`22b^{{BAr^{F}}_4}`), a list of `5c^{{BAr^{F}}_4}`, `5d^{{BAr^{F}}_4}`, and `5e^{{BAr^{F}}_4}`, and later re-cites `cat.b` with `counterion=BArF4` and `5d^{{BAr^{F}}_4}` in a different section.
*   **Then:**
    *   The labels render as `22a`, `22b`, `22b^{{BAr^{F}}_4}`, and `5c–e^{{BAr^{F}}_4}` (while a 2-item list of `22a` and `22b` renders uncompressed as `22a,b`).
    *   Clicking the later mention of `22b^{{BAr^{F}}_4}` jumps to the first visible appearance of `22b^{{BAr^{F}}_4}` rather than bare `22` or `22b`.
    *   Clicking the later mention of `5d^{{BAr^{F}}_4}` jumps to the hidden anchor emitted at the `5c–e^{{BAr^{F}}_4}` first appearance without dangling-destination warnings.
    *   Mistyping an unregistered static component key (`BArf4`) raises an immediate compile-time error even when base path auto-creation is active.

### CUJ 2: Measuring-Pass, Float, Caption & TOC Safety

*   **Given:** A KOMA-Script thesis (or standard `book`/`revtex` document with `\MakeUppercase` running headers) with `\tableofcontents` at the front, `hyperref` PDF bookmarks enabled, and compound references placed inside `\section` titles with `\label`, `\caption`s with `\label`, floating figures/tables, `amsmath` `align` environments, and `tabularray` `longtblr` cells.
*   **When:** The author compiles the document with `latexmk` (`pdfLaTeX`, `XeLaTeX`, or `LuaLaTeX`).
*   **Then:**
    *   Replaying `\section` titles and `\caption`s in TOC/LOF/LOT or running headers (including `\MakeUppercase` headers) does not initialize compound counters, corrupt case-sensitive IDs or option keys, or claim `hyperref` targets, and surrounding `\label`/`\autoref` targets on sections and captions remain intact.
    *   `tabularray` and `amsmath` trial measuring passes measure exact resolved label widths once `.aux` state converges (Pass 2+) without double-incrementing counters, duplicating `.aux` records, or emitting duplicate PDF destination warnings.
    *   Floating figures and tables assign compound numbers in printed page order, PDF bookmarks compile without `Token not allowed in a PDF string` warnings, and `latexmk` converges within 2–3 passes with no rerun warning.

### CUJ 3: Reusing One Chemical Database Across a `LuaLaTeX` Thesis and a `pdfLaTeX` Journal Manuscript

*   **Given:** A chemist maintains a shared 500-compound lab metadata file (multilingual names, formulas, molar masses, CAS, SMILES containing `#`/`%`/`\`, and InChI strings) in `.bib` or `.toml` format, keeping all formatting rules and active component declarations in each document's LaTeX preamble.
*   **When:** The chemist compiles a German KOMA-Script thesis under `LuaLaTeX` loading opt-in modules (`loader-toml`, `names`, `quantities`) with `freeze-data = true`, exporting a pruned `<jobname>.compounds.bib`, and later compiles a 10-compound English `achemso` manuscript under `pdfLaTeX` (declaring only the components used in that manuscript) loading either the shared `.bib` or the exported `.compounds.bib` via `loader-bib` alongside `names` (without loading `quantities` or `tabularray`).
*   **Then:**
    *   SMILES (including two-digit ring closures containing `%`) and InChI fields load verbatim without TeX catcode errors, and unused entries referencing components absent from the manuscript preamble do not cause load-time errors.
    *   The frozen `.compounds.bib` includes every TOML-sourced compound referenced by `\cnr`, `\cmpd`, or `\cname` (plus any parent-fallback ancestors) and compiles under `pdfLaTeX` via `loader-bib`, applying English journal formatting without editing chemical data files and without loading `siunitx` or `tabularray`.

### CUJ 4: Hierarchical Compound Overview & External Scheme Synchronization

*   **Given:** A thesis loading opt-in `overview-tabularray` (or `overview-list` with KOMA-Script heading/TOC options) and `export-json`, referencing `5^{{BAr^{F}}_4}` alone as well as `22a^{{BAr^{F}}_4}` and `22b^{{BAr^{F}}_4}` without citing bare `5` or `22`, plus a separate `twocolumn` journal manuscript (`revtex4-2` / `elsarticle`) using `overview-tabularray`.
*   **When:** The author compiles the documents and runs an external placeholder-replacement script against `<jobname>.compounds.json`.
*   **Then:**
    *   The overview renders `5^{{BAr^{F}}_4}` directly without an empty `5` wrapper row, while synthesizing an unlinked `22` grouping header above `22a^{{BAr^{F}}_4}` and `22b^{{BAr^{F}}_4}` (pruning single-child phantom `22a`/`22b` wrappers via bottom-up conditional grouping).
    *   In the `twocolumn` journal manuscript (or inside `multicol`), `overview-tabularray` detects multi-column mode and falls back to `overview-list` when `backend = auto` (emitting a log warning), or emits an error directing the author to `backend = list` / `\onecolumn` / `\onecolumngrid` when `backend = tabularray` is requested explicitly, rather than aborting compilation inside `longtblr`.
    *   `<jobname>.compounds.json` records each used compound's canonical ID, rendered plain and TeX labels, and initialization vs. first-printed page/abs_page/file/line in UTF-8 RFC 8259 JSON for scheme auditing and debugging.

## Technical Plan (Architecture)

### 1. High-Level System Architecture & Module Dependency Graph

`compounds` is packaged as a single CTAN bundle divided into an always-loaded numbering core (`compounds.sty`), internal on-demand bases (`registry`, `compat-babel`), opt-in feature modules, and a load-order-independent `hyperref` adapter. All arrows below point from dependent module to prerequisite (`A --> B` means `A` depends on `B`); missing explicit prerequisites raise compile-time errors.

```text
+------------------------------------------------------------------------------+
|  LaTeX Preamble / Document Author                                            |
|  \usepackage[...]{compounds}   /   \usecompoundsmodule{...}                  |
+--------------------------------------+---------------------------------------+
                                       |
                                       v
+------------------------------------------------------------------------------+
|  CORE (Always Loaded, Milestone 1): compounds.sty                            |
|  - Hybrid Path/KV Parser & Canonical Tuple Serializer (O(1) hash storage)    |
|  - Positional Slot Engine + Unified Text-Mode Script Compositor              |
|  - Deferred .aux Shipout Lifecycle + Two-Level Read-Only Gate                |
|  - Non-Static Range Compressor (min run = 3) + hyperref Adapter              |
+-----+-------------+----------------+----------------+---------------+--------+
      ^             ^                ^                ^               ^
      |             |                |                |               |
+-----+-----+  +----+--------+  +----+--------+  +----+------+  +-----+--------+
|export-json|  |  registry*  |  |compat-babel*|  |quantities |  |overview-list |
| (M1, opt) |  | (M2, auto)  |  | (M2, auto)  |  | (M3, opt) |  | (M4, opt)    |
| .json dump|  | metadata DB |  | BCP-47/lang |  | siunitx v3|  | tree + KOMA/ |
+-----------+  +--+---+---+--+  +---+----+----+  +-----+-----+  | plain list   |
                  ^   ^   ^         ^    ^             |        +------+-------+
         +--------+   |   +------+  |    +-------------+               ^
         |            |          |  |                                  |
  +------+-----+ +----+------+ +-+--+------+                 +---------+-------+
  | loader-bib | |loader-toml| |   names   |                 |overview-        |
  | (M2, opt)  | | (M2, Lua) | | (M2, opt) |                 |tabularray (M4)  |
  | non-regex  | | read-only | | \cmpd /   |                 |longtblr + multi-|
  | expl3 .bib | | + freeze  | | \cname    |                 |col auto fallback|
  +------------+ +-----------+ +-----------+                 +-----------------+

* Internal on-demand bases loaded automatically by dependent opt-in modules.

Later modules (not drawn): acronyms-acro --> acronyms* --> registry,
compat-babel; analytics --> registry, compat-babel, compat-siunitx*;
analytics-json --> analytics; quantities --> compat-siunitx*.
iupac loads no base; it formats registry names only when registry is loaded.
```

### 2. Module Loading API & Compatibility Hooks

*   **Dual Idempotent Loading:** Package options (`\usepackage[loader-bib, names]{compounds}`) delegate directly to the idempotent preamble-only loader `\usecompoundsmodule{<clist>}`. Accepted opt-in module names are `export-json`, `loader-bib`, `loader-toml`, `names`, `quantities`, `overview-list`, and `overview-tabularray`. Later releases add four modules, each specified in its own design: `acronyms-acro` (with the internal base `acronyms`, [acronyms.md](./acronyms.md)), `iupac` ([iupac.md](./iupac.md)), and `analytics` and `analytics-json` ([analytics.md](./analytics.md)). The error `unknown-module` lists all eleven. Repeated loads of the same module are no-ops, preventing LaTeX option clashes across thesis classes and shared `.sty` preambles. Calling `\usecompoundsmodule` after `\begin{document}` or passing unknown module names raises a compile-time error. No `all` shortcut exists.
*   **No Core Stubs for Unloaded Modules:** Core defines no stub commands or stub quantity keys for unloaded modules, preserving side-by-side coexistence with `chemnum` when `names` is not loaded and keeping core decoupled from downstream milestones. Calling an unloaded module's command or option key produces standard undefined-control-sequence or unknown-key errors.
*   **Load-Order-Independent Compatibility Hooks:** `hyperref` integration activates automatically whenever `hyperref` is loaded regardless of load order. `compat-babel` (supporting both `babel` and `polyglossia`) loads on demand when `names` or `quantities` is loaded; KOMA-Script heading/TOC detection lives inside `overview-list`. Minimum baseline enforced at load time: LaTeX2e `2023-11-01`+ (TeX Live 2024+, required for starred `\MakeLinkTarget*`).

### 3. Public Command Surface & Hybrid Call-Site Grammar

#### Public Command Catalog

*   **Core (`compounds`):**
    *   `\cnr*[<options>]{<ref-list>}` — Typesets compound labels only (never emits prose words such as "compound"/"compounds").
    *   `\cnrinit[<options>]{<ref-list>}` — Allocates numbers without typesetting output or emitting PDF anchors, usable in both preamble and document body.
    *   `\cnrreset[<options>][<start-int>]` — Body-only command starting a new reset epoch so the next newly allocated main counter equals `<start-int>` (default `1`; call `\cnrreset[][5]` when omitting `<options>`), optionally setting `prefix=S` for Supporting Information (`S1`, `S2`) and issuing `\clearpage` by default (`clearpage = true | false`) so floats do not cross reset boundaries. Calling `\cnrreset` without `prefix=` clears the new epoch's prefix. Main-ID allocation remains document-global: re-citing an earlier-epoch `main-id` retains its original epoch and prefix, and newly introduced sub-compounds inherit their parent `main-id`'s epoch and prefix.
    *   `\cnrplain{<single-ref>}` — Expandable plain-text accessor reading from the document-start in-memory `pdfstring` table (safe in PDF bookmarks and custom macros).
    *   `\cmpdsetup{<key=val>}` — Unified configuration interface across core and loaded modules. Core installs a bidirectional load-time conflict guard against `chemnum`.
    *   `\DeclareCompoundSlotRole{<role>}{<keys>}`, `\DeclareCompoundComponent{<key>}{<keys>}`, `\DeclareCompoundAnnotation{<key>}{<keys>}`, `\DeclareCompoundAlias{<alias>}{<canonical-ref>}` — Preamble-only declaration commands registering positional roles, static components, annotations, and shorthand aliases.
*   **Opt-in `loader-bib` / `loader-toml` modules:**
    *   `\LoadCompoundsBib{<filepath>}` — Queues a `.bib` file (including frozen `.compounds.bib` exports) for ingestion at document start (hook `begindocument/before`).
    *   `\LoadCompoundsToml{<filepath>}` — Queues a `.toml` file under `LuaLaTeX` (raises an error under `pdfLaTeX`/`XeLaTeX` directing authors to freeze `.compounds.bib` under `LuaLaTeX` and load it via `\LoadCompoundsBib`).
*   **Opt-in `names` module:**
    *   `\cmpd*[<options>]{<ref-list>}` / `\Cmpd*[<options>]{<ref-list>}` — Typesets localized compound name + number, e.g., benzene (**1**). Multi-item `<ref-list>` entries render separated by `format/list-sep`; `\Cmpd` titlecases only the first item.
    *   `\cname*[<options>]{<ref-list>}` / `\Cname*[<options>]{<ref-list>}` — Typesets localized compound name, acronym, or formula without number. Always read-only (`no-record`: never allocates numbers or claims anchors; still wraps the printed name in a hyperlink when `link` is not `none` and a target exists). Multi-item lists use `format/list-sep`, and `\Cname` titlecases only the first item.
*   **Opt-in `quantities` module:**
    *   Defines no standalone command; registers inline quantity option keys (`mass`, `volume`, `amount`, `concentration`, `equiv`, `yield`, `purity`, `fraction`) into the call-site option space of `\cnr[]{}`, `\cmpd[]{}`, and `\cname[]{}`:
        *   `\cnr[mass={150}{mg}, equiv=1.0]{cat.a}` → **1** (150 mg, 1.0 equiv)
        *   `\cmpd[mass={150}{mg}, equiv=1.0]{cat.a}` → benzene (**1**, 150 mg, 1.0 equiv)
        *   `\cname[mass={150}{mg}]{cat.a}` → benzene (150 mg)
*   **Opt-in `overview-list` / `overview-tabularray` modules:**
    *   `\printcompoundsoverview[<options>]` — Typesets the hierarchical compound overview using `backend = auto | list | tabularray`.

#### Uniform `*` and Option Symmetry Contract

Across `\cnr`, `\cmpd`, and `\cname`, `*` is exact shorthand for `[ref-only, link=none]` (reads cached labels without recording an occurrence or emitting a link/anchor). Orthogonal call-site options include `ref-only` (skips recording/anchoring while still allowing clickable links when `link` is not `none`), `link = exact | sub | main | none`, `lang = <bcp-tag>` (registered by `compat-babel` whenever `names` or `quantities` is loaded), and `style = full | acronym | formula` (registered by `names`, raising an error if passed to `\cnr`).

#### Hybrid Path-ID Grammar & Canonical Tuple Normalization

Every input reference is detokenized at API entry so active `babel` shorthands (`"`, `:`, `;`, `!`, `?`, `=`) cannot alter lookup. References follow this BNF grammar:

```text
ref-list       := ref ( "," ref )*
ref            := alias-id | path-ref
path-ref       := main-id ( "." sub-id )? ( "+" component-tok )* ( "@" annotation-key )*
component-tok  := ( role-name ":" )? component-key
main-id        := [A-Za-z0-9_-]+
sub-id         := [A-Za-z0-9_-]+
alias-id       := [A-Za-z0-9_-]+
role-name      := [A-Za-z0-9_-]+
component-key  := [A-Za-z0-9_-]+
annotation-key := [A-Za-z0-9_-]+
```

*   **Disambiguation, Alias & Merge Rules:**
    *   `alias-id` declarations forbid shadowing any existing `main-id` (and vice versa—call-time path parsing and database ingestion both check the alias table) and forbid alias chaining.
    *   If an unqualified `+component-key` is registered under multiple roles (such as `Cl` in both `counterion` and `substituent`), `compounds` raises an immediate ambiguity error requiring explicit `role:key` (`+counterion:Cl`).
    *   Optional call-site `[role={k1, k2}]` / `[annotation={a1, a2}]` arguments apply across every item in `<ref-list>` (enabling `\cnr[counterion=BArF4]{cat.c, cat.d, cat.e}` → `5c–e^{{BAr^{F}}_4}`). Multi-valued roles union inline and optional values; roles declared `unique = true` raise a compile-time error when given conflicting values.
*   **Canonical Compound Address Tuple:** Every resolved reference normalizes to `(main-id, sub-id?, sorted-components, sorted-annotations)` serialized deterministically with components sorted lexicographically by `(role, key)` and annotations sorted lexicographically by key (empty slots preserved as `main|sub|comps|anns`, e.g., `cat|b|counterion=BArF4,ligand=PPh3|rac` or `cat|||`). Visual rendering sorts within each slot by preamble `(priority, key)`, decoupling canonical identity from preamble priority settings so shared databases remain portable. PDF destination names hash the canonical address (`cmpd-<md5>`), avoiding delimiter collisions. Every registry, counter, and cache lookup indexes TeX's `O(1)` hash table rather than scanning linear property lists, with no regex evaluation on the hot path.
*   **Asymmetric Validation:** Counter-driven base paths (`main-id` and `main-id.sub-id`) follow `core/undeclared = auto | warn | strict` (default `auto`): in Milestone 1, "declared" means previously initialized via `\cnrinit`; when `registry` is loaded in Milestone 2+, a base path also counts as declared if present in the loaded database (so `\cnr{cat.b+BArF4}` passes `strict` mode when `cat.b` is declared and `BArF4` is registered). `warn` logs a warning and still allocates; `core/undeclared` operates independently of `names/missing`. Static component and annotation keys always validate against their preamble registries at document call sites, failing immediately on typos.

### 4. Positional Slot Engine & Text-Mode Script Compositor

*   **Positional Slots:** The label renderer assembles six positional slots around the core counter:

    ```text
    [pre-prefix] <main><sub-label> [post-sup / post-sub] [post-suffix]
    ```

    Leading script slots (`pre-sup`/`pre-sub`) are excluded in v1; leading labels such as `[^{13}C]-` use `pre-prefix`.
*   **Declarative Built-In Preamble Defaults:** No chemistry role is hardcoded in the renderer. Every registered slot role and annotation contributes to canonical variant identity in v1. Built-in registrations map onto slots via `(slot, priority, separator, unique)`:
    *   `ligand` → `post-sup`, priority `10`, separator `,`, `unique = false`
    *   `counterion` → `post-sup`, priority `20`, separator `,`, `unique = false`
    *   `substituent` → `post-sub`, priority `10`, separator `,`, `unique = false`
    *   `annotation` (`\textit{rac}`, `\textit{meso}`, `\textit{syn}`, `\textit{anti}`) → `pre-prefix` (configurable globally via `format/annotation-slot = pre-prefix | post-suffix`), separator `-`, `unique = false`
*   **Slot Boundaries, Same-Slot Merging & Flat Call-Key Collision Check:** `pre-prefix` appends its separator before `<main>` (`rac-22b`); `post-suffix` prepends its separator after trailing scripts. Merging all roles targeting the same slot (ordered by `(priority, key)`, joining cross-role merges with `,`) into one super/subscript group prevents cross-role `Double superscript` and `Double subscript` errors. `format/label-font` wraps the full rendered label (Pass 1 renders bare `format/placeholder`, `??`). Call-site options share a flat key-value namespace: whenever core, a loaded module (`compat-babel`, `names`, `quantities`), or `\DeclareCompoundSlotRole` registers a call-site key, it checks for existing keys and raises an immediate compile-time error on overlap.
*   **Unified Text-Mode Script Compositor:**
    *   All `.aux` recording and hyperlink anchor placement are hoisted outside visual formatting so rendering is side-effect-free.
    *   Every `\DeclareCompoundComponent` and `\DeclareCompoundAnnotation` `display` payload evaluates strictly in **text mode** regardless of sibling script slots or surrounding math mode, avoiding compositor-side `\boldmath`, `\bfdefault`, or `unicode-math` mode-switching workarounds.
    *   Both single-sided trailing scripts (`22b^{{BAr^{F}}_4}`) and stacked or outer math-mode scripts (`22b_{Me}^{{BAr^{F}}_4}`, `$k_{\cnr{cat.b}}$`) share one unified script-positioning path: scripts are positioned via TeX math `^{...}` / `_{...}` while wrapping every script payload inside a font-inheriting, script-sized text box (never nesting `\mathchoice` across inner script levels), giving consistent baseline and sizing metrics across single-sided and stacked labels.
*   **Three Compiled Representations:** Each registered component and annotation compiles to three fields: (1) `canonical-id` (ASCII key for hash lookup, `.aux`, sorting, and PDF targets), (2) `display` (text-mode rendered tokens), and (3) `pdfstring` (expandable Unicode/ASCII string wired into PDF bookmarks, defaulting to `<key>` when omitted).

### 5. Shipout-Deferred `.aux` Lifecycle, Moving Arguments & Range Compression

```text
Pass N Typesetting:
  \cnr{cat.b+BArF4}
      |
      +--> [Read-Only Gate active? (no-link: TOC/header/\cnr*/PDF; no-record: [ref-only]/\cname/overview)]
      |        YES --> Render from .aux-loaded cache (no writes, no anchors; links allowed in no-record)
      |        NO  --> 1. Increment global per-canonical-ID occurrence UID
      |                   (and fire provenance callback if export-json loaded)
      |                2. Emit deferred .aux occurrence write
      |                   (discarded trial boxes in tabularray/amsmath/caption drop it)
      |                3. If per-ID UID == .aux-confirmed first shipped UID:
      |                   save/restore link targets + emit starred link target
      |                   Else if hyperref active: wrap in hyperlink per core/link cascade
      |                4. Render label from .aux-loaded cache (Pass 1 placeholder: ??)
      v
Page Shipout:
  TeX executes deferred .aux writes ONLY for shipped-out boxes
  (in printed page order for floats) -> ordered versioned records in .aux
      |
      v
End of Document Hooks:
  - \clearpage -> close & re-read .aux
  - enddocument/afteraux (after .aux re-read, before enddocument/info):
      * diff previous .aux snapshot vs. current shipped state -> latexmk rerun warning
      * opt-in export-json joins Pass-N provenance with confirmed .aux -> writes <jobname>.compounds.json
      * loader-toml (freeze-data=true) writes pruned <jobname>.compounds.bib via TeX I/O
  - enddocument/end:
      * l3build .lvt sidecar assertions dump generated .compounds.json / .compounds.bib via \SHOWFILE
```

*   **Decoupled 3-Stage Lifecycle (`declared` → `allocated` → `anchored`):**
    *   Database ingestion (`loader-bib`/`loader-toml`) never allocates a number.
    *   `\cnrinit` allocates numbers without placing PDF anchors using two tiers: preamble `\cnrinit` appends to an in-memory preamble priority queue committed at document start *before* replaying buffered `.aux` records (strictly preceding page-1 shipouts), while body `\cnrinit` emits a shipout-deferred `.aux` record (preserving horizontal spacing in horizontal mode and attaching safely to the next paragraph/section/float boundary in vertical mode).
    *   Each non-read-only call increments a global per-pass per-canonical-ID occurrence UID counter (surviving trial-box TeX groups so shipped boxes receive stable UIDs across passes). The earliest shipped-out non-read-only appearance claims the single starred link target (`cmpd-<md5>`), saving and restoring both `hyperref` and kernel link-target state so surrounding `\section`/`\caption` `\label`s remain intact. Authors who want an early mention skipped may mark it `[ref-only]`. Unprinted initialized variants and phantom parents follow the single `core/link` upward cascade (`exact` → `sub` → `main` → `none`) to the nearest ancestor with a printed anchor (resolving to `none` when no ancestor is printed).
*   **Two-Level Read-Only Gate & `\MakeUppercase` Protection:** Core maintains two depth-counted read-only states: `no-record` (suppresses `.aux` writes and anchor claiming while allowing clickable links; used by `[ref-only]`, `\cname`, and overview rows) and `no-link` (also suppresses hyperlinks; used by `\cnr*`, TOC/LOF/LOT, running headers, and PDF bookmarks). Core hooks standard TOC/LOF/LOT boundaries, KOMA-Script TOC boundaries, output-page header/footer execution, and PDF bookmark rendering. All public `s O{} m` compound macros are registered with expand equivalents that wrap the whole call in `\NoCaseChange`, so `\MakeUppercase` running headers (`book`, `report`, `fancyhdr`, `revtex`) preserve both case-sensitive compound IDs and optional `[...]` keys.
*   **Versioned `.aux` Record Format:** Every `.aux` file begins with no-op guards for three versioned `vI` records (`@reset`, `@init`, `@occ`) so disabling modules or rolling back never fails on stale `.aux` files. Start-of-document `.aux` reading buffers records into a sequence replayed at document start after the preamble `\cnrinit` queue; deleted compound IDs from prior runs are evicted. At `enddocument/afteraux`, state diffs comparing `(epoch, epoch-prefix, main, sub, first-shipped-uid, first-printed-page)` emit `"Package compounds Warning: Compound labels may have changed. Rerun to get cross-references right."` for automatic `latexmk` convergence.
*   **In-Memory Expandable Plain-Text Cache:** Rather than writing per-variant plain-text records to `.aux`, core pre-computes expandable `pdfstring` values in memory at document start for all `.aux`-known compounds and declared aliases, indexed by `<canon>`, `<alias>`, and bare `main`/`main.sub`. `\cnrplain` and PDF bookmark rendering look up this table directly and return `format/placeholder` (`??`) on Pass 1 or cache miss; headings using inline `+`/`@` shorthands or `[<opts>]` modifiers use `\DeclareCompoundAlias` (or `\texorpdfstring`).
*   **Range Compression (Minimum Run Length = `3`):**
    *   Applies strictly to consecutive ascending non-static sub-labels sharing identical `(main-id, sorted-slots)` in input order (bare main-counter lists such as `1, 2, 3` and Pass-1 `??` lists remain uncompressed).
    *   Consecutive runs compress when length ≥ `core/min-range-length` (default `3`): sub-threshold consecutive runs (such as pairs `22a,b` or factored modified pairs `5a,b^{{BAr^{F}}_4}`) join sub-labels with `format/sub-list-sep` (`,`), while runs of `3+` compress with `format/range-sep` (`--`) and factor out shared static slots (`22a–c`, `5c–e^{{BAr^{F}}_4}`). Non-consecutive same-parent sub-labels (`22a, 22c`) and heterogeneous static components (`5c^{{BAr^{F}}_4}, 5d^{{PF}_6}`) stay separate via `format/list-sep`.
    *   Within a compressed range, each endpoint resolves its own anchor/link state independently (wrapping only the sub-label endpoints in hyperlinks so factored prefixes and trailing stacked scripts remain outside link boxes), while interior elements whose first shipped-out appearance falls inside the range receive zero-width hidden anchors at the range site.
*   **Opt-in `export-json` Module:** Kept outside core so minimal builds incur no JSON-escaping or provenance overhead. When loaded, it registers a call-site provenance callback capturing normalized source filepath and line number per `(canon, uid)`, joins them against the confirmed `.aux` shipped stream at `enddocument/afteraux`, and writes `<jobname>.compounds.json` in UTF-8 RFC 8259 JSON (escaping `"`, `\`, and control characters `0x00–0x1F`) including both formatted `page` and physical `abs_page`.

### 6. Normalized Metadata Registry & Data Loaders (`registry`, `loader-bib`, `loader-toml`)

*   **Variant-Aware `registry` (Internal On-Demand Base):** Stores records keyed by canonical compound address and tracks an `O(1)` set of accessed canonical IDs (including resolved parent-fallback ancestors) for downstream consumers such as `loader-toml` freeze export. Visual slot keys (`slot`, `priority`, `separator`, `display`, `label`, `position`) inside `.bib`/`.toml` raise an error; unrecognized non-visual fields (e.g., `notes`, `supplier`) are ignored silently. Variant-specific physical fields (`formula`, `mw`, `cas`, `smiles`, `inchi`, `inchikey`, `ghs`) never inherit from parent entries; `registry/parent-fallback = true` enables parent fallback only for descriptive naming fields (`name`, `name-cap`, `acronym`).
*   **Three Field Value Domains:**
    1.  **Opaque Verbatim Identifiers:** `smiles`, `inchi`, `inchikey`, `cas`, `ghs` — ASCII-only single-line values stored permanently as raw detokenized strings and never TeX-tokenized.
    2.  **Typed Numeric Scalar:** `mw` — stored as a raw ASCII numeric string for `siunitx` (or plain-text) formatting.
    3.  **Structured Display Strings:** `name`, `name-cap`, `acronym`, `formula`, and optional `pdfstring` (plus language suffixes `name-<tag>`, `name-cap-<tag>`, `acronym-<tag>`, `pdfstring-<tag>`) — stored as raw strings during scanning; expandable `pdfstring` representations for `.aux`-known compounds are pre-populated eagerly at document start (so headings before first body mention work in PDF bookmarks), while display tokens retokenize on first document access (cached in `O(1)` hash storage). `formula` delegates to a preamble-configurable formula renderer hook (`\ch`, `\ce`, or empty passthrough).
*   **Preamble-Independent Database Keys:** Modified variant keys in `.bib` and `.toml` MUST write explicit `role:key` prefixes (e.g., `@compound{cat.b+counterion:BArF4@rac}` / `[compounds."cat.b+counterion:BArF4@rac"]`) and MUST NOT use preamble aliases. Ingestion canonicalizes keys purely syntactically (lexicographic `(role, key)` sorting) without reading preamble component declarations, allowing a 500-compound lab database to load in a 10-compound manuscript without declaring unused components.
*   **`loader-bib` (Cross-Engine Non-Regex `expl3` Scanner):**
    *   `\LoadCompoundsBib` queues file paths in the preamble and performs a full-file scan at document start (hook `begindocument/before`; storing raw strings only; deferring `.aux` demand filtering until profiling indicates a need).
    *   Supports `@compound{<key>, ...}` (case-insensitive entry type and field names; case-sensitive keys; error on duplicate keys) with balanced `{...}` values (multi-line display values join lines with a single space) and bare alphanumeric/numeric tokens.
    *   Rejects structural `"..."`, `@string`, and `#` outside `{...}` inside `@compound` entries with filename, line, entry key, and field diagnostics. Unknown entry types (`@article`, `@book`, `@comment`) are skipped by balanced `{...}`/`(...)` scanning (ignoring `"..."` and `#` inside skipped entries), and `%` line comments outside entries are ignored.
*   **`loader-toml` (`LuaLaTeX`-Only Subset + Pruned `.bib` Freeze Export):**
    *   Scopes parsing to a documented `.bib`-equivalent TOML subset (`[compounds."<id>"]` or bare `[compounds.<id>]`, `"..."` basic strings, `'...'` literal strings for backslash-containing SMILES, numeric scalars, `#` comments, and 1-level inline localized tables `name = { default = "benzene", de = "Benzol" }` or flat `name-de = "Benzol"`) implemented in a local Lua module table with no external dependencies and no global writes.
    *   Lua remains read-only: all `.toml` reads route through one checked `kpse` helper respecting `openin_any` and recording input dependencies for `latexmk -recorder`, transferring raw strings verbatim to `expl3`.
    *   When `loader-toml/freeze-data = true`, TeX writes `<jobname>.compounds.bib` at `enddocument/afteraux` (automatically respecting `-output-directory`), exporting only the intersection of TOML-loaded keys (tracked privately by `loader-toml`) and `registry`-accessed / core-shipped keys (automatically capturing `\cname`-only compounds and `parent-fallback` ancestors without clashing with co-loaded `.bib` files). Freeze validates balanced `{...}` on all fields and unescaped `%` strictly on display fields (never verbatim SMILES), normalizing literal newlines to spaces.
    *   Under `pdfLaTeX`/`XeLaTeX`, `loader-toml` raises an immediate error instructing the author to freeze `<jobname>.compounds.bib` under `LuaLaTeX` and load it explicitly via `loader-bib` (`\LoadCompoundsBib{...}`).

### 7. Modular Inline `names` & `quantities`

*   **`names` Module (No `siunitx` Dependency):**
    *   Loads internal `compat-babel` on demand. To prevent LaTeX2e's built-in kernel `\BCPdata` (`en-US`) from overriding bare `name` in documents without a language package, `compat-babel` reads `\BCPdata` only when `babel` or `polyglossia` is loaded (treating blank, `und`, and `und-*` as unresolved and falling back to `\languagename` for `.ldf`-only dialects, handling `polyglossia`'s late `begindocument/end` initialization). Without `babel`/`polyglossia` and without a `lang` override, resolution checks bare `name` first and `name-en` only if `name` is absent.
    *   Normalizes all BCP-47 tags to lowercase and resolves localized `name` (and optional localized `acronym-<tag>`) in strict order: explicit override (`[lang=<bcp>]` or `names/lang`) → exact active tag (`de-at`) → primary active language (`de`) → `\languagename` fallback (only when `\BCPdata` is empty) → language-neutral default (`name`).
    *   Sentence-initial capitalization (`\Cmpd`, `\Cname`) locks the winning language bucket first and checks `name-cap-<resolved>` only within that bucket (preserving *tert*-Butyl, *N*,*N*-Dimethylformamide, 2,4-Dinitrophenol without falling back to another language's `name-cap`), falling back to locale-aware titlecasing using the active casing tag. Under `style = acronym | formula`, missing fields fall back to `name` with a warning (or `names/missing` if `name` is also absent), and `\Cmpd`/`\Cname` skip first-letter titlecasing.
    *   Combines localized name, `\cnr` label, and any populated generic call suffix via single-pass substitution in `names/template` (default `{name} ({number}{suffix})`, inserting the suffix separator when non-empty).
*   **`quantities` Module (`siunitx` v3 Only, Independent of `names`):**
    *   Loads `siunitx` and enforces v3 (aborting on v2). Calls `siunitx` v3's `expl3` quantity API directly (applying unit-specific options) to avoid `\qty` macro collisions in documents loading `physics` (common in `revtex4-2`).
    *   Declares internal package-prefixed unit macros once at load time (wrapping any custom `equiv-label`/`yield-label` overrides so all fixed-unit keys remain compatible with `forbid-literal-units = true`; dimensioned keys pass user-supplied units through to `siunitx` verbatim).
    *   Populates core's generic post-render suffix slot (`\cnr` and `\cname` append ` <open><suffix><close>`, default `(...)`; `\cmpd` consumes and clears the suffix slot to substitute `{suffix}` inside `names/template`, keeping Milestone 1 and Milestone 2 decoupled from `quantities`). Passing any quantity key with a multi-item `<ref-list>` raises an immediate error.
    *   Renders multiple quantity keys in call-site input order separated by `quantities/sep`. Dimensioned keys (`mass`, `volume`, `amount`, `concentration`) inspect braced-group structure: `2` braced groups `{val}{unit}` → single quantity, `3` braced groups `{min}{max}{unit}` → quantity range, any other structure → compile-time error. Fixed-unit keys (`equiv`, `yield`, `purity`, `fraction`) accept an ungrouped scalar or strictly `2` braced groups `{min}{max}` (erroring on `1` or `>= 3` braced groups), formatting via localized templates (`en`: `1.0 equiv`, `85% yield`; `de`: `1,0 Äq.`, `85% Ausbeute`; `fr`: `1,0 éq.`, `85 % rendement`; `purity`: `99%`; `fraction`: `mol% | wt% | %`; unsupported languages fall back to `en`). Comma decimals must be braced (`equiv={1,5}`); quantities are omitted inside PDF bookmarks.

### 8. Decoupled Overview Modules (`overview-list`, `overview-tabularray`)

*   **`overview-list` (Zero-Dependency Base & List Renderer):**
    *   Owns `\printcompoundsoverview[<opts>]` (`backend = auto | list | tabularray`) and shared hierarchical tree aggregation.
    *   Reads `.aux`-persisted usage inside the `no-record` gate (safe in front matter, clickable links preserved) and omits unprinted `\cnrinit`-only compounds unless `overview/include-unprinted = true`.
    *   Sorts entries by `(reset-epoch, main-rank, sub-rank, canonical-slot-order)` where bare `main` precedes `main.sub` and `canonical-slot-order` places unmodified entries before lexicographically ordered `comps|anns`.
    *   Builds the hierarchical tree (`22` → `22b` → `22b^{{BAr^{F}}_4}`) and applies bottom-up phantom-parent pruning (`conditional | omit | always`): in default `conditional` mode, any phantom `sub` node with `< 2` direct rendered children and no database entry is pruned (promoting its children to direct children of `main`), and an unlinked phantom `main` header row (blank page) is synthesized only when `main` has ≥ 2 direct rendered children or its own database entry.
    *   Renders the tree directly as a nested list (label, optional name/formula, and page) without writing an extra sidecar file. When a KOMA-Script class is active, inspects its `listof` setting (`totoc`/`numbered`) to emit the matching KOMA heading (`\addchap`/`\addchap*` or `\addsec`/`\addsec*`); standard classes emit `\chapter*`/`\section*`.
*   **`overview-tabularray` (`longtblr` Renderer):**
    *   Auto-loads `overview-list` (guaranteeing automatic multi-column fallback and sharing tree aggregation with no separate backend plugin SPI) and enforces minimum `tabularray` version `2024A` (`2024-02-16`).
    *   Single-column `backend = auto` selects `tabularray` when loaded (else `list`). Pre-assembles the table body using only structural `&`/`\\` separators and unexpanded per-cell wrapper macros (preventing `\\[...]` optional-argument hijacking on labels starting with `[`, such as `[^{13}C]-` or `[Ru(bpy)3]2+`).
    *   Renders default columns (`label,name,formula,page`, falling back to `label,page` when `registry` is unloaded; `mw` formats with `siunitx` when loaded or plain-text `g/mol` otherwise) with an empty-pass-1 notice row and emits a warning above `overview/row-warn-limit` (`400`).
    *   Detects `twocolumn` and `multicol` layouts: under `backend = auto`, falls back to `overview-list` with a log warning; when `backend = tabularray` is requested explicitly, raises an error directing authors to `backend = list`, `\onecolumn`, or `\onecolumngrid` (for `revtex4-2`).

## Alternatives Considered

### Alternative 1: Extending or Wrapping `chemnum` / `chemmacros`

*   **Pros:** Reuses established CTAN numbering and chemistry macro packages.
*   **Cons:** `chemnum`'s fixed `(main, sub)` hierarchy cannot represent reusable static modifiers (`22b^{{BAr^{F}}_4}`, `5^{{BAr^{F}}_4}`); its hyperlinks target only the parent main label; immediate `.aux` writes and global state mutations during trial boxes fail inside `tabularray`.
*   **Reason for Rejection:** Composable multi-part labels, exact-variant linking, and shipout-safe state handling cannot be built on `chemnum`'s fixed two-level state machine.

### Alternative 2: `LuaLaTeX`-Only Core Package

*   **Pros:** Allows implementing parsing, storage, sorting, and formatting solely in Lua with fast execution.
*   **Cons:** Excludes `pdfLaTeX`, which remains required by many chemistry journal submission systems (`achemso`, `elsarticle`, `revtex`) and arXiv pipelines.
*   **Reason for Rejection:** Journal manuscript authors require `pdfLaTeX` compatibility across core numbering, `.bib` loading, inline naming, quantities, and overviews.

### Alternative 3: Monolithic Single-Load Package or `all` Module Shortcut

*   **Pros:** Single preamble line with every command always defined.
*   **Cons:** Unconditionally loading `siunitx`, `tabularray`, and database code increases compile time and causes package option clashes in journal templates.
*   **Reason for Rejection:** Opt-in modules without an `all` shortcut keep minimal manuscripts free of unwanted dependencies.

### Alternative 4: Unphased Monolithic v1 Delivery

*   **Pros:** Ships all four subsystems simultaneously in one release.
*   **Cons:** High integration risk before the core numbering model and `.aux` convergence are proven across engines and journal classes.
*   **Reason for Rejection:** Phasing Milestones 1–4 lets each subsystem pass cross-engine `l3build` gates independently.

### Alternative 5: Hardcoded Semantic Component Roles (`counterion`, `ligand`, `substituent`)

*   **Pros:** Simpler initial declaration code tied directly to common organometallic roles.
*   **Cons:** Fails when authors need oxidation states, solvates, charges, polymorphs, or isotopes; separate superscript macros risk cross-role `Double superscript` errors.
*   **Reason for Rejection:** A generic positional slot engine with built-in preamble defaults supports arbitrary future roles without core changes and merges same-slot entries without `Double superscript`/`Double subscript` errors.

### Alternative 6: Immediate `.aux` Writes + Per-Package Measuring Guards (or `\UseTblrLibrary{counter}`)

*   **Pros:** Can target older TeX Live versions without relying on deferred shipout matching.
*   **Cons:** `\UseTblrLibrary{counter}` restores only LaTeX2e `\newcounter` registers and leaves `expl3` globals, `.aux` writes, and `hyperref` targets unprotected; per-package guards miss `tabularx`, `caption`, `tcolorbox`, and `tikz` while relying on undocumented private `tabularray` internals.
*   **Reason for Rejection:** TeX's native deferred `\protected@write\@auxout` automatically discards writes inside dropped trial boxes across boxing packages that discard trial boxes without shipping them out, without patching private internals.

### Alternative 7: Using `ltproperties` Alone for Ordered Shipout Streams

*   **Pros:** Reuses LaTeX2e's newer kernel property storage.
*   **Cons:** `ltproperties` writes kernel-owned random-access `r@<label>` macros with no ordered shipout list, no iterator, and no versioned `compounds` `.aux` guard.
*   **Reason for Rejection:** Package-owned deferred `.aux` records are required to recover shipped-out occurrence order and protect stale `.aux` rollback.

### Alternative 8: External Biber Pass for `.bib` Ingestion

*   **Pros:** Provides full BibTeX/Biber sorting and syntax support.
*   **Cons:** Adds a mandatory external build step and couples chemical metadata to bibliography tooling.
*   **Reason for Rejection:** Direct non-regex `expl3` `.bib` scanning runs inside standard LaTeX passes with no external tool dependencies.

### Alternative 9: Shipping a Lua `.bib` Fast-Path Alongside `expl3` in v1

*   **Pros:** Faster parsing on very large `.bib` files under `LuaLaTeX`.
*   **Cons:** Maintaining two `.bib` parsers before profiling risks behavioral divergence between local `LuaLaTeX` drafts and `pdfLaTeX` submission servers.
*   **Reason for Rejection:** Deferred to v2 until `bench-1000.bib` profiling demonstrates a bottleneck.

### Alternative 10: Custom `.cpd.dat` Binary/TeX Freeze Format Instead of Pruned `.bib`

*   **Pros:** Avoids running the `.bib` scanner on frozen `LuaLaTeX` exports.
*   **Cons:** Introduces a third metadata file format, a third parser in `registry`, and catcode-escaping hazards for verbatim SMILES/InChI strings (`%10`, `#`, `\`).
*   **Reason for Rejection:** Emitting a pruned `<jobname>.compounds.bib` reuses `loader-bib`'s existing verbatim scanner with no extra format or parser code.

### Alternative 11: Formatting Rules Inside Data Files & Quoted/`@string` `.bib` Subsets

*   **Pros:** Single combined config/data file; broader compatibility with legacy BibTeX tools.
*   **Cons:** Embedding visual rules in data files prevents reusing one database across theses and journals; `"..."` quotes and `@string`/`#` add `\"` umlaut escaping hazards, `#` SMILES conflicts, and `.bib`-only macro semantics absent in TOML.
*   **Reason for Rejection:** LaTeX-only formatting keeps databases portable, and braced-or-bare-token `@compound` syntax aligns 1:1 with the TOML subset.

### Alternative 12: Opaque Pre-Declared Flat IDs, Key-Value-Only, or Path-Only Grammars

*   **Pros:** Flat IDs avoid delimiters; KV-only minimizes path syntax; path-only minimizes typing.
*   **Cons:** Pre-declaring every hierarchical variant slows drafting; KV-only cannot mix differently modified variants in one comma list without aliases; path-only collides when two roles share a key (`Cl`).
*   **Reason for Rejection:** The hybrid grammar handles both heterogeneous comma lists and role-disambiguated or list-wide modifiers while preserving auto-created counter paths and strict static validation.

### Alternative 13: Uniform `\cpd` Prefix, Numbers-First `\cmpd` Core, or Automatic `\Cnr` Word Prefixes

*   **Pros:** `\cpd*` avoids all `chemnum` overlap; numbers-first `\cmpd` matches `chemnum` familiarity; `\Cnr` capitalizes automatic word prefixes.
*   **Cons:** `\cpdfull` adds verbosity for combined prose; numbers-first `\cmpd` blocks `chemnum` coexistence in core-only builds; automatic word prefixes add core surface area and make `\Cnr` a no-op for bare labels.
*   **Reason for Rejection:** Split semantic commands (`\cnr` for bare labels in core; `\cmpd`/`\Cmpd` and `\cname`/`\Cname` in `names`) keep core collision-free with `chemnum` and keep `\cnr` focused strictly on labels.

### Alternative 14: Package-Options-Only or Loader-Macro-Only Module Loading

*   **Pros:** Single loading syntax to document.
*   **Cons:** Package-options-only causes `Option clash` errors in thesis wrapper classes; loader-macro-only forces two preamble lines in simple manuscripts.
*   **Reason for Rejection:** Supporting both `\usepackage[...]{compounds}` and idempotent `\usecompoundsmodule{...}` via one shared routine avoids option clashes without sacrificing one-line setup.

### Alternative 15: Dual-Mode Payload Evaluation, Dual-Path Positioning, Pure Box-Stacking, or External Formula Hook as Primary Script Engine

*   **Pros:** Evaluating scripts in math mode when stacked avoids box wrappers; pure box-stacking avoids math positioning; delegating to external formula packages matches surrounding formula typography.
*   **Cons:** Switching component `display` payloads between text and math modes breaks payload determinism and requires mode-dependent `\boldmath`/`unicode-math` workarounds; separate text-box vs. math-positioned paths risk metric drift between single-sided and stacked labels; custom two-level `^`/`_` box-stacking in `expl3` carries kerning and clipping risk across fonts; external chemistry formula parsers apply formula-specific `^`/`_` rules that conflict with arbitrary nested scripts.
*   **Reason for Rejection:** Evaluating every `display` payload in text mode and delegating both single-sided and stacked script layout to one unified math-positioned script-sized text-box path preserves font inheritance and uniform script metrics.

### Alternative 16: Standalone `\cqty` Command, Preamble Default Units, or Whitespace-Split Strings for `quantities`

*   **Pros:** Dedicated command isolates syntax; default units or whitespace strings shorten typing.
*   **Cons:** A standalone command duplicates compound referencing; default units cause silent 1000× scale errors when moving procedures across documents; ambiguous whitespace splitting breaks on digit-grouping spaces, comparators (`< 5 mg`), ranges, and space-separated units (`mol L^{-1}`).
*   **Reason for Rejection:** Extending `\cnr[]{}`, `\cmpd[]{}`, and `\cname[]{}` with explicit braced `{value}{unit}` pairs and braced-group range dispatch avoids scale corruption and ambiguous whitespace splitting.

### Alternative 17: Range Compression Minimum Run Length `2`

*   **Pros:** Compresses consecutive pairs (`22a–b`).
*   **Cons:** Standard chemistry journal style formats pairs as `22a,b` and reserves dashes for three or more consecutive items (`22a–c`).
*   **Reason for Rejection:** Default minimum run length `3` (configurable) matches literature convention.

### Alternative 18: Always-Omit or Always-Materialize Phantom-Parent Overview Rows

*   **Pros:** Simpler tree traversal with no child-count check.
*   **Cons:** Strict omission loses grouping for multi-variant families; always-materializing adds redundant single-child wrapper rows (`5` above a lone `5^{{BAr^{F}}_4}`).
*   **Reason for Rejection:** Bottom-up conditional direct-child grouping (configurable to `omit` or `always`) synthesizes parent headers only when a parent has ≥ 2 direct rendered children or a database entry.

### Alternative 19: Bundled PDF/EPS/SVG Scheme Placeholder Replacement

*   **Pros:** Automates replacing temporary placeholder tags inside vector reaction schemes during LaTeX compilation.
*   **Cons:** Requires `--shell-escape` plus external Python/PyMuPDF/Conda dependencies that fail CTAN distribution and publisher build pipelines.
*   **Reason for Rejection:** External placeholder-replacement scripts can read the opt-in `export-json` manifest without adding `--shell-escape` or runtime dependencies to `compounds`.

### Alternative 20: `.aux`-Demand-Filtered `.bib` Loading on Pass 2+ vs. Full-File Raw Scan

*   **Pros:** Filtering `.bib` entries against `.aux` on Pass 2+ could shrink `pdfLaTeX` hash usage on multi-thousand-entry databases.
*   **Cons:** Compounds referenced solely via read-only `\cname` do not emit `.aux` occurrence records, so `.aux`-only filtering would silently drop their metadata; Pass 1 would still require a full scan or emit missing-name warnings across the entire document.
*   **Reason for Rejection:** Full-file scanning storing raw strings (with on-first-access retokenization for display tokens and eager `pdfstring` population only for `.aux`-known entries) avoids missing `\cname` metadata while bounding TeX tokenization cost; demand filtering can be revisited if benchmarks show `pdfLaTeX` pool exhaustion.

## Non-Functional Requirements

*   **Performance & Memory Budgets:**
    *   Core compound lookups and counter storage MUST index TeX's `O(1)` hash table (no monolithic linear-scan `expl3` `prop`) and MUST NOT invoke `l3regex` on the `\cnr` hot path or inside the `loader-bib` scan loop.
    *   Local reference targets under `pdfLaTeX`: core compilation delta for 500 compounds / 5,000 `\cnr` calls (`./benchmarks/bench-500-compounds.tex` minus `./benchmarks/bench-baseline.tex`) `< 1.5 s/pass`, and full-file `.bib` scanning (`./benchmarks/fixtures/bench-1000.bib`, 1,000 entries, 50 referenced) `< 1.0 s/pass`. CI gates on static invariants (`l3regex` ban) and 100-vs-500 linear scaling with zero TeX pool exhaustion (logging timings non-blockingly so shared runner jitter does not fail builds).
*   **Security & Sandbox Compliance:**
    *   No `--shell-escape` invocations anywhere in core or opt-in modules.
    *   Lua code in `loader-toml` MUST remain read-only: every `.toml` read MUST resolve paths via `kpse.find_file`, verify `openin_any` via `kpse.in_name_ok_silent_extended`, record dependencies via `kpse.record_input_file`, and route `io.open` through one checked helper (since v0.3.0 `open_checked` in `src/compounds-fileio.lua`, shared by `compounds-toml.lua` and `compounds-analytics-json.lua`). All `.compounds.bib` file output MUST execute via TeX `\iow_open:Nn`.
    *   All Lua code MUST reside in a local module table and write no global variables (`luacheck` with `std = "lua53"` and explicit `read_globals`).
*   **Rollout, Backward Compatibility & Diagnostics:**
    *   Minimum supported versions enforced via immediate `l3msg` version-mismatch errors: LaTeX2e `2023-11-01`+ (TeX Live 2024+), `siunitx` v3 (`2021-05-17`+, for `quantities`), and `tabularray` `2024A` (`2024-02-16`+, for `overview-tabularray`).
    *   `.aux` record format MUST include a version tag (`vI`) and emit `\providecommand` no-op guards so disabling opt-in modules or rolling back versions never aborts compilation on a stale `.aux` file.
    *   All `.bib`/`.toml` parse errors MUST report filename, line number, entry key, and field name via `l3msg`.

## Risks & Mitigations

*   **Security & Input Sanitization (Lua File Access & Database Trust Boundary):** A crafted `.toml` path could attempt to read files outside TeX's `openin_any` sandbox. As in standard BibTeX, display fields (`name`, `formula`) are trusted TeX markup (on-first-access retokenization is a performance optimization, not a security sandbox), whereas raw chemical syntax in verbatim identifier fields (`smiles`, `inchi`, `inchikey`, `cas`, `ghs`) could accidentally break TeX catcodes if tokenized. *Mitigation:* Lua code is read-only and routes all opens through one helper enforcing `kpse.find_file` + `kpse.in_name_ok_silent_extended`; verbatim identifier domains are read raw (via `\ior_str_get:NN` or LuaTeX catcode table `-2`) and never TeX-tokenized.
*   **Class Redefinition of `\@outputpage` / `\@starttoc` Read-Only Gate Boundaries:** Document classes or TOC packages (`revtex4-2`, `memoir`, `tocloft`, `hyperref`) can redefine `\@outputpage` or `\@starttoc`, causing `cmd/<name>/after` hooks to be skipped if patched globally. *Mitigation:* Track read-only state via depth-counted / group-scoped boundaries, verify running-header and TOC safety across `scrbook`, `achemso`, `elsarticle`, `revtex4-2`, and `fancyhdr` in `l3build` tests, and protect all `s O{} m` commands against `\MakeUppercase` with an expand equivalent that wraps the call in `\NoCaseChange`.
*   **`longtblr` Compile-Time & Multi-Column Limits (`400+` Rows in `pdfLaTeX`):** `tabularray` buffers entire tables before typesetting, slowing `pdfLaTeX` builds on large tables and failing in `twocolumn` (`revtex4-2`, `elsarticle`) or `multicol` layouts. *Mitigation:* Emit a warning above `overview/row-warn-limit` (`400`) recommending `overview-list`; detect `twocolumn` and `multicol`, falling back automatically to `overview-list` under `backend = auto` and raising a diagnostic error under explicit `backend = tabularray`.
*   **Full-File `.bib` Scan Scaling on Very Large Lab Databases (`2,000+` Entries):** Scanning `.bib` files in full trades pass-2 demand filtering for Pass 1 completeness and `\cname`-only metadata coverage. *Mitigation:* Store raw strings during scanning, retokenize display tokens on first access, profile `bench-1000.bib` in CI, and add demand filtering only if profiling shows `pdfLaTeX` pool exhaustion.
*   **Multi-Pass Pagination & Float Oscillation:** Width changes between Pass 1 (`??`) and Pass 2 (resolved labels) can shift line/page breaks or trial-pass counts. *Mitigation:* Use global per-pass occurrence UIDs scoped per canonical ID (isolating volatility to single compounds), flush floats on `\cnrreset`, and enforce `checkruns = 3` convergence tests with standard `latexmk` rerun warnings.
*   **Stale Frozen `.compounds.bib` Under `pdfLaTeX`:** Editing a local `.toml` file without re-running `LuaLaTeX` with `freeze-data = true` leaves an older `.compounds.bib` file on disk. *Mitigation:* Document the explicit `LuaLaTeX` freeze → `pdfLaTeX` `\LoadCompoundsBib` workflow in `./docs/ctan/compounds.tex` and fail immediately if `loader-toml` is loaded under `pdfLaTeX`/`XeLaTeX`.
*   **Publisher TeX Live Baseline Lag:** Requiring LaTeX2e `2023-11-01`+ (TeX Live 2024+) for starred `\MakeLinkTarget*` excludes older build servers (TL 2021–2023) until updated. *Mitigation:* Fail at load time with an explicit minimum-version message rather than low-level undefined-control-sequence errors (e.g., missing `\MakeLinkTarget*`).

## Additional Resources

*   **Local TeX Live 2026 package and macro check:** Verified `compounds.sty` is absent from local TeX Live 2026 and that the core/naming commands (`\cnr`, `\cnrinit`, `\cnrreset`, `\cnrplain`, `\cname`, `\Cname`) do not collide with `chemmacros`, `chemformula`, `mhchem`, `siunitx`, or `babel` (`\cmpdsetup` and `\cmpd` collide with `chemnum`, which is guarded bidirectionally in core `compounds.sty`; long package-prefixed commands `\usecompoundsmodule`, `\LoadCompounds*`, `\DeclareCompound*`, and `\printcompoundsoverview` use the `Compound(s)` namespace).

## Future Improvements

*   **Done:** `iupac` (v0.2.0, [iupac.md](./iupac.md)) and `analytics` / `analytics-json` (v0.3.0, [analytics.md](./analytics.md)). 2D NMR and hyphenation hints for narrow columns remain future work there.
*   **v2 Lua `.bib` Fast-Path:** Optional `LuaLaTeX` acceleration for `loader-bib` if cross-engine `l3build` profiling demonstrates a bottleneck in non-regex `expl3` `.bib` scanning, gated behind a byte-identical parity test suite.

--------------------------------------------------------------------------------

## Detailed Implementation Plan

All files below are created in the new repository: `.sty`/`.def`/`.lua` sources under `./src/`, documentation in `./docs/ctan/compounds.tex` and `./README.md`, `l3build`/CI configs at root and `./.github/`, tests under `./testfiles*/`, and benchmarks under `./benchmarks/`. Implementation proceeds milestone-by-milestone (M1 → M2 → M3 → M4), gated by per-milestone `l3build` checks.

### Concrete Configuration Keys, Data Schemas & Cross-Module SPIs

#### Public `l3keys` Specification (`\cmpdsetup`)

All setup keys live under `l3keys` module `compounds` with subkey paths (`\keys_define:nn { compounds } { core / ... }`):

| Key Path | Type / Values | Default | Scope / Module |
| :--- | :--- | :--- | :--- |
| `core/undeclared` | choice: `auto`, `warn`, `strict` | `auto` | Global / Core (M1) |
| `core/min-range-length` | int (`>= 2`) | `3` | Local / Core (M1) |
| `core/link` | choice: `exact`, `sub`, `main`, `none` (cascades upward to `none`) | `exact` | Local / Core (M1) |
| `format/main-prefix` | token list (epoch-0 initial prefix at `begindocument`) | *(empty)* | Global / Core (M1) |
| `format/main-format` | choice: `arabic`, `roman`, `Roman`, `alph`, `Alph` | `arabic` | Local / Core (M1) |
| `format/sub-format` | choice: `alph`, `Alph`, `arabic`, `roman` | `alph` | Local / Core (M1) |
| `format/label-font` | token list (e.g., `\bfseries`) | `\bfseries` | Local / Core (M1) |
| `format/annotation-slot` | choice: `pre-prefix`, `post-suffix` | `pre-prefix` | Global / Core (M1) |
| `format/list-sep` | token list | `,~` | Local / Core (M1) |
| `format/sub-list-sep` | token list | `,` | Local / Core (M1) |
| `format/range-sep` | token list | `--` | Local / Core (M1) |
| `format/placeholder` | token list | `??` | Local / Core (M1) |
| `registry/parent-fallback` | bool (applies to `name`, `name-cap`, `acronym`) | `false` | Global / `registry` (M2) |
| `loader-toml/freeze-data` | bool | `false` | Global / `loader-toml` (M2) |
| `names/template` | token list | `{name} ({number}{suffix})` | Local / `names` (M2) |
| `names/formula-cmd` | cs/token list (`\ch`, `\ce`, or empty passthrough) | *(empty passthrough)* | Local / `names` (M2) |
| `names/lang` | token list (BCP-47 tag; empty = auto-detect) | *(empty)* | Local / `names` (M2) |
| `names/missing` | choice: `id-warn`, `error` | `id-warn` | Local / `names` (M2) |
| `quantities/sep` | token list | `,~` | Local / `quantities` (M3) |
| `quantities/open` | token list | `(` | Local / `quantities` (M3) |
| `quantities/close` | token list | `)` | Local / `quantities` (M3) |
| `quantities/equiv-label` | token list (empty = localized default) | *(empty)* | Local / `quantities` (M3) |
| `quantities/yield-label` | token list (empty = localized default) | *(empty)* | Local / `quantities` (M3) |
| `quantities/fraction-unit` | choice: `mol%`, `wt%`, `%` | `mol%` | Local / `quantities` (M3) |
| `quantities/siunitx` | token list (`siunitx` keys applied to dimensioned keys: `mass`, `volume`, `amount`, `concentration`) | *(empty)* | Local / `quantities` (M3) |
| `quantities/fixed-siunitx` | token list (`siunitx` keys applied to fixed-unit keys: `equiv`, `yield`, `purity`, `fraction`) | *(empty)* | Local / `quantities` (M3) |
| `quantities/<key>-siunitx` | token list (per-key `siunitx` override for any of the 8 quantity keys, e.g. `quantities/yield-siunitx`) | *(empty)* | Local / `quantities` (M3) |
| `overview/backend` | choice: `auto`, `list`, `tabularray` | `auto` | Local / `overview-list` (M4) |
| `overview/phantom-parents` | choice: `conditional`, `omit`, `always` | `conditional` | Local / `overview-list` (M4) |
| `overview/include-unprinted` | bool | `false` | Local / `overview-list` (M4) |
| `overview/columns` | clist (`label`, `name`, `formula`, `mw`, `cas`, `page`) | `label,name,formula,page` (or `label,page` without `registry`) | Local / `overview-tabularray` (M4) |
| `overview/row-warn-limit` | int | `400` | Global / `overview-tabularray` (M4) |

#### Call-Site `l3keys` Specification

| Command(s) | Key / Values | Module |
| :--- | :--- | :--- |
| `\cnr`, `\cmpd`, `\Cmpd`, `\cname`, `\Cname` (`compounds/call`) | `ref-only` (bool), `link = exact \| sub \| main \| none`, registered `<role> = <clist>`, `annotation = <clist>` | Core (M1) |
| `\cnr`, `\cmpd`, `\Cmpd`, `\cname`, `\Cname` (`compounds/call`) | `lang = <bcp-tag>` | `compat-babel` (M2, loaded by `names`/`quantities`) |
| `\cmpd`, `\Cmpd`, `\cname`, `\Cname` (`compounds/call`) | `style = full \| acronym \| formula` (callback raises `l3msg` error if invoked on `\cnr`) | `names` (M2) |
| `\cnr`, `\cmpd`, `\Cmpd`, `\cname`, `\Cname` (`compounds/call`) | `mass`, `volume`, `amount`, `concentration` (`{val}{unit}` or `{min}{max}{unit}`); `equiv`, `yield`, `purity`, `fraction` (`<val>` or `{min}{max}`); `siunitx = {<siunitx keys>}` | `quantities` (M3) |
| `\cnrinit` (`compounds/init`) | registered `<role> = <clist>`, `annotation = <clist>` | Core (M1) |
| `\cnrreset` (`compounds/reset`) | `prefix = <token list>`, `clearpage = true \| false` (default `true`) | Core (M1) |
| `\printcompoundsoverview` (`compounds/overview-call`) | `backend = auto \| list \| tabularray`, `phantom-parents = conditional \| omit \| always`, `include-unprinted = true \| false`, `columns = <clist>` (table-only), `title = <token list>` | `overview-list` (M4) |

#### Preamble Declaration Macros & `ltcmd` Signatures

*   `\DeclareCompoundSlotRole{<role>}{<keys>}`: `slot` (`pre-prefix`, `post-sup`, `post-sub`, `post-suffix`), `priority` (int, default `50`), `separator` (token list, default `,`), `unique` (bool, default `false`). Checks `\keys_if_exist:nnTF { compounds/call } { <role> }` and raises an immediate `l3msg` error on collision.
*   `\DeclareCompoundComponent{<key>}{<keys>}`: `role` (required), `display` (token list, text mode, required), `pdfstring` (token list, optional; defaults to `<key>`), `priority` (int, optional override).
*   `\DeclareCompoundAnnotation{<key>}{<keys>}`: `display` (token list, text mode, required), `pdfstring` (token list, optional; defaults to `<key>`), `slot` (inherits `format/annotation-slot`, default `pre-prefix`), `separator` (inherits `annotation` role default `-`), `priority` (int, default `50`). Every registered role and annotation contributes to canonical variant identity in v1.
*   `\DeclareCompoundAlias{<alias>}{<canonical-ref>}`: preamble-only; rejects shadowing an existing `main-id` and rejects alias chaining.
*   `ltcmd` signatures:
    *   `\cnr`, `\cmpd`, `\Cmpd`, `\cname`, `\Cname` → `s O{} m`
    *   `\cnrinit` → `O{} m`
    *   `\cnrreset` → `O{} O{1}` (body-only; pass `\cnrreset[][5]` to set `<start-int>` without options)
    *   `\cnrplain` → `m` (expandable via `\NewExpandableDocumentCommand`)
    *   `\cmpdsetup`, `\usecompoundsmodule`, `\LoadCompoundsBib`, `\LoadCompoundsToml` → `m`
    *   `\DeclareCompoundSlotRole`, `\DeclareCompoundComponent`, `\DeclareCompoundAnnotation`, `\DeclareCompoundAlias` → `m m`
    *   `\printcompoundsoverview` → `O{}`

#### Data & Record Schemas (`.aux` & `<jobname>.compounds.json`)

*   **`.aux` records (emitted with `\providecommand` no-op guards at document start):**
    *   `\compounds@aux@vI@reset{<epoch>}{<start>}{<prefix>}`
    *   `\compounds@aux@vI@init{<canon>}{<uid>}{<epoch>}`
    *   `\compounds@aux@vI@occ{<canon>}{<uid>}{<epoch>}{<page>}{<abs-page>}`
*   **`<jobname>.compounds.json` schema:** Root object `{"schema_version": 1, "engine": "pdftex|xetex|luatex", "compounds": [ { "canonical_id": string, "plain_label": string, "tex_label": string, "init_site": {"file": string, "line": int} | null, "first_print_site": {"file": string, "line": int, "page": string, "abs_page": int} | null, "used_count": int } ]}`. The `compounds` array is sorted by `(reset-epoch, main-rank, sub-rank, canonical-slot-order)` (bare `main` before `main.sub`; unmodified entries before lexicographically ordered `comps|anns`). `"tex_label"` stores the detokenized slot-composited display tokens. `"init_site"` is `null` when auto-allocated without `\cnrinit`. `"used_count"` counts shipped recording calls (excluding `\cnrinit` and read-only references). Strings emit UTF-8 per RFC 8259 §8.1 via a non-regex escaper escaping `"`, `\`, and `0x00`–`0x1F`.

#### Cross-Module `expl3` SPI (`compounds_` vs. `__compounds_`)

*   `compounds_id_normalize_syntactic:nN {<raw-db-key>} {\l_tmpa_str}` (preamble-independent syntactic normalization for `.bib`/`.toml` loaders; requires explicit `role:key`, rejects aliases)
*   `compounds_id_resolve_call:nN {<raw-call-ref>} {\l_tmpa_str}` (call-site alias resolution, unqualified `+key` disambiguation, static key validation, and `[role=...]` merge)
*   `compounds_core_map_shipped:n {<code-with-#1-canon>}` (ordered shipped-variant iterator for `export-json`, `loader-toml` freeze, and `overview-list`)
*   `compounds_core_get_prop:nnNTF {<canon>} {<prop>} {\l_tmpa_tl} {<T>} {<F>}` (getters for `plain_label`, `tex_label`, `first_print_page`, `first_print_abs_page`, `used_count`, `epoch`, `main`, `sub`)
*   `compounds_core_provenance_hook_set:n {<code-#1-kind-#2-canon-#3-uid>}` (call-site provenance hook registered by `export-json` for `init`/`occ` records)
*   `compounds_if_read_only:TF {<T>} {<F>}` and `compounds_if_no_link:TF {<T>} {<F>}` (depth-counted two-level read-only gate)
*   `\l_compounds_call_suffix_tl` and `compounds_call_suffix_set:n {<tokens>}` (generic post-render suffix slot populated by `quantities` during call-site option parsing; `\cmpd` captures and clears it before delegating `{number}` to core so `\cnr` does not double-append `(...)`)
*   `compounds_registry_put_compound:nnn {<canon>} {<field>} {<raw-val>}`, `compounds_registry_get:nnNTF {<canon>} {<field>} {\l_tmpa_tl} {<T>} {<F>}`, `compounds_registry_if_exist:nTF {<canon>} {<T>} {<F>}`, `compounds_registry_map_accessed:n {<code-#1-canon>}`, and `compounds_registry_map_raw_fields:nn {<canon>} {<code-#1-field-#2-raw>}`
*   `compounds_lang_current_bcp:N {\l_tmpa_str}`, `compounds_lang_current_casing:N {\l_tmpa_str}`, and `compounds_lang_resolve_field:nnnNTF {<canon>} {<field-base>} {<override-bcp>} {\l_tmpa_tl} {<T>} {<F>}` (ordered probe: `override → exact tag → primary language → \languagename (if \BCPdata empty) → default`)

---

### Target Files to Create

#### Build, Repository & CI Configuration

##### 1. `./build.lua` (`Create`)
*   **Type / Scope:** `l3build` Build, Test & CTAN Packaging Configuration
*   **Proposed Changes:** Set `module = "compounds"`, `sourcefiledir = "src"`, `docfiledir = "docs/ctan"`, `unpackfiles = {}`, `sourcefiles = {"*.sty", "*.def", "*.lua"}`, `installfiles = {"*.sty", "*.def", "*.lua"}`, `typesetfiles = {"compounds.tex"}`, `textfiles = {"README.md"}`, `ctanreadme = "README.md"`, `testsuppdir = "testfiles/support"`, `auxfiles = {"*.aux", "*.lof", "*.lot", "*.toc"}`, `checkengines = {"pdftex", "xetex", "luatex"}`, `checkruns = 3`, `forcecheckruns = true`, `checkconfigs = {"build", "config-luatex", "config-xetex-luatex"}`, `tdsroot = "latex"`, `packtdszip = true`, and `tagfiles = {"*.sty", "*.def", "compounds.tex", "README.md"}` with an `update_tag` callback. Use `runtest_tasks` to remove generated `*.compounds.json` and `*.compounds.bib` between engines without touching `testsuppdir` fixtures. Configure an idempotent `normalize_log_hook` to normalize `"engine"` fields for deterministic `.tlg` diffs.

##### 2. `./config-luatex.lua` & `./config-xetex-luatex.lua` (`Create`)
*   **Type / Scope:** Engine-Scoped `l3build` Test Configurations
*   **Proposed Changes:** Override engine and directory variables directly (without re-calling `dofile("build.lua")`, which would undo `l3build`'s `escapepath()`): `config-luatex.lua` sets `testfiledir = "testfiles-luatex"`, `stdengine = "luatex"`, `checkengines = {"luatex"}` (`m2-toml-freeze.lvt`); `config-xetex-luatex.lua` sets `testfiledir = "testfiles-xetex-luatex"`, `stdengine = "luatex"`, `checkengines = {"xetex", "luatex"}` (`m4-polyglossia.lvt`).

##### 3. `./.luacheckrc` (`Create`)
*   **Type / Scope:** Lua Static Analysis Configuration
*   **Proposed Changes:** Set `std = "lua53"` and whitelist LuaTeX host globals (`read_globals = {"kpse", "tex", "texio", "token", "luatexbase"}`) so `luacheck src/*.lua` enforces zero undefined global reads (`"113"`) and zero global variable writes (`"111"`).

##### 4. `./.gitignore` (`Create`)
*   **Type / Scope:** Ignored Build Artifacts
*   **Proposed Changes:** Exclude `build/`, TeX auxiliary files (`*.aux`, `*.log`, `*.fls`, `*.fdb_latexmk`, `*.toc`, `*.lof`, `*.lot`, `*.out`, `*.pdf`), and `compounds` generated outputs (`*.compounds.json`, `*.compounds.bib`).

##### 5. `./.github/workflows/ci.yml` (`Create`)
*   **Type / Scope:** Continuous Integration Pipeline
*   **Proposed Changes:** Configure TeX Live 2024+ CI jobs installing `luacheck`, `l3build`, `babel`, `babel-german`, `babel-french`, `hyperref`, `fancyhdr`, `amsmath`, `caption`, `tabularx`, `chemnum`, `physics`, `unicode-math`, `achemso`, `elsarticle`, `revtex`, `koma-script`, `siunitx`, `tabularray`, `chemformula`, `mhchem`, `chemmacros`, and `polyglossia`. Run: (a) `l3build check` across `pdftex`, `xetex`, and `luatex` (all `checkconfigs`); (b) `luacheck src/compounds-toml.lua`; (c) static checks banning `l3regex` in `src/compounds-core-*.def` and `src/compounds-loader-bib.def`, banning write-mode `io.open` in `src/*.lua`, and ensuring all read-mode `io.open` calls pass through the checked helper; (d) `pdflatex` scaling check across `./benchmarks/bench-100-compounds.tex`, `bench-500-compounds.tex`, `bench-baseline.tex`, and `./benchmarks/fixtures/bench-1000.bib` (gating on zero pool exhaustion and logging timings non-blockingly); and (e) `l3build doc`. Later releases widened (b) to `luacheck src/*.lua` and (c) to ban `regex_` and `\acsetup` in all `src/*.sty` and `src/*.def` and to allow exactly one read-mode `io.open`, in `src/compounds-fileio.lua`.

---

#### Milestone 1 — Numbering Core, `hyperref` Adapter & Opt-In JSON Export

##### 6. `./src/compounds.sty` (`Create`)
*   **Type / Scope:** Milestone 1 — Core Package Entry Point & Module Loader
*   **Proposed Changes:**
    *   Enforce `\NeedsTeXFormat{LaTeX2e}[2023-11-01]` and declare `\ProvidesExplPackage{compounds}{2026-12-22}{0.1.0}{...}` with `compounds_` (cross-module SPI) vs. `__compounds_` (private) prefix discipline.
    *   Implement idempotent preamble-only `\usecompoundsmodule{<clist>}` and delegate `\usepackage[<opts>]{compounds}` directly to it (accepting only the seven opt-in module names of v1, to which the later designs add four; rejecting unknown options and post-`\begin{document}` calls; no `all` shortcut; verifying prerequisites with `l3msg` errors).
    *   Define no stubs for unloaded opt-in commands or keys (preserving Milestone 1 isolation) and install a bidirectional `chemnum` conflict guard (`\IfPackageLoadedTF{chemnum}` and `\AddToHook{package/chemnum/before}`).
    *   Define `\cmpdsetup{<key=val>}` per the Public `l3keys` table above, load core sub-units (`compounds-core-id.def`, `compounds-core-slots.def`, `compounds-core-state.def`), and load `compounds-compat-hyperref.def`.

##### 7. `./src/compounds-core-id.def` (`Create`)
*   **Type / Scope:** Milestone 1 — Hybrid Path/KV Parser, Canonical Identity & `O(1)` Store
*   **Proposed Changes:**
    *   Detokenize (`\tl_to_str:n`) all incoming reference arguments and keys at API entry so active `babel` shorthands cannot alter lookup.
    *   Implement non-regex `expl3` delimiter splitting exposing both `compounds_id_normalize_syntactic:nN` (for `.bib`/`.toml` loaders: requires explicit `role:key`, rejects aliases, checks alias-shadowing) and `compounds_id_resolve_call:nN` (for call sites: resolves `\DeclareCompoundAlias`, disambiguates unqualified `+key`, validates static keys, merges `[role={k1,k2}]`, enforces `unique = true`).
    *   Serialize every reference to `(main-id, sub-id?, sorted-components, sorted-annotations)` sorted lexicographically by `(role, key)` / annotation key, and compute PDF destination keys via `\str_mdfive_hash:n` (`cmpd-<md5>`), backed by `O(1)` `\csname`-indexed hash storage.
    *   Implement `core/undeclared = auto | warn | strict` checking counter-driven base paths (`main` / `main.sub`) against `\cnrinit` in M1 and `registry` in M2+ (`warn` still allocates after warning), alongside mandatory preamble-registry validation for static component and annotation keys at document call sites.

##### 8. `./src/compounds-core-slots.def` (`Create`)
*   **Type / Scope:** Milestone 1 — Positional Slot Engine & Text-Mode Script Compositor
*   **Proposed Changes:**
    *   Implement the six-slot assembler (`pre-prefix`, `main`, `sub`, `post-sup`, `post-sub`, `post-suffix`) merging same-slot entries ordered by preamble `(priority, key)` (joining cross-role merges with `,`), appending `pre-prefix` separator before `<main>` (`rac-22b`), prepending `post-suffix` separator, and wrapping the full rendered label in `format/label-font` (rendering bare `??` on Pass 1).
    *   Implement `\DeclareCompoundSlotRole` (validating `slot` in `{pre-prefix, post-sup, post-sub, post-suffix}` and checking `\keys_if_exist:nnTF { compounds/call } { <role> }` to block flat-key collisions), `\DeclareCompoundComponent`, `\DeclareCompoundAnnotation`, and built-in preamble defaults (`ligand`, `counterion`, `substituent`, `annotation` with italic `\textit{rac}`, `\textit{meso}`, `\textit{syn}`, `\textit{anti}` and `format/annotation-slot = pre-prefix | post-suffix`).
    *   Implement the unified text-mode script compositor: evaluate all component/annotation `display` payloads in text mode, and position both single-sided and stacked/math-mode scripts via math `^{...}` / `_{...}` wrapping each script payload inside a font-inheriting, script-sized text box (`\check@mathfonts` + `LuaTeX` `\mathstyle` or single outer `\mathchoice`, never nesting `\mathchoice`).
    *   Compile each registered component and annotation into `canonical-id`, `display`, and expandable `pdfstring` (defaulting to `<key>` when omitted).

##### 9. `./src/compounds-core-state.def` (`Create`)
*   **Type / Scope:** Milestone 1 — Deferred `.aux` Lifecycle, Read-Only Gate & Range Compression
*   **Proposed Changes:**
    *   **Commands:** Implement `\cnr*[<opts>]{<ref-list>}` (reading generic `\l_compounds_call_suffix_tl` when populated); `\cnrinit[<opts>]{<ref-list>}` (preamble priority queue; body deferred write using `\@bsphack`/`\@esphack` in horizontal mode and `para/begin` deferral flushed before floats/sections/`\end{document}` in vertical mode); body-only `\cnrreset[<opts>][<start-int>]` (`clearpage` default `true`, emitting `@reset` immediately after `\clearpage` when `true` and deferred at call-time `<epoch>` when `false`; epoch-0 initializes prefix from `format/main-prefix` at `begindocument`, and subsequent epochs use `\cnrreset[prefix=...]`; document-global `main-id` epoch retention); and expandable `\cnrplain{<single-ref>}` reading the `begindocument` in-memory `pdfstring` table (`format/placeholder` on Pass 1 / miss).
    *   **`.aux` lifecycle:** Prefix `.aux` with `\providecommand` no-op guards for `@reset`, `@init` (`{canon}{uid}{epoch}`), and `@occ` (`{canon}{uid}{epoch}{page}{abs-page}`). Buffer start-of-document `.aux` records into a sequence; at `begindocument`, commit the preamble `\cnrinit` queue first and then replay the buffered `.aux` stream (evicting deleted IDs). Increment a global per-pass integer UID per canonical ID; diff `(epoch, epoch-prefix, main, sub, first-shipped-uid, first-printed-page)` at `enddocument/afteraux` emitting `"Package compounds Warning: Compound labels may have changed. Rerun to get cross-references right."`
    *   **Read-only gate & case protection:** Track `compounds_if_read_only:TF` (`no-record`) and `compounds_if_no_link:TF` (`no-link`) via integer nesting depth counters hooked into `cmd/@starttoc/before`+`after`, KOMA `tocbasic` `\BeforeStartingTOC`/`\AfterStartingTOC`, `cmd/@outputpage/before`+`after`, overview rendering, `\cnr*`, `[ref-only]`, and `hyperref` PDF strings. Register `\cnr`, `\cmpd`, `\Cmpd`, `\cname`, `\Cname` with `\text_declare_expand_equivalent:Nn` (`\compounds_case_protect_cmd:NN`): the equivalent reads the star, the optional argument and the ID and wraps the whole call in `\NoCaseChange` (and `\cnrplain` via `\AddToNoCaseChangeList`) so `\MakeUppercase` headers preserve both IDs and `[...]` options.
    *   **Range compression & SPI:** Implement ascending non-static sub-label range compression (input order; `core/min-range-length = 3`; sub-threshold consecutive runs including modified pairs factored via `format/sub-list-sep = ,`; 3+ compressed via `format/range-sep = --`; non-consecutive same-parent sub-labels kept separate via `format/list-sep`; independent per-endpoint hyperlink wrapping leaving factored prefixes and trailing stacked scripts outside endpoint links; zero-width `\MakeLinkTarget*` anchors for first-appearance interior items; skipped on Pass 1). Expose `compounds_core_map_shipped:n`, `compounds_core_get_prop:nnNTF`, and `compounds_core_provenance_hook_set:n`.

##### 10. `./src/compounds-compat-hyperref.def` (`Create`)
*   **Type / Scope:** Milestone 1 — `hyperref` Compatibility Adapter
*   **Proposed Changes:** Register via `\AddToHook{package/hyperref/after}` (with `begindocument/before` fallback when `hyperref` is not loaded). Emit starred `\MakeLinkTarget*{cmpd-<md5>}` hoisted outside `\mathchoice` while saving and globally restoring both `\@currentHref` and `\@currenttarget` around every target. Wrap repeated mentions in `\hyperlink` per `core/link` upward cascade (`exact → sub → main → none`, walking upward to the nearest ancestor with a printed anchor), suppress nested links and links in `no-link` contexts, and wire `\pdfstringdefDisableCommands` to the in-memory expandable `pdfstring` table (covering bare `main`, `main.sub`, `<canon>`, and `<alias>`).

##### 11. `./src/compounds-export-json.def` (`Create`)
*   **Type / Scope:** Milestone 1 — Opt-In JSON Manifest Export Module (`export-json`)
*   **Proposed Changes:** Register via `compounds_core_provenance_hook_set:n` to capture call-time source filepath (`\CurrentFilePath` + conditional `/` when non-empty + `\CurrentFile`, falling back to `\c_sys_jobname_str .tex`) and `\inputlineno` in memory per `(kind, canon, uid)`. At `enddocument/afteraux`, iterate shipped variants via `compounds_core_map_shipped:n` + `compounds_core_get_prop:nnNTF`, join against captured provenance (`init_site: null` if auto-allocated without `\cnrinit`), and write `<jobname>.compounds.json` in UTF-8 per RFC 8259 §8.1 (escaping `"`, `\`, and `0x00`–`0x1F`), including both `page` (`\thepage`) and `abs_page` (`\ReadonlyShipoutCounter`).

---

#### Milestone 2 — Metadata Registry, Data Loaders & Inline Names

##### 12. `./src/compounds-registry.def` (`Create`)
*   **Type / Scope:** Milestone 2 — Internal On-Demand Normalized Metadata Store
*   **Proposed Changes:** Implement `compounds_registry_put_compound:nnn`, `compounds_registry_get:nnNTF`, `compounds_registry_if_exist:nTF`, `compounds_registry_map_accessed:n` (recording every accessed key and resolved `parent-fallback` ancestor in an `O(1)` set), and `compounds_registry_map_raw_fields:nn` in `O(1)` `\csname` storage keyed by canonical compound address. Enforce the three field domains (`smiles`/`inchi`/`inchikey`/`cas`/`ghs` raw ASCII verbatim; `mw` raw ASCII numeric; display fields stored raw during scanning, pre-populating expandable `pdfstring` eagerly at `begindocument` for `.aux`-known entries and retokenizing display tokens on first access with `O(1)` caching). Allow `pdfstring` and `pdfstring-<tag>`, reject visual slot keys (`slot`, `priority`, `separator`, `display`, `label`, `position`), silently ignore unknown non-visual fields, and enforce `registry/parent-fallback` only for `name`, `name-cap`, and `acronym`.

##### 13. `./src/compounds-compat-babel.def` (`Create`)
*   **Type / Scope:** Milestone 2 — Internal On-Demand Language Adapter (`babel` / `polyglossia`)
*   **Proposed Changes:** Auto-loaded by `names` and `quantities`. Register `lang` into `compounds/call` with dynamic `\keys_if_exist:nnTF` collision checking so `[lang=<bcp>]` works in both `names` and `quantities`-only builds. Gate `\BCPdata` reads on `\IfPackageLoadedTF{babel}` or `\IfPackageLoadedTF{polyglossia}` (so LaTeX2e's built-in `en-US` kernel `\BCPdata` does not override bare `name` when neither language package is loaded), treating blank, `und`, and `und-*` as unresolved before falling back to `\languagename` (handling `polyglossia`'s `begindocument/end` initialization). Generate `\cs_generate_variant:Nn \str_lowercase:n { e }` to lowercase all BCP-47 tags and expose `compounds_lang_current_bcp:N`, `compounds_lang_current_casing:N` (`\BCPdata{casing}` → `\BCPdata{language}`), and `compounds_lang_resolve_field:nnnNTF` (`override → exact tag → primary language → \languagename (if \BCPdata empty) → default`).

##### 14. `./src/compounds-loader-bib.def` (`Create`)
*   **Type / Scope:** Milestone 2 — Opt-In Cross-Engine `.bib` Loader (`loader-bib`)
*   **Proposed Changes:**
    *   Provide preamble-only `\LoadCompoundsBib{<filepath>}` queuing file paths for full-file scanning in `begindocument/before`, ordered after `compounds/state` (moved there by [acronyms.md](./acronyms.md)), auto-loading `compounds-registry.def`.
    *   Implement a non-regex `expl3` finite-state scanner over `\ior_str_get:NN` supporting `@compound{<key>, ...}` normalized via `compounds_id_normalize_syntactic:nN` (rejecting aliases, duplicate keys, and visual slot keys; ignoring unrecognized non-visual fields), balanced `{...}` values (joining multi-line display strings with a single space; enforcing ASCII single-line verbatim fields), and bare tokens (ending at the next `,` or `}`). A braced value ends at its matching `}`, so several `field = value` pairs, and the entry's closing `}`, may share a line; after an error, a closing `}` later on the same line still ends the entry. Reject structural `"..."`, `@string`, and `#` outside `{...}` inside `@compound` entries with `(file, line, entry-key, field)` diagnostics; skip unknown entry types by balanced `{...}`/`(...)` scanning and ignore `%` comments outside entries.

##### 15. `./src/compounds-loader-toml.def` (`Create`)
*   **Type / Scope:** Milestone 2 — Opt-In `LuaLaTeX` TOML Loader Wrapper (`loader-toml`)
*   **Proposed Changes:** Auto-load `compounds-registry.def`; expose preamble-only `\LoadCompoundsToml{<filepath>}` and `loader-toml/freeze-data`. Under `pdfLaTeX`/`XeLaTeX`, raise an immediate `l3msg` error directing the author to export `<jobname>.compounds.bib` under `LuaLaTeX` with `loader-toml/freeze-data = true` and load it explicitly via `loader-bib` (`\LoadCompoundsBib`). Under `LuaLaTeX`, call `require("compounds-toml").load_file(path)` in `begindocument/before`, ordered after `compounds/state` (moved there by [acronyms.md](./acronyms.md)), recording loaded canonical keys privately in `loader-toml`. When `freeze-data = true`, at `enddocument/afteraux` intersect `loader-toml`'s loaded keys with the union of `compounds_registry_map_accessed:n` and `compounds_core_map_shipped:n`, iterate raw fields via `compounds_registry_map_raw_fields:nn`, normalize literal newlines to spaces, validate balanced `{...}` on all fields and unescaped `%` only on TeX display fields (aborting with an `l3msg` error on failure), and write `<jobname>.compounds.bib` via TeX `\iow_open:Nn`.

##### 16. `./src/compounds-toml.lua` (`Create`)
*   **Type / Scope:** Milestone 2 — Read-Only Pure-Lua TOML Subset Parser
*   **Proposed Changes:**
    *   Implement a pure-Lua parser in a local module table (no global writes), invoked via `require("compounds-toml").load_file(path)`, supporting `[compounds."<id>"]` / `[compounds.<id>]` headers, `"..."` basic strings (`\\`, `\"`, `\n`, `\t`), `'...'` literal strings (for backslash SMILES), numeric scalars, `#` comments, and 1-level inline localized tables (`name = { default = "...", de = "..." }` or flat `name-de`), rejecting multi-line strings and dotted sub-table headers with `(file, line)` diagnostics.
    *   Keep Lua read-only: route every `io.open` read through one checked helper calling `kpse.find_file(path, "other text files", true)`, `kpse.in_name_ok_silent_extended`, and `kpse.record_input_file`. Since v0.3.0 the helper is `open_checked` in `src/compounds-fileio.lua` ([analytics.md](./analytics.md), item 3); `compounds-toml.lua` loads it with `require`.
    *   Push raw strings to `expl3` via LuaTeX's built-in verbatim catcode table `-2` (`tex.sprint(-2, ...)`), normalizing localized inline tables (`name.de` → `name-de`, `name.default` → `name`).

##### 17. `./src/compounds-names.def` (`Create`)
*   **Type / Scope:** Milestone 2 — Opt-In Localized Inline Naming Module (`names`)
*   **Proposed Changes:**
    *   Auto-load `compounds-registry.def` and `compounds-compat-babel.def` (no `siunitx` dependency).
    *   Register `style` in `compounds/call` with dynamic `\keys_if_exist:nnTF` collision checking and a callback guard raising an `l3msg` error if `style` is invoked on `\cnr`.
    *   Define `\cmpd*` / `\Cmpd*` and `\cname*` / `\Cname*`: `\cname` is always read-only (`no-record`, wrapping its printed text in `\hyperlink` when an anchor exists and `link` is not `none`); multi-item lists use `format/list-sep`; `\Cmpd`/`\Cname` titlecase only the first item, locking the winning language bucket before checking `name-cap-<resolved>` vs. `\text_titlecase_first:Vn` using `compounds_lang_current_casing:N` (skipping titlecasing for `style = acronym | formula`).
    *   Missing `acronym`/`formula` falls back to `name` with an `l3msg` warning (or `names/missing` if `name` is absent). Perform single-pass substitution of `{name}`, `{number}`, and `{suffix}` in `names/template` (capturing and clearing `\l_compounds_call_suffix_tl` before delegating `{number}` to core). Wire `\cmpd`/`\Cmpd`/`\cname`/`\Cname` into `\pdfstringdefDisableCommands` using the pre-populated expandable `pdfstring` table (degrading `style=formula` to raw formula text or `pdfstring-<tag>`).

---

#### Milestone 3 — Inline Reagent Quantities

##### 18. `./src/compounds-quantities.def` (`Create`)
*   **Type / Scope:** Milestone 3 — Opt-In `siunitx` v3 Reagent Quantities Module (`quantities`)
*   **Proposed Changes:**
    *   Auto-load `compounds-compat-babel.def`; load `siunitx` via `\RequirePackage{siunitx}` and enforce v3 via `\IfPackageAtLeastTF{siunitx}{2021-05-17}` (aborting with an `l3msg` error on v2); independent of `names`. Since v0.3.0 the version guard and the shared unit macros live in `src/compounds-compat-siunitx.def`, which `quantities` and `analytics` both load ([analytics.md](./analytics.md), item 1).
    *   Register quantity keys into `compounds/call` with dynamic `\keys_if_exist:nnTF` collision checks and populate `\l_compounds_call_suffix_tl` via `compounds_call_suffix_set:n`. Declare internal prefixed unit macros once at load time (`equiv`, `mol\%`, `wt\%`, `\%`, wrapping user `equiv-label`/`yield-label` overrides so fixed-unit keys remain compatible with `forbid-literal-units = true`; dimensioned keys pass user units through verbatim).
    *   Call `\mode_leave_vertical:` and wrap `\siunitx_quantity:nn` and `\siunitx_quantity_range:nnn` in `\group_begin: \siunitx_unit_options_apply:n {#unit} ... \group_end:`, avoiding the user-level `\qty` command collision with `physics`. Render multiple keys in input order using `en`/`de`/`fr` templates (`1.0 equiv` / `1,0 Äq.` / `1,0 éq.`; `85% yield` / `85% Ausbeute` / `85 % rendement`; `99%` for `purity`; `mol% | wt% | %` for `fraction`; unsupported languages fall back to `en`).
    *   Parse arguments via an iterative `\tl_if_head_is_group:nTF` braced-group scanner after space trimming: dimensioned keys require strictly `2` or `3` braced groups with no ungrouped remainder (else `l3msg` error); fixed-unit keys check `\tl_if_head_is_group:nTF` (if braced, require strictly `2` braced groups `{min}{max}`, erroring on `1` or `>= 3` groups; otherwise treat `#1` as a single scalar). Raise an `l3msg` error when quantities are paired with a multi-item `<ref-list>`. Suppress quantity output in PDF bookmarks.

---

#### Milestone 4 — Decoupled Compound Overviews & Tables

##### 19. `./src/compounds-overview-list.def` (`Create`)
*   **Type / Scope:** Milestone 4 — Zero-Dependency Hierarchical Tree Aggregator & List / KOMA-Script Renderer (`overview-list`)
*   **Proposed Changes:**
    *   Define `\printcompoundsoverview[<opts>]`, aggregate `.aux`-persisted usage inside the `no-record` gate (omitting unprinted `\cnrinit`-only compounds unless `overview/include-unprinted = true`), sort by `(reset-epoch, main-rank, sub-rank, canonical-slot-order)`, build the hierarchical tree applying bottom-up phantom-parent pruning based on direct children (`conditional | omit | always`), and expose internal `\__compounds_overview_map_tree:N <function>`, which calls `<function>` for each row with four arguments `{<depth>}{<is-phantom>}{<canon>}{<page>}` for `overview-tabularray`.
    *   Render directly from the `.aux`-derived tree as a nested `description`/`itemize` list (printing `label`, optional `name`/`formula`, and `page`, plus an empty-pass-1 notice `"No compounds recorded yet; rerun LaTeX."`; emit an info message and ignore table-only `columns`).
    *   Detect KOMA-Script via `\cs_if_exist:NTF \KOMAClassName` and query `\KOMAoptionOf{\KOMAClassName}{listof}` to invoke `\addchap`/`\addchap*` (or `\addsec`/`\addsec*`) with default title `"List of Compounds"`, falling back to standard `\chapter*`/`\section*` on non-KOMA classes.

##### 20. `./src/compounds-overview-tabularray.def` (`Create`)
*   **Type / Scope:** Milestone 4 — Opt-In `tabularray` `longtblr` Renderer (`overview-tabularray`)
*   **Proposed Changes:**
    *   Auto-load `compounds-overview-list.def`, load `tabularray` via `\RequirePackage{tabularray}`, verify `\IfPackageAtLeastTF{tabularray}{2024-02-16}`, and set single-column `overview/backend = auto` to select `tabularray`.
    *   Pre-assemble the table body using only structural `&`/`\\` separators and unexpanded per-cell wrapper macros (preventing `\\[...]` optional-argument hijacking on labels starting with `[`), expanding via outer `\begin{longtblr}[expand=...]{...}` with `rowhead = 1`, `colspec` left-aligned columns, tree-depth indentation in the `label` column, and headers (`Label`, `Name`, `Formula`, `MW`, `CAS`, `Page`).
    *   Default `overview/columns` to `label,name,formula,page` (`label,page` without `registry`; explicit metadata columns render empty cells when `registry` is absent; `mw` calls `\siunitx_quantity:nn {<mw>} {\gram\per\mole}` with `\siunitx_unit_options_apply:n` when `siunitx` is loaded, else plain-text `<mw> g/mol`). Render an empty-pass-1 notice row and emit a warning when rows exceed `overview/row-warn-limit` (`400`).
    *   Detect `\if@twocolumn` and guarded `\cs_if_exist:NTF \col@number` (`\col@number > 1`): fall back to `overview-list` with a log warning under `backend = auto`, or raise an `l3msg` error directing authors to `backend = list`, `\onecolumn`, or `\onecolumngrid` (for `revtex4-2`) under explicit `backend = tabularray`.

---

#### Documentation, Test Suite & Benchmarks

##### 21. `./docs/ctan/compounds.tex` (`Create`)
*   **Type / Scope:** User Manual
*   **Proposed Changes:** Document all public commands, hybrid path/KV grammar, explicit `role:key` database keys, slot registration, deferred `.aux` float/TOC behavior, `\DeclareCompoundAlias` for `+`/`@` or `[<opts>]` heading calls, `.bib`/TOML subset schemas, explicit `LuaLaTeX` freeze → `pdfLaTeX` `\LoadCompoundsBib` workflow, `chemnum` migration differences, and comma-decimal bracing (`equiv={1,5}`).

##### 22. `./README.md` (`Create`)
*   **Type / Scope:** Repository & CTAN Landing Documentation
*   **Proposed Changes:** Summarize package scope, TeX Live 2024+ baseline, opt-in module table, minimal examples, and milestone status.

##### 23. `./testfiles/m1-core-numbering.lvt` & `.tlg` (`Create`)
*   **Type / Scope:** Milestone 1 Regression Tests (Core Numbering, Slots & Ranges)
*   **Proposed Changes:**
    *   Verify hybrid path/KV normalization, lexicographic canonical sorting vs. priority rendering order, ambiguity/conflict errors, dynamic `compounds/call` collision rejection in `\DeclareCompoundSlotRole`, and invalid `main`/`sub` slot rejection.
    *   Verify six-slot merging (`22b_{Me}^{{BAr^{F}}_4}`), boundary separators (`rac-22b`), `format/annotation-slot = post-suffix`, unified text-mode script rendering (single-sided, bold headings, stacked scripts, `$k_{\cnr{cat.b}}$`), `auto`/`warn`/`strict` + mandatory static-key validation, body `\cnrinit` vertical-mode spacing, `\cnrreset[prefix=S]` and epoch-crossing rules, ascending non-static range compression (`22a,b`, `5a,b^{{BAr^{F}}_4}`, `22a–c`, `5c–e^{{BAr^{F}}_4}`, non-consecutive `22a, 22c`, non-merging `5c^{{BAr^{F}}_4}, 5d^{{PF}_6}`), and the bidirectional `chemnum` conflict guard in core.

##### 24. `./testfiles/m1-shipout-hyperref-moving.lvt` & `.tlg`, `./testfiles/m1-export-json.lvt` & `.tlg` (`Create`)
*   **Type / Scope:** Milestone 1 Regression Tests (Shipout, `hyperref`, Moving Args, `.aux` & JSON)
*   **Proposed Changes:**
    *   Verify measuring-pass safety (`tabularray`, `amsmath`, `caption`, `tabularx`); depth-counted TOC/LOF/LOT and running-header (`@outputpage`, `fancyhdr`, `scrlayer-scrpage`) read-only protection; `\MakeUppercase` headers preserving both IDs and `[...]` options (`\cnr[counterion=BArF4]{cat.b}`).
    *   Verify starred `\MakeLinkTarget*` (`cmpd-<md5>`) + `\@currentHref`/`\@currenttarget` preservation on `\section{...\cnr{...}}\label{...}` and `\caption`; phantom-parent upward link cascade; interior range anchors; in-memory `\cnrplain` and `\pdfstringdefDisableCommands` bookmarks; stale/module-disabled `.aux` rollback; deleted-ID eviction; rerun warning text (including `epoch-prefix` change); and `enddocument/end` `\SHOWFILE` dumping of `<jobname>.compounds.json` (verifying `\CurrentFilePath`/`/` joining, root-file fallback, UTF-8 RFC 8259 escaping, `init_site`, `tex_label`, and `abs_page`).

##### 25. `./testfiles/m2-bib-registry-names.lvt` & `.tlg`, `./testfiles-luatex/m2-toml-freeze.lvt` & `.tlg`, `./testfiles/m2-toml-engine-error.lvt` & `.tlg`, `./testfiles/support/compounds-sample.bib`, `./testfiles/support/compounds-sample.toml`, `./testfiles/support/compounds-frozen-sample.bib` (`Create`)
*   **Type / Scope:** Milestone 2 Regression & Parity Tests
*   **Proposed Changes:**
    *   **Loaders & freeze:** Verify verbatim SMILES (`#`, `%`, `C%10CCCCC%10`, `\`, `@`, `$`) and InChI loading, shared-database reuse with unused undeclared components, 1:1 `@compound` parity between `.bib` and `.toml` (`[compounds."cat.b+counterion:BArF4@rac"]`, `'...'` literal strings, `name = { default = ..., de = ... }`), unknown-entry skipping, ignored unknown non-visual fields, line-numbered parse errors, rejection of structural `"..."`/`@string`/`#` and visual slot keys, read-only `kpse` lookup, `LuaLaTeX` `.compounds.bib` emission via TeX `\iow_open:Nn` (including `\cname`-only entries, `parent-fallback` ancestors, mixed `.bib`+`.toml` isolation, dumped via `\SHOWFILE`), `loader-bib` replay of `compounds-frozen-sample.bib`, and `pdfLaTeX`/`XeLaTeX` immediate error on `loader-toml`.
    *   **Localization & `names`:** Verify `babel` active shorthands, `\BCPdata` package-loaded gating (bare `name` precedence without `babel`, including `siunitx` without `babel`; `und`/`und-*` fallback to `\languagename`), `override → exact tag → primary language → \languagename → default` resolution (including English abstract in a German document and `[lang=...]` / `names/lang` overrides), `\cname` read-only + hyperlink behavior, `\cnr[style=...]` error, `style = acronym | formula` fallbacks and capitalization skip, locked-bucket `name-cap` capitalization (*tert*-Butyl, 2,4-Dinitrophenol) + `\text_titlecase_first:Vn` without falling back to another language bucket, `\section{\cmpd{...}}` PDF bookmarks before first body mention, and bidirectional `chemnum` conflict guard.

##### 26. `./testfiles/m3-quantities.lvt` & `.tlg`, `./testfiles/m3-quantities-nonames.lvt` & `.tlg` (`Create`)
*   **Type / Scope:** Milestone 3 Regression Tests (`quantities` + `siunitx` v3)
*   **Proposed Changes:** Verify `{val}{unit}` and 3-group `{min}{max}{unit}` ranges, invalid-arity errors (`mass=150`, `equiv={1}{2}{3}`), negative ranges, uncertainties, `equiv=10`, `equiv=1.0`, braced comma decimals (`equiv={1,5}`), `{1}{2}` ranges, fixed units (`equiv`, `yield`, `purity`, `fraction` choices), `\siunitx_unit_options_apply:n` (`\degree`, `\percent`), input-order rendering, `\cnr[]{}`, `\cmpd[]{}`, and `\cname[]{}`, `\cnr[lang=de, equiv=1.0]{cat}` without `names`, error on multi-item `<ref-list>` with quantities, `physics` package coexistence, `forbid-literal-units = true` (using symbolic `\milli\gram`), `en`/`de`/`fr` `babel` localization + `en` fallback, and `siunitx` v2 version-mismatch error (via mocked `ver@siunitx.sty`). `m3-quantities-nonames` covers `quantities` without `names`, `registry` or `babel`.

##### 27. `./testfiles/m4-overview.lvt` & `.tlg`, `./testfiles/m4-class-scrbook.lvt` & `.tlg`, `./testfiles/m4-class-achemso.lvt` & `.tlg`, `./testfiles/m4-class-elsarticle.lvt` & `.tlg`, `./testfiles/m4-class-revtex.lvt` & `.tlg`, `./testfiles/m4-coexist-chem.lvt` & `.tlg`, `./testfiles-xetex-luatex/m4-polyglossia.lvt` & `.tlg` (`Create`)
*   **Type / Scope:** Milestone 4 Regression & Per-Class Ecosystem Matrix Tests
*   **Proposed Changes:** Verify bottom-up `conditional`, `omit`, and `always` phantom-parent pruning, `include-unprinted`, `\cnrreset` `S1` sort separation, KOMA `scrbook` `listof=totoc` heading hooks (without generating a `tocbasic` list sidecar file), outer `[expand=...]` `longtblr` with leading-`[` labels (`[^{13}C]-`), registry-less default columns, plain-text `mw` without `siunitx`, `\if@twocolumn` and `multicol` `backend = auto` fallback vs. explicit `backend = tabularray` error in `revtex4-2`/`elsarticle`, both load orders, coexistence with `achemso`, `chemmacros`, `chemformula`, `mhchem`, and `polyglossia` (`XeLaTeX`/`LuaLaTeX` only). All `.lvt` tests use engine-neutral `\START`/`\OMIT`/`\TIMO`/`\TYPE`/`\SHOWFILE` assertions (optional `*.xetex.tlg`/`*.luatex.tlg` files are permitted where engine output differs).

##### 28. `./benchmarks/bench-500-compounds.tex`, `./benchmarks/bench-100-compounds.tex`, `./benchmarks/bench-baseline.tex`, `./benchmarks/bench-1000-bib.tex`, `./benchmarks/fixtures/bench-1000.bib` (`Create`)
*   **Type / Scope:** Performance Budget Verification Harness (Outside `./testfiles/`)
*   **Proposed Changes:** Measure added `pdfLaTeX` core compile time (`pdflatex -interaction=nonstopmode bench-500-compounds.tex` minus `bench-baseline.tex`, averaged over 3 runs, against `< 1.5 s/pass` local target plus 100-vs-500 linear scaling) and full-file `loader-bib` scan time of `./benchmarks/bench-1000-bib.tex`, which loads `./benchmarks/fixtures/bench-1000.bib` (`< 1.0 s/pass` local target).

---

### Verification Plan

*   **Per-Milestone Exit Gates:**
    *   **M1:** `l3build check -c build --engine=pdftex,xetex,luatex m1-core-numbering m1-shipout-hyperref-moving m1-export-json` passes with `checkruns = 3`, no `l3regex` in `src/compounds-core-*.def`, and `./benchmarks/` 100-vs-500 scaling passes with zero pool exhaustion.
    *   **M2:** M1 gate + `l3build check -c build --engine=pdftex,xetex,luatex m2-bib-registry-names m2-toml-engine-error` + `l3build check -c config-luatex m2-toml-freeze`, `luacheck src/compounds-toml.lua` (0 warnings), no `l3regex` in `src/compounds-loader-bib.def`, read-only checked-helper `io.open` verification, and `bench-1000.bib` pool check.
    *   **M3:** M2 gate + `l3build check -c build --engine=pdftex,xetex,luatex m3-quantities`.
    *   **M4 (Release):** Full `l3build check` across all three engines and all `checkconfigs` (`build`, `config-luatex`, `config-xetex-luatex`), `l3build doc` (no errors, no undefined references, no `Token not allowed in a PDF string` warnings), and `l3build ctan` (valid CTAN + TDS archive with `packtdszip = true` and no `l3build` errors).
*   **Sidecar File Assertions:** `.lvt` tests for `export-json` and `loader-toml` `freeze-data` schedule `l3build`'s built-in `\SHOWFILE{<filename>}` in `enddocument/end` (after `enddocument/afteraux` writes complete) so `l3build check` diffs sidecar output verbatim and deterministically with `normalize_log_hook`.
*   **Ecosystem Matrix:** Per-class `.lvt`/`.tlg` tests cover `scrbook` (KOMA-Script), `achemso`, `elsarticle` (`twocolumn`), `revtex4-2`, `hyperref`, `babel` (`ngerman`, `french`, `english`), `polyglossia` (`XeLaTeX`/`LuaLaTeX`), `siunitx` v3 (`forbid-literal-units`, `physics`), `tabularray` `2024A`+, `chemformula`, `mhchem`, and `chemmacros` (both load orders).

--------------------------------------------------------------------------------

*Drafted with EGM*
