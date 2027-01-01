/******************************************************************************
compounds-mnova.qs — MestReNova script for the LaTeX package compounds

Writes the 1D NMR multiplets of the active spectrum as \technique commands of
the `analytics` module, or as a JSON file (format version 1) for the
`analytics-json` module.

Installation: copy this file into a folder listed under
File > Preferences > Scripts > Scripts Directories, and restart MestReNova.
Then
  * the multiplet report dialog offers the reporter "LaTeX (compounds)",
    which places the \technique text on the page;
  * compoundsSaveTex() and compoundsSaveJson() save the active spectrum to a
    file; run them from the Scripts menu or a toolbar button.

Requires MestReNova 17 or newer. It uses only calls that the reporters bundled
with MestReNova 17.0.1 use (MultipletReporter.qs).

The file has two parts. The writing part uses no MestReNova objects, so
Node.js can load the file and test it (testfiles/mnova/test-mnova.js). Every
call into MestReNova is inside `if (typeof MultipletReporter !== "undefined")`.
******************************************************************************/

/*globals MultipletReporter, Env, NMRSpectrum, Multiplets, Multiplet, JList,
  mainWindow, MessageBox, FileDialog, File, TextStream, Application*/
/*jslint plusplus: true, indent: 4*/

var compoundsSaveTex, compoundsSaveJson;

// ============================================================================
// Writing part (no MestReNova calls)
// ============================================================================
//
// `data` describes one spectrum; every number is a string that is already
// rounded:
//   { nucleus: "1H", freq: "400", solvent: "CDCl3", temperature: null,
//     peaks: [ { shift: "7.42", range: null, m: "d", int: "2",
//                assign: "Ar-H", note: null,
//                J: [ { value: "8.2", bonds: null, nuclei: null } ] } ] }
// `range` is [first, second] and replaces `shift`. `bonds` and `nuclei`
// (two element symbols) are null if unknown. Empty texts count as missing.

// Characters with a special meaning in LaTeX, in assignments and remarks
var COMPOUNDS_ESCAPES = {
    "\\": "\\textbackslash{}", "{": "\\{", "}": "\\}", "$": "\\$", "&": "\\&",
    "#": "\\#", "^": "\\^{}", "_": "\\_", "%": "\\%", "~": "\\~{}"
};

function compoundsEscape(aText) {
    "use strict";
    return String(aText).replace(/[\\{}$&#\^_%~]/g, function (c) {
        return COMPOUNDS_ESCAPES[c];
    });
}

function compoundsGiven(aValue) {
    "use strict";
    return aValue !== undefined && aValue !== null && String(aValue) !== "";
}

function compoundsList(aData) {
    "use strict";
    return Array.isArray(aData) ? aData : [aData];
}

// --- \technique text ---------------------------------------------------------

function compoundsTextCoupling(aJ) {
    "use strict";
    if (typeof aJ !== "object") {
        return String(aJ);
    }
    if (!compoundsGiven(aJ.bonds) && !aJ.nuclei) {
        return aJ.value;
    }
    return "\\J[" + (compoundsGiven(aJ.bonds) ? aJ.bonds : "") + ";" +
        (aJ.nuclei ? compoundsEscape(aJ.nuclei[0]) + "," + compoundsEscape(aJ.nuclei[1]) : "") +
        "]{" + aJ.value + "}";
}

function compoundsTextPeak(aPeak) {
    "use strict";
    var opts = [], shift;
    shift = aPeak.range ? aPeak.range[0] + "--" + aPeak.range[1] : aPeak.shift;
    if (compoundsGiven(aPeak.m)) {
        opts.push("m={" + compoundsEscape(aPeak.m) + "}");
    }
    if (aPeak.J && aPeak.J.length > 0) {
        opts.push("J={" + aPeak.J.map(compoundsTextCoupling).join(", ") + "}");
    }
    if (compoundsGiven(aPeak.int)) {
        opts.push("int=" + aPeak.int);
    }
    if (compoundsGiven(aPeak.assign)) {
        opts.push("assign={" + compoundsEscape(aPeak.assign) + "}");
    }
    if (compoundsGiven(aPeak.note)) {
        opts.push("note={" + compoundsEscape(aPeak.note) + "}");
    }
    if (opts.length === 0) {
        return "\\peak{" + shift + "}";
    }
    return "\\peak[" + opts.join(", ") + "]{" + shift + "}";
}

function compoundsTextSpectrum(aData) {
    "use strict";
    var opts = ["nucleus={" + aData.nucleus + "}"];
    if (compoundsGiven(aData.freq)) {
        opts.push("freq=" + aData.freq);
    }
    if (compoundsGiven(aData.solvent)) {
        opts.push("solvent={" + aData.solvent + "}");
    }
    if (compoundsGiven(aData.temperature)) {
        opts.push("temperature=" + aData.temperature);
    }
    return "\\technique[" + opts.join(", ") + "]{nmr}{" +
        (aData.peaks || []).map(compoundsTextPeak).join("") + "}";
}

