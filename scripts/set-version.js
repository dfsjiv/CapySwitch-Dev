// Keep Tauri's resource, Cargo and npm versions in sync without updating dependencies.
const fs = require("node:fs");
const path = require("node:path");
process.chdir(path.resolve(__dirname, ".."));
const read = file => fs.readFileSync(file, "utf8");
const current = JSON.parse(read("package.json")).version;
const next = process.argv[2];
function parts(version) {
  if (!/^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)$/.test(version)) throw Error("Expected X.Y.Z");
  const nums = version.split(".").map(Number);
  if (nums.some(n => n > 65535)) throw Error("Windows version components cannot exceed 65535");
  return nums;
}
const [a,b,c] = parts(next);
const [x,y,z] = parts(current.split("-")[0]);
if (a < x || (a === x && (b < y || (b === y && (c < z || (c === z && !current.includes("-"))))))) {
  throw Error("Choose a newer stable release");
}
const edits = [
  ["package.json", /^  "version": "([^"]+)"/gm, 1],
  ["package-lock.json", /(?:^  "version": "|^    "": \{\r?\n      "name": "capyswitch",\r?\n      "version": ")([^"]+)"/gm, 2],
  ["src-tauri/tauri.conf.json", /^  "version": "([^"]+)"/gm, 1],
  ["src-tauri/Cargo.toml", /^name = "capyswitch"\r?\nversion = "([^"]+)"/gm, 1],
  ["src-tauri/Cargo.lock", /^name = "capyswitch"\r?\nversion = "([^"]+)"/gm, 1],
].map(([file, pattern, count]) => {
  let matches = 0;
  const content = read(file).replace(pattern, (line, version) => {
    if (version !== current) throw Error("Mismatched version in " + file);
    matches++;
    return line.replace(version, next);
  });
  if (matches !== count) throw Error("Unexpected layout in " + file);
  return [file, content];
});
for (const [file, content] of edits) fs.writeFileSync(file, content);
console.log("CapySwitch-Dev " + current + " -> " + next);
