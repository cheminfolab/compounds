# `compounds` 0.3.0: `analytics` Characterization Module and `analytics-json` Importer

*   **Author:** Jan Haase
*   **Status:** Implemented
*   **Date:** 2026-12-31

--------------------------------------------------------------------------------

## Overview

Experimental sections and Supporting Information list the analytical data of every compound, for example NMR shifts, IR bands, mass spectra, elemental analysis and melting points. This design adds two opt-in modules to the `compounds` LaTeX3 package that typeset this data next to the compound's number and stored properties.

1.  **`analytics`** (pdfLaTeX, XeLaTeX and LuaLaTeX) provides the environment `\begin{characterization}[<opts>]{<id>}`. The author enters the measured data once, and the module prints it either as an aligned block for a thesis or as a run-in paragraph in ACS, RSC or Wiley style. User-defined templates are also possible. The environment can read compound properties from the database, but it never changes compound numbering.
2.  **`analytics-json`** reads analytical data from JSON files under LuaLaTeX and translates it into the same LaTeX commands an author would type for `analytics`. Under LuaLaTeX it writes the translated data to one file, `<jobname>.compounds-analytics.tex`, so that a journal can compile the manuscript with pdfLaTeX and without the JSON files. On pdfLaTeX and XeLaTeX the module reads only this file.

**Background.** `compounds` numbers chemical compounds in a LaTeX document. `\cnr{<id>}` prints the number of a compound and records the occurrence. Numbers follow the order of first occurrence and are read from the `.aux` file of the previous run, so a new compound gets its number in the second run. `\cnrinit{<ids>}` assigns numbers without printing anything. An ID can name a variant, `<main>[.<sub>][+[role:]key...][@ann...]`: `cat.b+BArF4@rac` is compound `cat`, variant `b`, with the counterion `BArF4` as a slot role and the annotation `rac`. Each variant has its own number. Properties such as `formula` or `mp` come from a database that a loader module reads. `loader-bib` reads `.bib` files on all engines. `loader-toml` reads `.toml` files under LuaLaTeX and writes the entries it used to `<jobname>.compounds.bib`, which other engines read. `registry` stores the properties, `compat-babel` detects the document language, and `names`, `iupac`, `quantities` and `acronyms` are further opt-in modules. [compounds.md](./compounds.md) describes the full model.

The previous release, 0.2.0, is described in [iupac.md](./iupac.md). It added these database fields, which this design reads together with the older fields `formula`, `mw` and `cas`: `appearance`, `exact-mass`, `mp`, `bp`, their pressure and decomposition fields, and `iupac`.

## The Problem

Chemists who write a thesis and then publish parts of it in journals run into these problems:

1.  **The same data is formatted several times.** A thesis usually shows an aligned block with one line per technique, while a journal wants one dense paragraph. Journals also disagree on the order inside an NMR signal: ACS and Wiley put the multiplicity first, RSC the number of nuclei (Technical Plan §5). Authors convert this by hand, for dozens of compounds with dozens of signals each, and introduce errors.
2.  **Stored compound properties have no output.** Since 0.2.0 the database can hold appearance, exact mass, melting point and boiling point, but no command prints them. Authors still retype values that are already in the database, and the two copies can drift apart.
3.  **Spectrometer software output needs manual rework.** MestReNova reports multiplets through scripts. A LaTeX reporter script that circulates among users, and is not part of MestReNova 17.0.1, writes commands such as `\NMR{1,H}(300)[CDCl3]`, `\val{...}`, `\J{8.3; 1.5}` and `\#{1}`, which `compounds` does not define. `chemmacros` defines them, but it loads `chemnum` and cannot be used together with `compounds`, so authors define the commands themselves or edit the text by hand.
4.  **Typing errors in masses are hard to see.** The exact mass stored in the database belongs to the neutral molecule. High-resolution mass spectra report ions such as `[M+H]+` or `[M+Na]+`, whose mass is different. A tool that filled in the neutral mass as the calculated ion mass would print a wrong value, and its four decimal places would give no sign of the error.
5.  **Supporting Information contains compounds the main text never cites.** Such compounds have no number yet, so a purely read-only environment prints `??` for them. The author needs a clear message that says how to fix this.

## Goals

### `analytics`

*   **One input, several layouts:** The same environment prints as a thesis block or as an ACS, RSC or Wiley paragraph when only an option changes. For NMR the template also sets the order of the values inside each signal. Techniques print in source order. Users can define further templates.
*   **Structured NMR signals:** Each signal is entered as separate values, so that templates can arrange them and the module can report missing ones.
*   **Eight techniques:** 1D NMR, IR, MS and HRMS, elemental analysis, melting and boiling point, R<sub>f</sub>, optical rotation and UV-Vis.
*   **Short command names only on request:** `\technique` covers all techniques. Short names such as `\NMR` exist only if the author enables them, and only inside the environment. Inside the environment, `\technique`, `\peak`, `\data` and `\J` are always defined locally.
*   **The environment does not number its own compound:** It prints the existing number or `??`, and a warning says how to give the compound a number. `\cnr` in the body works as everywhere else.
*   **Acronyms keep working inside the environment.**
*   **Database properties without retyping:** The environment prints the stored properties that the author lists, so adding a property to the database that is not listed changes nothing. A listed property that the database lacks gives a warning.
*   **No neutral mass in place of an ion mass:** `exact-mass` is never used as the calculated mass of an ion.
*   **Localized output:** Labels exist in English, German and French, and other languages use English. The decimal marker follows the document language as in `quantities`. Input works when French `babel` makes `;` and `:` active.
*   **Known solvents without setup:** Ten common deuterated solvents print with subscripts without a database entry (§6). A database entry with the same ID takes precedence; its formula prints with subscripts only if `names/formula-cmd` is set.
*   **Import from `.tex` files on all three engines.**
*   **NMR data from MestReNova without retyping:** A MestReNova script that ships with the project writes `\technique` commands for NMR spectra, with couplings and assignments, as text or as a `.tex` file, for all three engines. It also writes the JSON format below.
*   **Long entries break across pages,** also in two-column documents.

### `analytics-json`

*   **One JSON format:** `analytics-json` reads a format defined and documented by this package, with a format version, so that scripts and other programs can write it. Format version 1 covers 1D NMR only, the data the MestReNova script writes. Other techniques are added in a later format version, once a program writes them.
*   **JSON is only another way to type the same data:** For the same data, JSON input and typed commands give identical output.
*   **Submission without LuaLaTeX:** After a LuaLaTeX run, the manuscript compiles on pdfLaTeX and XeLaTeX from the exported file, with identical text. The export contains only the JSON files the document reads.
*   **Clear errors:** Missing files, invalid JSON and missing or unexpected fields name the file and the position or field.
*   **Read-only Lua:** The Lua code opens files only through TeX's file search and its access checks, writes no files itself, sets no global variables and does not use `--shell-escape`. TeX writes the export file.

### Both modules

*   **One release:** Both modules and the MestReNova script ship together as release 0.3.0, so the commands and the JSON format are tested against each other before publication.
*   **No change for existing documents:** Documents that load neither module give the same output as before, and all existing test files stay unchanged.

## Non-Goals

*   **Calculating values from the formula:** No molecular weights, ion masses or elemental analysis percentages are computed. Isotope patterns, charges and solvates can make the results differ from the chemist's own software without a warning.
*   **Spectra in the compound database:** Shift lists, IR bands and ion masses do not go into `.bib` or `.toml` files. Only single values such as `mp` belong there.
*   **2D NMR (COSY, HSQC, HMBC, NOESY) and crystal structure tables:** They need a different data model and are left for later. This narrows an earlier note in [compounds.md](./compounds.md), which lists "1D/2D NMR".
*   **JSON on pdfLaTeX or XeLaTeX:** These engines read the exported `.tex` file instead.
*   **Other JSON formats:** The module does not read MestReNova's JSON formats or any other third-party format. MestReNova's formats contain raw spectrum points and no IR or elemental analysis data, and no third-party format is under this project's control.
*   **Processing spectra:** The modules do not pick peaks, analyze multiplets or draw spectra, and they do not read MestReNova or ChemDraw binary files.
*   **Free-form NMR lines:** Signals typed as running text, such as `7.42 (d, J = 8.2 Hz, 2H)`, are not parsed or reordered.
*   **Checking the chemistry:** The modules do not check whether the number of protons, the shifts or the masses fit the compound.

## Open Questions

None.

## Critical User Journeys (CUJs)

### CUJ 1: From Thesis Block to Journal Paragraph

*   **Given:** A thesis with `analytics`, `names` and `loader-bib`. The compound `ketone` has a number, and its database entry contains `formula` and `mp`. Its `characterization` environment contains a `\data` line, a <sup>1</sup>H NMR spectrum with eight `\peak` signals, written without blank lines between the techniques, a <sup>13</sup>C spectrum with one C–F coupling, IR bands and one HRMS ion.
*   **When:** The author changes `analytics/template` from `thesis` to `rsc` in the preamble and compiles on any of the three engines.
*   **Then:** The aligned block becomes one paragraph. Every <sup>1</sup>H signal changes from `7.42 (d, J = 8.2 Hz, 2H, Ar-H)` to `7.42 (2 H, d, J 8.2, Ar-H)`. The techniques stay in the order of the source. No compound number changes.

### CUJ 2: Supporting Information with an Uncited Compound

*   **Given:** A Supporting Information document in which `intermediate` appears only in its `characterization` environment.
*   **When:** The author compiles.
*   **Then:** The block prints `??` as the number. A warning at the end of the run says that `intermediate` has no number and names two fixes. The author sets `heading = none`, writes a heading with `\cnr{intermediate}` above the block and compiles twice. The number appears, follows the document order, and the compound gets an entry in `\printcompoundsoverview` and a link target. The warning is gone.

### CUJ 3: From MestReNova to a pdfLaTeX Submission

*   **Given:** MestReNova with the project's script installed, an assigned <sup>1</sup>H spectrum, and a LuaLaTeX manuscript with `analytics-json` and `loader-bib`.
*   **When:** The author exports `ketone.json`, writes `\inputcharacterization{ketone.json}` in the environment, compiles with LuaLaTeX, and sends the `.tex` source with `<jobname>.compounds-analytics.tex`, but without the JSON file, to a journal that uses pdfLaTeX.
*   **Then:** The journal's run prints the same text without changes to the source. An author who pastes the script's text output instead gets the same text without LuaLaTeX.

