import Score 1.0

Script {
  ValueInlet { id: sectionIn; objectName: "section" }
  ValueInlet { id: panicIn; objectName: "panic" }
  ValueInlet { id: cmdIn; objectName: "cmd" }
  ValueInlet { id: rhAccl; objectName: "rh accl" }
  ValueInlet { id: rhYpr; objectName: "rh ypr" }
  ValueInlet { id: lhAccl; objectName: "lh accl" }
  ValueInlet { id: lhYpr; objectName: "lh ypr" }

  ValueOutlet { id: b1Freeze; objectName: "b1 freeze" }
  ValueOutlet { id: b1Pitch; objectName: "b1 pitch" }
  ValueOutlet { id: b1Gain; objectName: "b1 gain" }
  ValueOutlet { id: b2Freeze; objectName: "b2 freeze" }
  ValueOutlet { id: b3Freeze; objectName: "b3 freeze" }
  ValueOutlet { id: b3Pitch; objectName: "b3 pitch" }
  ValueOutlet { id: b3Gain; objectName: "b3 gain" }
  ValueOutlet { id: b4Freeze; objectName: "b4 freeze" }
  ValueOutlet { id: b4Gain; objectName: "b4 gain" }
  ValueOutlet { id: granGain; objectName: "gran gain" }
  ValueOutlet { id: granPitch; objectName: "gran pitch" }
  ValueOutlet { id: hb1; objectName: "hb partial 1" }
  ValueOutlet { id: hb2; objectName: "hb partial 2" }
  ValueOutlet { id: hb3; objectName: "hb partial 3" }
  ValueOutlet { id: hb4; objectName: "hb partial 4" }
  ValueOutlet { id: hbLow; objectName: "hb low" }
  ValueOutlet { id: hbHigh; objectName: "hb high" }
  ValueOutlet { id: hbStop; objectName: "hb stop" }
  ValueOutlet { id: hbMix; objectName: "hb mix" }
  ValueOutlet { id: hu1; objectName: "hu partial 1" }
  ValueOutlet { id: hu2; objectName: "hu partial 2" }
  ValueOutlet { id: hu3; objectName: "hu partial 3" }
  ValueOutlet { id: hu4; objectName: "hu partial 4" }
  ValueOutlet { id: hu5; objectName: "hu partial 5" }
  ValueOutlet { id: hu6; objectName: "hu partial 6" }
  ValueOutlet { id: hu7; objectName: "hu partial 7" }
  ValueOutlet { id: hu8; objectName: "hu partial 8" }
  ValueOutlet { id: hu9; objectName: "hu partial 9" }
  ValueOutlet { id: hu10; objectName: "hu partial 10" }
  ValueOutlet { id: hu11; objectName: "hu partial 11" }
  ValueOutlet { id: hu12; objectName: "hu partial 12" }
  ValueOutlet { id: huLow; objectName: "hu low" }
  ValueOutlet { id: huHigh; objectName: "hu high" }
  ValueOutlet { id: huStop; objectName: "hu stop" }
  ValueOutlet { id: huMix; objectName: "hu mix" }
  ValueOutlet { id: masterGain; objectName: "master gain" }
  ValueOutlet { id: logOut; objectName: "log" }

  property var cfg: ({
    elevAxis: 1,
    elevSign: 1,
    elevRangeDeg: 60,
    elevSmoothMs: 120,
    rollAxis: 2,
    rollSign: 1,
    rollMinDeg: -90,
    rollMaxDeg: 90,
    jabThresholdG: 2.0,
    jabWindow: 4,
    jabRefractoryMs: 400,
    jabOut: { axis: 1, sign: 1 },
    jabDown: { axis: 2, sign: -1 },
    descentDrop: 0.9,
    descentWindowMs: 600,
    descentRefractoryMs: 1500,
    pitchOctaves: 1,
    granSemitones: 12,
    granLevel: 0.8,
    granFadeMs: 3000,
    bufferLevel: 1.0,
    fallawayMs: 6000,
    fallawayRatio: 0.5,
    bassLevel: 0.9,
    bassRatio: 0.5,
    bassPartials: 3,
    bassLow: 2,
    bassHigh: 7,
    bassMix: 0.5,
    bassRatios: [0.5, 0.5625, 0.625, 0.6875, 0.75, 0.8125, 0.875, 0.9375, 1.0],
    bassStepMinMs: 4000,
    bassStepMaxMs: 9000,
    bassGlideMs: 1500,
    upperLevel: 0.9,
    upperLow: 13,
    upperHigh: 34,
    upperMinPartials: 5,
    upperMaxPartials: 11,
    upperMix: 0.7,
    codaSwellMs: 20000,
    codaFadeMs: 30000
  })

  property var st: null
  property bool panicPending: false

  function clamp(x, lo, hi) { return Math.min(hi, Math.max(lo, x)); }
  function quant(x) { return Math.round(x * 1000) / 1000; }
  function isList(v) { return v !== undefined && v !== null && typeof v === "object" && typeof v.length === "number"; }
  function toVec(v) {
    if (v === undefined || v === null) return null;
    if (typeof v.x === "number") return [v.x, v.y, v.z];
    if (isList(v) && v.length >= 3) return [Number(v[0]), Number(v[1]), Number(v[2])];
    return null;
  }
  function randInt(lo, hi) { return lo + Math.floor(Math.random() * (hi - lo + 1)); }
  function tmPitch(ratio) { return quant(clamp((ratio - 0.5) / 1.5, 0, 1)); }
  function rank(r) { return quant((clamp(r, 1, 34) - 1) / 33); }
  function elevRatio(e) { return Math.pow(2, e * cfg.pitchOctaves); }

  function note() {
    var args = [];
    for (var i = 0; i < arguments.length; i++) args.push(arguments[i]);
    if (st.logs.length < 64) st.logs.push(args);
  }

  function send(o, v) {
    var k = o.objectName;
    if (st.sent[k] === v) return;
    st.sent[k] = v;
    o.value = v;
  }

  function later(fn) { st.next.push(fn); }

  function runScheduled() {
    var jobs = st.next;
    st.next = [];
    for (var i = 0; i < jobs.length; i++) jobs[i]();
  }

  function newHand() {
    return { win: [], gravity: 0, lastJab: -1e9, lastDescent: -1e9, elev: 0, elevRaw: 0, rollDeg: 0, hist: [], has: false };
  }

  function reset(t) {
    st = {
      t: t,
      section: 0,
      sent: {},
      next: [],
      logs: [],
      ramps: {},
      frozen: [false, false, false, false],
      hands: { rh: newHand(), lh: newHand() },
      hb: { toggles: [hb1, hb2, hb3, hb4], stop: hbStop, mix: hbMix, mixOn: cfg.bassMix, open: 0 },
      hu: { toggles: [hu1, hu2, hu3, hu4, hu5, hu6, hu7, hu8, hu9, hu10, hu11, hu12], stop: huStop, mix: huMix, mixOn: cfg.upperMix, open: 0 },
      huCount: 0,
      bassNext: 0,
      bassRatio: cfg.bassRatio
    };
  }

  function initialValues() {
    for (var i = 1; i <= 4; i++) send(freezeOut(i), 0);
    send(b1Pitch, tmPitch(1));
    send(b3Pitch, tmPitch(cfg.bassRatio));
    send(b1Gain, cfg.bufferLevel);
    send(b3Gain, cfg.bassLevel);
    send(b4Gain, cfg.upperLevel);
    send(granGain, 0);
    send(granPitch, 0);
    send(hbLow, rank(cfg.bassLow));
    send(hbHigh, rank(cfg.bassHigh));
    send(huLow, rank(cfg.upperLow));
    send(huHigh, rank(cfg.upperHigh));
    harmOpen(st.hb, 0);
    harmOpen(st.hu, 0);
    send(hbStop, 0);
    send(huStop, 0);
    send(masterGain, 1);
  }

  function freezeOut(i) { return [b1Freeze, b2Freeze, b3Freeze, b4Freeze][i - 1]; }

  function setFreeze(i, on) {
    st.frozen[i - 1] = on;
    send(freezeOut(i), on ? 1 : 0);
  }

  function freezeBuffer(i) {
    cancelRamps("b" + i);
    if (st.frozen[i - 1]) {
      setFreeze(i, false);
      later(function() { setFreeze(i, true); });
    } else {
      setFreeze(i, true);
    }
    note("b" + i, "freeze");
  }

  function choke(i) {
    cancelRamps("b" + i);
    setFreeze(i, false);
    note("b" + i, "choke");
  }

  function harmOpen(h, n) {
    for (var i = 0; i < h.toggles.length; i++) send(h.toggles[i], i < n ? 1 : 0);
    send(h.mix, n > 0 ? h.mixOn : 0);
    h.open = n;
  }

  function harmReset(h, after) {
    harmOpen(h, 0);
    send(h.stop, 1);
    later(function() {
      send(h.stop, 0);
      if (after) later(after);
    });
  }

  function ramp(key, from, to, dur, apply, done) {
    st.ramps[key] = { from: from, to: to, t0: st.t, dur: dur, apply: apply, done: done };
    apply(from);
  }

  function runRamps(t) {
    for (var k in st.ramps) {
      var r = st.ramps[k];
      var x = r.dur <= 0 ? 1 : clamp((t - r.t0) / r.dur, 0, 1);
      r.apply(r.from + (r.to - r.from) * x);
      if (x >= 1) {
        delete st.ramps[k];
        if (r.done) r.done();
      }
    }
  }

  function cancelRamps(prefix) {
    for (var k in st.ramps) if (k.indexOf(prefix) === 0) delete st.ramps[k];
  }

  function rampActive(key) { return st.ramps[key] !== undefined; }

  function currentGain(o, fallback) {
    var v = st.sent[o.objectName];
    return typeof v === "number" ? v : fallback;
  }

  function fallaway() {
    if (!st.frozen[0]) return;
    var r0 = Math.log(elevRatio(st.hands.rh.elev)) / Math.LN2;
    var r1 = Math.log(cfg.fallawayRatio) / Math.LN2;
    var g0 = Math.sqrt(currentGain(b1Gain, cfg.bufferLevel));
    ramp("b1pitch", r0, r1, cfg.fallawayMs, function(v) { send(b1Pitch, tmPitch(Math.pow(2, v))); });
    ramp("b1gain", g0, 0, cfg.fallawayMs, function(v) { send(b1Gain, quant(v * v)); }, function() {
      choke(1);
      send(b1Gain, cfg.bufferLevel);
      send(b1Pitch, tmPitch(1));
    });
    note("b1", "fallaway");
  }

  function startBass() {
    freezeBuffer(3);
    st.bassRatio = cfg.bassRatio;
    send(b3Pitch, tmPitch(cfg.bassRatio));
    send(b3Gain, cfg.bassLevel);
    send(hbLow, rank(cfg.bassLow));
    send(hbHigh, rank(cfg.bassHigh));
    var open = function() { harmOpen(st.hb, cfg.bassPartials); note("bass", "partials", cfg.bassPartials); };
    if (st.hb.open > 0) harmReset(st.hb, open);
    else later(open);
  }

  function stopBass() {
    harmReset(st.hb);
    choke(3);
  }

  function bassWander(t) {
    if (!st.frozen[2] || t < st.bassNext) return;
    var choices = cfg.bassRatios.filter(function(r) { return r !== st.bassRatio; });
    var target = choices[randInt(0, choices.length - 1)];
    var from = Math.log(st.bassRatio) / Math.LN2;
    var to = Math.log(target) / Math.LN2;
    st.bassRatio = target;
    ramp("b3pitch", from, to, cfg.bassGlideMs, function(v) { send(b3Pitch, tmPitch(Math.pow(2, v))); });
    st.bassNext = t + randInt(cfg.bassStepMinMs, cfg.bassStepMaxMs);
    note("bass", "ratio", target);
  }

  function openUpper() {
    freezeBuffer(4);
    send(b4Gain, cfg.upperLevel);
    send(huLow, rank(cfg.upperLow));
    send(huHigh, rank(cfg.upperHigh));
    var n = randInt(cfg.upperMinPartials, cfg.upperMaxPartials);
    var open = function() { harmOpen(st.hu, n); note("upper", "partials", n); };
    if (st.hu.open > 0) harmReset(st.hu, open);
    else later(open);
  }

  function closeUpper() {
    harmReset(st.hu);
    choke(4);
  }

  function rotation(h) {
    if (!h.has) return;
    var x = clamp((h.rollDeg - cfg.rollMinDeg) / (cfg.rollMaxDeg - cfg.rollMinDeg), 0, 1) * 11 + 1;
    var c = st.huCount;
    if (c === 0 || Math.abs(x - c) > 0.6) c = clamp(Math.round(x), 1, 12);
    if (c === st.huCount) return;
    st.huCount = c;
    if (c === 1) harmReset(st.hu, function() { harmOpen(st.hu, 1); });
    else harmOpen(st.hu, c);
    note("upper", "count", c);
  }

  function allOff() {
    st.ramps = {};
    for (var i = 1; i <= 4; i++) setFreeze(i, false);
    harmReset(st.hb);
    harmReset(st.hu);
    st.huCount = 0;
    send(granGain, 0);
    send(b1Gain, cfg.bufferLevel);
    send(b1Pitch, tmPitch(1));
    send(b3Gain, cfg.bassLevel);
    send(b4Gain, cfg.upperLevel);
  }

  function coda() {
    for (var i = 1; i <= 4; i++) if (!st.frozen[i - 1]) freezeBuffer(i);
    var up = function(key, o, from, to) {
      ramp(key, from, to, cfg.codaSwellMs, function(v) { send(o, quant(v)); });
    };
    up("b1gain", b1Gain, currentGain(b1Gain, 0), cfg.bufferLevel);
    up("gran", granGain, currentGain(granGain, 0), cfg.granLevel);
    up("b3gain", b3Gain, currentGain(b3Gain, 0), cfg.bassLevel);
    up("b4gain", b4Gain, currentGain(b4Gain, 0), cfg.upperLevel);
    ramp("swell", 0, 1, cfg.codaSwellMs, function(v) {}, function() {
      ramp("master", 1, 0, cfg.codaFadeMs, function(v) { send(masterGain, quant(v * v)); }, function() {
        allOff();
        note("coda", "end");
      });
      note("coda", "fade");
    });
    note("coda", "swell");
  }

  function enterSection(s) {
    if (s === st.section) return;
    st.section = s;
    note("section", s);
    if (s === 0) {
      allOff();
      return;
    }
    if (s === 1) {
      send(masterGain, 1);
      send(b1Gain, cfg.bufferLevel);
    } else if (s === 2) {
      ramp("gran", currentGain(granGain, 0), cfg.granLevel, 2000, function(v) { send(granGain, quant(v)); });
    } else if (s === 3) {
      ramp("gran", currentGain(granGain, 0), 0, cfg.granFadeMs, function(v) { send(granGain, quant(v)); }, function() { choke(2); });
      send(b1Pitch, tmPitch(1));
      send(b1Gain, cfg.bufferLevel);
    } else if (s === 4) {
      st.bassNext = st.t + 1000;
    } else if (s === 5) {
      if (!st.frozen[3]) freezeBuffer(4);
      send(huLow, rank(cfg.upperLow));
      send(huHigh, rank(cfg.upperHigh));
      send(b4Gain, cfg.upperLevel);
      st.huCount = 0;
      if (currentGain(granGain, 0) === 0) ramp("gran", 0, cfg.granLevel, 2000, function(v) { send(granGain, quant(v)); });
    } else if (s === 6) {
      coda();
    }
  }

  function gesture(hand, kind) {
    var s = st.section;
    if (s === 0 || s === 6) return;
    if (hand === "rh" && kind === "jabout") {
      if (s === 4) openUpper();
      else freezeBuffer(1);
    } else if (hand === "rh" && kind === "jabdown") {
      if (s === 4) closeUpper();
      else choke(1);
    } else if (hand === "rh" && kind === "descent") {
      if (s === 3) fallaway();
    } else if (hand === "lh" && kind === "jabout") {
      if (s === 2 || s === 5) freezeBuffer(2);
      else if (s === 3) startBass();
    } else if (hand === "lh" && kind === "jabdown") {
      if (s === 2 || s === 5) choke(2);
      else if (s === 3 || s === 4) stopBass();
    }
  }

  function matches(spec, axis, sign) {
    return spec.axis === axis && (spec.sign === 0 || spec.sign === sign);
  }

  function detectJab(name, h, a, t) {
    var mag = Math.sqrt(a[0] * a[0] + a[1] * a[1] + a[2] * a[2]);
    h.gravity = h.gravity === 0 ? mag : h.gravity + (mag - h.gravity) * 0.02;
    var unit = h.gravity > 4 ? 9.80665 : 1;
    h.win.push([a[0] / unit, a[1] / unit, a[2] / unit]);
    if (h.win.length > cfg.jabWindow) h.win.shift();
    if (h.win.length < 2 || t - h.lastJab < cfg.jabRefractoryMs) return;
    var best = -1, range = 0, sign = 0;
    for (var ax = 0; ax < 3; ax++) {
      var lo = Infinity, hi = -Infinity, iLo = 0, iHi = 0;
      for (var i = 0; i < h.win.length; i++) {
        var v = h.win[i][ax];
        if (v < lo) { lo = v; iLo = i; }
        if (v > hi) { hi = v; iHi = i; }
      }
      if (hi - lo > range) {
        range = hi - lo;
        best = ax;
        sign = iLo < iHi ? 1 : -1;
      }
    }
    if (range < cfg.jabThresholdG) return;
    h.lastJab = t;
    h.win = [];
    var kind = matches(cfg.jabOut, best, sign) ? "jabout" : (matches(cfg.jabDown, best, sign) ? "jabdown" : "");
    note(name, "jab", best, sign, quant(range), kind);
    if (kind !== "") gesture(name, kind);
  }

  function detectDescent(name, h, t) {
    if (h.hist.length === 0 || t - h.lastDescent < cfg.descentRefractoryMs) return;
    var top = -Infinity;
    for (var i = 0; i < h.hist.length; i++) top = Math.max(top, h.hist[i][1]);
    if (top - h.elev < cfg.descentDrop) return;
    h.lastDescent = t;
    h.hist = [];
    note(name, "descent");
    gesture(name, "descent");
  }

  function readHand(name, accl, ypr, t, dt) {
    var h = st.hands[name];
    var o = toVec(ypr);
    if (o !== null) {
      h.has = true;
      h.elevRaw = clamp(o[cfg.elevAxis] * cfg.elevSign / cfg.elevRangeDeg, -1, 1);
      h.rollDeg = o[cfg.rollAxis] * cfg.rollSign;
    }
    h.elev += (h.elevRaw - h.elev) * (1 - Math.exp(-dt / cfg.elevSmoothMs));
    h.hist.push([t, h.elev]);
    while (h.hist.length > 0 && t - h.hist[0][0] > cfg.descentWindowMs) h.hist.shift();
    var a = toVec(accl);
    if (a !== null) detectJab(name, h, a, t);
    detectDescent(name, h, t);
  }

  function command(v) {
    var a = isList(v) ? v : [v];
    var hand = String(a[0]);
    var kind = a.length > 1 ? String(a[1]) : "";
    note("cmd", hand, kind);
    if (hand === "panic") panicPending = true;
    if (hand !== "rh" && hand !== "lh") return;
    var h = st.hands[hand];
    if (kind === "elev") {
      h.elevRaw = clamp(Number(a[2]), -1, 1);
      h.has = true;
    } else if (kind === "roll") {
      h.rollDeg = Number(a[2]);
      h.has = true;
    } else {
      gesture(hand, kind);
    }
  }

  function continuous(t) {
    var s = st.section, rh = st.hands.rh, lh = st.hands.lh;
    if ((s === 1 || s === 2 || s === 5) && !rampActive("b1pitch")) send(b1Pitch, tmPitch(elevRatio(rh.elev)));
    if (s === 2 && !rampActive("b1gain")) send(b1Gain, quant(clamp((rh.elev + 1) / 2, 0, 1) * cfg.bufferLevel));
    if (s === 2 || s === 5) send(granPitch, quant(lh.elev * cfg.granSemitones));
    if (s === 4) bassWander(t);
    if (s === 5) rotation(rh);
  }

  tick: function(token, state) {
    var t = 1000 * (token.date * state.model_to_physical) / state.sample_rate;
    if (st === null || t < st.t) {
      reset(t);
      initialValues();
      note("conductor", "ready");
    }
    var dt = Math.max(0, t - st.t);
    st.t = t;
    runScheduled();
    if (typeof sectionIn.value !== "undefined") enterSection(Math.round(Number(sectionIn.value)));
    if (typeof cmdIn.value !== "undefined") command(cmdIn.value);
    if (panicIn.values.length > 0) panicPending = true;
    if (panicPending) {
      panicPending = false;
      allOff();
      note("panic");
    }
    readHand("rh", rhAccl.value, rhYpr.value, t, dt);
    readHand("lh", lhAccl.value, lhYpr.value, t, dt);
    continuous(t);
    runRamps(t);
    if (st.logs.length > 0) logOut.value = st.logs.shift();
  }
}
