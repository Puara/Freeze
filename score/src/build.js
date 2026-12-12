var SRC = ROOT + "/src/";
var DSP = SRC + "dsp/";
var OUT = ROOT + "/build/stage1.score";

var VST3 = "4cc30435-3237-4e94-a79e-1c2bd6b724a1";
var TIME_MACHINE = "7F8A9B0C1D2E3F4A5B6C7D8E9F0A1B2C";
var HASEGAWA = "B4D2C8F16A3E4B5D9C7F2E8A1D0B3F6C";

var RIGHT_HAND = "AMIWrist_001";
var LEFT_HAND = "AMIWrist_002";

var SECTIONS = [
  ["S1_Freeze", "90s"],
  ["S2_Granulation", "90s"],
  ["S3_Fallaway_Bass", "90s"],
  ["S4_Virtual_fundamental", "90s"],
  ["S5_Rotation", "90s"],
  ["S6_Coda", "60s"]
];

var failed = false;

function need(obj, what) {
  if (!obj) {
    console.log("BUILD ERROR: " + what);
    failed = true;
  }
  return obj;
}

function tag(proc, marker) {
  Score.setComment(proc, "freeze:" + marker);
  return proc;
}

function faust(engine, file, marker, name) {
  var code = Score.readFile(DSP + file);
  if (name) code = code.replace("FADER_NAME", name);
  return tag(need(Score.createProcess(engine, "Faust", code), "faust " + marker), marker);
}

function vst3(engine, uid, marker) {
  return tag(need(Score.createProcess(engine, VST3, uid), "vst3 " + marker), marker);
}

function cable(from, outlet, to, inlet, what) {
  var o = need(Score.outlet(from, outlet), "outlet " + what);
  var i = need(Score.inlet(to, inlet), "inlet " + what);
  if (o && i) need(Score.createCable(o, i), "cable " + what);
}

function control(conductor, outletName, proc, inlet) {
  cable(conductor, outletName, proc, inlet, outletName);
}

Score.createOSCDevice("amiwrist", "127.0.0.1", 8000, 8001);
Score.createOSCDevice("freeze", "127.0.0.1", 9000, 9001);

var root = Score.rootInterval();
Score.setIntervalMaxInfinite(root, true);
var scenario = need(Score.process(root, 0), "root scenario");
var start = Score.startState(scenario);

var engine = need(Score.createIntervalAfter(start, "600s", 0.04), "engine interval");
Score.setName(engine, "Engine");
Score.setIntervalMaxInfinite(engine, true);
Score.enableTrigger(Score.endSync(engine));

var previous = start;
for (var s = 0; s < SECTIONS.length; s++) {
  var itv = need(Score.createIntervalAfter(previous, SECTIONS[s][1], 0.5), SECTIONS[s][0]);
  Score.setName(itv, SECTIONS[s][0]);
  Score.setIntervalMaxInfinite(itv, true);
  Score.setMessages(Score.startState(itv), [{ address: "freeze:/section", value: s + 1 }]);
  Score.enableTrigger(Score.endSync(itv));
  previous = Score.endState(itv);
}
Score.setMessages(previous, [{ address: "freeze:/section", value: 0 }]);

var kit = faust(engine, "kit.dsp", "kit");
var bass = faust(engine, "bass.dsp", "bass");
var b1 = vst3(engine, TIME_MACHINE, "buffer1");
var b2 = vst3(engine, TIME_MACHINE, "buffer2");
var b3 = vst3(engine, TIME_MACHINE, "buffer3");
var b4 = vst3(engine, TIME_MACHINE, "buffer4");
var gran = faust(engine, "granulator.dsp", "granulator");
var hb = vst3(engine, HASEGAWA, "harmonizer-bass");
var hu = vst3(engine, HASEGAWA, "harmonizer-upper");
var f1 = faust(engine, "fader.dsp", "fader1", "Fader 1");
var f3 = faust(engine, "fader.dsp", "fader3", "Fader 3");
var f4 = faust(engine, "fader.dsp", "fader4", "Fader 4");
var master = faust(engine, "master.dsp", "master");
var conductor = tag(need(Score.createProcess(engine, "Javascript", Score.readFile(SRC + "conductor.qml")), "conductor"), "conductor");