### CUJ 4: Broken or Incomplete Data

*   **Given:** A JSON file with a missing comma and, separately, a typed <sup>1</sup>H signal without a proton count.
*   **When:** The author compiles.
*   **Then:** The JSON error names the file, line and column, and nothing from that file is printed. The signal prints without the count, and a warning names the compound, the shift and the missing value.

## Technical Plan (Architecture)

### 1. Components

In the upper part, arrows show the flow of data. In the lower part, an arrow from A to B means that A loads B.

```text
 MestReNova script (.qs)                 other programs (ELN, scripts)
   |  text output      |  JSON output         |
   |                   v                      v
   |             +-----------------------------------+
   |             | compounds-analytics-json.lua      |  LuaLaTeX only
   |             | JSON decoder, checks, translation |
   |             +-----------------+-----------------+
   |                               | string of analytics commands
   |                               v
   |             +-----------------------------------+     LuaLaTeX   
   |             | analytics-json                    |---------------------+
   |             | \inputcharacterization            |                     v
   |             +-----------------+-----------------+   <jobname>.compounds-analytics.tex
   |                               |        ^                              |
   v                               v        +------ pdfLaTeX, XeLaTeX -----+
 +-------------------------------------------------+
 | analytics                                       |
 | characterization, \technique, \peak, \J, \data  |
 | templates, technique definitions, solvent table |
 +----+-----------------+----------------+---------+
      |                 |                |
      v                 v                v
 +----------+   +---------------+  +----------------+
 | registry |   | compat-babel  |  | compat-siunitx |<--- quantities
 +----------+   +---------------+  +----------------+
```

*   `analytics` loads `registry`, `compat-babel` and the new internal file `compat-siunitx`. It does not need `names`, `iupac` or a database loader. Without a loader, `\data` reports missing properties.
*   `compat-siunitx` holds the siunitx version check, the shared percent units and the decimal marker setting, which are in `quantities` today. `quantities` keeps its behavior and loads the new file.
*   `analytics-json` loads `analytics`. The Lua file is only read under LuaLaTeX.

### 2. The Environment

```latex
\begin{characterization}[<options>]{<id>}
  \data{formula, mw, mp=142--144}
  \technique[nucleus=1H, freq=400, solvent=CDCl3]{nmr}{
    \peak[m=d, J=8.2, int=2, assign=Ar-H]{7.42}
    \peak[m=m, int=4]{7.31--7.20}
  }
  \technique{ir}{1715 (s), 1602}
  \technique{hrms}{method=ESI, ion={[M+H]+}, calcd=289.0597, found=289.0601}
\end{characterization}
```

*   **Processing:** The body is typeset as TeX reads it. Techniques print where they stand, and free text is allowed between them. The body is not collected into an argument, so `\input{ketone.tex}` works inside it. This is the whole import mechanism for `.tex` files.
*   **Options** use their own key path, `compounds/analytics-call`: `template`, `heading`, `lang` and `siunitx`. Slot roles and annotations are part of the ID, as in `\begin{characterization}{cat.b+BArF4@rac}`; the environment has no options for them.
*   **Heading:** `heading = number | none` (default `number`) controls whether the block starts with the compound number. Authors who write their own heading use `none`.
*   **Read-only heading:** With `heading = number`, the environment prints `heading-format` with `\cnr[ref-only]{<id>}` as `{number}`. `ref-only` stops the occurrence from being recorded, as in headings, so the environment never assigns or changes a number. The link and the check for undeclared IDs work as for `\cnr`. The global counter `\g__compounds_norecord_depth_int` is not used, because it would also stop `acronyms-acro` from recording `\ac` in the body.
*   **No number:** If the previous run assigned no number to the compound, the core prints `format/placeholder` (`??`). The environment remembers its reference. At `enddocument/afteraux`, the core knows all numbers assigned in the current run. The warning `analytics-no-number` is issued there for every remembered reference that still has none, so a `\cnr` added in the same run causes no false warning. Numbers belong to a compound with its slot roles and annotations, so the warning shows the complete ID. With `heading = none` nothing is remembered. The warning names two fixes, in this order: first, `heading = none` with `\cnr{<id>}` in the author's own heading, which numbers the compound in document order and gives it an overview entry and a link target; second, `\cnrinit{<id>}` in the body directly before the environment, which numbers it in place but gives no link target and an overview entry only with `include-unprinted`. The warning does not suggest the preamble: a preamble `\cnrinit` gives the compound the first number and shifts every compound numbered in the body.
*   **Empty ID:** `{}` is allowed for data without a database entry. No number is printed, and `\data` accepts only properties with a value.
*   **Local commands:** `\technique`, `\peak`, `\data` and the enabled shortcuts are defined at the start of the environment and end with it. `\J` is defined only while a `J` value is processed. Definitions from `chemmacros` or the author are unchanged outside.

### 3. Techniques

`\technique[<options>]{<name>}{<data>}` looks up `<name>` in a table of definitions. Each definition has a label per language, a set of option keys and a formatter for `<data>`.

| Name | Shortcut | Options | Data |
| :--- | :--- | :--- | :--- |
| `nmr` | `\NMR` | `nucleus`, `freq`, `solvent`, `temperature`, `reference`, `decoupled` | `\peak` commands only |
| `ir` | `\IR` | `method` | list of wavenumbers, each with an optional remark: `1715 (s), 1602` |
| `ms` | `\MS` | `method` | list of *m/z* values, each with an optional remark: `156 (100), 141 (35)` |
| `hrms` | `\HRMS` | | keys `method`, `ion`, `formula`, `calcd`, `found` |
| `ea` | `\EA` | | keys `formula`, `calcd`, `found`: `calcd={C=65.2, H=4.3}` |
| `mp`, `bp` | `\MP`, `\BP` | `dec`, `pressure`; `from` for `mp` only | value, range or bound: `142--144`, `> 300` |
| `rf` | `\Rf` | `eluent` | number |
| `rotation` | `\OptRot` | `temperature`, `wavelength`, `conc`, `solvent` | number with sign |
| `uvvis` | `\UV` | `solvent` | list of wavelengths, each with an optional ε: `254 (12000), 310` |

*   **Remarks** follow a value in parentheses. A comma inside the parentheses does not split the list, so `183 (M+, 41)` is one entry; braces (`1715 ({s, br})`) also work. Text after the parentheses is kept as given: `1790 (s) (C=O)`, `171 (100) [M+H]+`. An entry with a `(` but no `)` prints as given.
*   **Shortcuts:** `\cmpdsetup{analytics/shortcuts={nmr, hrms}}` enables `\NMR[<options>]{<data>}` and `\HRMS[<options>]{<data>}` inside the environment. The list is empty by default.
*   **NMR:** `nucleus` is required. Without it the spectrum is not printed, and the error `analytics-missing-nucleus` names the compound. Missing `freq`, `solvent`, `temperature` and `reference` give no warning. `reference` is the reference standard, printed as given (`reference=TMS`, `reference=Me\textsubscript{4}Si`). `decoupled=true` (or `decoupled` alone) adds {<sup>1</sup>H} to the label, as in <sup>13</sup>C{<sup>1</sup>H} NMR, and `decoupled=false` leaves it out; without the option, the template's `decoupled` list decides (§5).
*   **User techniques:** `\DeclareCompoundTechnique{<name>}{<keys>}` (preamble only) adds a technique with `label`, `label-<lang>`, `shortcut` and `format`. `format` is a command that receives the options as an unprocessed list and the data. Redefining a built-in technique is an error.
*   **HRMS:** `calcd` has no default. If it is missing, a warning names the ion. The stored `exact-mass` is never used here.
*   **mp:** `from` is the recrystallization solvent. It prints in the parentheses after the value, as "from EtOH" (German "aus", French "dans"); a solvent name goes through the solvent lookup of §6. `\data{mp}` has no `from`.

**Output.** The table shows the `thesis` template. IR, MS, HRMS, elemental analysis, melting and boiling point, optical rotation and UV-Vis follow the style keys of the template (§5); R<sub>f</sub> prints the same in all templates. In block layout the part before the colon or equals sign goes into the label column. In run-in layout it is printed as shown and followed by `technique-end`. The ten entries of the table above cover the eight techniques of the Goals, because melting and boiling point, and MS and HRMS, are separate entries.

| Input | Output (English) |
| :--- | :--- |
| `\technique[method=ATR]{ir}{1715 (s), 1602}` | IR (ATR): ν̃ = 1715 (s), 1602 cm<sup>−1</sup> |
| `\technique[method=EI]{ms}{156 (100), 141 (35)}` | MS (EI): *m*/*z* = 156 (100), 141 (35) |
| `\technique{hrms}{method=ESI, ion={[M+H]+}, formula=C17H13O4, calcd=289.0597, found=289.0601}` | HRMS (ESI): *m*/*z* [M+H]<sup>+</sup> calcd for C<sub>17</sub>H<sub>13</sub>O<sub>4</sub> 289.0597, found 289.0601 |
| `\technique{ea}{formula=C17H12O4, calcd={C=72.85, H=4.32}, found={C=72.61, H=4.40}}` | Anal.: calcd for C<sub>17</sub>H<sub>12</sub>O<sub>4</sub>: C 72.85, H 4.32; found: C 72.61, H 4.40 |
| `\technique[dec]{mp}{142--144}` | mp: 142–144 °C (dec.) |
| `\technique[from=EtOH]{mp}{75}` | mp: 75 °C (from EtOH) |
| `\technique[pressure=12 mbar]{bp}{85}` | bp: 85 °C (12 mbar) |
| `\technique{mp}{> 300}` | mp: > 300 °C |
| `\technique[eluent={hexane/EtOAc 4:1}]{rf}{0.35}` | *R*<sub>f</sub> = 0.35 (hexane/EtOAc 4:1) |
| `\technique[temperature=20, wavelength=D, conc=1.00, solvent=MeOH]{rotation}{12.3}` | [α]<sub>D</sub><sup>20</sup> = +12.3 (*c* 1.00, MeOH) |
| `\technique[solvent=MeCN]{uvvis}{254 (12000), 310}` | UV-Vis (MeCN): λ<sub>max</sub> (ε) = 254 (12 000), 310 nm |

