# `compounds`

Composable LaTeX3 (`expl3`) package for chemical compound numbering, cross-referencing, multilingual metadata, inline reagent quantities, and hierarchical compound overviews.

**Version:** `0.2.0` (`2026-12-31`)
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

## Development & Verification

```sh
l3build check   # Run full 3-engine regression & ecosystem matrix (pdftex, xetex, luatex)
l3build doc     # Build docs/ctan/compounds.pdf
l3build ctan    # Build CTAN + TDS release archive
```

## License

LaTeX Project Public License (LPPL) 1.3c or later.
