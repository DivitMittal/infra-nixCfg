const fs = require("fs");
const x = fs.readFileSync(process.argv[2], "utf8");
const js = x.match(/<!\[CDATA\[([\s\S]*?)\]\]>/)[1];
function run(tag, files, ok = true) {
  const log = [];
  new Function("evtprm", "readFile", "confirm", "loadApp", "flash", js)(
    tag === undefined ? undefined : ["04AA", tag],
    (p) => {
      if (!(p in files)) throw Error("nf");
      return files[p];
    },
    (m) => {
      log.push(["confirm", m]);
      return ok;
    },
    (a) => {
      log.push(["load", a]);
      return true;
    },
    (m) => log.push(["flash", m]),
  );
  return log;
}
const H = "/storage/emulated/0/Download/M1-NFC/hosts.txt",
  C = (i) => "/storage/emulated/0/Sync/HostCards/" + i + ".txt";
const base = { [H]: "T2\nT3\n", [C("T2")]: "<b>x</b> $(rm -rf /)" };
const a = require("assert");
let l = run("T2", base);
a.equal(
  l[0][1],
  "RexPocket host: T2\n\n<b>x</b> $(rm -rf /)\n\nOpen RexPocket?",
);
a.deepEqual(l[1], ["load", "me.leaver.rexpocket"]);
l = run("T3", base, false);
a.match(l[0][1], /T3-ssh[\s\S]*No synced card/);
a.equal(l.length, 1);
for (const t of ["T9", "t2", "../T2", "T2;ls", "", undefined, "T2\n", " T2"])
  a.deepEqual(run(t, base), []);
a.deepEqual(run("T2", {}), []);
a.match(
  run("T2", { [H]: "T2", [C("T2")]: "y".repeat(5000) })[0][1],
  /truncated/,
);
console.log("ok");
