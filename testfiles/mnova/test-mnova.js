// Test of the writing part of docs/ctan/compounds-mnova.qs without MestReNova.
//   node testfiles/mnova/test-mnova.js            check
//   node testfiles/mnova/test-mnova.js --save     rewrite the expected files of
//                                                 the samples in this folder
//
// The script is loaded with vm and an empty context, so no MestReNova call
// runs. Each sample is a list of spectra in the `data` form of the script.
//  * sample-ketone.json must give testfiles/support/analytics-ketone.tex and
//    analytics-ketone.json, which m7-analytics-json reads: the script and the
//    package are tested against the same files.
//  * sample-special.json must give expected-special.tex and .json.
//  * If texlua is available, the Lua reader of analytics-json translates each
//    JSON output; the result must equal the text output.
"use strict";

const fs = require("fs");
const path = require("path");
const vm = require("vm");
const { spawnSync } = require("child_process");

const here = __dirname;
const root = path.join(here, "..", "..");
const save = process.argv.includes("--save");

const context = {};
vm.createContext(context);
vm.runInContext(fs.readFileSync(path.join(root, "docs", "ctan", "compounds-mnova.qs"), "utf8"),
  context, { filename: "compounds-mnova.qs" });

const samples = [
  { data: "sample-ketone.json", compound: "ketone",
    tex: path.join(root, "testfiles", "support", "analytics-ketone.tex"),
    json: path.join(root, "testfiles", "support", "analytics-ketone.json") },
  { data: "sample-special.json", compound: "",
    tex: path.join(here, "expected-special.tex"),
    json: path.join(here, "expected-special.json") },
];

let failures = 0;
function check(name, actual, expectedFile) {
  if (save && !expectedFile.includes(path.join("testfiles", "support"))) {
    fs.writeFileSync(expectedFile, actual);
    console.log(`saved ${path.relative(root, expectedFile)}`);
    return;
  }
  const expected = fs.readFileSync(expectedFile, "utf8");
  if (actual === expected) {
    console.log(`ok    ${name}`);
  } else {
    failures++;
    console.log(`FAIL  ${name}: output differs from ${path.relative(root, expectedFile)}`);
    console.log("--- expected\n" + expected + "--- actual\n" + actual);
  }
}

const texlua = spawnSync("texlua", ["-v"], { encoding: "utf8" });
const haveTexlua = !texlua.error && texlua.status === 0;
if (!haveTexlua) {
  console.log("note  texlua not found: the JSON outputs are not translated");
}

for (const s of samples) {
  const data = JSON.parse(fs.readFileSync(path.join(here, s.data), "utf8"));
  const text = context.compoundsWriteText(data);
  const json = context.compoundsWriteJson(data, s.compound);
  check(`${s.data}: text`, text, s.tex);
  check(`${s.data}: JSON`, json, s.json);

  // The JSON output must be valid JSON
  try {
    JSON.parse(json);
  } catch (e) {
    failures++;
    console.log(`FAIL  ${s.data}: JSON output does not parse: ${e.message}`);
  }

  if (haveTexlua) {
    const tmp = path.join(require("os").tmpdir(), `compounds-mnova-${process.pid}.json`);
    fs.writeFileSync(tmp, json);
    const r = spawnSync("texlua", [path.join(here, "translate.lua"), tmp], { encoding: "utf8" });
    fs.unlinkSync(tmp);
    if (r.status !== 0) {
      failures++;
      console.log(`FAIL  ${s.data}: analytics-json rejects the JSON output: ${r.stderr}`);
    } else if (r.stdout !== text) {
      failures++;
      console.log(`FAIL  ${s.data}: analytics-json translates the JSON output differently\n` +
        "--- text output\n" + text + "--- translation\n" + r.stdout);
    } else {
      console.log(`ok    ${s.data}: analytics-json translates the JSON output into the text output`);
    }
  }
}

if (failures > 0) {
  console.log(`${failures} check(s) failed`);
  process.exit(1);
}
console.log("All checks passed");
