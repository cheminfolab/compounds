# `compounds` v2.0 — `iupac` Typographic Processor, Extended DB Schema & Alphabetical Sorting

*   **Author:** Jan Haase
*   **Status:** Implemented
*   **Date:** 2026-12-30
*   **Release:** v0.2.0 ("v2.0" is the name of the design milestone)

--------------------------------------------------------------------------------

## Overview

This design specifies the **v2.0** feature increment of the `compounds` LaTeX3 (`expl3`) package, comprising three closely coupled capabilities that sit between the existing v1 data/naming layer (`registry`, `loader-bib`, `loader-toml`, `names`, `overview-list`, `acronyms-acro`) and the planned v2.1 `analytics` characterization module:

1.  **Opt-in `iupac` typographic processor (`iupac`):** Automatically processes chemical names in database fields (`name`, `name-<lang>`, `iupac`, `iupac-<lang>`)—and standalone inline text via `\iupac{...}`—using a cross-engine, non-regex `expl3` delimiter scanner with `{...}` literal escape guards and per-entry opt-out. A single cached parse produces four synchronized outputs: formatted display tokens (locant/stereodescriptor italicization, small-caps `D-`/`L-`, and cross-engine ASCII/UTF-8 Greek and hapticity rendering), sentence-initial capitalized display tokens (removing the need for manual `name-cap` duplication across `names` and `acronyms-acro`), prefix-stripped case-folded sort keys, and clean `hyperref` PDF bookmark strings.
2.  **Extended scalar database schema (`registry`, `loader-bib`, `loader-toml`):** Adds compact, single-valued chemical metadata fields shared by prose, overviews, and the upcoming `analytics` module: localized `appearance`/`appearance-<lang>`, neutral monoisotopic `exact-mass`, `mp`/`bp` (assuming standard pressure unless `mp-pressure`/`bp-pressure` is supplied) with boolean `mp-dec`/`bp-dec` decomposition flags (requiring TOML boolean parsing in `compounds-toml.lua`), and an optional systematic `iupac`/`iupac-<lang>` field usable even when `name` is omitted.
3.  **Prefix-stripped alphabetical sorting (`overview-list`, `acronyms-acro`):** Adds `overview/sort = number | name` (and call-site `sort = number | name` on `\printcompoundsoverview`) using `iupac`'s prefix-stripped, case-folded sort keys, and hooks `iupac` short-form prefix stripping into `acronyms-acro` (the bridge that exposes database acronyms to the `acro` package; see [acronyms.md](./acronyms.md)) so abbreviations such as *t*-BuOK and *i*-PrOH sort by chemical stem (`BuOK`, `PrOH`) rather than italic locants (`t`, `i`).

## The Problem

Chemists maintaining multilingual compound databases (`compounds.bib` / `compounds.toml`) copied from ChemDraw and reused across theses, journal manuscripts, overviews, and acronym lists currently hit five recurring authoring failures:

1.  **Manual LaTeX typography inside portable data files:** ChemDraw's *Structure to Name* produces plain-text IUPAC strings such as `(Z)-N-(2-bromophenyl)benzimidoyl chloride`, `2-arylbenzo[d][1,3]tellurazole`, or `(η5-cyclopentadienyl)iron`. To typeset them in v1 `compounds`, authors must hand-edit every database entry with `\textit{N}`, `\textit{Z}`, `\textit{d}`, `\textit{tert}`, and math/text Greek macros—which puts LaTeX formatting into the database and prevents direct copy and paste.
2.  **Duplicate `name-cap` fields for sentence-initial capitalization:** Standard titlecasing turns `\textit{tert}-butyl` or `(Z)-N-(2-bromophenyl)...` into malformed casing or requires authors to maintain parallel `name-cap` and `name-cap-<lang>` fields for every locant-prefixed entry across both `names` (`\Cmpd`, `\Cname`; `\cmpd` prints name and number, `\cname` the name only, `\cnr` the number only, and capitalized forms start a sentence) and `acronyms-acro` (`\Ac`, `\Acl`).
3.  **Cross-engine Greek and hapticity breakage:** Raw UTF-8 Greek characters copied from ChemDraw (`η`, `μ`, `κ`, `α`, `β`, `Δ`, `Λ`) abort compilation under `pdfLaTeX` and silently produce missing-glyph blanks under `XeLaTeX`/`LuaLaTeX` because the default Latin Modern Roman font lacks lowercase Greek glyphs. Hapticity (`η5` → $\eta^5$, `κ2` → $\kappa^2$) and bridging (`μ2` → $\mu_2$) also require asymmetric script placement and clean `hyperref` PDF bookmark degradation.
4.  **Codepoint sorting of chemical names and short acronyms:** `\printcompoundsoverview` supports only compound-number ordering, and `acronyms-acro` sorts by raw purified short strings (`t-BuOK` under `T`, `i-PrOH` under `I`) without stripping chemical locant prefixes or folding diacritics/case.
5.  **Missing systematic name separation and scalar physical constants in the shared database:** Prose names (`mesitylene`, `acetone`) often differ from systematic IUPAC names (`1,3,5-trimethylbenzene`, `propan-2-one`) needed in experimental headings, and basic intrinsic scalar metadata (`appearance`, `exact-mass`, `mp`/`bp` with decomposition and pressure flags) cannot yet be stored in `.bib`/`.toml` (nor parsed as TOML booleans in `compounds-toml.lua`) ahead of the `analytics` module.

## Goals

*   **Opt-in, zero-overhead when unloaded:** Loading `compounds` without `iupac` leaves the output of existing documents unchanged; the only additions are new fields, `overview/sort` and `style=iupac`; `iupac` can also be loaded standalone (for `\iupac{...}`) without requiring `registry` or `names`.
*   **Automatic database name processing with safe escapes:** When `iupac` is loaded alongside `registry`, automatically process `name`, `name-<lang>`, `iupac`, and `iupac-<lang>` on first access (cached in `O(1)` hash storage) via a cross-engine, non-regex `expl3` delimiter scanner, respecting `{...}` literal escape guards, existing LaTeX control sequences (v1 backward compatibility), and per-entry opt-out (`iupac-format = false`).
*   **IUPAC token coverage with strict boundaries:** Format italic locants and prefixes (`tert-`, `cis-`, `N,N'-`, `1H-`), stereodescriptors (`(Z)`, `(1R,2S)`), fusion locants (`[d]`, `[1,2-a]`) and small-caps `D-`/`L-` only between IUPAC delimiters, so that `bromo-`, `acetate` and `bicyclo[2.2.1]` stay unchanged. Technical Plan §2 has the complete list.
*   **Cross-engine Greek and hapticity/bridging rendering:** Accept spelled-out (`eta5`, `mu2`, `alpha`) and UTF-8 Greek (`η5`, `μ2`, `α`) on `pdfLaTeX`, `XeLaTeX` and `LuaLaTeX`, use IUPAC Red Book script positions ($\eta^5$, $\kappa^2$, $\mu_2$), and produce `hyperref` bookmarks without warnings.
*   **Single-pass multi-artifact compilation:** Derive all four representations (`display`, sentence-initial `display-cap`, prefix-stripped case-folded `sort`, and `pdfstring`) from one cached scan so `\Cmpd`, `\Cname`, `\Ac`, `\Acl`, `\printcompoundsoverview`, and PDF bookmarks stay mutually consistent without post-processing formatted macros. Explicit `name-cap`/`name-cap-<lang>` overrides remain honored with higher precedence.
*   **Extended scalar database schema & TOML booleans:** Extend `registry`, `loader-bib`, and `loader-toml` (`src/compounds-toml.lua`) to support `appearance`/`appearance-<lang>`, `exact-mass` (raw numeric neutral monoisotopic mass $M$, display/metadata only), `mp`/`bp` (range/inequality-safe values), `mp-pressure`/`bp-pressure` (defaulting to standard conditions when omitted), boolean `mp-dec`/`bp-dec` and `iupac-format`, and optional `iupac`/`iupac-<lang>` (usable without `name` via deterministic fallback across `names`, `overview`, and `acronyms-acro`, plus `\cname[style=iupac]` / `\cmpd[style=iupac]`).
*   **Prefix-stripped alphabetical sorting:** Add `overview/sort = number | name` (and call-site `sort` on `\printcompoundsoverview`, flattening hierarchy and folding case/basic Latin diacritics when `sort = name`) and integrate prefix-stripped short-form sort keys into `acronyms-acro` (*t*-BuOK → `buok`, *i*-PrOH → `proh`, while leaving plain acronyms like `NMP`, `THF`, `DMF` untouched and preserving explicit `acronym-sort` precedence).

## Non-Goals

*   **Analytical characterization environment (`analytics` / `\begin{characterization}`):** Specified in [analytics.md](./analytics.md), which also covers the `analytics-json` importer; both ship together in release 0.3.0.
*   **Computed chemical properties:** No automatic calculation of molecular weight, HRMS adduct $m/z$, or elemental analysis percentages from `formula`.
*   **Full IUPAC nomenclature validation or grammatical parsing:** `iupac` performs deterministic typographic formatting and prefix stripping; it does not validate chemical structure validity or parse arbitrary prose sentences.
*   **Automatic hyphenation dictionary (`\-` injection) inside `iupac`:** Deferred unless real-world narrow-column testing demonstrates that TeX's language hyphenation plus manual `\-` hints are insufficient (preserving existing manual `\-` hints untouched).
*   **Full Unicode Collation Algorithm (UCA):** Alphabetical sorting uses deterministic ASCII case-folding plus basic German/Latin diacritic folding (`Ä/ä → a`, `Ö/ö → o`, `Ü/ü → u`, `ß → ss`, accented Latin letters), not full locale-dependent UCA.
*   **Lua `.bib` fast-path:** Deferred until profiling shows `loader-bib` exceeds its `< 1.0 s/pass` budget on 1,000-entry databases.