// One spectrum or a list of spectra; one line per spectrum
function compoundsWriteText(aData) {
    "use strict";
    return compoundsList(aData).map(function (d) {
        return compoundsTextSpectrum(d) + "\n";
    }).join("");
}

// --- JSON (format version 1) ------------------------------------------------

function compoundsJsonCoupling(aJ) {
    "use strict";
    var members;
    if (typeof aJ !== "object") {
        return JSON.stringify(String(aJ));
    }
    if (!compoundsGiven(aJ.bonds) && !aJ.nuclei) {
        return JSON.stringify(aJ.value);
    }
    members = ["\"value\": " + JSON.stringify(aJ.value)];
    if (compoundsGiven(aJ.bonds)) {
        members.push("\"bonds\": " + JSON.stringify(aJ.bonds));
    }
    if (aJ.nuclei) {
        members.push("\"nuclei\": [" + JSON.stringify(compoundsEscape(aJ.nuclei[0])) + ", " +
            JSON.stringify(compoundsEscape(aJ.nuclei[1])) + "]");
    }
    return "{ " + members.join(", ") + " }";
}

function compoundsJsonPeak(aPeak) {
    "use strict";
    var members = [], js;
    members.push("\"shift\": " + (aPeak.range ?
            "[" + JSON.stringify(aPeak.range[0]) + ", " + JSON.stringify(aPeak.range[1]) + "]" :
            JSON.stringify(aPeak.shift)));
    if (compoundsGiven(aPeak.m)) {
        members.push("\"m\": " + JSON.stringify(compoundsEscape(aPeak.m)));
    }
    if (aPeak.J && aPeak.J.length > 0) {
        js = aPeak.J.map(compoundsJsonCoupling);
        if (aPeak.J.some(function (j) { return typeof j === "object" && (compoundsGiven(j.bonds) || j.nuclei); })) {
            members.push("\"J\": [ " + js.join(", ") + " ]");
        } else {
            members.push("\"J\": [" + js.join(", ") + "]");
        }
    }
    if (compoundsGiven(aPeak.int)) {
        members.push("\"int\": " + JSON.stringify(aPeak.int));
    }
    if (compoundsGiven(aPeak.assign)) {
        members.push("\"assign\": " + JSON.stringify(compoundsEscape(aPeak.assign)));
    }
    if (compoundsGiven(aPeak.note)) {
        members.push("\"note\": " + JSON.stringify(compoundsEscape(aPeak.note)));
    }
    return "{ " + members.join(", ") + " }";
}

function compoundsJsonSpectrum(aData) {
    "use strict";
    var members = ["\"technique\": \"nmr\"", "\"nucleus\": " + JSON.stringify(aData.nucleus)],
        peaks = aData.peaks || [];
    if (compoundsGiven(aData.freq)) {
        members.push("\"freq\": " + JSON.stringify(aData.freq));
    }
    if (compoundsGiven(aData.solvent)) {
        members.push("\"solvent\": " + JSON.stringify(aData.solvent));
    }
    if (compoundsGiven(aData.temperature)) {
        members.push("\"temperature\": " + JSON.stringify(aData.temperature));
    }
    if (peaks.length === 0) {
        return "    { " + members.join(", ") + ",\n      \"peaks\": [] }";
    }
    return "    { " + members.join(", ") + ",\n      \"peaks\": [\n" +
        peaks.map(function (p) { return "        " + compoundsJsonPeak(p); }).join(",\n") +
        "\n      ] }";
}

// One spectrum or a list of spectra; aCompound (optional) is the compound ID
function compoundsWriteJson(aData, aCompound) {
    "use strict";
    var head = "{\n  \"compounds-analytics\": 1,\n";
    if (compoundsGiven(aCompound)) {
        head += "  \"compound\": " + JSON.stringify(String(aCompound)) + ",\n";
    }
    return head + "  \"techniques\": [\n" +
        compoundsList(aData).map(compoundsJsonSpectrum).join(",\n") + "\n  ]\n}\n";
}

// ============================================================================
// Reading part and registration (MestReNova only)
// ============================================================================