*   Options in parentheses after the label (`method`, `solvent` for UV-Vis) are left out with their parentheses if they are not given. "(ε)" appears only if at least one band has a value for ε.
*   Remarks after a value print in parentheses as given.
*   An ion prints as given, except that a final `+` or `-`, optionally with a number before it (`2+`), is set as a superscript.
*   Formulas follow the rule in §6. The example assumes `names/formula-cmd = \ch`.
*   Elements of `ea` print in the order of the input.

| Technique | English | German | French |
| :--- | :--- | :--- | :--- |
| `nmr` | <sup>1</sup>H NMR | <sup>1</sup>H-NMR | RMN <sup>1</sup>H |
| `ir`, `ms`, `hrms` | IR, MS, HRMS | IR, MS, HRMS | IR, SM, SMHR |
| `ea` | Anal.; calcd for; found | Elementaranalyse; ber. für; gef. | Anal. élém.; calc. pour; trouvé |
| `mp`, `bp`, `dec` | mp, bp, dec. | Schmp., Sdp., Zers. | F, Éb, déc. |
| `rf`, `rotation` | *R*<sub>f</sub>, [α] | *R*<sub>f</sub>, [α] | *R*<sub>f</sub>, [α] |
| `uvvis` | UV-Vis | UV/Vis | UV-Vis |
| `hrms`, `ea` (`acs`) | Calcd for; Calcd; Found | Ber. für; Ber.; Gef. | Calc. pour; Calc.; Trouvé |
| `ea` (`rsc`) | Found; Calc.; requires | Gef.; Ber.; erfordert | Trouvé; Calc.; requiert |
| `ea` (`wiley`) | Elemental analysis | Elementaranalyse | Analyse élémentaire |
| `uvvis` (`wiley`) | UV/Vis | UV/Vis | UV/Vis |
| joiners `and`, `from` | and; from | und; aus | et; dans |

### 4. NMR Signals

`\peak[<keys>]{<shift>}` stores one signal. The end of the `nmr` data prints all stored signals through the active template.

| Key | Meaning | Reported if missing |
| :--- | :--- | :--- |
| *(argument)* | shift `7.42` or range `7.31--7.20` | always |
| `m` | multiplicity as printed: `d`, `dd`, `br s` | for <sup>1</sup>H |
| `J` | coupling constants in Hz | if `m` is a combination of the letters `d`, `t`, `q` |
| `int` | number of nuclei | for <sup>1</sup>H |
| `assign` | assignment, any LaTeX text | no |
| `note` | free text at the end of the signal | no |

*   **Couplings to named nuclei:** `J={8.2, \J[2;C,F]{14.2}}` prints the second value as <sup>2</sup>*J*<sub>C,F</sub> = 14.2 Hz. The number of bonds can be empty (`[;C,F]`), and nuclei can have a mass number (`[1;13C,19F]`).
*   **Braces around `J`:** A single coupling to named nuclei can be written without braces, `J=\J[2;C,F]{14.2}`: before the options of `\peak` are split, the module braces the bracket of every `\J` that is not inside braces. A list of several values needs braces, as every key-value list does: `J={8.2, \J[2;C,F]{14.2}}`.
*   **Splitting the list:** The `J` list is split at commas. Parts are joined again while a `[` has no matching `]`, so the comma in `[2;C,F]` does not split. The bracket content is converted to a string before it is split at `;`. This works when French `babel` makes `;` active. A prototype confirmed it on all three engines.
*   **Decimal commas:** Every comma-separated list of the module (`J` and the data of `ir`, `ms` and `uvvis`) is split at commas. A value with a decimal comma is braced: `J={{8,2}, {1,5}}`. siunitx prints the decimal marker of the document language in either case.
*   **Empty values** count as missing, so generated input may contain `int={}`.
*   **Missing values** give one warning per signal. `analytics/check = false` turns these warnings off.
*   **Processing:** The data of `nmr` is read one `\peak` after the other. The module skips spaces and blank lines and checks whether the next token is `\peak`. If so, it stores the signal and continues. At the end of the data it prints all stored signals with the separators of the template. Any other token is an error that shows the text found, and the rest of this spectrum is skipped. Commands that expand to `\peak` and `\input` are therefore not allowed inside the data of `nmr`. A whole `\technique` can be in a separate file.

### 5. Templates

A template is a set of keys. `\DeclareCompoundCharacterizationTemplate{<name>}{<keys>}` creates one, and `inherit = <name>` starts from an existing one. Built-in templates use the same mechanism.

| Key | Meaning |
| :--- | :--- |
| `layout` | `block` or `run-in` |
| `label-width`, `label-format` | width and font of the label column (block layout) |
| `heading-format` | the compound number, with the placeholder `{number}` |
| `technique-end` | text after each technique and after `\data` |
| `nmr-header` | start of an NMR spectrum, with the placeholders `{label}`, `{conditions}` and `{element}` |
| `header-sep` | text between `nmr-header` and the first signal |
| `conditions` | order of the conditions: list of `freq`, `solvent`, `temperature`, `reference`, `ppm` |
| `temperature-unit` | `K` or `C`: the unit of the NMR temperature |
| `conditions-sep` | text between two conditions |
| `decoupled` | nuclei whose label shows {<sup>1</sup>H}, such as `13C` |
| `peak-order` | list of `m`, `J`, `int`, `assign` |
| `peak-sep` | text between two signals |
| `last-peak-sep` | text before the last signal, with the placeholder `{and}` for the localized word (and, und, et); `peak-sep` if the template and the templates it inherits from do not set it |
| `value-sep` | text between two values inside a signal |
| `assign-sep` | text before the assignment; `value-sep` if not set |
| `j-format` | one group of couplings, with the placeholders `{symbol}`, `{values}` and `{unit}` |
| `int-format` | number of nuclei, with the placeholders `{n}` and `{element}` |
| `hrms-style` | `default`, `acs` or `wiley`: the arrangement of HRMS |
| `ea-style`, `rotation-style` | `default`, `acs`, `wiley` or `rsc`: the arrangement of elemental analysis and optical rotation |
| `ir-style`, `ms-style`, `uvvis-style` | `default`, `wiley` or `rsc`: the arrangement of IR, MS and UV-Vis |
| `mp-style` | `default` or `rsc`: the arrangement of melting and boiling point |

*   `{label}`: the localized label of the spectrum, such as <sup>1</sup>H NMR.
*   `{conditions}`: frequency (MHz), solvent, temperature and reference standard, as far as they are given, in the order of `conditions` and separated by `conditions-sep`. A template whose own `conditions` list lacks `reference` does not print it. `ppm` in `conditions` prints "ppm", but only if another condition is given. If none is given, `{conditions}` is left out together with the parentheses directly around it.
*   **Temperature:** The option is in kelvin. With `temperature-unit = C` a plain decimal such as `298` or `298.2` (or `298,2`) is converted to degrees Celsius, T − 273.15, and rounded to as many decimals as the input has, with ties away from zero: 298 gives 25 °C, 298.2 gives 25.1 °C, 298.15 gives 25.00 °C, 273 gives 0 °C. Other input, such as `298(1)`, prints in kelvin. siunitx itself does not convert units.
*   `{element}`: the element symbol of the nucleus without mass number, such as H.
*   `{symbol}`: *J* for the group of plain couplings. Each coupling to named nuclei forms its own group with the symbol <sup>n</sup>*J*<sub>X,Y</sub>.
*   `{values}`: the values of a group, separated by commas. `{unit}`: the unit Hz, formatted by siunitx (§7). `{n}`: the number of nuclei.
*   A signal prints as the shift, followed by its values in parentheses. If it has no values, the parentheses are left out.

| Key | `thesis` | `acs` | `wiley` | `rsc` |
| :--- | :--- | :--- | :--- | :--- |
| `layout` | `block` | `run-in` | `run-in` | `run-in` |
| `label-width` | `7em` | | | |
| `label-format` | `\normalfont` | `\normalfont` | `\normalfont` | `\normalfont` |
| `heading-format` | `\textbf{{number}}\par` | `\textbf{{number}}:~` | `\textbf{{number}}:~` | `\textbf{{number}}:~` |
| `technique-end` | empty | `.` | `.` | `.` |
| `nmr-header` | `({conditions}) $\delta$` | `{label} ({conditions}): $\delta$` | `{label} ({conditions}): $\delta$=` | `$\delta$\textsubscript{{element}}({conditions})` |
| `header-sep` | a space | a space | empty | a space |
| `conditions` | `freq, solvent, temperature, reference` | `solvent, freq, temperature, reference` | `freq, solvent, temperature, reference, ppm` | `freq, solvent, temperature, reference` |
| `temperature-unit` | `K` | `K` | `C` | `K` |
| `conditions-sep` | `,~` | `,~` | `,~` | `;~` |
| `decoupled` | empty | `13C` | empty | empty |
| `peak-order` | `m, J, int, assign` | `m, int, J, assign` | `m, J, int, assign` | `int, m, J, assign` |
| `peak-sep`, `value-sep` | `,~` | `,~` | `,~` | `,~` |
| `last-peak-sep` | not set | not set | not set | `~{and}~` |
| `assign-sep` | `,~` | `,~` | `;~` | `,~` |
| `j-format` | `{symbol} = {values}\,{unit}` | `{symbol} = {values}\,{unit}` | `{symbol}={values}\,{unit}` | `{symbol} {values}` |
| `int-format` | `{n}{element}` | `{n}{element}` | `{n}{element}` | `{n}~{element}` |
| `hrms-style` | `default` | `acs` | `wiley` | `default` |
| `ea-style`, `rotation-style` | `default` | `acs` | `wiley` | `rsc` |
| `ir-style`, `ms-style`, `uvvis-style` | `default` | `default` | `wiley` | `rsc` |
| `mp-style` | `default` | `default` | `default` | `rsc` |

The three run-in templates start from an internal template `@run-in` with `layout`, `heading-format` and `technique-end`, so a change to one of them does not reach the others.

In block layout the label column holds `{label}` for NMR and the label of the table in §3 for the other techniques. In run-in layout the NMR label comes only from `nmr-header`, so `rsc` prints δ<sub>H</sub> instead of a label.