## Open Questions

None.

## Critical User Journeys (CUJs)

### CUJ 1: Copy-Pasting Plain ChemDraw IUPAC Names into a Multilingual Database

*   **Given:** A German/English thesis loading `loader-bib` (or `loader-toml`), `names`, `iupac`, and `hyperref`, with database entries containing plain-text ChemDraw strings (`(Z)-N-(2-bromophenyl)benzimidoyl chloride`, `2-arylbenzo[d][1,3]tellurazole`, `(η5-cyclopentadienyl)iron`, `potassium tert-butoxide`, `{S}-block reagent`) and no manual `name-cap` fields.
*   **When:** The author compiles the thesis across `pdfLaTeX`, `XeLaTeX`, and `LuaLaTeX`, citing entries mid-sentence (`\cmpd`), sentence-initially (`\Cmpd`, `\Cname`), and in section headings (`\section{\cmpd{...}}`), which also become PDF bookmarks.
*   **Then:**
    *   Locants and stereodescriptors render italicized (`(\textit{Z})-\textit{N}-(2-bromophenyl)...`, `2-arylbenzo[\textit{d}][1,3]tellurazole`, `potassium \textit{tert}-butoxide`), `{S}-block` remains upright `S-block`, and `(η5-cyclopentadienyl)` renders with $\eta^5$ on all three engines with no missing-glyph blanks or `pdfLaTeX` UTF-8 errors.
    *   `\Cmpd` capitalizes the first chemical stem letter after skipping leading prefixes (`(\textit{Z})-\textit{N}-(2-Bromophenyl)...`, `\textit{tert}-Butyl...`) without requiring manual `name-cap` fields, while explicit `name-cap` overrides still win when present.
    *   `hyperref` PDF bookmarks expand cleanly with zero `Token not allowed in a PDF string` warnings.

### CUJ 2: Prefix-Stripped Alphabetical Overview and Acronym Sorting

*   **Given:** A document loading `loader-bib`, `names`, `iupac`, `overview-tabularray`, and `acronyms-acro` (with `acro` v3), containing compounds `tert-butyl chloride`, `2-iodoaniline`, `(Z)-N-(2-bromophenyl)benzimidoyl chloride`, `mesitylene` (with `iupac = {1,3,5-trimethylbenzene}`), and acronyms `t-BuOK`, `i-PrOH`, `DCM`, and `THF`.
*   **When:** The author invokes `\printcompoundsoverview[sort=name]` and `\printacronyms`.
*   **Then:**
    *   `\printcompoundsoverview[sort=name]` flattens hierarchy (ignoring `phantom-parents`, the unnumbered parent rows that group sub-compounds such as `22a` and `22b`) and orders compounds alphabetically by prefix-stripped, case-folded stem (`(Z)-N-(2-bromophenyl)...` under `B`, `tert-butyl chloride` under `B`, `2-iodoaniline` under `I`, `mesitylene` under `M`).
    *   `\printacronyms` sorts *t*-BuOK under `B` (`BuOK`), `DCM` under `D`, *i*-PrOH under `P` (`PrOH`), and `THF` under `T`, without stripping letters from `DCM` or `THF`, and while still honoring explicit `acronym-sort` overrides.

### CUJ 3: Systematic `iupac` Field Without `name` & Extended Scalar Metadata Round-Trip

*   **Given:** A `LuaLaTeX` thesis using `loader-toml` (`freeze-data = true`), `names`, `iupac`, and `acronyms-acro` with: (a) a substrate entry defining `iupac = {2-iodoaniline}`, `appearance = { default = "pale pink solid", de = "rosafarbener Feststoff" }`, `exact-mass = 218.9545`, `mp = "56--58"`, `mp-dec = true`, and no `name` field; and (b) a reagent entry defining `name = {mesitylene}` and `iupac = {1,3,5-trimethylbenzene}`.
*   **When:** The author cites `\cmpd{sub}`, `\cname[style=iupac]{mesitylene}`, and `\cname{mesitylene}`, freezes `<jobname>.compounds.bib`, and compiles the manuscript on `pdfLaTeX` via `loader-bib`.
*   **Then:**
    *   `compounds-toml.lua` parses boolean `mp-dec = true` without error, and `freeze-data` exports all accessed extended fields into `<jobname>.compounds.bib`.
    *   `\cmpd{sub}` resolves `2-iodoaniline` from `iupac` without raising a missing-name warning; `\cname{mesitylene}` prints `mesitylene`; `\cname[style=iupac]{mesitylene}` prints `1,3,5-trimethylbenzene`; and `pdfLaTeX` prints the same names from the frozen `.bib` file.

## Technical Plan (Architecture)

### 1. Module Boundaries & Dependency Graph

`iupac` is delivered as a single opt-in module (`src/compounds-iupac.def`), loaded via `\usepackage[iupac]{compounds}` or `\usecompoundsmodule{iupac}` with zero extra package dependencies. It can run **standalone** (providing `\iupac{<text>}`, which formats a name, and `\Iupac{<text>}`, which also capitalizes its first stem letter, without `registry` or `names`) and automatically hooks into `registry`, `names`, `overview-list`, and `acronyms-acro` via optional SPI callbacks when those modules are loaded (in any module load order). The Detailed Implementation Plan lists all new options and commands.

```text
                       \usepackage[..., iupac]{compounds}
                                      |
                                      v
+-----------------------------------------------------------------------------+
|  src/compounds-iupac.def  (Opt-in, Standalone-Capable, Zero External Deps)  |
|  - Public commands: \iupac{<text>}, \Iupac{<text>}                          |
|  - Single-Pass Delimiter Scanner (non-regex expl3, UTF-8 byte-safe)         |
|  - Multi-Artifact Compiler -> (display, display-cap, sort, pdfstring)       |
|  - Short-Acronym Prefix Stripper (for acronyms-acro sort keys)              |
+-----+--------------------+--------------------+--------------------+--------+
      |                    |                    |                    |
      v (optional hook)    v (optional hook)    v (optional hook)    v (optional hook)
+-----+--------+   +-------+-------+   +--------+-------+   +--------+--------+
| registry     |   |  names        |   | overview-list  |   | acronyms        |
| extended DB  |   | style=iupac,  |   | overview/sort  |   | short sort key, |
| domains +    |   | lang-first    |   | = number|name  |   | auto-cap switch,|
| first-access |   | name<->iupac, |   | flattened tree |   | lang-first      |
| compile hook |   | display-cap   |   | + diacritic    |   | name<->iupac    |
+------+-------+   +---------------+   |   case-fold    |   +-----------------+
       ^                               +----------------+
       |
+------+-----------------------+
| loader-bib.def &             |
| loader-toml.def / toml.lua   |
| (TOML booleans, fast RHS)    |
+------------------------------+
```

### 2. Single-Pass Multi-Artifact `iupac` Compiler

Downstream consumers require four distinct representations of each chemical name: (1) typeset display tokens, (2) sentence-initial capitalized display tokens, (3) a purely expandable prefix-stripped sort key, and (4) a `hyperref`-safe PDF bookmark token list. Running post-hoc `\text_titlecase_first:nn` or `\text_purify:n` over already-formatted `\textit{...}` and `\ensuremath{...}` tokens breaks across engines and formats. Instead, `compounds-iupac.def` parses each raw string **once** on first access (caching results in `O(1)` `\csname` hash storage keyed by `(entry-hash, field)`) and emits all four outputs together:

```text
field tokens (rescanned DB value or \iupac argument), e.g. "(Z)-N-(2-bromophenyl)benzimidoyl chloride"
   |
   v  [Single non-regex expl3 token-list scanner]
      Splits on: whitespace, '-', '(', ')', '[', ']', ',', '{...}' escape groups,
      and existing TeX control sequences (\textit, \ch, \-, etc.)
   |
   v  [Token classifier (closed allowlists, strict delimiter boundaries)]
      Tags each token as: PREFIX_ITALIC | PREFIX_SMALLCAPS | PREFIX_GREEK |
                          PREFIX_NUMERIC | DELIM | LITERAL_ESCAPED | STEM
   |
   +--> 1. display     : (\textit{Z})-\textit{N}-(2-bromophenyl)benzimidoyl chloride
   +--> 2. display-cap : (\textit{Z})-\textit{N}-(2-Bromophenyl)benzimidoyl chloride
   +--> 3. sort        : "bromophenylbenzimidoyl chloride" (case+diacritic folded str)
   +--> 4. pdfstring   : "(Z)-N-(2-bromophenyl)benzimidoyl chloride" (token list, see §3)
```

#### Scanner Rules, Token Allowlists & Escapes

This section and §3 are the only normative list of recognized tokens.

