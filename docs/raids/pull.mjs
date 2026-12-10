// Pulls what each raid boss does from Warcraft Logs Forever (API v2).
//
// usage: node pull.mjs <zoneID> <out.json> [reportsPerBoss=4] [encounterIDs,comma]
//   env WCL_ID + WCL_SECRET (API client), or a token in ./token
//
// Per boss: reports from its kill rankings (then recent zone reports when
// there are no kills), every pull of that boss in each report, and three
// tables: debuffs on players, buffs on enemies, enemy casts.
// An existing <out.json> is updated: bosses already done are kept unless
// listed in encounterIDs.
import fs from "node:fs";

const [zoneID, outPath, perBoss = "4", only = ""] = process.argv.slice(2);
const HOST = "https://forever.warcraftlogs.com";
const API = `${HOST}/api/v2/client`;

async function token() {
  const { WCL_ID, WCL_SECRET } = process.env;
  if (WCL_ID && WCL_SECRET) {
    const r = await fetch(`${HOST}/oauth/token`, {
      method: "POST",
      headers: { Authorization: "Basic " + Buffer.from(`${WCL_ID}:${WCL_SECRET}`).toString("base64"),
        "Content-Type": "application/x-www-form-urlencoded" },
      body: "grant_type=client_credentials",
    });
    const t = (await r.json()).access_token;
    if (!t) throw new Error("token refused");
    fs.writeFileSync("token", t);
    return t;
  }
  return fs.readFileSync("token", "utf8").trim();
}
const TOKEN = await token();

async function q(query, variables = {}) {
  for (let attempt = 0; attempt < 3; attempt++) {
    const r = await fetch(API, {
      method: "POST",
      headers: { Authorization: `Bearer ${TOKEN}`, "Content-Type": "application/json" },
      body: JSON.stringify({ query, variables }),
    });
    const j = await r.json().catch(() => ({}));
    if (r.status === 401) throw new Error(JSON.stringify(j));
    if (r.status === 429) { console.error("rate limited, waiting"); await new Promise(s => setTimeout(s, 60000)); continue; }
    if (j.errors) console.error(JSON.stringify(j.errors).slice(0, 300));
    return j.data;
  }
}

const zone = (await q(`query($z:Int){ worldData { zone(id:$z) { name encounters { id name } } } }`, { z: +zoneID })).worldData.zone;
const old = fs.existsSync(outPath) ? JSON.parse(fs.readFileSync(outPath)) : { bosses: {} };
const redo = new Set(only.split(",").filter(Boolean).map(Number));
const bosses = {};

let recent;   // zone reports, fetched only when some boss has no kills
async function RecentReports() {
  if (recent) return recent;
  recent = [];
  for (let page = 1; page <= 4; page++) {
    const d = await q(`query($z:Int,$p:Int){ reportData { reports(zoneID:$z, limit:25, page:$p) { data { code } } } }`, { z: +zoneID, p: page });
    recent.push(...(d?.reportData?.reports?.data ?? []).map(r => r.code));
  }
  return recent;
}

for (const enc of zone.encounters) {
  const prev = old.bosses[enc.id];
  if (prev && prev.reports > 0 && !redo.has(enc.id) && redo.size > 0) { bosses[enc.id] = prev; continue; }
  const b = { name: enc.name, reports: 0, fights: 0, kills: 0, auras: {}, casts: {} };
  bosses[enc.id] = b;

  const rk = await q(`query($e:Int){ worldData { encounter(id:$e) { fightRankings(page:1) } } }`, { e: enc.id });
  const codes = [...new Set((rk?.worldData?.encounter?.fightRankings?.rankings ?? []).map(r => r.report.code))];
  b.kills = rk?.worldData?.encounter?.fightRankings?.count ?? 0;
  if (codes.length < +perBoss) for (const c of await RecentReports()) if (!codes.includes(c)) codes.push(c);

  for (const code of codes) {
    if (b.reports >= +perBoss) break;
    const d = await q(`query($c:String){ reportData { report(code:$c) { fights { id encounterID } } } }`, { c: code });
    const ids = (d?.reportData?.report?.fights ?? []).filter(f => f.encounterID === enc.id).map(f => f.id);
    if (!ids.length) continue;
    const t = await q(`query($c:String,$f:[Int]){ reportData { report(code:$c) {
        debuffs: table(dataType:Debuffs, hostilityType:Friendlies, fightIDs:$f)
        bossBuffs: table(dataType:Buffs, hostilityType:Enemies, fightIDs:$f)
        casts: table(dataType:Casts, hostilityType:Enemies, fightIDs:$f) } } }`, { c: code, f: ids });
    const rep = t?.reportData?.report;
    if (!rep) continue;
    b.reports++; b.fights += ids.length;
    const add = (list, kind) => {
      for (const a of list ?? []) {
        const e = (b.auras[a.guid] ??= { id: a.guid, name: a.name, kind, reports: 0, uses: 0 });
        e.reports++; e.uses += a.totalUses ?? 0;
      }
    };
    add(rep.debuffs?.data?.auras, "debuff on players");
    add(rep.bossBuffs?.data?.auras, "buff on enemies");
    for (const e of rep.casts?.data?.entries ?? []) {
      for (const a of e.abilities ?? [e]) {
        if (!a.guid) continue;
        const c = (b.casts[a.guid] ??= { id: a.guid, name: a.name, reports: 0, casts: 0 });
        c.reports++; c.casts += a.total ?? 0;
      }
    }
  }
  console.error(`${b.name}: ${b.kills} kills ranked, ${b.reports} reports, ${b.fights} pulls`);
}

fs.writeFileSync(outPath, JSON.stringify({ zone: zone.name, zoneID: +zoneID, bosses }, null, 1));
const rl = await q(`{ rateLimitData { pointsSpentThisHour limitPerHour } }`);
console.error("points", JSON.stringify(rl?.rateLimitData));
