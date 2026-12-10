import fs from "node:fs";
const files = process.argv.slice(2, -1), out = process.argv.at(-1);
const runs = files.map(f => JSON.parse(fs.readFileSync(f)));
// how many bosses (any raid) show each debuff: generic class debuffs show everywhere
const seen = {};
for (const r of runs) for (const b of Object.values(r.bosses)) for (const id of Object.keys(b.auras)) seen[id] = (seen[id] ?? 0) + 1;
const rows = [["raid","boss","reports","spellID","name","kind","uses","reportsSeen","bossCasts"]];
for (const r of runs) for (const b of Object.values(r.bosses)) {
  const list = Object.values(b.auras).filter(a => (b.casts[a.id] || a.id >= 1240000) && seen[a.id] <= 2)
    .sort((x, y) => (x.kind > y.kind) - (x.kind < y.kind) || y.uses - x.uses);
  for (const a of list) rows.push([r.zone, b.name, b.reports, a.id, a.name, a.kind, a.uses, a.reports, b.casts[a.id]?.casts ?? 0]);
  if (!list.length) rows.push([r.zone, b.name, b.reports, "", "(no data)", "", "", "", ""]);
}
fs.writeFileSync(out, rows.map(r => r.join("\t")).join("\n") + "\n");