*   **One input form:** The scanner always works on a token list. Database values arrive already rescanned under the document category codes; `\iupac` and `\Iupac` arguments are used as given. Brace groups, commands and `pdfLaTeX`'s active UTF-8 bytes can therefore be told apart without counting braces.
*   **Strict delimiter boundaries:** A token is eligible for prefix/locant transformation **only** when bounded on the left by start-of-string, whitespace, `-`, `(`, `[`, or `,` and on the right by `-`, `)`, `]`, or `,` (with explicit sub-rules for parenthesized and bracketed groups). Ordinary words containing substrings (`bromo-`, `chloro-`, `oxo-`, `acetate`, `metal`, `betaine`, `muriatic`, `2D-`, `bicyclo[2.2.1]`) do not match.
*   **Closed token classes:**
    *   *Italic hyphenated prefixes:* `tert`, `sec`, `cis`, `trans`, `syn`, `anti`, `rac`, `meso`, `endo`, `exo`, `erythro`, `threo`, `fac`, `mer`, `o`, `m`, `p`, `ortho`, `meta`, `para`, `ipso`, `vic`, `gem`, `n`, `s`, `t`, `i` (only when immediately followed by `-`; note `iso` is kept upright per IUPAC).
    *   *Italic element & indicated-hydrogen locants:* Standalone hyphen- or comma-delimited element locants (`N`, `O`, `S`, `P`, `Se`, `Te`) with optional trailing digits or primes (`N,N'-`, `O,O'-`, `N1-`, `S-`), plus `<digits>H` tokens (`1H-`, `2H-`, `9H-`, `1H,3H-` → `1\textit{H}-`, keeping digits upright and italicizing `H`). `B-`, `C-` and `H-` are not recognized, because `B-ring`, `C-terminal` and `H-bond` are ordinary words. In a comma-separated list, an element locant counts only if the item before the comma is a locant too, so `kappa2N,N'-` stays unformatted (its `kappa2N` counts as stem).
    *   *Parenthesized stereodescriptors:* Groups `(...)` whose comma-separated items each consist exclusively of optional numeric locants, optional `a`/`p` axial/planar prefix, and a CIP/stereo symbol from `{E, Z, R, S, r, s, M, P, R*, S*, +, -, ±}` (e.g., `(E)`, `(Z)`, `(1R,2S)`, `(2E,4Z)`, `(aR)`, `(1R*,2S*)`) keep parentheses, digits, commas, and `*` upright while italicizing only the descriptor letters. Any parenthesized group containing other text (e.g., `(2-bromophenyl)`) is recursed into normally rather than treated as a stereo-only group. `(+)`, `(-)` and `(±)` are kept upright and treated as prefixes; `(+/-)` is printed as `(±)`. After a digit, `a` belongs to the locant and stays upright: `(3aR,7aS)` → `(3a\textit{R},7a\textit{S})`.
    *   *Bracketed fusion locants:* Groups `[...]` immediately following a stem letter (e.g., `benzo[d][1,3]tellurazole`, `pyrrolo[1,2-a]pyrazine`, `dibenzo[b,d]furan`) whose comma/hyphen-separated items contain single lowercase letters `a`–`z` (optionally preceded by digits+`-`) italicize only those lowercase fusion letters. Numeric-only bridge descriptors (`bicyclo[2.2.1]heptane`, `[1,3]`), deuterium isotope brackets (`[d6]-DMSO`, where a digit follows `d`), and organometallic coordination brackets (`[Rh(cod)Cl]2`) remain untouched.
    *   *Unformatted locants:* `<digits><lowercase letter>` (`4a-`), the same with `H` (`4aH-`), `(1H)` after a digit, and isotope brackets (`[d6]-`) print unchanged but count as `PREFIX_NUMERIC`, so capitalization and sorting skip them.
    *   *Small-caps configuration prefixes:* `D-` and `L-` (and `DL-` / `D,L-`) emit `\textsc{d}-` and `\textsc{l}-` (lowercase argument to `\textsc` so small caps render at x-height rather than full-height capitals) when bounded on the left by start-of-string, space, `-`, or `(` and followed by `-` (or `,L-`). Authors needing deuterium `D-` or ligand `L-` escape them with `{D}-labeled` or `{L}-type`.
*   **Escape mechanism & v1 backward compatibility:**
    *   *Brace escape (`{...}`):* Wrapping any segment in `{...}` (e.g., `{S}-block`, `{p}-type`, `{o}-ring`, `{D}-labeled`) suppresses all transformations inside that group, strips the guard braces in `display`/`display-cap`/`pdfstring`, and marks the tokens as `STEM` (capitalizable and sortable). Exception: a group that starts with a command, such as `{\itshape N}`, is existing markup. It keeps its braces and is classified by its purified text.
    *   *Existing TeX control sequences:* Whenever the scanner encounters a backslash command (such as `\textit{N}`, `\ch{...}`, `\-`, `\"a`), it passes that control sequence (and all directly following braced arguments; for `\ch` and `\ce` also an optional argument) through unchanged into `display`/`display-cap`, so manual `\textit` and `\-` in v1 databases print as before. For classification only, a command counts as its purified text: `\textit{tert}-butyl` has the prefix `tert-`, so capitalization and sorting skip it as they do in plain input. Commands with no text, such as `\-`, do not interrupt a token. `\ch` and `\ce` count as stem. `$...$`, `\ensuremath{...}` and `\text<greek>` count as `PREFIX_GREEK`, and `\textsc{d}-` counts like `D-`. The first argument of `\textcolor`, `\color` and `\href` is not text: it is ignored for classification and sorting and is never capitalized.
    *   *Per-entry opt-out:* Setting `iupac-format = false` on a database entry skips `iupac` display rewriting for that entry while still allowing manual `name-cap` and plain sort-key generation.