if (typeof MultipletReporter !== "undefined") {

    // Reads the active spectrum into the data object of the writing part.
    // Returns undefined if there is no 1D NMR spectrum with multiplets.
    var compoundsReadSpectrum = function (aReporter, aSpectrum) {
        "use strict";
        var data, multiplets, multiplet, jList, pairs, i, j, k, nucleus, element, digits,
            category, peak, jVal, pair, problems = [];

        if (aSpectrum === undefined || !aSpectrum.isValid() || aSpectrum.dimCount !== 1) {
            MessageBox.warning("compounds: there is no active 1D NMR spectrum.");
            return undefined;
        }
        nucleus = aSpectrum.nucleus(false);           // such as "1H"
        element = nucleus.replace(/[0-9]*/, "");      // such as "H"
        digits = nucleus === "1H" ? 2 : 1;
        data = { nucleus: nucleus, freq: String(Math.round(aSpectrum.frequency())),
                 solvent: aSpectrum.solventName(false), temperature: null, peaks: [] };
        if (isNaN(Number(data.freq))) {
            problems.push("frequency '" + data.freq + "'");
            data.freq = null;
        }

        aReporter.assignedMolecules = undefined;
        multiplets = new Multiplets(aSpectrum.multiplets());
        multiplets.sort(false);                       // descending shifts
        for (i = 0; i < multiplets.count; i++) {
            if (!multiplets.at(i) || !multiplets.at(i).isValid()) {
                continue;
            }
            multiplet = new Multiplet(multiplets.at(i));
            if (!multiplet || multiplet.category === "") {
                continue;
            }
            category = multiplet.category.charAt(0) === "m" ? "m" : multiplet.category;
            peak = { shift: null, range: null, m: category, int: null, assign: "",
                     note: null, J: [] };
            if (category === "m") {
                peak.range = [multiplet.rangeMax.toFixed(digits), multiplet.rangeMin.toFixed(digits)];
            } else {
                peak.shift = multiplet.delta.toFixed(digits);
            }
            if (isNaN(Number(peak.range ? peak.range[0] : peak.shift))) {
                problems.push("signal " + (i + 1) + ": shift");
                continue;
            }
            if (element === "H" || element === "F") {
                if (isFinite(multiplet.nH)) {
                    peak.int = String(Math.round(multiplet.nH));
                } else {
                    problems.push("signal " + peak.shift + ": number of nuclei");
                }
            } else if (category === "s") {
                peak.m = null;                        // as the bundled reporters
            }
            peak.assign = aReporter.assignmentString(multiplet, aSpectrum);

            jList = new JList(multiplet.jList(true));
            jList.sort(false);                        // descending
            pairs = jList.length > 0 ?
                    aReporter.getCoupledAssignedAtomsInfo(multiplet, aSpectrum, jList) : undefined;
            for (j = 0; j < jList.length; j++) {
                jVal = jList.at(j).toFixed(1);
                if (isNaN(Number(jVal))) {
                    problems.push("signal " + peak.shift + ": coupling " + (j + 1));
                    continue;
                }
                pair = undefined;
                if (pairs !== undefined) {
                    for (k = 0; k < pairs.length; k++) {
                        if (pairs[k] && !pairs[k].used && pairs[k].multJ.toFixed(1) === jVal) {
                            pair = pairs[k];
                            pair.used = true;
                            break;
                        }
                    }
                }
                // Couplings to the same element stay plain values
                if (pair !== undefined && pair.coupledNucleus !== element) {
                    peak.J.push({ value: jVal, bonds: null, nuclei: [element, pair.coupledNucleus] });
                } else {
                    peak.J.push({ value: jVal, bonds: null, nuclei: null });
                }
            }
            data.peaks.push(peak);
        }

        if (problems.length > 0) {
            MessageBox.warning("compounds (" + Application.name + " " + Application.version.full +
                "): these values could not be read and are left out:\n" + problems.join("\n"));
        }
        return data;
    };

    var CompoundsMultipletReporter = function () {
        "use strict";
        MultipletReporter.call(this);
        this.name = "LaTeX (compounds)";
        this.alias = [this.name, "compounds"];
        this.useHtml = false;
    };
    CompoundsMultipletReporter.prototype = new MultipletReporter();
    CompoundsMultipletReporter.prototype.toString = function () {
        "use strict";
        return "CompoundsMultipletReporter()";
    };
    CompoundsMultipletReporter.prototype.report = function (aSpectrum, aCreateItem) {
        "use strict";
        var data = compoundsReadSpectrum(this, aSpectrum), text;
        if (data === undefined) {
            return "";
        }
        text = compoundsWriteText(data);
        if (aCreateItem) {
            this.createItem(aSpectrum, text);
        }
        return text;
    };

    if (Env.MultipletReportersArray) {
        Env.MultipletReportersArray.push(new CompoundsMultipletReporter());
    }

    var compoundsSave = function (aFilter, aWrite) {
        "use strict";
        var spectrum, data, fileName, fout, sout;
        spectrum = new NMRSpectrum(mainWindow.activeDocument.getActiveItem("NMR Spectrum"));
        data = compoundsReadSpectrum(new CompoundsMultipletReporter(), spectrum);
        if (data === undefined) {
            return;
        }
        fileName = FileDialog.getSaveFileName(aFilter, "", "");
        if (!fileName.length) {
            return;
        }
        fout = new File(fileName);
        if (!fout.open(File.WriteOnly)) {
            MessageBox.warning("compounds: the file '" + fileName + "' cannot be written.");
            return;
        }
        try {
            sout = new TextStream(fout);
            sout.write(aWrite(data));
        } finally {
            fout.close();
        }
    };

    compoundsSaveTex = function () {
        "use strict";
        compoundsSave("LaTeX Files (*.tex)", compoundsWriteText);
    };
    compoundsSaveJson = function () {
        "use strict";
        compoundsSave("JSON Files (*.json)", function (d) { return compoundsWriteJson(d); });
    };
}