if (!failed) {
  Score.setAddress(Score.inlet(kit, 0), "audio:/in/main");
  Score.setAddress(Score.inlet(bass, 0), "audio:/in/5");

  var buffers = [b1, b2, b3, b4];
  for (var b = 0; b < buffers.length; b++) {
    Score.setValue(Score.inlet(buffers[b], 2), 1.0);
    Score.setValue(Score.inlet(buffers[b], 3), 0.5);
    Score.setValue(Score.inlet(buffers[b], 5), (0.5 - 0.05) / 3.95);
  }

  cable(kit, 0, b1, 0, "kit > buffer 1");
  cable(kit, 0, b2, 0, "kit > buffer 2");
  cable(kit, 0, b4, 0, "kit > buffer 4");
  cable(bass, 0, b3, 0, "bass > buffer 3");
  cable(b1, 0, f1, 0, "buffer 1 > fader 1");
  cable(b2, 0, gran, 0, "buffer 2 > granulator");
  cable(b3, 0, hb, 0, "buffer 3 > harmonizer bass");
  cable(b4, 0, hu, 0, "buffer 4 > harmonizer upper");
  cable(hb, 0, f3, 0, "harmonizer bass > fader 3");
  cable(hu, 0, f4, 0, "harmonizer upper > fader 4");
  cable(f1, 0, master, 0, "fader 1 > master");
  cable(gran, 0, master, 0, "granulator > master");
  cable(f3, 0, master, 0, "fader 3 > master");
  cable(f4, 0, master, 0, "fader 4 > master");

  var silent = [kit, bass, b1, b2, b3, b4, gran, hb, hu, f1, f3, f4];
  for (var p = 0; p < silent.length; p++) Score.setPropagate(Score.outlet(silent[p], 0), false);

  Score.setAddress(Score.inlet(conductor, "section"), "freeze:/section");
  Score.setAddress(Score.inlet(conductor, "panic"), "freeze:/panic");
  Score.setAddress(Score.inlet(conductor, "cmd"), "freeze:/cmd");
  Score.setAddress(Score.inlet(conductor, "rh accl"), "amiwrist:/" + RIGHT_HAND + "/accl");
  Score.setAddress(Score.inlet(conductor, "rh ypr"), "amiwrist:/" + RIGHT_HAND + "/ypr");
  Score.setAddress(Score.inlet(conductor, "lh accl"), "amiwrist:/" + LEFT_HAND + "/accl");
  Score.setAddress(Score.inlet(conductor, "lh ypr"), "amiwrist:/" + LEFT_HAND + "/ypr");
  Score.setAddress(Score.outlet(conductor, "log"), "freeze:/log");

  control(conductor, "b1 freeze", b1, 1);
  control(conductor, "b1 pitch", b1, 4);
  control(conductor, "b2 freeze", b2, 1);
  control(conductor, "b3 freeze", b3, 1);
  control(conductor, "b3 pitch", b3, 4);
  control(conductor, "b4 freeze", b4, 1);
  control(conductor, "b1 gain", f1, "gain");
  control(conductor, "b3 gain", f3, "gain");
  control(conductor, "b4 gain", f4, "gain");
  control(conductor, "gran gain", gran, "gain");
  control(conductor, "gran pitch", gran, "pitch");
  control(conductor, "master gain", master, "gain");
}

if (failed) {
  console.log("BUILD FAILED");
  Qt.exit(4);
} else {
  Score.saveAs(OUT);
  console.log("BUILD OK " + OUT);
  Qt.exit(0);
}
