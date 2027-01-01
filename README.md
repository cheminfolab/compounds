# `compounds`

Composable LaTeX3 (`expl3`) package for chemical compound numbering, cross-referencing, multilingual metadata, inline reagent quantities, hierarchical compound overviews, and characterization data (NMR, IR, MS, …).

**Version:** `0.3.0` (`2026-12-31`)
**Engines:** `pdfLaTeX`, `XeLaTeX`, `LuaLaTeX`
**Baseline:** LaTeX2e `2023-11-01`+ (TeX Live 2024+)

## Key Features

- **Composable 6-slot label engine:** Combine main/sub counters with reusable preamble-declared static modifiers (counterions, ligands, substituents, annotations, isotopes) such as `22b^{{BAr^{F}}_4}`, `5^{{BAr^{F}}_4}`, and `rac-22b`, with unified text-mode script rendering and range compression (`22a,b` vs. `22a–c`, `5c–e^{{BAr^{F}}_4}`).
- **Shipout-safe numbering & exact-variant hyperlinking:** Deferred `.aux` shipout records keep trial passes in `tabularray`, `amsmath`, `tabularx`, and `caption` side-effect-free, order floating figures/tables by printed page, protect running headers (`\MakeUppercase`) and TOCs, and link to the first visible appearance of the exact variant by default.
- **Opt-in modular architecture (no `all` shortcut):**

| Module | Description | Requirements |
| :--- | :--- | :--- |
| *(core)* | `\cnr`, `\cnrinit`, `\cnrreset`, `\cnrplain`, `\cmpdsetup`, slot engine, `hyperref` adapter | LaTeX2e `2023-11-01`+ |
| `export-json` | UTF-8 RFC 8259 `<jobname>.compounds.json` manifest export | Core |
| `loader-bib` | Cross-engine non-regex `expl3` `.bib` database loader | Core |
| `loader-toml` | Read-only `LuaLaTeX` TOML loader + pruned `.compounds.bib` freeze export | `LuaLaTeX` |
| `names` | Localized `\cmpd`, `\Cmpd`, `\cname`, `\Cname` (`babel`/`polyglossia`) | Core |
| `iupac` | Automatic formatting of plain-text chemical names (italic locants, small caps, Greek, capitalization, sort keys, bookmarks) + `\iupac`, `\Iupac` | Core |
| `quantities` | Inline reagent quantities (`mass`, `volume`, `amount`, `concentration`, `equiv`, `yield`, `purity`, `fraction`) + scoped `siunitx` rounding | `siunitx` v3 (`2021-05-17`+) |
| `overview-list` | Hierarchical tree aggregator with bottom-up phantom-parent pruning & KOMA-Script/list renderer | Core |
| `overview-tabularray` | `longtblr` overview table with automatic `twocolumn`/`multicol`/`revtex4-2` fallback | `tabularray` `2024A`+ |
| `acronyms-acro` | Lazy $O(K)$ bilingual database acronym bridge to `acro` v3 (`\printacronyms` + `\cname[style=acronym]`) | `acro` v3 |
| `analytics` | `characterization` environment for NMR, IR, MS/HRMS, elemental analysis, mp/bp, R<sub>f</sub>, optical rotation and UV-Vis, printed as a thesis block or in ACS, RSC or Wiley style | `siunitx` v3 |
| `analytics-json` | `\inputcharacterization{<file>.json}`: NMR data from JSON (for example from the bundled MestReNova script), frozen into `<jobname>.compounds-analytics.tex` for pdfLaTeX and XeLaTeX | `LuaLaTeX` to read JSON |

## Minimal Example

```latex
\documentclass{article}
\usepackage[loader-bib,names,quantities,overview-tabularray]{compounds}

\DeclareCompoundComponent{BArF4}{
  role = counterion,
  display = {BAr\textsuperscript{F}\textsubscript{4}},
  pdfstring = {BArF4},
}
\LoadCompoundsBib{compounds.bib}

\begin{document}
Treatment of \cmpd[mass={150}{\milli\gram}, equiv=1.0]{benz} with
\cnr[fraction=2.5]{cat.b+BArF4} afforded \cmpd[yield=85]{prod}.

\printcompoundsoverview
\end{document}
```