| Template | <sup>1</sup>H NMR output |
| :--- | :--- |
| `thesis` | label column: <sup>1</sup>H NMR; text: (400 MHz, CDCl<sub>3</sub>) δ 7.42 (d, *J* = 8.2 Hz, 2H, Ar-H) |
| `acs` | <sup>1</sup>H NMR (CDCl<sub>3</sub>, 400 MHz): δ 7.42 (d, 2H, *J* = 8.2 Hz, Ar-H) |
| `wiley` | <sup>1</sup>H NMR (400 MHz, CDCl<sub>3</sub>, 25 °C, TMS, ppm): δ=7.42 (d, *J*=8.2 Hz, 2H; Ar-H), 7.31–7.20 (m, 4H) |
| `rsc` | δ<sub>H</sub>(400 MHz; CDCl<sub>3</sub>; Me<sub>4</sub>Si) 7.42 (2 H, d, *J* 8.2, Ar-H) and 7.31–7.20 (4 H, m) |
| `acs`, <sup>13</sup>C | <sup>13</sup>C{<sup>1</sup>H} NMR (CDCl<sub>3</sub>, 101 MHz): δ 162.3 (d, <sup>1</sup>*J*<sub>C,F</sub> = 248.1 Hz), 128.4 |

| Technique | `default` style | `acs` style | `wiley` style | `rsc` style |
| :--- | :--- | :--- | :--- | :--- |
| HRMS | HRMS (ESI): *m*/*z* [M+H]<sup>+</sup> calcd for F 289.0597, found 289.0601 | HRMS (ESI) *m*/*z*: [M+H]<sup>+</sup> Calcd for F 289.0597; Found 289.0601 | HRMS (ESI) *m*/*z* calcd for F: 289.0597 [M+H]<sup>+</sup>; found: 289.0601 | |
| EA | Anal.: calcd for F: C 72.85, H 4.32; found: C 72.61, H 4.40 | Anal. Calcd for F: C, 72.85; H, 4.32. Found: C, 72.61; H, 4.40 | Elemental analysis calcd for F: C 72.85, H 4.32, found: C 72.61, H 4.40 | (Found: C, 72.61; H, 4.40. F requires C, 72.85; H, 4.32%) |
| Rotation | [α]<sub>D</sub><sup>20</sup> = +12.3 (*c* 1.00, MeOH) | [α]<sub>D</sub><sup>20</sup> +12.3 (*c* 1.00, MeOH) | [α]<sub>D</sub><sup>20</sup>=+12.3 (*c*=1.00 in MeOH) | [α]<sub>D</sub><sup>20</sup> +12.3 (*c* 1.00 in MeOH) |
| IR | IR (KBr): ν̃ = 1780 (vs), 1790 (s) (C=O) cm<sup>−1</sup> | | IR (KBr, cm<sup>−1</sup>): ν̃=1780 (vs), 1790 (s) (C=O) | ν<sub>max</sub>(KBr)/cm<sup>−1</sup> 3460, 3330 (NH) |
| MS | MS (EI): *m*/*z* = 183 (M+, 41), 168 (38) | | MS (EI, 70 eV) *m*/*z* (%): 173 (32), 171 (100) [M+H]+ | MS (EI) *m*/*z* 183 (M+, 41%), 168 (38) |
| UV-Vis | UV-Vis (EtOH): λ<sub>max</sub> (ε) = 228 (40 900), 262 nm | | UV/Vis (EtOH, nm (mol<sup>−1</sup> dm<sup>3</sup> cm<sup>−1</sup>)): λ<sub>max</sub> (ε)=228 (40 900), 262 | λ<sub>max</sub>(EtOH)/nm 228 (ε/dm<sup>3</sup> mol<sup>−1</sup> cm<sup>−1</sup> 40 900) and 262 |
| mp | mp: 75 °C (from EtOH) | | | mp 75 °C (from EtOH) |

An empty cell means the template uses the `default` style there. F stands for the formula.

*   **EA, `rsc`:** Without a formula the calculated part reads "Calc.: C, 72.85; H, 4.32%". In run-in layout there is no label; in block layout the label column shows "Anal.".
*   **Intensity and ε:** a remark counts as an intensity (MS) or an ε (UV-Vis) if its part after the last comma is a number: `41` and `M+, 41` do, `CO2`, `C7H7` and `sh` do not. A remark with an ion and an intensity is written `183 (M+, 41)`.
*   **MS:** `wiley` prints "(%)" and `rsc` prints "%" only if a remark is an intensity; `rsc` puts the "%" after the first intensity.
*   **UV-Vis:** in `wiley` and `rsc` the ε unit (`wiley`: in the label; `rsc`: before the first ε) and "(ε)" print only if a band has an ε. The `default` style prints "(ε)" if a band has any remark.
*   **Parentheses** inside a remark are kept: `1738 (C=O (ester))`, `57 (C(CH3)3)`. `rsc` puts "and" before the last band, as the RSC example does; IR and MS keep commas, as their examples do.
*   **Units** in labels are formatted by siunitx with the options of §7, so `per-mode` changes them.