*   **Sentence-initial capitalization (`display-cap`):**
    *   During the single pass, the compiler tracks a boolean `stem_started`. Leading tokens classified as `PREFIX_*`, numeric locants (`2-`, `1,2-`), or delimiters (`(`, `[`, `-`, `,`) do not set `stem_started`.
    *   The very first `STEM` or `LITERAL_ESCAPED` token triggers `stem_started = true` and capitalizes its first letter (via `\text_titlecase_first:nn` with the field's own language suffix, or `\text_titlecase_first:n` for a field without one) inside `display-cap`, leaving all leading prefixes intact (`(Z)-N-(2-bromophenyl)...` → `(\textit{Z})-\textit{N}-(2-Bromophenyl)...`; `tert-butyl chloride` → `\textit{tert}-Butyl chloride`; `2-iodoaniline` → `2-Iodoaniline`).
    *   Explicit `name-cap` / `name-cap-<lang>` fields in the database always override computed `display-cap` (as in v1, where the capitalized form always comes from the same language as the name).
    *   In `compounds-acronyms.def`, `\__compounds_ac_build_case_switch:nn` uses an explicit `name-cap<suf>` when the name came from `name<suf>`, and otherwise the cached `display-cap`, so `\Ac{dmf}` and `\Acl{tbu}` work without manual `name-cap` (together with Target File #13).
*   **Intentional limits:**
    *   `iupac-cap` does not exist. An entry with only `iupac` and `iupac-format = false` is capitalized by `\text_titlecase_first:nn`; authors who need another form add `name` and `name-cap`.
    *   An escaped token at the start of a name counts as stem, so `\Cmpd` capitalizes it.
    *   `\iupac` and `\Iupac` take one argument and are not cached.
    *   `style=iupac` uses `name` without a warning when `iupac` is missing.
    *   The columns of `overview-tabularray` do not change in v2.0.

### 3. Cross-Engine Greek & Hapticity/Bridging Handling (`iupac/greek`)

*   **Input normalization (ASCII + UTF-8 across all 3 engines):**
    *   Before token classification, the scanner maps raw UTF-8 Greek codepoints (`α`, `β`, `γ`, `δ`, `ε`, `ζ`, `η`, `θ`, `κ`, `λ`, `μ`, `ν`, `ξ`, `π`, `ρ`, `σ`, `τ`, `φ`, `χ`, `ψ`, `ω`, `Δ`, `Λ`, `Σ`, `Ω`)—matching 2-byte UTF-8 sequences under `pdfLaTeX` (e.g., `0xCE 0xB7` for `η`) and single characters under `XeLaTeX`/`LuaLaTeX`—to internal Greek tokens.
    *   ASCII Greek prefix tokens (`alpha`, `beta`, `gamma`, `delta`, `epsilon`, `eta`, `kappa`, `lambda`, `mu`, `omega`, `Delta`, `Lambda`) are recognized **only** at strict IUPAC prefix boundaries (followed by optional digits and `-`, `,`, or `)` — e.g., `eta5-`, `kappa2-`, `mu2-`, `alpha-`, `beta-`, `Delta-`, `Lambda-`, never inside `acetate`, `metal`, `betaine`, or `muriatic`). This set is smaller than the UTF-8 set on purpose: a raw Greek letter is always Greek, while a spelled-out name can be part of ordinary text.
*   **Asymmetric IUPAC Red Book script positioning:**
    *   `eta<n>` (`η5`, `eta5`) → superscript $\eta^5$ (hapticity).
    *   `kappa<n>` (`κ2`, `kappa2`) → superscript $\kappa^2$ (denticity/kappa convention).
    *   `mu<n>` (`μ2`, `mu2`, `μ3`, `mu3`) → **subscript** $\mu_2$, $\mu_3$ (bridging ligands); unnumbered `mu-` → $\mu$-.
*   **Rendering modes (`iupac/greek = auto | math | text`, default `auto`, preamble-only):** The mode is fixed at `begindocument/before`, because formatted names are cached once for the whole document.
    *   `auto`: `text` rendering if `textgreek` is loaded, otherwise `math`.
    *   `math`: one math group per token, such as `\ensuremath{\eta^{5}}`, `\ensuremath{\mu_{2}}` and `\ensuremath{\mathrm{\Delta}}`. This works with the default fonts on every engine.
    *   `text`: `\text<greek>` commands with `\textsuperscript` / `\textsubscript`, such as `\texteta\textsuperscript{5}` and `\textmugreek\textsubscript{2}`. Without `textgreek`, `XeLaTeX` and `LuaLaTeX` print the UTF-8 letter, and `pdfLaTeX` issues the warning `iupac-greek-text-unavailable` once and uses `math`.
*   **PDF bookmark & sort output:**
    *   The `pdfstring` artifact is a token list, not a string: `pdfLaTeX` garbles non-ASCII characters in bookmarks when they come from a detokenized string. Each Greek letter is stored as `\ifpdfstringunicode{<UTF-8 letter>}{<ASCII name>}`, so `η5` becomes `η5` in Unicode bookmarks and `eta5` with `pdfencoding=pdfdoc` on `pdfLaTeX`. Formatting commands and guard braces are omitted.
    *   The `sort` key is built in two steps. First, drop all prefixes, locants and delimiters before the stem starts. Then remove the characters `( ) [ ] - , '` from the rest, and fold case and diacritics; other characters, such as the dots in `[2.2.1]`, stay. `(Z)-N-(2-bromophenyl)benzimidoyl chloride` gives `bromophenylbenzimidoyl chloride`, and `(η5-cyclopentadienyl)iron` gives `cyclopentadienyliron`. A name with no stem keeps its full folded text as the sort key and its display form as `display-cap`.

### 4. Extended Scalar Database Schema & TOML Booleans

The `registry` field domain table in `src/compounds-registry.def` is extended with compact, single-valued metadata fields (all backward-compatible with v1 `.bib`/`.toml` files):

The domain decides how a value is stored: `display` values are typeset, `verbatim` and `numeric` values are kept as raw text. With `registry/parent-fallback = true`, a variant inherits the fields marked "Yes" from its parent compound (see [compounds.md](./compounds.md)).

| Field(s) | Domain | `parent-fallback` | Format / Semantics |
| :--- | :--- | :--- | :--- |
| `iupac`, `iupac-<tag>` | `display` | Yes | Optional systematic IUPAC name (localized; processed by `iupac` when loaded; usable without `name`). |
| `appearance`, `appearance-<tag>` | `display` | No | Localized physical appearance (e.g., `pale pink solid` / `rosafarbener Feststoff`). |
| `exact-mass` | `numeric` | No | Raw ASCII monoisotopic neutral mass $M$ (metadata/display only; never used for adduct arithmetic). |
| `mp`, `bp` | `verbatim` | No | Melting/boiling point value or range/inequality in °C (e.g., `56--58`, `> 300`, `142`). Stored verbatim so ranges and `>`/`<` never fail numeric parsing. |
| `mp-pressure`, `bp-pressure` | `verbatim` | No | Optional non-standard pressure for `mp`/`bp` (standard ambient pressure assumed when omitted, e.g., `15 mbar`, `0.1 Torr`). |
| `mp-dec`, `bp-dec` | `bool` | No | Boolean decomposition flag (`true` / `false`, default `false`). |
| `iupac-format` | `bool` | No | Per-entry boolean opt-out (`false` skips `iupac` display rewriting for this entry; default `true`). |

*   **New `bool` domain in `registry`, `loader-bib`, and `loader-toml`:**
    *   `registry` trims and lowercases `bool` values. `true` and `false` are stored; anything else raises `invalid-bool-field` with the entry, field and value, and the field is skipped, so its default applies. A quoted TOML `"true"` is accepted, because values reach the registry as text. `exact-mass` is stored as written, like `mw`, without a numeric check.
    *   `src/compounds-toml.lua` (`parse_scalar`) adds native TOML boolean parsing (`true` / `false` followed by whitespace, `#`, or EOL), keeping Lua read-only and zero-global. Inline localized tables (`appearance = { default = "...", de = "..." }`, `iupac = { ... }`) work via existing `parse_inline_table`.
    *   `src/compounds-loader-bib.def` extends `\__compounds_bib_fast_rhs:n` to accept bare tokens for `exact-mass`, `mp-dec`, `bp-dec`, and `iupac-format`; the benchmark in the Verification Plan checks the scan time.
    *   `loader-toml/freeze-data = true` exports the new fields without code changes: every value is written in braces, as in v1.

### 5. Language-First Bidirectional `name` ↔ `iupac` Fallback & `style = iupac`

`compounds-compat-babel.def` adds a paired resolver, `\compounds_lang_resolve_pair:nnnnNTF {<canon>} {<primary-base>} {<secondary-base>} {<override-bcp>} <tl var>`. In each language bucket it tries the primary base, then the secondary base, before moving to the next bucket. An override and the active language are mutually exclusive branches, as in v1:

*   **Override given (`[lang=<bcp>]` or `names/lang`):** exact override tag → its primary subtag → bare default. The active document language is never consulted.
*   **No override, `babel` or `polyglossia` loaded:** exact active tag → active primary subtag → `\languagename` (only when `\BCPdata` returns neither) → bare default.
*   **No override, no language package:** bare default → `-en`.

*   **Callers:**
    *   `names` (`style = full`) and `overview-list` (`\__compounds_ov_get_name:nN`) invoke with `primary = name`, `secondary = iupac`. `acronyms-acro` does not call the resolver, because its lookups must be expandable: it fills missing `name<suf>` entries from `iupac<suf>` when it materializes an acronym, which gives the same order and satisfies the `acronym-missing-name` check.
    *   `names` (`style = iupac`, newly added to `compounds/call` `style` choices alongside `full`, `acronym`, `formula`) invokes with `primary = iupac`, `secondary = name` (emitting no warning when falling back to `name` if `iupac` is absent, or warning only if both are absent per `names/missing`).
*   **Locked-bucket capitalization:** Once the winning `(field-base, lang-suffix)` pair is resolved, `\Cmpd`/`\Cname` checks explicit `name-cap<lang-suffix>` (if `field-base == name`), else `iupac`'s cached `display-cap` for `(canon, field-base<lang-suffix>)`, else `\text_titlecase_first:Vn` (when `iupac` is unloaded or `iupac-format = false`).

### 6. Prefix-Stripped Alphabetical Sorting (`overview` & `acronyms-acro`)

#### A. `\printcompoundsoverview` (`overview/sort = number | name`)

*   New key `overview/sort = number | name` (default `number`) and call-site key `sort = number | name` on `\printcompoundsoverview[...]`.
*   When `sort = number`: unchanged hierarchical tree (main compound → sub-compound → variant, such as `22` → `22a` → a salt of `22a`) with bottom-up `phantom-parents` pruning.
*   When `sort = name`:
    *   Flattens the rendered list to depth `0` (skipping `phantom-parents` synthesis, since siblings under one `main` can have unrelated alphabetical names).
    *   Computes each row's sort key using `iupac`'s prefix-stripped, case-and-diacritic-folded `sort` string for the active language (falling back to plain purified, case-and-diacritic-folded `name`/`iupac` when `iupac` is not loaded or the entry sets `iupac-format = false`).
    *   Diacritic folding maps common German/Latin accented letters deterministically (`Ä/ä → a`, `Ö/ö → o`, `Ü/ü → u`, `ß → ss`, `é/è/ê/ë → e`, `á/à/â → a`, `ó/ò/ô → o`, `ú/ù/û → u`, `ñ → n`, `ç → c`) via a pure `expl3` character map (no `l3regex`).
    *   Entries with no resolved name sort after named entries; ties break deterministically by original compound-number order.

#### B. `acronyms-acro` Short-Form Prefix Stripping & `iupac/format-acronyms`

*   **Sort-key stripping (always active when both `iupac` and `acronyms-acro` are loaded):** For each `acronym` / `acronym-<lang>` field, the scanner runs in its acronym profile and stores the resulting sort key in a dedicated string, `g__compounds_ac_acsort_<hash>_acronym<suf>_str`. The existing `plain` string is not changed, because it also supplies `pdfstring` and `short-acc`.
    *   **Acronym profile:** Only these leading prefixes are recognized: the lowercase italic prefixes, parenthesized stereodescriptors, Greek prefixes, numeric locants (`2-`, `1,2-`), and `D-`, `L-`, `DL-`. A prefix counts only when a letter follows its hyphen. Bare element locants (`N-`, `O-`, `S-`, `P-`) are never recognized. Leading `(` and `[` are dropped and case and diacritics are folded.
    *   **Examples:** `\textit{t}-BuOK` → `buok`, `i-PrOH` → `proh`, `2-MeTHF` → `methf`, `1,2-DCE` → `dce`, `(COCl)\textsubscript{2}` → `cocl2`. Codes without a recognized prefix lose only punctuation and case: `THF` → `thf`, `S-1` → `s1`, `L-1` → `l1`, `O-H` → `oh`.
    *   **Opt-out:** With `iupac-format = false`, the entry keeps its v1 sort key. `acro` folds case when it compares keys, so both kinds sort together.
    *   Because the sort key is pre-computed at materialization time into a `str` csname, `acro` v3's `e`-expanded `\acro_list_sort:` remains purely expandable with zero runtime scanner cost.
    *   Explicit `acronym-sort` in the database always takes precedence.
*   **Display formatting toggle (`iupac/format-acronyms = true | false`, default `false`):**
    *   When `false` (default): `acronym`/`acronym-<lang>` display tokens are untouched (protecting custom lab codes like `S-1`, `P-2`, `N-cat`).
    *   When `true`: `acronym`/`acronym-<lang>` are also displayed as formatted by the scanner's acronym profile (see above), unless the entry sets `iupac-format = false`. This italicizes `t-BuOK` → `\textit{t}-BuOK`, `i-PrOH` → `\textit{i}-PrOH`, `n-BuLi` → `\textit{n}-BuLi`, `m-CPBA` → `\textit{m}-CPBA`.

## Alternatives Considered

### Alternative 1: Drafting `iupac`, `analytics`, and `analytics-json` in One Monolithic v2 Design Document

*   **Pros:** Reconciles the extended DB schema, `iupac` formatting, and `\begin{characterization}` consumption inside a single document.
*   **Cons:** Produces a large, multi-subsystem specification that reduces review depth per subsystem and delays v2.0 delivery of `iupac` and alphabetical sorting while 8 analytical techniques and JSON schemas are designed.
*   **Reason for Rejection:** Staging v2.0 (`iupac` + extended scalar DB schema + `overview/sort`) ahead of a separate design keeps each design review and `l3build` verification cycle focused. `analytics` and `analytics-json` are specified together in [analytics.md](./analytics.md) and ship together in release 0.3.0.

### Alternative 2: Using `l3regex` for IUPAC Pattern Matching

*   **Pros:** Shorter pattern declarations for complex CIP stereodescriptors and fused-ring locants.
*   **Cons:** Violates `compounds`'s zero-`l3regex` runtime invariant and adds `pdfLaTeX` compile time during `begindocument` `[compounds/registry-pdf]` eager compilation across hundreds of entries.
*   **Reason for Rejection:** A deterministic non-regex `expl3` delimiter scanner stays `O(L)` linear in string length across all three TeX engines and matches the rest of the codebase's performance architecture.

### Alternative 3: Post-Processing Formatted `iupac` Display Tokens for Capitalization, Sorting & PDF Bookmarks

*   **Pros:** Reuses existing `l3text` `\text_titlecase_first:nn` and `\text_purify:n` pipelines downstream.
*   **Cons:** Applying `\text_titlecase_first:nn` over already-emitted `\textit{...}`, `\textsc{d}`, and `\ensuremath{\eta^{5}}` tokens mis-capitalizes italic prefixes or breaks on math groups; purifying formatted tokens inside `hyperref` PDF strings produces warnings or dropped Greek characters.
*   **Reason for Rejection:** Single-pass multi-artifact compilation produces synchronized `display`, `display-cap`, `sort`, and `pdfstring` outputs from raw tokens without fragile macro post-processing.

### Alternative 4: Text-Mode Upright Greek Only or Explicit-Only `math | text` Without Auto-Detection

*   **Pros:** Text-only guarantees strict IUPAC upright Greek everywhere supported fonts exist; explicit-only `math | text` avoids package detection.
*   **Cons:** Text-only breaks default Latin Modern Roman documents (silent missing lowercase Greek glyphs under `XeLaTeX`/`LuaLaTeX` and hard errors under `pdfLaTeX` without `textgreek`); explicit-only `math | text` forces authors who already load `textgreek` to configure a second key.
*   **Reason for Rejection:** `iupac/greek = auto | math | text` works with the default Latin Modern fonts across all three engines while upgrading automatically when `textgreek` is loaded.

### Alternative 5: Field-First or One-Way `name` / `iupac` Fallback

*   **Pros:** Field-first (`name*` chain → `iupac*` chain) keeps prose and systematic fields strictly separated; one-way fallback (requiring `name` on every entry) avoids touching `acronyms-acro` or `overview` name lookup.
*   **Cons:** Field-first prefers an untranslated bare field over a localized field in the active language; one-way fallback forces ChemDraw-imported pure-IUPAC entries to duplicate `iupac` into `name`.
*   **Reason for Rejection:** Language-first bidirectional fallback prioritizes the active document language across both `name` and `iupac` before falling back to bare default fields, and allows pure-`iupac` entries without `name`.

### Alternative 6: Unconditional `acronym` Display Rewriting or Sort-Key-Only Without Display Toggle

*   **Pros:** Unconditional rewriting eliminates manual `\textit` on `t-BuOK` without any extra option; sort-key-only removes one configuration branch.
*   **Cons:** Unconditional display rewriting risks falsely italicizing custom hyphenated lab-code acronyms (`S-1`, `P-2`, `N-cat`); sort-key-only prevents authors with clean reagent databases from omitting manual `\textit` in `acronym` fields.
*   **Reason for Rejection:** Always running short-form prefix stripping for `acronyms-acro` sort keys while gating `acronym` display rewriting behind `iupac/format-acronyms = true | false` (default `false`) keeps lab-code databases safe while supporting markup-free reagent acronyms on opt-in.

### Alternative 7: Storing Full Spectroscopic Data in `.bib`/`.toml` or Computing Analytical Values from `formula`

*   **Pros:** Centralizes all chemical data in one database file or automates MW / HRMS / EA calculations.
*   **Cons:** Multi-record spectra would enlarge 1,000-entry databases by an estimated 5–15× (hurting `pdfLaTeX` scan time and string memory) and lose LaTeX syntax highlighting and comments in the editor; TeX-side chemical arithmetic risks silent 4th-decimal HRMS adduct or heavy-isotope (`^{128}Te`/`^{130}Te`) disagreements with ChemDraw and spectrometer software.
*   **Reason for Rejection:** Database extensions are restricted to compact scalar constants (`appearance*`, `exact-mass`, `mp*`/`bp*`, `iupac*`), and all analytical calculations remain out of scope.

### Alternative 8: Preserving Phantom-Parent Hierarchy Under `overview/sort = name`

*   **Pros:** Reuses the existing nested tree builder unchanged.
*   **Cons:** Grouping `22a` (*acetophenone*) and `22b` (*zinc chloride*) under phantom parent `22` contradicts alphabetical ordering and produces sub-entries out of alphabetical order.
*   **Reason for Rejection:** `sort = name` flattens rendered overview entries to depth `0`, ignoring `phantom-parents`, with compound-number tie-breaking and nameless entries sorted last.

## Non-Functional Requirements

*   **Performance & Memory Budgets:**
    *   `compounds-iupac.def` MUST contain zero `l3regex` calls (`grep -rnE '\\regex_' src/` returns zero matches).
    *   Scanning and compiling a single name string MUST run in `O(L)` time relative to string length `L` and cache its results in `\csname` storage (display tokens in the registry's existing slot; `display-cap`, `sort` and `pdfstring` in `iupac`'s own) so repeated `\cmpd`/`\cname` calls incur zero re-scanning.
    *   Extending `loader-bib` and `registry` with the new scalar fields (`appearance*`, `exact-mass`, `mp*`, `bp*`, `iupac*`, `iupac-format`) MUST keep `./benchmarks/fixtures/bench-1000.bib` scanning within the existing `< 1.0 s/pass` local `pdfLaTeX` budget with zero string-pool exhaustion.
    *   `acronyms-acro` sort keys produced by `iupac` MUST be pre-computed during protected materialization so `acro` v3's `e`-expanded `\acro_list_sort:` executes zero runtime scanning.
*   **Cross-Engine & UTF-8 Correctness:**
    *   Identical logical output across `pdfLaTeX`, `XeLaTeX`, and `LuaLaTeX` on LaTeX2e `2023-11-01`+ (TeX Live 2024+), including 2-byte UTF-8 Greek and accented Latin character handling under `pdfLaTeX`.
    *   Zero `hyperref` `Token not allowed in a PDF string` warnings for names processed by `iupac`, including Greek prefixes and `style=iupac`, on all three engines. Exception: `acro` provides no bookmark form for some of its commands, such as `\Acf`.
*   **Security & Sandbox Compliance:**
    *   `src/compounds-toml.lua` boolean support MUST remain read-only, write zero Lua globals (`luacheck` 0 warnings), and invoke no `--shell-escape` commands.
*   **Backward Compatibility & Rollback:**
    *   **Without `iupac`:** all existing v1 databases and documents MUST compile with unchanged output, and all 24 existing `l3build` suites MUST pass with unchanged `.tlg` files.
    *   **With `iupac`:** manual `\textit{...}`, `\-`, `name-cap` and `acronym-sort` MUST keep their v1 effect. Plain-text names change by design; `iupac-format = false` turns this off per entry.
    *   **Rollback:** removing `iupac` from the module list MUST restore v1 output without deleting `.aux` files.

## Risks & Mitigations

| Risk | Failure Mode | Mitigation |
| :--- | :--- | :--- |
| **Scanner coverage limits** | Added hydrogen (`2(1H)-`, `4aH-`), primed or colon fusion locants (`[1,2-b:3,4-b']`), kappa donor suffixes (`kappa2N,N'`), and Unicode primes, minus signs and non-breaking hyphens are not recognized and print unformatted. | Document the constructs in the manual. Authors mark them up with `\textit{...}`, which the scanner passes through. |
| **False positives on ordinary words** | A token such as `N-terminal`, `S-block` or `P-type` matches a locant rule and is italicized. | Keep the closed allowlist in Technical Plan §2, exclude `B`, `C` and `H` as bare element locants, and support `{...}` escapes and `iupac-format = false`. |
| **TeX hash and string-pool growth** | Three extra control sequences per processed field exhaust `pdfLaTeX` memory on large databases. | Compile on first access only, store display tokens in the existing registry slot, limit the eager bookmark pass to documents that load `hyperref`, and run the 1,000-entry benchmark in every release check. |
| **Bookmark encoding** | With `pdfencoding=pdfdoc`, `pdfLaTeX` cannot represent Greek. Raw UTF-8 Greek inside a standalone `\iupac{...}` in a heading, and raw UTF-8 accented letters in any name, are garbled there. | Database names fall back to ASCII (`eta5`). For standalone use, document `\texorpdfstring` or ASCII input; for accented letters, commands such as `\"a`. The default Unicode encoding is unaffected. |
| **Math-mode Greek style** | Greek set through `\ensuremath` does not follow surrounding bold or italic text. | Document loading `textgreek`, which `iupac/greek = auto` detects. |
| **Simplified collation** | Folding (`ä` to `a`, `ß` to `ss`) differs from language-specific dictionary order, for example in Swedish. | State the rule in the manual. Full UCA collation stays a non-goal; `acronym-sort` overrides individual acronyms. |
| **Changed output when `iupac` is enabled** | Existing plain-text names gain italics and automatic capitals. | The module is opt-in. `iupac-format = false` restores the unprocessed form per entry, and existing LaTeX markup is preserved. |

## Additional Resources

*   **Core package design:** [compounds.md](./compounds.md)
*   **Acronym bridge design:** [acronyms.md](./acronyms.md)

## Future Improvements

*   **Analytical characterization (`analytics` and `analytics-json`):** Specified in [analytics.md](./analytics.md) and released together in 0.3.0. It replaces this earlier plan: read-only `\begin{characterization}[<opts>]{<id>}` environment formatting 1D NMR (with heteronuclear `\J[n;X,Y]{...}`), IR, MS/HRMS, EA, mp/bp, $R_f$, optical rotation, and UV-Vis across localized thesis, ACS/RSC/Wiley, and custom templates, consuming the extended scalar DB fields added in v2.0 and supporting 3-engine `.tex` fragment import.
*   **`LuaLaTeX` JSON characterization importer (`analytics-json`):** Part of the same design and release. It replaces this earlier plan, which [analytics.md](./analytics.md) changed to a JSON format of the package's own: read-only `kpse`-checked Lua translator reading MestReNova/ELN JSON into canonical `analytics` macros with single-file `<jobname>.compounds-analytics.tex` freeze export.
*   **Post-v2.2 Extensions:** 2D NMR and XRD characterization blocks, optional hyphenation-hint injection if narrow-column testing demonstrates a need, and a profiled Lua `.bib` fast-path.

--------------------------------------------------------------------------------

## Detailed Implementation Plan

### Concrete `l3keys`, Command Signatures & Cross-Module SPIs

#### Public `l3keys` Additions (`\cmpdsetup` and Call-Site Keys)

| Key (path) | Type / Values | Default | Scope / Module |
| :--- | :--- | :--- | :--- |
| `iupac/greek` (`compounds`) | choice: `auto`, `math`, `text` | `auto` | Global (preamble-only) / `iupac` |
| `iupac/format-acronyms` (`compounds`) | bool (`true` / `false`) | `false` | Global (preamble-only) / `iupac` |
| `overview/sort` (`compounds`) | choice: `number`, `name` | `number` | Local / `overview-list` |
| `sort` (`compounds/overview-call`) | choice: `number`, `name` | inherits `overview/sort` | Call-site / `overview-list` |
| `style` (`compounds/call`) | extends choices to `full`, `iupac`, `acronym`, `formula` | `full` | Call-site / `names` |

*   **Public `ltcmd` Signatures (`src/compounds-iupac.def`):**
    *   `\iupac{<raw-text>}` (`m`): Typesets formatted IUPAC display output directly (protected against `\MakeUppercase`; inside PDF bookmarks both commands reduce to their argument).
    *   `\Iupac{<raw-text>}` (`m`): Typesets sentence-initial capitalized IUPAC display output (skipping leading prefixes).

#### Cross-Module `expl3` SPIs

*   `\compounds_iupac_process_field:nn {<hash>} {<field>}`: scans the rescanned tokens in `g__compounds_reg_<hash>_t_<field>_tl`, replaces them with the display tokens, and stores `g__compounds_iupac_<hash>_<field>_cap_tl`, `..._sort_str` and `..._pdf_tl`. `<hash>` is the MD5 hash of the canonical ID.
*   `\compounds_iupac_get_artifact:nnnNTF {<hash>} {<field>} {<kind>} <tl var> {<T>} {<F>}`: retrieves `cap`, `sort` or `pdf`. Takes the `<F>` branch if the field was not compiled.
*   `\compounds_registry_fold_sort:nN {<tokens>} <str var>` (in `compounds-registry.def`): the only case and diacritic folder. It applies `\text_purify:n`, then `\text_lowercase:n`, then the replacement table in Technical Plan §6A with `\str_replace_all:Nnn`. During purification `\ch` and `\ce` reduce to their argument.
*   `\compounds_lang_resolve_pair:nnnnNTF {<canon>} {<primary-base>} {<secondary-base>} {<override-bcp>} {\l_tmpa_tl} {<T>} {<F>}` — Language-first two-base resolver storing winning base in `\l_compounds_lang_resolved_base_str` (`name` or `iupac`) and winning suffix in `\l_compounds_lang_resolved_suffix_str` (`""`, `"-de"`, `"-de-at"`, etc.).

### Target Files to Create/Modify

Files changed in two phases carry the suffixes `a` and `b`.

### Phase 1: Schema, Ingestion & Shared Helpers

#### 1a. `./src/compounds.sty` (`Modify`)
*   **Type / Scope:** Core Package Entry Point & Module Registry
*   **Proposed Changes:** Move the `key-preamble-only` message here from `compounds-acronyms.def`, so that `iupac` can use it without `acronyms-acro`.

#### 2a. `./src/compounds-registry.def` (`Modify`)
*   **Type / Scope:** Internal Normalized Metadata Store
*   **Proposed Changes:**
    *   Add the `bool` field domain alongside `visual | verbatim | numeric | display | ignore`, validating case-insensitive `true` / `false` at ingestion (raising an `l3msg` `invalid-bool-field` error reporting entry key, field name, and invalid value) and normalizing to `true` / `false`. Put the check in one helper and call it from both ingestion paths: `\__compounds_reg_put_fast:nnnn` (`loader-bib`) and `\compounds_registry_put_compound:nnn` (`loader-toml`).
    *   Extend `c__compounds_dom_*_str` and `\__compounds_reg_classify_lc:n` with:
        *   `iupac`, `iupac-*` (`display`)
        *   `appearance`, `appearance-*` (`display`)
        *   `exact-mass` (`numeric`)
        *   `mp`, `bp`, `mp-pressure`, `bp-pressure` (`verbatim`)
        *   `mp-dec`, `bp-dec`, `iupac-format` (`bool`)
    *   Extend `\__compounds_reg_can_fallback:n` to accept `iupac` and `iupac-<lang>`, but not `iupac-format`. The other new fields are not inherited.
    *   Fields that `iupac` processes: `name`, `name-<lang>`, `iupac`, `iupac-<lang>`, `acronym`, `acronym-<lang>`. Always excluded: `name-cap`, `name-cap-<lang>`, `iupac-format`, and the reserved keys `acronym-id`, `acronym-sort`, `acronym-pdfstring` and `acronym-tag`.
    *   Add the expandable predicate `\compounds_registry_is_iupac_disabled_p:n {<hash>}`, which is true when that entry's raw `iupac-format` value is `false`. It does not mark the entry as accessed.
    *   Wrap the body of the `begindocument` hook `[compounds/registry-pdf]` (which copies fields of `.aux`-known entries into the `regpdf` bookmark cache) in `\IfPackageLoadedTF { hyperref } { ... } { }`. In `\__compounds_reg_populate_pdf_entry:nn`, copy only `name*`, `iupac*` (not `iupac-format`), `acronym*`, `formula` and `pdfstring*`.
    *   Add `\compounds_registry_fold_sort:nN`. Move `\__compounds_ac_chem_passthrough:w` here from `compounds-acronyms.def`, rename it `\__compounds_reg_chem_passthrough:w`, and use it in both files.
    *   To meet the scan budget with the extended fields, dispatch `\__compounds_reg_put_fast:nnnn` through one handler per domain (`\__compounds_reg_put_<domain>:nnnn`), and call the acronym index check only for field names that start with `a`.

#### 3. `./src/compounds-loader-bib.def` (`Modify`)
*   **Type / Scope:** Cross-Engine `.bib` Loader
*   **Proposed Changes:** Extend the bare-token fast-path in `\__compounds_bib_fast_rhs:n` from `mw`-only to all `numeric` and `bool` fields (`mw`, `exact-mass`, `mp-dec`, `bp-dec`, `iupac-format`) by checking the field's classified domain (`numeric` or `bool`). Classify the field only after the braced fast path has failed, so braced values cost nothing extra. Trim the value again after removing the trailing comma, so that `mp-dec = true ,` parses.

#### 4. `./src/compounds-toml.lua` (`Modify`)
*   **Type / Scope:** `LuaLaTeX` TOML Parser
*   **Proposed Changes:**
    *   In `./src/compounds-toml.lua` (`parse_scalar`), recognize unquoted TOML booleans `true` and `false` (strictly lowercase per TOML spec, bounded by whitespace, `#`, or EOL) and return `"true"` / `"false"` strings to `compoundsTomlPut`, keeping Lua read-only and zero-global (`luacheck` clean).

#### 9a. `./src/compounds-acronyms.def` (`Modify`)
*   **Type / Scope:** Internal Acronym Bridge Adapter
*   **Proposed Changes:** Remove the `key-preamble-only` message, which is now defined in `compounds.sty`. Remove `\__compounds_ac_chem_passthrough:w` and use `\__compounds_reg_chem_passthrough:w` instead.

#### 10a. `./build.lua` & `./README.md` (`Modify`)
*   **Type / Scope:** Documentation Build
*   **Proposed Changes:** In `./build.lua`, set `docfiledir = "docs/ctan"`; the current value, `"doc"`, names a missing folder, so `l3build doc` succeeds without building the manual. Update the build comment in `./README.md` to match.

#### 11. Test Suites for This Phase (`Create`)

*   `m6-iupac-schema`, `m6-iupac-errors`, `m6-iupac-toml-freeze`, `m6-iupac-toml-errors` (specified under [Test Suites & Fixtures](#test-suites--fixtures)).
*   Create the shared fixtures. `m6-iupac-errors` covers only `invalid-bool-field` in this phase.

#### 12. `./.github/workflows/ci.yml` (`Modify`)

*   **Type / Scope:** Continuous Integration
*   **Proposed Changes:** Add `acro` and `textgreek` to the TeX Live package list, with `greek-inputenc`, `cbfonts` and `cbfonts-fd` for the LGR-encoded Greek fonts.

**Checkpoint:** `l3build check` passes with no changes to the 24 existing `.tlg` files, `luacheck src/compounds-toml.lua` is clean, and `l3build doc` produces a PDF.

### Phase 2: Paired Resolver & `iupac` Module

#### 1b. `./src/compounds.sty` (`Modify`)
*   **Type / Scope:** Core Package Entry Point & Module Registry
*   **Proposed Changes:** Register `iupac` in `\__compounds_load_optin_module:n` and update the `unknown-module` `l3msg` valid-module list. Add zero unloaded-module stubs for `iupac`.

#### 2b. `./src/compounds-registry.def` (`Modify`)
*   **Type / Scope:** Internal Normalized Metadata Store
*   **Proposed Changes:**
    *   In `\__compounds_reg_ensure_tokenized_hash:nn`, directly after `\tl_gset_rescan:cnv` and inside the same first-access guard, add `\cs_if_exist:NT \compounds_iupac_process_field:nn { \compounds_iupac_process_field:nn {#1} {#2} }`. The check runs at first use, so `[iupac, loader-bib]` and `[loader-bib, iupac]` behave the same and no stub is needed.
    *   In `\__compounds_reg_prep_pdf_val:nnN` and `\__compounds_reg_pdf_expand_aux:nnnTF`, use `g__compounds_iupac_<hash>_<field>_pdf_tl` when it exists, before `g__compounds_reg_<hash>_t_<field>_tl`. `formula` stays raw.

#### 5. `./src/compounds-compat-babel.def` (`Modify`)
*   **Type / Scope:** Language Adapter (`babel` / `polyglossia`)
*   **Proposed Changes:**
    *   Implement `\compounds_lang_resolve_pair:nnnnNTF {<canon>} {<primary-base>} {<secondary-base>} {<override-bcp>} {\l_tmpa_tl} {<T>} {<F>}` using exactly the three mutually exclusive branches in Technical Plan §5. Within each bucket, probe `<primary-base>`, then `<secondary-base>`; skip the second probe when `<secondary-base>` is empty.
    *   Store the winning base (`name` or `iupac`) in `\l_compounds_lang_resolved_base_str` and winning suffix (`""`, `"-de"`, `"-de-at"`, etc.) in `\l_compounds_lang_resolved_suffix_str`.
    *   Redefine `\compounds_lang_resolve_field:nnnNTF {<canon>} {<base>} {<override>} <tl var>` as a wrapper that calls `\compounds_lang_resolve_pair:nnnnNTF` with an empty secondary base. Its results stay identical for existing callers.

#### 6. `./src/compounds-iupac.def` (`Create`)
*   **Type / Scope:** Opt-In `iupac` Typographic Processor Module (Standalone-Capable)
*   **Proposed Changes:**
    *   Define the preamble-only `\cmpdsetup` keys `iupac/greek = auto | math | text` (default `auto`) and `iupac/format-acronyms = true | false` (default `false`). Setting either in the document body raises `key-preamble-only`.
    *   Protect both commands from `\MakeUppercase` with `\AddToNoCaseChangeList { \iupac \Iupac }`, as `compounds-core-state.def` does for `\cnrplain`. `\compounds_case_protect_cmd:NN` does not fit, because it is written for commands with a star and an optional argument.
    *   Implement the non-regex `expl3` token-list scanner and single-pass multi-artifact compiler emitting `(disp_tl, cap_tl, sort_str, pdf_tl)`:
        *   **Input:** Scan a token list with `\tl_if_head_is_group:nTF` and `\tl_if_head_is_N_type:nTF`. Match UTF-8 Greek against the same letters written literally in the source file, which are two active bytes under `pdfLaTeX` and one character otherwise.
        *   **Classification:** Apply the token classes, boundaries and Greek sets in Technical Plan §2–§3. Do not keep a second list here.
        *   **`disp_tl`:** Emit formatting per Technical Plan §2–§3. Strip `{...}` guard braces; pass commands and their arguments through unchanged.
        *   **`cap_tl`:** Same as `disp_tl`, with the first `STEM` or `LITERAL_ESCAPED` token passed through `\text_titlecase_first:nn {<field suffix>}`, or `\text_titlecase_first:n` when the field has no suffix.
        *   **`sort_str`:** Apply the two-step rule in Technical Plan §3, then `\compounds_registry_fold_sort:nN` when `registry` is loaded. Standalone `\iupac` does not compute it.
        *   **`pdf_tl`:** Unformatted tokens, with each Greek letter as `\ifpdfstringunicode{<UTF-8 letter>}{<ASCII name>}`.
    *   For `acronym` and `acronym-<lang>`, run the scanner in the acronym profile (Technical Plan §6B). Always store `sort_str`; replace the display tokens only when `iupac/format-acronyms = true`.
    *   Define `\compounds_iupac_process_field:nn`. It handles `name*`, `iupac*` and `acronym*` with the exclusions listed under Target File #2a, and leaves the field unchanged when `\compounds_registry_is_iupac_disabled_p:n` is true.
    *   Define `\iupac{<text>}` and `\Iupac{<text>}` as protected one-argument commands that run the same scanner without caching. In `\pdfstringdefDisableCommands`, set both to `\use:n`, using the `package/hyperref/after` pattern in `compounds-names.def` so that load order does not matter.

#### 11. Test Suites for This Phase (`Create`)

*   `m6-iupac-standalone`, `m6-iupac-textgreek`, `m6-iupac-greek-math`, `m6-iupac-greek-text` (specified under [Test Suites & Fixtures](#test-suites--fixtures)).
*   Add the `key-preamble-only` cases to `m6-iupac-errors`.

**Checkpoint:** `l3build check` passes; the 24 existing `.tlg` files are unchanged.

### Phase 3: `names` & `overview` Integration

#### 7. `./src/compounds-names.def` (`Modify`)
*   **Type / Scope:** Localized Inline Naming Module
*   **Proposed Changes:**
    *   Extend `compounds/call` `style` choices to `{ full , iupac , acronym , formula }` (keeping the `\cnr` error guard).
    *   Route `style = full` through `\compounds_lang_resolve_pair:nnnnNTF` with `primary = name`, `secondary = iupac`; route `style = iupac` with `primary = iupac`, `secondary = name`.
    *   In sentence-initial capitalization (`\Cmpd`, `\Cname`), check explicit `name-cap<suffix>` first (when resolved base is `name`), then consult `\compounds_iupac_get_artifact:nnnNTF` for `cap` on `(<resolved-canon-hash>, <resolved-base><suffix>)` (when `iupac` is loaded and `iupac-format` is not `false`), falling back to `\text_titlecase_first:Vn`.
    *   Extend `\__compounds_pdf_detect_style:n` to recognize `iupac`. Add one expandable helper, `\__compounds_pdf_lookup_pair:nnn {<ref>} {<primary>} {<secondary>}`, used with `{name}{iupac}` for `full` and `{iupac}{name}` for `iupac`. It keeps the v1 probe order and adds the secondary base after each primary probe. With `names/lang` empty: `pdfstring` → primary → secondary → raw reference. With `names/lang` set: `pdfstring-<lang>` → primary-`<lang>` → secondary-`<lang>` → `pdfstring` → primary → secondary → raw reference. For `style=iupac`, skip the `pdfstring*` probes so that the bookmark shows the systematic name.
    *   In the `formula` branch of `\__compounds_pdf_lookup_name:nn` and in `\__compounds_pdf_lookup_acronym_fallback:n`, probe `iupac` after `name` and before the raw reference, so that entries with only `iupac` do not show their ID in bookmarks.

#### 8. `./src/compounds-overview-list.def` (`Modify`)
*   **Type / Scope:** Hierarchical Tree Aggregator & List/Tabularray Overview Base
*   **Proposed Changes:**
    *   Add `overview/sort = number | name` (default `number`) to `\cmpdsetup` and `sort = number | name` to `compounds/overview-call`.
    *   Update `\__compounds_ov_get_name:nN` to use `\compounds_lang_resolve_pair:nnnnNTF` with `name`, then `iupac`. In the branch without `compat-babel`, read `name`, then `iupac`.
    *   When `sort = name`, emit every filtered shipped entry as a depth-`0` row without phantom parents. Before sorting, store three values per entry in control sequences indexed by its compound-number rank: whether it has a name, its sort key, and the rank.
        *   **Sort key:** the `sort` artifact of the resolved field, looked up under the hash of `\l_compounds_reg_resolved_canon_str` so that names inherited through `parent-fallback` are found. If there is no artifact (`iupac` not loaded, or `iupac-format = false`), use `\compounds_registry_fold_sort:nN` on the resolved name.
        *   **Order:** `\seq_sort:Nn` compares named before unnamed, then keys with `\str_compare:nNnTF`, then rank.

#### 11. Test Suites for This Phase (`Create`)

*   `m6-iupac-db-names-overview`, `m6-iupac-load-order`, `m6-overview-sort-noiupac`, `m6-iupac-polyglossia` (specified under [Test Suites & Fixtures](#test-suites--fixtures)).

**Checkpoint:** `l3build check` passes; the 24 existing `.tlg` files are unchanged.

### Phase 4: `acronyms-acro` Integration, Documentation & Release Checks

#### 9b. `./src/compounds-acronyms.def` (`Modify`)
*   **Type / Scope:** Internal Acronym Bridge Adapter
*   **Proposed Changes:**
    *   Extend `\__compounds_ac_is_bridged_display_field:n` to accept `iupac` and `iupac-<lang>`, but not `iupac-format`.
    *   In `\__compounds_ac_cache_field:nnn`, first undefine the target's `cap` and `acsort` entries for this field. The fallback chain runs from parent to child, so a child that overrides the field with `iupac-format = false` must not keep its parent's values. Then, when `iupac` has compiled the source field (under `<src-hash>`):
        *   Copy its `cap_tl` to `g__compounds_ac_cap_<hash>_<field>_tl` under the target hash. This makes capitalization work with `parent-fallback`. Copy `pdf_tl` to `g__compounds_ac_pdf_<hash>_<field>_tl`, and drop and alias it like `cap`.
        *   For `name*` and `iupac*` fields, and for `acronym` / `acronym-<lang>` when `iupac/format-acronyms = true`, build the `plain` and `fold` strings from `pdf_tl` instead of the display tokens, with `\ifpdfstringunicode` locally set to `\use_i:nn` inside the group of `\__compounds_ac_purify_and_fold:cNN`.
        *   For `acronym` and `acronym-<lang>`, copy `sort_str` to `g__compounds_ac_acsort_<hash>_<field>_str`. Do this whether or not `acronym-sort` is set, because fields arrive in file order.
    *   In `\compounds_acronyms_materialize:n`, after the fallback-chain loop and before the mandatory name check, backfill: for every suffix `<suf>` that has `iupac<suf>` but no `name<suf>`, alias the `tok`, `plain`, `fold` and (if present) `cap` entries of `iupac<suf>` to `name<suf>`, add `<suf>` to `\l__compounds_ac_name_sufs_seq`, set `\l__compounds_ac_has_name_bool` to true, and record the suffix as backfilled. All expandable dispatchers then work unchanged. The `acronym-missing-name` message text stays as it is.
    *   In `\__compounds_ac_build_case_switch:nn`, take the capitalized form from `name-cap<suf>` if it exists and the suffix was not backfilled, otherwise from `g__compounds_ac_cap_<hash>_name<suf>_tl`. If neither exists, build nothing, as in v1.
    *   In `\compounds_acronyms_sort_exp:n`, use this order: `acronym-sort`, then the `acsort` string, then the `plain` string. Keep the fast path for entries without a localized acronym.

#### 13. `./src/compounds-acronyms-acro.def` (`Modify`)
*   **Type / Scope:** `acro` v3 Backend
*   **Proposed Changes:**
    *   When `iupac` is loaded, let the `long` and `first-long` properties expand to the name through `\compounds_acronyms_long_noexp:n`; `acro` otherwise hides them behind `\exp_not:n`, and `\Ac` / `\Acl` cannot capitalize them. Without `iupac`, the v1 output stays unchanged, so `\Ac` and `\Acl` ignore `name-cap` there.
    *   Inside `\pdfstringdef`, use the `iupac` bookmark tokens of the long name (`\compounds_acronyms_long_pdf_exp:n`) and skip `acro`'s capitalization for bridged entries, because it would turn a leading `η` into `Η`. Bookmarks therefore show the uncapitalized name, as for `\Cmpd`.

#### 10b. `./docs/ctan/compounds.tex` & `./README.md` (`Modify`)
*   **Type / Scope:** User Manual & Package Overview
*   **Proposed Changes:** Document the `iupac` module (`\iupac`, `\Iupac`, `iupac/greek`, `iupac/format-acronyms`, `{...}` escapes, `iupac-format = false`, Greek/hapticity Red Book rules), extended scalar DB fields (`iupac*`, `appearance*`, `exact-mass`, `mp*`, `bp*`, TOML booleans), `style=iupac`, language-first `name` ↔ `iupac` fallback, `overview/sort = number | name`, and `acronyms-acro` short-form prefix-stripped sorting.

#### 11. Test Suites for This Phase (`Create`)

*   `m6-iupac-acronyms`, `m6-iupac-acronyms-format` (specified under [Test Suites & Fixtures](#test-suites--fixtures)).

**Checkpoint:** the full Verification Plan below.

### Test Suites & Fixtures

`m6` stands for Milestone 6, this release.

*   **`./testfiles/support/compounds-iupac.bib` & `./testfiles/support/compounds-iupac.toml` (`Create`):** Fixtures covering plain ChemDraw IUPAC names, compound locants (`N,N'-`, `(1R,2S)-`, `1H,3H-`, `[b,d]`, `[1,2-a]`), false-positive guards (`bromo-`, `acetate`, `metal`, `betaine`, `bicyclo[2.2.1]heptane`, `[d6]-DMSO`, `[Rh(cod)Cl]2`), `{...}` escapes (`{S}-block`, `{D}-labeled`), `D-`/`L-` small caps, ASCII & UTF-8 Greek/hapticity (`eta5-`, `η5-`, `kappa2-`, `mu2-`, `μ2-`, `alpha-`, `Delta-`), `iupac-format = false`, v1 manual `\textit`/`\-` entries, pure-`iupac` entries without `name`, mixed-language `name`/`iupac` entries, extended scalar fields (`appearance*`, `exact-mass`, `mp`, `bp`, `mp-pressure`, `bp-pressure`, `mp-dec`, `bp-dec`), and reagent acronyms (`t-BuOK`, `i-PrOH`, `n-BuLi`, `m-CPBA`, `(COCl)2`, `S-1`, `DCM`, `THF`).
*   **Further fixtures in `./testfiles/support/`:** `compounds-iupac-acronyms.bib` (acronym cases for `m6-iupac-acronyms*`: sort override, markup, lab codes, opt-out, an entry with only `iupac`, parent fallback), `compounds-iupac-parent.bib` (parent fallback, `name-cap` override, phantom parents and a nameless entry), `compounds-iupac-spacing.bib` (spelling variants of valid `bool` and numeric values), `compounds-iupac-flags.toml` (spelling variants of valid TOML booleans and localized inline tables), `compounds-iupac-bad.bib` and `compounds-iupac-bad.toml` (invalid booleans for `m6-iupac-errors` and `m6-iupac-toml-errors`), and the shared log helpers `m6-iupac-db.tex` (database suites) and `m6-iupac-show.tex` (standalone suites).
*   **Functional suites (`Create`, each `.lvt` + `.tlg`, zero TeX errors expected).** In `./testfiles/`, on all three engines:
    *   `m6-iupac-schema`: extended fields and valid `bool` values through `loader-bib`, without `iupac`.
    *   `m6-iupac-standalone`: `\iupac` / `\Iupac` without `registry`, all token classes, false-positive guards, escapes, `\MakeUppercase` headers, `hyperref` bookmarks, and default Greek without `textgreek`.
    *   `m6-iupac-textgreek`: `iupac/greek = auto` with `textgreek` loaded.
    *   `m6-iupac-greek-math`: `iupac/greek = math` with `textgreek` loaded.
    *   `m6-iupac-greek-text`: `iupac/greek = text` without `textgreek`. The `pdfLaTeX` warning needs engine-specific `.tlg` files.
    *   `m6-iupac-db-names-overview`: load order `[loader-bib, names, iupac, overview-list]`; database formatting, `iupac-format = false`, preserved v1 markup, capitalization and `name-cap` override, both `name` ↔ `iupac` directions, `parent-fallback`, bookmarks, and `\printcompoundsoverview[sort=name]`.
    *   `m6-iupac-load-order`: a short subset with `[iupac, loader-bib, names]`.
    *   `m6-overview-sort-noiupac`: `sort=name` without `iupac`, `babel` or `polyglossia`.
    *   `m6-iupac-acronyms`: `iupac/format-acronyms = false`; sort order, `acronym-sort` precedence, unchanged lab codes, `\Ac` / `\Acl`, an entry with only `iupac`, and capitalization through `parent-fallback`.
    *   `m6-iupac-acronyms-format`: `iupac/format-acronyms = true`; `t-BuOK` is italicized, `S-1` is not.
*   **`./testfiles-luatex/m6-iupac-toml-freeze` (`Create`):** valid TOML booleans, inline tables, and the `freeze-data` round trip via `\SHOWFILE`.
*   **`./testfiles-xetex-luatex/m6-iupac-polyglossia` (`Create`):** bilingual formatting, fallback, and UTF-8 Greek.
*   **Diagnostic suites (`Create`; TeX errors are the expected output):** `./testfiles/m6-iupac-errors` (`invalid-bool-field`, `key-preamble-only`) and `./testfiles-luatex/m6-iupac-toml-errors` (malformed booleans such as `True` and `yes`).

### Verification Plan

*   **Full 3-Engine Regression Matrix:** `TEXMFVAR=/tmp/texmf-var l3build check` (covering `build` on `pdftex`/`xetex`/`luatex`, `config-luatex`, and `config-xetex-luatex`, `checkruns = 3`) — all 24 existing suites plus all 14 new `m6-*` suites (38 total) must pass with 0 `.tlg` diffs. Functional suites must also show 0 TeX errors and 0 rerun warnings on pass 3; diagnostic suites contain only the errors they test for.
*   **Lua Static Analysis:** `luacheck src/*.lua` must exit with 0 warnings and 0 errors.
*   **Static Code Hygiene:** Verify zero `\regex_` commands and zero `\acsetup` calls (the package must not change the author's `acro` settings) across all `src/*.sty` and `src/*.def`, and verify that the only `io.open` call is the read-only one in the path-checking helper in `src/*.lua`.
*   **Performance & Scaling Check:** Time `./benchmarks/bench-1000-bib.tex` under `pdfLaTeX` with `./benchmarks/fixtures/bench-1000.bib`. Then repeat with `iupac` loaded and a temporary copy of the fixture that adds `iupac`, `exact-mass`, `mp` and `mp-dec` to every entry. Both runs must scan the `.bib` file in under 1.0 s per pass without a TeX capacity error. Measured on 2027-01-01 (Apple M2, TeX Live 2026, `pdfLaTeX`, mean of 3 passes; scan time = document with `\LoadCompoundsBib` minus the same document without it): 0.47 s without `iupac`, 0.70 s with `iupac` and the extended fixture; no capacity errors.
*   **Documentation & CTAN Packaging:** `TEXMFVAR=/tmp/texmf-var l3build doc` (`build/doc/compounds.pdf` must exist; 0 errors and 0 overfull hboxes in `build/doc/compounds.log`) and `TEXMFVAR=/tmp/texmf-var l3build ctan` (verify `compounds-iupac.def` appears in both `compounds-ctan.zip` and `compounds.tds.zip`).
*   **Optional Visual Check:** Copy a real document that uses `compounds` (`<compounds-demo-dir>`) to a temporary folder, enable `iupac`, and remove manual `\textit` and `name-cap` from a few entries. Compile with `lualatex` and `pdflatex`. It passes if there are no errors or bookmark warnings and the PDF shows: italic `tert`, `N` and `(Z)`; a raised 5 in $\eta^5$ and a lowered 2 in $\mu_2$; `tert-butyl chloride` under B in the overview; and *t*-BuOK under B in the list of abbreviations.

--------------------------------------------------------------------------------

*Drafted with EGM*