## Automatic Name Formatting

With the `iupac` module, names can be stored as plain text:

```bibtex
@compound{imcl,
  name    = {(Z)-N-(2-bromophenyl)benzimidoyl chloride},
  name-de = {(Z)-N-(2-Bromphenyl)benzimidoylchlorid},
}
@compound{sub,
  iupac      = {2-iodoaniline},
  exact-mass = 218.9545,
  mp         = {56--58},
  mp-dec     = true,
}
```

- `\cmpd{imcl}` prints (*Z*)-*N*-(2-bromophenyl)benzimidoyl chloride; `\Cmpd{imcl}` capitalizes "Bromophenyl" without a `name-cap` field.
- `eta5-`, `η5-`, `mu2-`, and `alpha-` print as Greek letters on all three engines. `iupac/greek = auto | math | text` selects the style.
- Braces protect ordinary text (`{S}-block`), and `iupac-format = false` switches formatting off for one entry.
- `\cname[style=iupac]{...}` prints the systematic name. An entry can define `iupac` without `name`.
- `\printcompoundsoverview[sort=name]` lists compounds alphabetically and ignores leading prefixes (*tert*-butyl chloride under B). `\printacronyms` does the same for short forms (*t*-BuOK under B).

The manual (`docs/ctan/compounds.tex`) lists all recognized tokens, database fields, and limitations.

## Characterization Data

```latex
\usepackage[loader-bib,names,analytics]{compounds}
\cmpdsetup{analytics/template = acs}   % thesis (default), acs, wiley, rsc

\begin{characterization}{ketone}
  \data{appearance, mp}
  \technique[nucleus=1H, freq=400, solvent=CDCl3]{nmr}{
    \peak[m=d, J=8.2, int=2, assign=Ar-H]{7.42}
    \peak[m=m, int=4]{7.31--7.20}
  }
  \technique[method=ATR]{ir}{1715 (s), 1602}
\end{characterization}
```

- With `acs`, the spectrum prints as <sup>1</sup>H NMR (CDCl<sub>3</sub>, 400 MHz): δ 7.42 (d, 2H, *J* = 8.2 Hz, Ar-H), 7.31–7.20 (m, 4H); `wiley` prints it as <sup>1</sup>H NMR (400 MHz, CDCl<sub>3</sub>, ppm): δ=7.42 (d, *J*=8.2 Hz, 2H; Ar-H), … and `rsc` as δ<sub>H</sub>(400 MHz; CDCl<sub>3</sub>) 7.42 (2 H, d, *J* 8.2, Ar-H) and 7.31–7.20 (4 H, m). The templates also arrange IR, MS, UV-Vis, HRMS, elemental analysis, optical rotation and melting point in the style of each journal.
- The templates follow the current ACS (JOC, Org. Lett.), Angewandte and RSC author guidelines.
- The environment prints the compound's number but never assigns one; a warning explains how to number a compound that has none.
- `\data` prints stored database fields; missing NMR values give a warning.
- With `analytics-json`, `\inputcharacterization{ketone.json}` reads NMR data under LuaLaTeX. The data is frozen into `<jobname>.compounds-analytics.tex`, so the same source compiles on pdfLaTeX and XeLaTeX without the JSON files.
- `docs/ctan/compounds-mnova.qs` adds a "LaTeX (compounds)" multiplet reporter to MestReNova 17 that writes the text or JSON form.

## Development & Verification

```sh
l3build check   # Run full 3-engine regression & ecosystem matrix (pdftex, xetex, luatex)
l3build doc     # Build docs/ctan/compounds.pdf
l3build ctan    # Build CTAN + TDS release archive
```

## License

LaTeX Project Public License (LPPL) 1.3c or later.
