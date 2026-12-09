import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import vm from "node:vm";

// Exercise the actual imported JavaScriptlet, without a phone or NFC hardware.
const xml = readFileSync(new URL("./project.prj.xml", import.meta.url), "utf8");
const script = new vm.Script(xml.match(/<!\[CDATA\[([\s\S]+?)\]\]>/)[1]);
const list = "/storage/emulated/0/Download/M1-NFC/hosts.txt";
const file = "/storage/emulated/0/Sync/HostCards/T3.txt";
const card = "<b>literal</b> %DATE $(test)";
function scan(id, accept, files = { [list]: "T3\r\nM1\r\n", [file]: card }) {
  const reads = [],
    dialogs = [],
    launches = [];
  script.runInNewContext({
    evtprm: ["untrusted UID", id],
    flash() {},
    readFile(path) {
      reads.push(path);
      if (!(path in files)) throw Error(path);
      return files[path];
    },
    confirm(text) {
      dialogs.push(text);
      return accept;
    },
    loadApp(...args) {
      launches.push(args);
      return true;
    },
  });
  return { reads, dialogs, launches };
}
for (const id of [
  "T3\n",
  "T3;id",
  "../T3",
  " T3",
  "t3",
  "X".repeat(33),
  undefined,
  "",
])
  assert.deepEqual(scan(id, true).reads, []);
assert.deepEqual(scan("T", true).reads, [list]);
assert.deepEqual(scan("T3", true, {}).launches, []);
assert.match(
  scan("T3", false, { [list]: "T3" }).dialogs[0],
  /No synced card available/,
);
assert.match(
  scan("T3", false, { [list]: "T3", [file]: "x".repeat(5000) }).dialogs[0],
  /\[truncated\]/,
);
assert.deepEqual(scan("T3", false).launches, []);
assert.deepEqual(scan("T3", true), {
  reads: [list, file],
  dialogs: [
    `RexPocket host: T3 (alternate: T3-ssh)\n\n${card}\n\nOpen RexPocket?`,
  ],
  launches: [["me.leaver.rexpocket", "", false]],
});
