// Prova del gioco prima di pubblicare: node tools/prova.js   (serve playwright: npm i -g playwright; NODE_PATH=$(npm root -g))
// Apre index.html in un browser con un server finto: nessuna partita arriva al database vero. Esce con errore se qualcosa non torna.
const { chromium, devices } = require("playwright"), fs = require("fs"), path = require("path"), assert = require("assert");
const root = path.join(__dirname, ".."), UID = "11111111-1111-1111-1111-111111111111", END = "requestAnimationFrame(frame);\n})();";
let b;
async function open(o = {}, device = "Pixel 7 landscape", lang = "it") {
  const ctx = await b.newContext({ ...devices[device], locale: { it: "it-IT", en: "en-GB", de: "de-DE" }[lang], timezoneId: "Europe/Rome", serviceWorkers: "block" }), st = { hits: [], sent: [], errs: [], ...o };
  await ctx.route("**/*", async r => {
    const u = new URL(r.request().url()), J = (s, x) => r.fulfill({ status: s, contentType: "application/json", body: JSON.stringify(x) });
    if (u.hostname === "game.test") {
      const f = path.join(root, u.pathname === "/" ? "index.html" : decodeURIComponent(u.pathname)); if (!fs.existsSync(f)) return r.fulfill({ status: 404, body: "" });
      if (u.pathname !== "/") return r.fulfill({ path: f });
      const h = fs.readFileSync(f, "utf8"); assert(h.includes(END), "aggancio della prova non trovato in index.html");
      return r.fulfill({ contentType: "text/html", body: h.replace(END, END.replace("})();", "window.__g = s => eval(s);\n})();")) });
    }
    if (!u.hostname.includes("supabase")) return r.abort();
    const k = u.pathname.replace(/.*\/(rest|auth)\/v1\//, ""), lg = (u.searchParams.get("league") || "").slice(3); st.hits.push(k + " " + lg);
    if (st.hang === k) { st.hang = null; return; }   // this request never gets an answer
    if (k === "token" && st.tokenCode) return J(st.tokenCode, {});
    if (k === "player_team_stats" && st.career) return J(200, st.career.filter(x => !lg || x.league === lg));
    if (/^(signup|token)/.test(k)) return J(200, { access_token: "a", refresh_token: "r", expires_in: 3600, user: { id: UID } });
    if (k === "rpc/submit_game_v2") { st.sent.push(JSON.parse(r.request().postData())); const c = (st.codes || []).shift(); return c ? J(c, { message: st.why || "errore" }) : J(200, 5); }
    if (k === "rpc/my_referrals") return st.refFail-- > 0 ? J(500, {}) : J(200, 5);
    if (k === "season_winners") { if (st.slow) await new Promise(z => setTimeout(z, st.slow)); return st.down === lg ? r.abort() : J(200, [{ season: "2026-W51", team: lg === "serie-a" ? "Lazio" : "Bari", pts: 10, fans: 1, mvp_nick: "x", mvp_pts: 1 }]); }
    if (k === "rpc/post_taunt" && st.noTaunt) return r.abort();
    if (st.google && k === "user") return J(200, { id: UID, email: "x@y.it", is_anonymous: false });
    if (st.google && k === "players") return J(200, [{ nick: "Vecchio", team: "Bari" }]);
    if (st.google && k === "rpc/my_ref_code") return J(200, "nuovo");
    return J(200, k.startsWith("rpc/") ? null : []);
  });
  const p = await ctx.newPage(); p.on("pageerror", e => st.errs.push(e.message));
  if (o.lang) await p.addInitScript(l => localStorage.getItem("cucchiaio.settings") || localStorage.setItem("cucchiaio.settings", JSON.stringify({ lang: l })), o.lang);
  if (!o.fresh) await p.addInitScript(uid => { const s = (k, v) => localStorage.getItem(k) === null && localStorage.setItem(k, JSON.stringify(v));
    s("cucchiaio.teamName", "Lazio"); s("cucchiaio.nick", "Prova"); s("pm.howSeen", true); s("pm.gpop", true); s("pm.appInv", 2); s("cucchiaio.stats", { games: 12 });
    s("pm.session", { at: "t", rt: "r", exp: Date.now() + 3e6, uid }); }, UID);
  await p.goto("https://game.test/"); await p.waitForTimeout(1500);
  return { p, st, g: s => p.evaluate(x => window.__g(x), s), wait: ms => p.waitForTimeout(ms), close: async () => { assert.deepStrictEqual(st.errs, [], "errori nella pagina"); await ctx.close(); } };
}
const GAME = 'srvSubmit("Lazio",{localId:"x",score:900,shots:4,goals:3,perfect:0,top:0,bestStreak:3},60)';
const tests = {
  "un errore passeggero non butta la partita": async () => { for (const c of [401, 404, 429, 500]) { const t = await open({ codes: [c, c, c, c, c, c] }); await t.g(GAME); await t.wait(600); assert.equal(await t.g('store.get("pm.queue",[]).length'), 1, "errore " + c); await t.close(); } },
  "una partita non valida si toglie e si segnala": async () => { const t = await open({ codes: [400], why: "bad score" }); await t.g(GAME); await t.wait(600); assert.equal(await t.g('store.get("pm.queue",[]).length'), 0); assert.equal(await t.g("window.__errs.length"), 1); await t.close(); },
  "\"too fast\" fa aspettare la partita": async () => { const t = await open({ codes: Array(9).fill(400), why: "too fast" }); await t.g(GAME); await t.wait(600); assert.equal(await t.g('store.get("pm.queue",[]).length'), 1); await t.close(); },
  "cambio di serie mentre carica": async () => { const t = await open(); t.st.slow = 500; await t.g("srvLoad()&&0"); await t.g('setLeague("serie-b")'); await t.wait(1800); assert.equal(await t.g("srv.league"), "serie-b"); assert.equal(await t.g("srv.winners[0].team"), "Bari"); await t.close(); },
  "ritorno in A dopo una B senza rete": async () => { const t = await open(); t.st.down = "serie-b"; await t.g('setLeague("serie-b")'); await t.wait(700); await t.g('setLeague("serie-a")'); await t.wait(900); assert.equal(await t.g("srv.winners.length"), 1); await t.close(); },
  "senza rete non si gira a vuoto": async () => { const t = await open(); t.st.down = "serie-b"; t.st.hits.length = 0; await t.g('setLeague("serie-b")'); await t.wait(1500); assert(t.st.hits.length < 20, "richieste: " + t.st.hits.length); await t.close(); },
  "avviso amici solo con un conteggio vero": async () => { const t = await open({ refFail: 1 }); await t.g("srvRefs()"); await t.wait(1900); assert.equal(await t.g('$("refCard").hidden'), true); await t.close(); },
  "lo sfottò dice «Inviato» solo se è arrivato": async () => { const t = await open({ noTaunt: true }); await t.g(GAME); await t.wait(500); await t.g('SAY.gid = "x", SAY.text = "Forza ragazzi", 0'); await t.g("sendSay()");
    assert.match(await t.g('$("sayHint").textContent'), /Non inviato/); assert.equal(await t.g("SAY.text"), "Forza ragazzi"); t.st.noTaunt = false; await t.g("sendSay()"); assert.match(await t.g('$("sayHint").textContent'), /Inviato alla curva/); await t.close(); },
  "filtro parolacce: frasi pulite sì, insulti no": async () => { const t = await open(); for (const [f, bad] of [["C'è un tifoso in curva", false], ["Raccogliono punti", false], ["Forza Montenegro", false], ["sei un c.o.g.l.i.o.n.e", true], ["n3gro", true], ["che merda", true], ["Dicke Chance", false], ["Der Ball schwankt", false], ["Marsch nach vorn", false], ["Hurra Leute", false], ["Kurz vor Schluss", false], ["Forza nazionale", false], ["Wir sind besser", false], ["Che fico questo gol", false], ["Scunthorpe", false], ["what a prick", true], ["you tosser", true], ["du Arschloch", true], ["Scheiße", true], ["SCHEISSE", true], ["H u r e n s o h n", true], ["fick dich", true], ["Wichser", true], ["verfickt", true], ["sch31ss", true], ["you dick", true]]) assert.equal(await t.g(`badText(${JSON.stringify(f)})`), bad, f); await t.close(); },
  "rientro con Google su un altro telefono": async () => { const t = await open({ google: true }); await t.g('store.set("pm.refCode", "provvisorio"), store.set("pm.refSeen", 0), 0'); await t.g('googleDone({ ok: true, mode: "login", ticket: null })'); await t.wait(2200);
    assert.equal(await t.g("myRefCode()"), "nuovo"); assert.equal(await t.g('$("refCard").hidden'), true, "amici vecchi annunciati come nuovi"); assert.equal(await t.g("LEAGUE + TEAMS[teamIdx][0]"), "serie-cBari"); assert.equal(await t.g('store.get("cucchiaio.nick")'), "Vecchio"); await t.close(); },
  "un link non cambia il profilo del telefono": async () => { const t = await open(), who = () => t.p.evaluate(() => JSON.parse(localStorage["pm.session"]).uid), b64 = x => Buffer.from(JSON.stringify(x)).toString("base64url");
    const go = async (hash, wait) => { await t.p.evaluate(w => localStorage.setItem("pm.gwait", w), JSON.stringify(wait || null)); await t.p.goto("https://game.test/privacy.html"); await t.p.goto("https://game.test/#" + hash); await t.wait(500); }, back = "access_token=x." + b64({ sub: "altro" }) + ".y&refresh_token=z&expires_in=3600";
    await go("trasloco=" + b64({ "pm.session": JSON.stringify({ at: "a", rt: "r", exp: Date.now() + 3e6, uid: "altro" }), "cucchiaio.stats": '{"games":99999}' })); assert.equal(await who(), UID, "vecchio trasloco");
    await go(back); assert.equal(await who(), UID, "accesso mai iniziato"); await go(back, { mode: "link", t: Date.now() - 36e5 }); assert.equal(await who(), UID, "accesso lasciato a metà un'ora fa");
    await go(back, { mode: "link", t: Date.now() - 6e4 }); assert.equal(await who(), "altro", "il ritorno vero da Google deve funzionare"); await t.close(); },
  "carriera e maglie valgono in ogni serie": async () => { const r = (league, team, points, best) => ({ league, team, points, best, games: 10, goals: 5, best_streak: 3 });
    const t = await open({ career: [r("serie-a", "Lazio", 100, 40), r("serie-b", "Bari", 900, 90), r("serie-a", "Bari", 50, 30)] }); assert.deepEqual(await t.g("(c => [c.points, c.best, c.goals])(careerStats())"), [1050, 90, 15]);
    for (const n of ["Lazio", "Palermo", "Bari"]) assert.match(await t.g(`teamIcon("${n}")`), /<svg/, "maglia: " + n); await t.close(); },
  "una richiesta appesa non ferma le altre": async () => { const t = await open(); await t.g("AbortSignal.timeout = (f => () => f.call(AbortSignal, 400))(AbortSignal.timeout), 0"); t.st.hang = "team_week"; await t.g("srvLoad(), 0"); await t.wait(200);
    assert.equal(await t.g("srv.loading"), true); await t.wait(900); assert.equal(await t.g("srv.loading"), false); await t.close(); },
  "un profilo nuovo non risulta salvato con Google": async () => { for (const [code, left] of [[500, "x@y.it"], [400, null]]) { const t = await open(); await t.p.evaluate(() => { localStorage["pm.google"] = '"x@y.it"'; localStorage["pm.session"] = localStorage["pm.session"].replace(/"exp":\d+/, '"exp":1'); });
    t.st.tokenCode = code; await t.p.reload(); await t.wait(900); assert.equal(await t.g('store.get("pm.google", null)'), left, "errore " + code); await t.close(); } },
  "ogni scritta è tradotta in inglese e tedesco": async () => { const t = await open(), src = fs.readFileSync(path.join(root, "index.html"), "utf8");
    const all = [...new Set([...src.matchAll(/\btr\((?:[^"]{0,40} \? )?"([^"]+)"(?: : "([^"]+)")?/g)].flatMap(m => [m[1], m[2]]).filter(x => x && /[a-zà-ù]{3}/i.test(x.replace(/{\w+}/g, ""))))]; assert(all.length > 150, "trovate solo " + all.length + " scritte");
    for (const l of ["en", "de"]) assert.deepEqual(await t.g(`${JSON.stringify(all)}.filter(x => !I18N.${l}[x] && !(x === "{n} {t}"))`), [], l);
    assert.deepEqual(await t.g("Object.keys(I18N.en).filter(k => !I18N.de[k])"), []); assert.deepEqual(await t.g("Object.keys(I18N.de).filter(k => String(k.match(/{\\w+}/g)?.sort()) !== String(I18N.de[k].match(/{\\w+}/g)?.sort()))"), [], "segnaposto"); await t.close(); },
  "alla prima visita si sceglie la lingua, partendo dall'italiano": async () => { const t = await open({ fresh: true }, "iPhone SE landscape", "de"); await t.wait(700); assert.equal(await t.g("LANG"), "it"); assert.equal(await t.g('$("langCard").hidden || $("howVeil").hidden'), false);
    await t.p.click('#langSeg [lang="de"]'); assert.equal(await t.p.textContent("#langOk"), "Weiter"); await t.p.click("#langOk"); assert.equal(await t.g('$("langCard").hidden && !$("howCard").hidden'), true); await t.p.reload(); await t.wait(1500); assert.equal(await t.g("LANG + LEAGUE + teamChosen"), "debundesligafalse", "chi sceglie il tedesco parte dalla Bundesliga"); await t.close();
    const v = await open({}, "Pixel 7 landscape", "en"); assert.equal(await v.g("LANG"), "en", "chi giocava già in inglese resta in inglese"); assert.equal(await v.g('$("howVeil").hidden'), true); await v.close(); },
  "il link tedesco apre in tedesco sulla Bundesliga, senza chiedere la lingua": async () => { const t = await open({ fresh: true }, "iPhone SE landscape", "it"); await t.p.goto("https://game.test/de/index.html"); await t.wait(1500);
    assert.equal(await t.g("LANG + LEAGUE + teamChosen"), "debundesligafalse"); assert.equal(await t.g('$("langCard").hidden && !$("howCard").hidden && !$("howVeil").hidden'), true); await t.g("closeHow()"); await t.p.goto("https://game.test/"); await t.wait(900); assert.equal(await t.g("LANG + LEAGUE"), "debundesliga", "resta in tedesco"); await t.close();
    const v = await open(); await v.p.goto("https://game.test/?lang=de"); await v.wait(900); assert.equal(await v.g("LANG + LEAGUE"), "itserie-a", "chi gioca già in italiano non cambia"); await v.close(); },
  "un link con una squadra tedesca apre il suo campionato": async () => { const t = await open({ fresh: true }, "Pixel 7 landscape", "de"); await t.p.goto("https://game.test/?team=" + encodeURIComponent("St. Pauli") + "&lang=de"); await t.wait(900); assert.equal(await t.g("LANG + LEAGUE + TEAMS[teamIdx][0]"), "debundesliga2St. Pauli"); await t.close(); },
  "Bundesliga aperta: squadre, partita, promozioni": async () => {
    const t = await open({}, "iPhone SE landscape", "de"), src = fs.readFileSync(path.join(root, "supabase/021_bundesliga.sql"), "utf8"), sql = l => src.match(new RegExp(`'${l}' then array\\[(.*)\\]`))[1].split(",").map(x => x.slice(1, -1));
    assert.deepEqual(await t.g("TEAMS_DE.map(x => x[0])"), sql("bundesliga"), "elenco diverso dal server"); assert.deepEqual(await t.g("TEAMS_DE2.map(x => x[0])"), sql("bundesliga2")); assert.deepEqual(await t.g("[...TEAMS_DE, ...TEAMS_DE2].filter(x => !KIT[x[0]])"), []); assert.equal(await t.g("new Set(ALL_TEAMS.map(x => x[0])).size"), 96);
    await t.g('setLeague("bundesliga")'); assert.equal(await t.g("TEAMS.length"), 18); await t.g('$("team-" + TEAMS.findIndex(x => x[0] === "Köln")).click()'); await t.g(GAME.replace("Lazio", "Köln")); await t.wait(500);
    assert.deepEqual([t.st.sent[0].p_league, t.st.sent[0].p_team], ["bundesliga", "Köln"]);
    await t.p.reload(); await t.wait(1500); assert.equal(await t.g("LEAGUE + TEAMS[teamIdx][0]"), "bundesligaKöln");
    const zone = "[...document.querySelectorAll('.zup, .zdown')].map(x => x.className.match(/zup|zdown/)[0]).join()"; await t.g('MEMBERS = { season: isoWeekNow(), map: {}, moved: [], next: null, swaps: { ab: 3, bc: 3, de: 2 } }, renderRanks(), 0'); assert.equal(await t.g(zone), "zdown,zdown", "retrocessioni in Bundesliga");
    await t.g('applyMembers({ season: isoWeekNow(), map: { "Köln": "bundesliga2", Kiel: "bundesliga" }, moved: [], next: null, swaps: { ab: 0, bc: 0, de: 0 } }), 0'); assert.equal(await t.g("LEAGUE + TEAMS.length + TEAMS[teamIdx][0]"), "bundesliga218Köln", "la squadra si segue in 2. Bundesliga"); await t.g('applyMembers({ season: isoWeekNow(), map: {}, moved: [], next: null, swaps: null }), 0');
    await t.g('setLeague("serie-a")'); assert.equal(await t.g("TEAMS[teamIdx][0]"), "Lazio"); assert(await t.g('document.querySelectorAll(".zq").length') > 0); await t.close(); },
  "messaggi «Chiama rinforzi»": async () => { const t = await open();
    const need = (pts, i) => t.g(`(()=>{ MEMBERS={season:isoWeekNow(),swaps:{ab:3,bc:3},map:{}}; const v=${JSON.stringify(pts)}; return teamNeed(TEAMS.map((x,k)=>({name:x[0],pts:v[k]||0})), ${i}); })()`);
    assert.equal(await need([1000, 900], 19), null, "tutti a zero: nessun allarme"); const full = Array.from({ length: 20 }, (_, k) => 30000 - k * 1000);
    assert.match(await need(full, 19), /servono 3100 punti/); assert.match(await need(full, 8), /dall'8° posto/); assert.match(await need([500, 500], 1), /a 10 punti/); await t.close(); },
  "il gioco installato si apre anche con la rete ferma": async () => { let stuck = false;
    const srv = require("http").createServer((q, r) => { const u = q.url.split("?")[0], f = path.join(root, u === "/" ? "index.html" : u); if (u === "/" && stuck) return;
      if (!fs.existsSync(f)) return r.writeHead(404).end(); r.writeHead(200, { "content-type": f.endsWith(".html") ? "text/html" : f.endsWith(".js") ? "text/javascript" : "application/octet-stream" }).end(fs.readFileSync(f)); }).listen(0);
    const url = "http://localhost:" + srv.address().port + "/?app=1", ctx = await b.newContext(), p = await ctx.newPage();
    try { await p.goto(url); await p.evaluate(() => navigator.serviceWorker.register("/sw.js")); await p.waitForFunction(() => navigator.serviceWorker.controller); stuck = true; await p.goto(url, { waitUntil: "domcontentloaded", timeout: 8000 }); assert(await p.evaluate(() => !!document.getElementById("playBtn").onclick)); }
    finally { await ctx.close(); srv.closeAllConnections(); srv.close(); } },
  "una partita intera, fino alla classifica": async () => { for (const [d, lang] of [["Pixel 7 landscape", "it"], ["iPhone SE landscape", "en"], ["iPad Mini landscape", "de"]]) {
      const t = await open({ lang }, d, lang); await t.g("leagueOpen = () => true, renderHome()"); await t.p.click("#playBtn"); await t.wait(700);
      for (const id of ["soundBtn", "pauseBtn"]) await t.p.click("#" + id, { timeout: 2000 });   // visible and really under the finger
      assert.equal(await t.g('$("pauseScreen").hidden'), false, d + ": la pausa non si apre"); await t.p.click("#resumeBtn"); await t.wait(300);
      for (let i = 0; i < 90 && await t.g('$("overScreen").hidden'); i++) { if (await t.g('phase === "hold" && !sim.kicked')) { await t.p.mouse.move(400, 200); await t.p.mouse.down(); await t.wait(200 + (i % 3) * 120); await t.p.mouse.up(); } await t.wait(350); }
      assert.equal(await t.g('$("overScreen").hidden'), false, d + ": la partita non finisce"); await t.wait(900);
      assert.equal(t.st.sent.length, 1, d + ": invii"); const s = t.st.sent[0]; assert(s.p_shots - s.p_goals === 3 && s.p_duration > 3 && s.p_nick === "Prova", JSON.stringify(s));
      assert.equal(await t.g('store.get("cucchiaio.stats",{}).games'), 13);
      if (process.argv[2]) await t.p.screenshot({ path: path.join(process.argv[2], "fine_" + d.split(" ")[0] + ".png") });
      await t.g("startDemo(), $('overScreen').hidden = true, $('startScreen').hidden = false, 0");
      for (const id of ["rankBtn", "histHomeBtn", "tauntBtn", "profileBtn", "settingsBtn"]) if (await t.g(`!!$("${id}")`)) { await t.g(`$("${id}").click()`); await t.wait(250); await t.g('document.querySelectorAll(".screen").forEach(x => x.hidden = x.id !== "startScreen")'); }
      await t.close(); } }
};
(async () => { b = await chromium.launch(); let bad = 0;
  for (const [n, f] of Object.entries(tests)) try { await f(); console.log("ok   ", n); } catch (e) { bad++; console.log("ERRORE", n, "→", e.message.split("\n").slice(0, 6).join(" ")); }
  await b.close(); console.log(bad ? bad + " prove fallite" : "tutto a posto"); process.exit(bad ? 1 : 0); })();