Parts that are not given are left out with their punctuation. In the `wiley` style the ion follows the calculated mass, as in the guideline, or follows *m*/*z* if there is no calculated mass.

**Sources.** `acs` follows the JOC and Organic Letters author guidelines (updated December 18, 2026), which follow the ACS Guide to Scholarly Communication. `wiley` follows section B2 of the Angewandte Chemie author guidelines, supplied by the author because the Wiley pages refuse automated reading. `rsc` follows the RSC experimental reporting page as far as it could be read through search excerpts, because the page refuses automated reading: the order inside a signal and the semicolons between conditions. The RSC styles follow the RSC guide to the presentation of experimental data, supplied by the author: signals in the order integration, multiplicity, *J*, assignment, "and" before the last signal, δ<sub>H</sub> directly followed by the conditions, and the forms of mp, rotation, EA, IR, MS and UV-Vis. These differences remain and are listed in the manual:

*   An ion prints as typed, so ACS's spaced form [M + Na]<sup>+</sup> must be typed with spaces.
*   In MS remarks an ion prints as typed, without the superscript that HRMS sets: type `[M+H]\textsuperscript{+}`.
*   RSC gives *J* without unit and states the unit once in the Experimental section; the module does not write that sentence.
*   RSC's "3460 and 3330 (NH)" groups bands with one assignment. The module does not group bands, so the "and" is typed: `3460 and 3330 (NH)` is not a number and prints as given.
*   No template has an HRMS style for RSC, and `acs` has no IR, MS and UV-Vis styles; they use `default`.
*   Wiley's "mp: 90.2–91.2°C" has no space before °C; siunitx sets a thin space.
*   Yield, refractive index and mixed melting point of the RSC guide are not techniques of the module.

*   **Missing values** and their separators are left out, because `peak-order` is a list and `{conditions}` collects only the conditions that are given.
*   **Block layout:** Each technique is a paragraph with a fixed left indent and the label in the margin created by it. Labels wider than the column push the text to the right. The block uses neither `list` nor `description`: a LaTeX list raises an error when free text comes before its first `\item`, and source order allows such text. In a prototype, 60 blocks broke across pages in two-column mode without errors on all three engines.
*   **Run-in layout:** The techniques form one paragraph as long as the source has no blank line between them. A blank line ends the paragraph, as everywhere in LaTeX. Each technique is followed by `technique-end`, and free text prints where it stands.
*   **Labels** exist in English, German and French. Other languages use English. `lang` on the environment or `analytics/lang` overrides the document language. The language applies to the module's own output: labels, decimal markers, `appearance` and `iupac`. `\cnr`, `\cname` and `\ac` typed in the body keep the document language.

### 6. Database Properties and Solvents

*   `\data{formula, mw, mp}` prints the listed properties in this order, with localized labels. Allowed names are `appearance`, `formula`, `mw`, `exact-mass`, `mp`, `bp`, `cas` and `iupac`. `appearance` and `iupac` follow the language rules of `compat-babel`.
*   `\data{mp=142--144}` prints the given value instead of the stored one. The stored `mp-dec` and `mp-pressure` are then ignored, because they belong to the stored value. A replaced value that needs them is written with `\technique[dec, pressure=...]{mp}{...}`. The same applies to `bp`.
*   Because the source order is kept, a property printed by `\data` and by a technique prints twice.
*   `mp` and `bp` use the same formatter as the techniques, with the stored `mp-dec`, `mp-pressure` and so on.
*   All formulas (`\data{formula}`, database solvents, `hrms`, `ea`) use `names/formula-cmd` if the module `names` is loaded and the key is set. Otherwise they print as given.
*   **Solvents** (`solvent`): If the value is a valid compound ID in the database, print its `formula`, else its `acronym`, else its name, and mark it as used, so that `loader-toml` also writes it to `<jobname>.compounds.bib`. It gets no number. Otherwise look in the built-in table of deuterated solvents. Otherwise print the text as given. A database entry therefore takes precedence over the built-in table: an entry `CDCl3` without `names/formula-cmd` prints its `formula` as given, without subscripts, and the manual says so.

| Solvent | Print form | Solvent | Print form |
| :--- | :--- | :--- | :--- |
| `CDCl3` | CDCl<sub>3</sub> | `THF-d8` | THF-*d*<sub>8</sub> |
| `DMSO-d6` | DMSO-*d*<sub>6</sub> | `acetone-d6` | acetone-*d*<sub>6</sub> |
| `C6D6` | C<sub>6</sub>D<sub>6</sub> | `toluene-d8` | toluene-*d*<sub>8</sub> |
| `CD2Cl2` | CD<sub>2</sub>Cl<sub>2</sub> | `CD3CN` | CD<sub>3</sub>CN |
| `MeOD` | CD<sub>3</sub>OD | `D2O` | D<sub>2</sub>O |

*   `\data` prints each property on its own line with its label in block layout. In run-in layout it prints `<label>: <value>` items separated by semicolons, followed by `technique-end`; `appearance` prints without a label. Labels (English, German, French): Appearance/Aussehen/Aspect, Formula/Summenformel/Formule, *M*, Exact mass/Exakte Masse/Masse exacte, CAS, IUPAC name/IUPAC-Name/Nom IUPAC. `mw` prints as *M* = 280.28 g mol<sup>−1</sup>; `mp` and `bp` print as the techniques do.

### 7. Numbers and Units

siunitx formats and prints all numbers, so its options for numbers and the localized decimal marker apply. Trailing zeros are kept.

**Number forms:** A value is a number, a range `<number>--<number>`, or a bound `>` or `<` followed by a number, with optional spaces. Ranges print with an en dash. Any other text, such as a stored `mp` of `ca. 142`, prints as given, without siunitx and without unit.

| Quantity | Unit |
| :--- | :--- |
| `freq` | MHz |
| `J` | Hz |
| `temperature` | K for `nmr` (printed in °C with `temperature-unit = C`), °C for `rotation` |
| `ir` data | cm<sup>−1</sup> |
| `mp`, `bp` data | °C |
| `uvvis` data | nm |
| `conc` | none; the value is in g per 100 mL |
| `pressure` | part of the value, printed as given: `12 mbar` |
| `rotation` value, ε, `ea` values, `exact-mass` | none |
| `mw` | g mol<sup>−1</sup> |

The units are fixed, except the NMR temperature, which `temperature-unit` switches between K and °C.

Printing a number with its unit through the siunitx quantity function is slow, and most of the time goes into processing the unit. The module therefore formats the unit of `J` once at the start of each NMR spectrum and inserts it at the placeholder `{unit}` of `j-format`. The measurements are in Non-Functional Requirements.

Only `J` uses this fast path, because it is the only value with a unit inside a signal. For `J` the space between number and unit is the one written in `j-format` (a thin space, `\,`, in the built-in templates), and unit options take effect only if they are set before the spectrum: in the document, in `analytics/siunitx` or in the `siunitx` option of the environment. IR and UV-Vis data are lists of numbers with one unit at the end (or in the label): the numbers go through siunitx's number function, and the unit follows after a thin space `\,` through `\siunitx_print_unit:n`, so `quantity-product` does not apply to them. All other values use the siunitx quantity function, so `quantity-product` applies to them, including the shared percent units.

### 8. JSON Import and Export

**Command:** `\inputcharacterization{<file>}` works only inside the environment. It prints the techniques of the file in file order.

**Format, version 1:**

```json
{
  "compounds-analytics": 1,
  "compound": "ketone",
  "techniques": [
    { "technique": "nmr", "nucleus": "1H", "freq": "400", "solvent": "CDCl3",
      "peaks": [
        { "shift": "7.42", "m": "d", "J": ["8.20"], "int": "2", "assign": "Ar-H" },
        { "shift": ["7.31", "7.20"], "m": "m", "int": "4" }
      ] },
    { "technique": "nmr", "nucleus": "13C", "freq": "101", "solvent": "CDCl3",
      "peaks": [
        { "shift": "162.3", "m": "d", "J": [ { "value": "248.1", "bonds": "1", "nuclei": ["C", "F"] } ] }
      ] }
  ]
}
```

*   `compound` is optional. If it differs from the ID of the environment, a warning names both. The frozen file keeps it, so the warning also appears on pdfLaTeX and XeLaTeX.
*   `technique` must be `nmr` in version 1. Other techniques, including user-defined ones, unknown fields and a higher format version are errors.
*   Strings are LaTeX text, as if typed in the source. A string with unbalanced braces or an unescaped `%` is an error.
*   The translation writes every text value in braces and numbers without braces: `solvent={CDCl3}`. A remark is written in braces: `note={br}`. The decoder keeps the order of object members.

**Fields:** *Number* means a JSON string that contains a number, such as `"8.20"`. A bare JSON number is an error, because many programs drop trailing zeros when they write numbers. *Range* means a number or a list of two numbers. Required fields are marked with an asterisk.

| Technique | Field | Type |
| :--- | :--- | :--- |
| all | `technique`* | text |
| `nmr` | `nucleus`*, `solvent` | text |
| | `freq`, `temperature` | number |
| | `reference` | text |
| | `decoupled` | `true` or `false` (JSON literal) |
| | `peaks`* | list of signals |
| signal | `shift`* | range |
| | `m`, `assign`, `note` | text |
| | `int` | number |
| | `J` | list of numbers or of couplings |
| coupling | `value`* | number |
| | `bonds` | number |
| | `nuclei` | list of two texts |

Missing signal values cause the same warnings as typed input. Fields marked as required are errors in JSON, while the same values missing in typed input give warnings.

**Decoder:** The Lua file contains its own JSON decoder, like the existing TOML reader, because the JSON library of TeX Live (`lualibs`) returns nothing for invalid input and gives no position. The project's decoder reports line and column.

**One path for all engines:**

1.  Lua checks the file and translates it into a string of `analytics` commands.
2.  TeX stores the string under the file name given in the source.
3.  TeX reads the string with the normal character meanings of the document and typesets it.
4.  Under LuaLaTeX, TeX writes each string that was read in this run to the frozen file at the end of the document, with the file name and the MD5 checksum of the JSON file. If an import failed in this run, the frozen file is not rewritten, and `analytics-json-export-skipped` says so.

**Frozen file** (excerpt: the first <sup>1</sup>H signal of the example):

```latex
%% compounds-analytics-frozen 1
%% file ketone.json md5 5F2B...
%% compound ketone
%% technique nmr
\technique[nucleus={1H}, freq=400, solvent={CDCl3}]{nmr}{\peak[m={d}, J={8.20}, int=2, assign={Ar-H}]{7.42}}
%% end
```

| Engine | JSON file exists | JSON file is missing |
| :--- | :--- | :--- |
| LuaLaTeX | read the JSON file | error |
| pdfLaTeX, XeLaTeX | use the frozen data; warning if the checksum differs; error if there is none | use the frozen data; error if there is none |

*   Only LuaLaTeX writes the frozen file, so a submitted source never overwrites its own data on the journal's engine.
*   The source needs no change between engines. This differs from `loader-toml`, which stops on pdfLaTeX and XeLaTeX and asks the author to read `<jobname>.compounds.bib` with `loader-bib` instead.
*   `analytics-json/frozen-file` names the frozen file for reading and writing, for example if the journal renames the main file.

### 9. MestReNova Script

`compounds-mnova.qs` is new code, not a modified reporter. It uses only calls that the reporters bundled with MestReNova 17.0.1 also use (`MultipletReporter.qs` in MestReNova's `scripts` folder). Older versions are not supported. It has two parts.

*   **Reading part** (needs MestReNova). It returns a plain object and formats no text.
    *   Spectrum: `new NMRSpectrum(mainWindow.activeDocument.getActiveItem("NMR Spectrum"))`; nucleus `spectrum.nucleus(false)`, such as `1H`; frequency `Math.round(spectrum.frequency())`; solvent `spectrum.solventName(false)`.
    *   Signals: `new Multiplets(spectrum.multiplets())`, sorted descending. For each valid entry, `new Multiplet(...)` gives `delta`, `rangeMin`, `rangeMax`, `category` and `nH`. The couplings come from `new JList(multiplet.jList(true))`, sorted descending. Entries with an empty `category` are skipped, as in the bundled reporter.
    *   Assignments come from the inherited `assignmentString(multiplet, spectrum)`. Coupling partners come from the inherited `getCoupledAssignedAtomsInfo(multiplet, spectrum, jList)`, which returns the partner atom and its element for each coupling that matches exactly one assignment. The number of bonds is not available and stays empty.
    *   Rounding: shifts of <sup>1</sup>H with 2 decimals, other nuclei with 1, couplings with 1, frequency as an integer. Every category that starts with `m` is written as `m`, and such a signal is written as a range from `rangeMax` to `rangeMin`. The solvent is written as MestReNova returns it, and §6 decides how it prints.
    *   As in the bundled reporters, the number of nuclei is written only for <sup>1</sup>H and <sup>19</sup>F, and a singlet of another nucleus is written without `m`. A coupling partner of the observed element (an H–H coupling in a <sup>1</sup>H spectrum) gives a plain value; a partner of another element gives `nuclei`.
*   **Writing part** (no MestReNova calls): `compoundsWriteText(data)` returns the `\technique` text, one line per spectrum, and `compoundsWriteJson(data, compound)` returns the JSON text, with `compound` only if it is given. `data` is one spectrum or a list of spectra. The JSON layout is the one of the example in §8. Both escape `\ { } $ & # ^ _ % ~` in assignments and remarks. `data` has this form, with every number as a string that is already rounded:

    ```js
    { nucleus: "1H", freq: "400", solvent: "CDCl3",
      temperature: null,
      peaks: [ { shift: "7.42", range: null, m: "d", int: "2", assign: "Ar-H", note: null,
                 J: [ { value: "8.2", bonds: null, nuclei: null } ] },
               { shift: null, range: ["7.31", "7.20"], m: "m", int: "4", assign: "",
                 J: [] } ] }
    ```

    `temperature`, `note`, `bonds` and `nuclei` are `null` if unknown; the reading part leaves `temperature` and `note` empty. The reading part always leaves `bonds` empty, because MestReNova does not give the number of bonds; the writing functions write it when it is given, so that they can also write the JSON of §8.

*   **Registration:** `CompoundsMultipletReporter` inherits from `MultipletReporter` (`MultipletReporter.call(this)` and `prototype = new MultipletReporter()`). It sets `name = "LaTeX (compounds)"` and `useHtml = false`, overrides `report(spectrum, createItem)` and adds itself with `Env.MultipletReportersArray.push(...)`. It then appears in the multiplet report dialog, and the report is placed on the page as a text item. `compoundsSaveJson()` and `compoundsSaveTex()` ask for a file name with `FileDialog.getSaveFileName` and write it with `File` and `TextStream`; the author runs them from the Scripts menu or a toolbar button.
*   **Messages:** If a value cannot be read, `MessageBox.warning` names the signal and the value. The number of bonds is excepted.
*   **Node.js:** Everything that uses MestReNova objects is inside `if (typeof MultipletReporter !== "undefined")`. Node.js loads the file with `vm.runInNewContext` and an empty context, which runs no MestReNova call, and then calls the two writing functions.

### 10. Messages

| Name | Type | Text (shortened) |
| :--- | :--- | :--- |
| `analytics-no-number` | warning | Compound '<id>' has no number. Write \cnr{<id>} in your own heading and set heading=none, or add \cnrinit{<id>} in the document body. |
| `analytics-missing-value` | warning | Compound '<id>', <technique> <shift or ion>: <value> is missing. |
| `analytics-missing-property` | warning | Property '<name>' of compound '<id>' is not in the database. |
| `analytics-unknown-property` | error | '<name>' is not a property for \data. Allowed: appearance, formula, mw, exact-mass, mp, bp, cas, iupac. |
| `analytics-empty-id-property` | error | \data{<name>} needs a value when the compound ID is empty. |
| `analytics-unknown-technique` | error | Technique '<name>' is not defined. Known: <list>. Also for names in `analytics/shortcuts`. |
| `analytics-technique-exists` | error | Technique '<name>' is built in and cannot be redefined. |
| `analytics-unknown-template` | error | Template '<name>' is not defined. Also for `inherit`. |
| `analytics-missing-nucleus` | error | The nmr data of compound '<id>' has no nucleus; it is not printed. |
| `analytics-stray-peak-text` | error | Text '<text>' between \peak commands of compound '<id>'; the rest of this spectrum is skipped. |
| `analytics-unknown-item` | error | '<item>' is not allowed in '<key>' and is ignored. Allowed: <list>. For `peak-order` and `conditions`. |
| `analytics-misplaced-command` | error | \<command> is only allowed <place>. For `\peak` outside `nmr` data and `\inputcharacterization` outside the environment. |
| `analytics-json-error` | error | File '<file>', line <l>, column <c>: <problem>. Also for a missing file. |
| `analytics-json-not-frozen` | error | File '<file>' is not in the frozen file '<frozen>'. Run LuaLaTeX once. |
| `analytics-json-stale` | warning | File '<file>' has changed since it was frozen. |
| `analytics-json-export-skipped` | warning | An import failed; '<frozen>' was not rewritten. |
| `analytics-json-compound` | warning | File '<file>' is for compound '<a>', the environment for '<b>'. |

Reused messages: `preamble-only` and `key-preamble-only` (`src/compounds.sty`) for the preamble-only commands and keys, `siunitx-v3-required`, and `unknown-module`.

## Alternatives Considered

### Data Storage and Calculation

#### Alternative 1: Full Spectra in the Compound Database

*   **Pros:** One file for all data of a compound.
*   **Cons:** A shared database with 1,000 entries would grow by an estimated factor of 5 to 15. Editors no longer highlight the LaTeX in it, and several spectra per compound need awkward field names.
*   **Reason for Rejection:** Rejected by author: larger databases slow every pdfLaTeX run and can exhaust its string memory. Only single values such as `mp` belong in the database.

#### Alternative 2: Calculating Masses and Elemental Analysis in TeX

*   **Pros:** Fewer typed values, and automatic comparison of calculated and found values.
*   **Cons:** Adducts, hydrates, charges, the electron mass and isotope patterns of elements such as Br and Te all have to be handled.
*   **Reason for Rejection:** Rejected by author: results could silently differ from ChemDraw or the spectrometer software.

### Environment

#### Alternative 3: Options after the Compound ID

*   **Pros:** The ID comes first: `\begin{characterization}{ketone}[...]`.
*   **Cons:** All other commands of the package take options first.
*   **Reason for Rejection:** Rejected by author: TeX would take a body that starts with `[M+H]+` for the options.

#### Alternative 4: An Option that Assigns Numbers

*   **Pros:** A standalone Supporting Information needs no `\cnrinit` list, and numbers follow the document order.
*   **Cons:** In a paper, an analytical block before the first mention in the text would change the numbering.
*   **Reason for Rejection:** Rejected by author: an option that assigns numbers lets the position of an analytical block change the numbering of the main text. The environment therefore never numbers its own compound.

#### Alternative 5: Techniques in the Order of the Template

*   **Pros:** Changing the journal style also changes the order of the techniques.
*   **Cons:** The environment has to collect its content first. Free text between techniques has no defined place and needs its own command.
*   **Reason for Rejection:** Rejected by author: techniques print in source order. An optional sorting mode was also rejected, because it needs a second processing path and can break documents that contain free text.

#### Alternative 6: Printing Database Properties Automatically

*   **Pros:** No list per compound. This could be set per template or once per document.
*   **Cons:** A new value in a shared database would appear in documents nobody edited.
*   **Reason for Rejection:** Rejected by author: `\data` prints only what the source names, and can therefore report missing properties.

#### Alternative 7: Only Short Commands, or Only `\technique`

*   **Pros:** Short commands such as `\IR` keep the source short. `\technique` alone gives one spelling everywhere.
*   **Cons:** Short commands replace commands of the author with the same name. `\technique` alone makes lines longer.
*   **Reason for Rejection:** Rejected by author: short names by default would replace commands of the author, and `\technique` alone makes every line longer. Short names that the author enables avoid both.

#### Alternative 8: Table or List for the Thesis Block

*   **Pros:** `tabularray` aligns columns exactly. The LaTeX `list` environment is already available.
*   **Cons:** `tabularray` adds a dependency and does not suit long, page-breaking entries in two-column text. A `list` raises an error if free text comes before the first item.
*   **Reason for Rejection:** Rejected by author: `tabularray` adds a dependency and does not suit long, page-breaking entries, and a `list` does not allow free text at the start, which source order permits. The design uses indented paragraphs instead.

### NMR Signals

#### Alternative 9: Signals as Running Text

*   **Pros:** Any wording is possible, including overlapping signals. Current MestReNova output is close to this form.
*   **Cons:** The module cannot tell which value is which, so it cannot change the order between ACS and RSC or report missing values. Exported JSON data would be tied to one journal style.
*   **Reason for Rejection:** Rejected by author: running text cannot be reordered between journal styles or checked for missing values. Offering both forms was also rejected; the `note` key covers remarks.

### Import

#### Alternative 10: Reading JSON on pdfLaTeX, or Using CSV or TOML

*   **Pros:** No frozen file. CSV can be edited in a spreadsheet.
*   **Cons:** A JSON reader in TeX macros would need an estimated 400 lines and would be a second decoder to maintain. CSV cannot hold couplings with named nuclei. MestReNova does not write TOML.
*   **Reason for Rejection:** Rejected by author: a second decoder doubles the code that must agree on every field. LuaLaTeX reads JSON, and the other engines use the frozen `.tex` file.

#### Alternative 11: Reading MestReNova's Own JSON

*   **Pros:** No script is needed for this route.
*   **Cons:** MestReNova's JSON formats, the "JSON NMR" export and the `.mnjs` document format of Mnova 17, contain raw spectrum points. They cover NMR, LC/GC-MS data and structures, but not IR, elemental analysis or the other techniques of this design. Mestrelab can change them.
*   **Reason for Rejection:** Rejected by author: the package defines one format for the techniques of this design. Reading both formats was also rejected.

#### Alternative 12: Only One Route from MestReNova

*   **Pros:** One route to build and test, either text or JSON.
*   **Cons:** Text alone gives no import from files that follow a changed spectrum. JSON alone needs a LuaLaTeX run after every change.
*   **Reason for Rejection:** Rejected by author: one script writes both forms. Publishing only instructions for changing the existing reporter was also rejected, because assignments would be lost.

#### Alternative 13: Writing the Script in Python

*   **Pros:** Easier to test, and more chemists know the language.
*   **Cons:** It needs MestReNova 15.1 or newer. In version 17.0.1, the documentation strings of the Python multiplet class list no coupling constants.
*   **Reason for Rejection:** Rejected by author: the JavaScript reporter functions bundled with MestReNova 17.0.1 give access to all needed values except the number of bonds, and do not need the Python interface of MestReNova 15.1 or newer.

### Scope and Release

#### Alternative 14: 2D NMR and Crystal Structures in This Release

*   **Pros:** Complete characterization data in one step.
*   **Cons:** Both need tables or cross-peaks, which are different data models.
*   **Reason for Rejection:** Rejected by author: deferred to a later release (see [Future Improvements](#future-improvements)).

#### Alternative 15: Separate Designs or Releases for `analytics` and `analytics-json`

*   **Pros:** Smaller reviews, and `analytics` could ship earlier. The design in [iupac.md](./iupac.md) planned it this way.
*   **Cons:** `\peak` would be published before the JSON format has been tested against it.
*   **Reason for Rejection:** Rejected by author: publishing `\peak` before the JSON format is tested against it could force an incompatible change after the release.

### Existing Packages

#### Alternative 16: Using `chemmacros`, or Defining the Reporter's Commands

*   **Pros:** `chemmacros` defines `\NMR`, `\J` and the other commands that a LaTeX reporter for MestReNova writes, so its output would compile unchanged.
*   **Cons:** `chemmacros` cannot be loaded together with `compounds`: it always loads `chemnum`, which `compounds` rejects (tested with TeX Live 2026). Its `\NMR` takes the signals as running text, and so would a compatible layer for the reporter's commands.
*   **Reason for Rejection:** Rejected by author: the conflict rules out `chemmacros`, and running text cannot be reordered or checked (Alternative 9).

## Non-Functional Requirements

*   **Performance:** Reference machine: Apple M2, TeX Live 2026, pdfLaTeX. There, a prototype needed 1.3 ms per value with the siunitx quantity function and 3.3 ms for a signal with two couplings; with the unit formatted once, a signal needed about 1.6 ms, with the same width to within 0.0002 pt. Limits on the reference machine: a signal with a shift and two couplings takes less than 2.5 ms, and `benchmarks/bench-analytics.tex` needs less than 5 s more per run with the environments than without. With LuaLaTeX, `benchmarks/bench-analytics-json.tex` reads and translates a JSON file with 1,000 signals in less than 0.2 s. CI runs the benchmarks and logs the times without failing, as for the existing benchmarks. Larger documents and JSON files are not tested.
*   **Compatibility:** All 38 existing test suites must pass with unchanged `.tlg` files. The output of `quantities` does not change.
*   **File access:** The Lua code has one `io.open` call, in read mode, in `compounds-fileio.lua`, after the `kpse` checks. It writes no global variables.
*   **Code rules of the package:** No `\regex_` functions and no `\acsetup` in `src/`.
*   **Rollback:** After both modules are removed from the module list and their environments from the source, the document gives the earlier output. Old `.aux` files need not be deleted.

## Risks & Mitigations

| Risk | Effect | Mitigation |
| :--- | :--- | :--- |
| MestReNova changes its internal reporter functions | The script fails or loses values. | Keep all calls in the reading part. Print the MestReNova version in the script's messages. Check by hand before each release. |
| Journal guidelines differ from the MestReNova reporters | Built-in templates print an outdated style. | Compare the templates with the current guidelines before the release. Authors can change the keys listed in Technical Plan §5 with their own template, and can declare their own techniques. |
| Pasted text is older than the spectrum | The document contains old values. | Save the script's text output as a `.tex` file per compound, read it with `\input`, and save it again after the spectrum changes. The manual says that pasted text is a copy. |
| Mistakes in the JSON format become permanent | Later changes break exported files. | Include a format version. Test the script output and the importer against the same files before the release. |
| JSON and frozen files come from other people or programs | Their strings run as TeX code, like any `.tex` file. | The manual says to treat them like `.tex` source. Lua reads files only after the `kpse` checks, writes none and needs no `--shell-escape`. |

## Additional Resources

*   [compounds.md](./compounds.md), [iupac.md](./iupac.md) and [acronyms.md](./acronyms.md)
*   [Mnova JSON format](https://chemedata.github.io/panacea/mnova-json.html) and [sample files](https://github.com/CHEMeDATA/MnovaJson-reader)
*   [What's new in Mnova 17](https://support.mestrelab.com/kb/article/567-what-s-new-in-mnova-17-changelog/)

## Future Improvements

*   2D NMR and crystal structure tables.
*   A later JSON format version for the other seven techniques, once further scripts or electronic lab notebooks write them.
*   A Python version of the MestReNova script, if its Python interface gives access to the coupling constants of every signal.

--------------------------------------------------------------------------------

## Detailed Implementation Plan

The work is split into five phases. Each ends with a checkpoint. All paths are relative to the repository root. A file that is changed in several phases has an item per phase with a letter suffix (5a and 5b, 13a and 13b, 14a to 14c), and 7b and 10b are items added to their phase.

### Commands, Keys and Internal Interfaces

| Command | Signature | Where |
| :--- | :--- | :--- |
| `characterization` | `O{} m` | body |
| `\technique` | `O{} m +m` | inside the environment |
| shortcuts, such as `\NMR` | `O{} +m` | inside, if enabled |
| `\peak` | `+O{} +m` | inside `nmr` data |
| `\J` | `o +m` | inside the `J` value of `\peak` |
| `\data` | `m` | inside the environment |
| `\inputcharacterization` | `m` | inside, with `analytics-json` |
| `\DeclareCompoundTechnique`, `\DeclareCompoundCharacterizationTemplate` | `m m` | preamble |

| Key for `\cmpdsetup` | Values | Default |
| :--- | :--- | :--- |
| `analytics/template` | name of a template | `thesis` |
| `analytics/heading` | `number`, `none` | `number` |
| `analytics/shortcuts` (preamble only) | list of technique names | empty |
| `analytics/lang` | language tag | document language |
| `analytics/siunitx` | siunitx options; applied after the document's siunitx settings and before the environment's `siunitx` option | empty |
| `analytics/check` | `true`, `false` | `true` |
| `analytics-json/frozen-file` (preamble only) | file name, expanded, so that `\jobname` can be used | `<jobname>.compounds-analytics.tex` |

New interfaces between modules:

*   `\compounds_analytics_typeset_string:n {<string>}`: typesets a string of `analytics` commands with the current character meanings.
*   The four `\__compounds_siunitx_...` functions of Phase 1, item 1, used by `quantities` and `analytics`.
*   `\compounds_analytics_if_inside:TF`: true inside a `characterization` environment. `analytics-json` defines `\inputcharacterization` once and raises `analytics-misplaced-command` outside.

### Phase 1: Shared Foundations

#### 1. `src/compounds-compat-siunitx.def` (Create)

*   **Why:** `quantities` and `analytics` need the same siunitx setup.
*   **Changes:** Add `\__compounds_siunitx_check_version:nTF {<module>}`, which tests the siunitx version on every call and raises `siunitx-v3-required` with the module name in both places of its text, so the text for `quantities` stays the same. Move here the units `\compoundsUnitPctTight` and `\compoundsUnitPctSpaced` with their `Nen` variant, the loading of `compat-babel`, and the decimal marker setting with its language detection (`\__compounds_siunitx_resolve_lang:N`). Add `\__compounds_siunitx_unit_format:nN` (formats a unit into a token list, printed later with `\siunitx_print_unit:n`). The file defines the units only if siunitx is new enough.

#### 2. `src/compounds-quantities.def` (Modify)

*   **Why:** It must use the moved code instead of its own copy.
*   **Changes:** Load `compat-siunitx` and stop if `\__compounds_siunitx_check_version:nTF {quantities}` fails. Keep `\__compounds_qty_check_siunitx_version:TF`, `\__compounds_qty_resolve_lang:` and `\l__compounds_qty_lang_str` with their signatures, as wrappers around the moved code, because `m3-quantities`, `m3-quantities-nonames` and `m4-polyglossia` use them. Keep all formatting calls as they are, so that the output stays the same.

**Checkpoint:** All 38 suites pass with unchanged `.tlg` files.

### Phase 2: The `analytics` Module

#### 5a. `src/compounds.sty` (Modify)

*   **Why:** The module must be loadable.
*   **Changes:** Add `analytics` to `\__compounds_load_optin_module:n` and to the list in the message `unknown-module`.

#### 6. `src/compounds-analytics.def` (Create)

*   **Why:** It implements the `analytics` module.
*   **Changes:**
    *   Load `registry`, `compat-babel` and `compat-siunitx`, and stop if `\__compounds_siunitx_check_version:nTF {analytics}` fails. Define the keys, commands and messages listed in this document.
    *   Start of the environment: read the options. Unless the ID is empty, resolve it with `\compounds_id_resolve_call:nN` and keep the canonical ID for `\data` and the warning. If `heading = number`, print `heading-format` with `\cnr[ref-only]{<id>}` and remember the canonical ID for the missing-number warning. Store the language in a module variable and set `\l_compounds_call_lang_str` only around the module's own lookups. Then define the local commands and start the layout.
    *   Technique table: labels in English, German and French, option keys, formatter and shortcut name for the ten techniques in Technical Plan §3 (melting and boiling point, and MS and HRMS, are separate entries).
    *   `\peak`: read the keys into local variables that are cleared first, split `J` as described in §4, check for missing values, and print through the active template.
    *   Templates `thesis`, `acs`, `wiley` and `rsc` as in §5, created with the public declaration command.
    *   `\data`: read stored values with `\compounds_registry_get:nnNTF`, or with `\compounds_lang_resolve_field:nnnNTF` for `appearance` and `iupac`.
    *   Solvent lookup as in §6. Test first whether the value is a plain ID: letters, digits, `_` and `-`, optionally followed by `.` and a second such part. Only then look it up with `\compounds_id_normalize_syntactic:nN` and `\compounds_registry_if_exist:nTF`. Values such as `CDCl3/MeOH 9:1` or `MeOH+D2O` therefore cause no error. The test is a new silent predicate `\compounds_id_if_plain:nTF` in `src/compounds-core-id.def` (Modify), taken from `\__compounds_id_validate_ident:nn` without the error. Built-in names print with `\textsubscript`, without a chemistry package.
    *   End of the environment: end the last paragraph.
    *   At `enddocument/afteraux`, after the hook label `compounds/core`: for each remembered canonical ID, test `\compounds_core_get_prop:nnNTF {<canon>} {main}`. At this point it reads the numbers of the current run, including preamble `\cnrinit` entries. Report each compound without a number once, as an ID built with `\compounds_id_canon_to_db_key:nN`.

#### 7. Test suites for this phase (Create)

*   In `testfiles/`, each as `.lvt` and `.tlg`: `m7-analytics-core`, `m7-analytics-nmr`, `m7-analytics-templates`, `m7-analytics-techniques`, `m7-analytics-data`, `m7-analytics-errors`, `m7-analytics-lang`, `m7-analytics-coexist`. In `testfiles-xetex-luatex/`: `m7-analytics-polyglossia`. Fixture: `testfiles/support/analytics-db.bib` (see [Test Suites](#test-suites)).

#### 7b. `benchmarks/bench-analytics.tex` (Create)

*   **Why:** It checks the `analytics` time limits in Non-Functional Requirements.
*   **Changes:** 60 compounds with 30 signals each. Each signal has a shift and two couplings, and the shifts differ within each compound. Running `pdflatex '\def\analyticsoff{}\input{bench-analytics}'` replaces the environments with empty ones for the comparison.

#### 14a. `.github/workflows/ci.yml` (Modify)

*   **Changes:** Add `benchmarks/bench-analytics.tex` to the benchmark step.

**Checkpoint:** `l3build check` passes. `benchmarks/bench-analytics.tex` meets the `analytics` limits in Non-Functional Requirements on the reference machine.

### Phase 3: The `analytics-json` Module

#### 5b. `src/compounds.sty` (Modify)

*   **Changes:** Add `analytics-json` in the same two places.

#### 3. `src/compounds-fileio.lua` (Create)

*   **Why:** Both Lua files need the same checked file access.
*   **Changes:** Move `open_checked_toml` from `compounds-toml.lua` here as `open_checked`, unchanged except for the name.

#### 4. `src/compounds-toml.lua` (Modify)

*   **Changes:** `require` the new file. All TOML suites must pass with unchanged `.tlg` files.

#### 8. `src/compounds-analytics-json.lua` (Create)

*   **Why:** It reads JSON and translates it into `analytics` commands.
*   **Changes:**
    *   File access through `open_checked` from the new file `src/compounds-fileio.lua`, which both Lua files `require`.
    *   JSON decoder according to RFC 8259 that keeps the text of numbers and records the line and column of every value. It rejects duplicate names in an object and text after the end.
    *   One table with the fields, types and required fields of Technical Plan §8 and the matching LaTeX options.
    *   Translation into one line per technique. Line breaks in strings become spaces. Strings are checked for balanced braces and unescaped `%`.
    *   Entry: `require("compounds-analytics-json").load_file(<name>)`. Results go to TeX through `\compoundsAnalyticsJsonBegin{<file>}{<compound>}`, `\compoundsAnalyticsJsonPut{<technique>}{<line>}`, `\compoundsAnalyticsJsonErr{<file>}{<line>}{<column>}{<text>}` and `\compoundsAnalyticsJsonFileErr{<file>}{<text>}`, as in the TOML loader.

#### 9. `src/compounds-analytics-json.def` (Create)

*   **Why:** It provides the command, the export and the frozen file on the other engines.
*   **Changes:**
    *   Load `analytics`. Load the Lua file only under LuaLaTeX.
    *   `\inputcharacterization`: get the lines for the file, from Lua or from the frozen data, and pass the result to `\compounds_analytics_typeset_string:n`. Read each file only once per run.
    *   Export at `enddocument/afteraux`, only under LuaLaTeX, only if at least one JSON file was read and no import failed: write a header with the format version, then the lines of Technical Plan §8 for each file read, to `frozen-file`.
    *   Frozen file: read it line by line as plain strings, not with `\input`. This keeps `#` and other special characters unchanged.
    *   Compare checksums with `\file_mdfive_hash:n`, which works on all engines.

#### 10. Test suites for this phase (Create)

*   In `testfiles-luatex/`: `m7-analytics-json`, `m7-analytics-json-errors`, `m7-analytics-json-freeze`. In `testfiles/`: `m7-analytics-frozen`, with its own result for LuaLaTeX (`m7-analytics-frozen.luatex.tlg`), where the module reads the JSON files instead of the frozen file, and for XeLaTeX (`m7-analytics-frozen.xetex.tlg`), whose log writes a non-ASCII letter differently. Fixtures in `testfiles/support/`: `analytics-ketone.json` (the example of §8), `analytics-ketone.tex` (the same data as typed commands, which is also the expected text output of the script), `analytics-allfields.json` (every field and coupling form), `analytics-broken.json` (a missing comma) and `analytics-frozen-sample.tex` (the frozen file that `m7-analytics-json-freeze` writes). The small invalid files of `m7-analytics-json-errors` are written by the test with `filecontents`.

#### 10b. `benchmarks/bench-analytics-json.tex` and `benchmarks/fixtures/bench-analytics-1000.json` (Create)

*   **Why:** It checks the JSON time limit in Non-Functional Requirements.
*   **Changes:** One environment that reads a JSON file with 1,000 signals in 10 spectra. `\sys_timer:` measures reading and translating (the limit) and, separately, typesetting the signals. CI runs it with LuaLaTeX in the benchmark step and prints its `BENCH` lines.

#### 13a. `build.lua` and `.gitignore` (Modify)

*   **Changes:** Add `.compounds-analytics.tex` to the files that `runtest_tasks` deletes after the last run. `m7-analytics-frozen` reads its sample from `testfiles/support` under another name, so this step does not delete it. Add `*.compounds-analytics.tex` to `.gitignore`; the fixture `analytics-frozen-sample.tex` does not match this pattern.

#### 14b. `.github/workflows/ci.yml` (Modify)

*   **Changes:** Run `luacheck` on all Lua files. Change the static check to exactly one `io.open`, in read mode, in all Lua files together, in `compounds-fileio.lua`. Add `bench-analytics-json.tex` to the benchmark step, with `LUAINPUTS` set to `src`.

**Checkpoint:** `l3build check` passes. The frozen file written by `m7-analytics-json-freeze` equals the sample file that `m7-analytics-frozen` reads. `benchmarks/bench-analytics-json.tex` meets the JSON limit on the reference machine.

### Phase 4: The MestReNova Script

#### 11. `docs/ctan/compounds-mnova.qs` (Create)

*   **Why:** It provides the text and the JSON route from MestReNova.
*   **Changes:** The reading part, writing part, registration and messages of Technical Plan §9.

#### 12. `testfiles/mnova/test-mnova.js` and sample data (Create)

*   **Why:** The writing part can be tested without MestReNova.
*   **Changes:** Load the script in Node.js, pass sample signals to the writing part, and compare text and JSON with stored files. The test compares the script's output with `testfiles/support/analytics-ketone.tex` and `analytics-ketone.json`, which `m7-analytics-json` reads, so script and package are tested against the same files. The samples include a <sup>13</sup>C spectrum, a range, a C–F coupling, a signal without assignment and trailing zeros. A second sample (`sample-special.json`, expected in `expected-special.tex` and `.json`) has every LaTeX special character, a note, a temperature, a coupling with bonds only, a <sup>13</sup>C signal without `m` and a spectrum without signals. If `texlua` is available, `translate.lua` runs the reader of `analytics-json` on each JSON output, and the result must equal the text output. `--save` rewrites the expected files in `testfiles/mnova`.

#### 14c. `.github/workflows/ci.yml` (Modify)

*   **Changes:** Add a step that runs `testfiles/mnova/test-mnova.js` with Node.js.

**Checkpoint:** The Node.js test passes. A manual check in MestReNova 17 with one assigned <sup>1</sup>H and one <sup>13</sup>C spectrum gives the expected text and JSON. The check records the solvent names that MestReNova returns for the ten solvents of §6. If a name differs from the table, it is added to the table as a second spelling.

### Phase 5: Documentation, CI and Release

#### 13b. `build.lua` (Modify)

*   **Changes:** Add `docfiles = {"compounds-mnova.qs"}`, so that `l3build ctan` puts the script next to the manual in the CTAN and TDS archives.

#### 15. `docs/ctan/compounds.tex` (Modify)

*   **Changes:** Add both modules to the overview table. Add a section on characterization data: the environment, all techniques with options, templates, `\data`, solvents (including that a database entry takes precedence over the built-in table and needs `names/formula-cmd` for subscripts), shortcuts, the full JSON format, the export for journals, and installing the script. State these limits: `exact-mass` is the mass of the neutral molecule and is never used for ions; pasted text does not follow later changes to the spectrum; labels exist only in English, German and French.

#### 16. `README.md` (Modify)

*   **Changes:** Add both modules to the module table and a short example.

#### 17. `docs/designs/iupac.md` and `docs/designs/compounds.md` (Modify)

*   **Why:** Both still describe the earlier plan.
*   **Changes:** In `iupac.md`, point Non-Goals, Alternative 1 and Future Improvements to `analytics.md`, and state that `analytics-json` is part of it and ships in the same release. In `compounds.md`, change "1D/2D NMR" to "1D NMR" and link to `analytics.md`.

#### 18. Version numbers in `src/*.sty`, `src/*.def`, `README.md` and `docs/ctan/compounds.tex` (Modify)

*   **Changes:** Run `l3build tag 0.3.0`. Its `tagfiles` (`build.lua`) cover every `.sty` and `.def` file, the manual and `README.md`, and the release job in `ci.yml` checks the same stamps. The Lua files and the MestReNova script carry no version.

**Checkpoint:** All checks in the Verification Plan pass.

### Test Suites

The prefix `m7-` marks the test suites of this release; 0.2.0 used `m6-`.

| Suite | Covers |
| :--- | :--- |
| `m7-analytics-core` | numbers before and after an environment are the same; `??` and the warning; no warning if `\cnr` or `\cnrinit` was added in the same run; warning with a complete ID that names the heading fix before `\cnrinit`; `heading = none`; empty ID; an ID with a slot role and an annotation; `\ac` in the body is recorded; free text first; `\input` in the body |
| `m7-analytics-nmr` | single shift and range; one and several couplings; `\J` with and without bond number and mass number; a single `\J` without braces; empty and missing values; `check = false` |
| `m7-analytics-templates` | one <sup>1</sup>H spectrum in all four templates; own template with `inherit` and `{unit}` in `j-format`; missing values without leftover separators; HRMS, EA and rotation in each style with parts missing, also in German and French; conditions with none given, only `ppm` and a temperature; a signal with only an assignment; decoupling from the template list and the option; an own template that sets every new key; the Wiley and RSC guide examples for NMR, IR, MS, UV-Vis, mp, rotation and EA, with method, solvent or remarks missing; RSC spectra with one, two and several signals, in German, and in a block-layout template; trailing text, commas and nested parentheses in remarks; remarks that are formulas or shoulders, not intensities or ε; `reference` and `from`; Kelvin to Celsius with rounding, padding, zero and input that is not converted; two-column page break |
| `m7-analytics-techniques` | every technique with all options; shortcuts; a user-defined technique |
| `m7-analytics-data` | every property; replaced value without the stored `dec` and `pressure`; missing property; solvents from the database, the built-in table and plain text; no number for solvents; a stored `mp` that is not a number |
| `m7-analytics-errors` | every error in Technical Plan §10 that does not need JSON; unknown items in `peak-order` and `conditions`; unknown values of `hrms-style`, `mp-style` and `temperature-unit` |
| `m7-analytics-lang` | English, German and French labels and decimal markers; active `;` and `:`; language change within one document |
| `m7-analytics-coexist` | an `\NMR` and a `\data` defined by the author before the environment are unchanged outside it; siunitx with `forbid-literal-units` |
| `m7-analytics-polyglossia` | German and French labels and decimal markers under polyglossia |
| `m7-analytics-json` | every NMR field, signal and coupling form; same output as typed commands; trailing zeros; the fixtures that the script test also uses |
| `m7-analytics-json-errors` | missing file; invalid JSON with line and column; unknown field; wrong type; higher version; a technique other than `nmr`; unescaped `%`; missing required fields; column in characters; a failed import keeps the old frozen file |
| `m7-analytics-json-freeze` | exact content of the frozen file; only files read, each once; the frozen file equals `analytics-frozen-sample.tex` |
| `m7-analytics-frozen` | output on pdfTeX and XeTeX from a stored sample file, named with `frozen-file`; file not frozen; changed checksum; JSON file missing, so the frozen data is used; on LuaTeX the stored JSON file is missing, which gives the error (`m7-analytics-frozen.luatex.tlg`) |

### Verification Plan

*   **Existing behavior:** `l3build check` passes for all 38 existing suites, and `git diff` shows no change to their `.tlg` files.
*   **New behavior:** All 13 new suites pass on their engines.
*   **Lua:** `luacheck src/compounds-toml.lua src/compounds-analytics-json.lua` reports no warnings.
*   **Script:** `node testfiles/mnova/test-mnova.js` passes, and the manual MestReNova check is recorded in the pull request.
*   **Static checks:** no `\regex_` and no `\acsetup` in `src/`; exactly one `io.open`, in read mode, in all Lua files together, in `compounds-fileio.lua`.
*   **Performance:** On the reference machine, the limits in Non-Functional Requirements hold, and the existing benchmarks stay within the limits of [compounds.md](./compounds.md): less than 1.5 s per pass for the core and less than 1.0 s per pass for the `.bib` scan.
*   **Documentation:** `l3build doc` runs without errors or overfull lines. Every command and key in this document appears in the manual.
*   **Journal styles:** The output of `acs`, `rsc` and `wiley` matches the current author guidelines (§5, Sources). Intended differences are listed in the manual.
*   **User journeys:** CUJ 1 to CUJ 4 are run by hand once with a sample document, and each gives the result described under "Then".

--------------------------------------------------------------------------------

*Drafted with EGM*
