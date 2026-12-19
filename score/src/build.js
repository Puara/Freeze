var SRC = ROOT + "/src/";
var DSP = SRC + "dsp/";
var OUT = ROOT + "/build/stage1.score";

var VST3 = "4cc30435-3237-4e94-a79e-1c2bd6b724a1";
var TIME_MACHINE = "7F8A9B0C1D2E3F4A5B6C7D8E9F0A1B2C";
var HASEGAWA = "B4D2C8F16A3E4B5D9C7F2E8A1D0B3F6C";
var MONO_MIX = "a3b16235-5855-43a6-8a2f-fc7d6f3a8038";
var STEREO_MIXER = "93910fcf-e45a-4eac-ad55-a14b221a12aa";
var GAIN = "6c158669-0f81-41c9-8cc6-45820dcda867";
var PUARA_JAB_3D = "70cf4250-d66e-4a78-824f-4b51fb3d0075";
var PUARA_SWEEP = "d9904404-d706-420a-9013-9fa618746922";
var SPIGOT = "8b75d69b-5ce4-4360-a066-c4a7f37f3353";
var ARRAYMAP = "1fe9c806-b601-4ee0-9fbb-0ab817c4dd87";

var KIT_LEVELS = [0.5, 0.5, 0.8, 0.8, 0.8, 0.5, 0.5];
var KIT_BUS = "audio:/kit";
var JAB = { threshold: 1.9, window: 4, minInterval: 400 };
var DESCENT = { threshold: 54, windowMs: 600, smoothMs: 120, minInterval: 1500, direction: "Down" };

var RIGHT_HAND = "AMIWrist_001";
var LEFT_HAND = "AMIWrist_002";
// One phone through puara-server stands for both hands (see src/input.qml).
// puara-server sends m/s² with gravity, the AMIwrists send g.
var PHONE = "puara:/puara/audience/0";
var PHONE_TO_G = "x / 9.81";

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

function faust(engine, file, marker) {
  var code = Score.readFile(DSP + file);
  return tag(need(Score.createProcess(engine, "Faust", code), "faust " + marker), marker);
}

function vst3(engine, uid, marker) {
  return tag(need(Score.createProcess(engine, VST3, uid), "vst3 " + marker), marker);
}

function native(engine, uuid, marker) {
  return tag(need(Score.createProcess(engine, uuid, ""), "process " + marker), marker);
}

function script(engine, file, marker) {
  return tag(need(Score.createProcess(engine, "Javascript", Score.readFile(SRC + file)), "script " + marker), marker);
}

function set(proc, inlet, value, what) {
  var i = need(Score.inlet(proc, inlet), "inlet " + what);
  if (i) Score.setValue(i, value);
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
Score.createOSCDevice("puara", "127.0.0.1", 9002, 9003);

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

var kitMix = native(engine, MONO_MIX, "kit-mix");
var kitBus = native(engine, STEREO_MIXER, "kit-bus");
var bass = faust(engine, "bass.dsp", "bass");
var b1 = vst3(engine, TIME_MACHINE, "buffer1");
var b2 = vst3(engine, TIME_MACHINE, "buffer2");
var b3 = vst3(engine, TIME_MACHINE, "buffer3");
var b4 = vst3(engine, TIME_MACHINE, "buffer4");
var gran = faust(engine, "granulator.dsp", "granulator");
var hb = vst3(engine, HASEGAWA, "harmonizer-bass");
var hu = vst3(engine, HASEGAWA, "harmonizer-upper");
var f1 = native(engine, GAIN, "fader1");
var f3 = native(engine, GAIN, "fader3");
var f4 = native(engine, GAIN, "fader4");
var master = faust(engine, "master.dsp", "master");
var jabRh = native(engine, PUARA_JAB_3D, "jab-rh");
var jabLh = native(engine, PUARA_JAB_3D, "jab-lh");
var descentRh = native(engine, PUARA_SWEEP, "descent-rh");
var conductor = script(engine, "conductor.qml", "conductor");
var input = script(engine, "input.qml", "input-select");
var phoneG = native(engine, ARRAYMAP, "phone-g");
var gates = {
  "jab-rh-wrist": native(engine, SPIGOT, "jab-rh-wrist"),
  "jab-rh-phone": native(engine, SPIGOT, "jab-rh-phone"),
  "jab-lh-wrist": native(engine, SPIGOT, "jab-lh-wrist"),
  "jab-lh-phone": native(engine, SPIGOT, "jab-lh-phone"),
  "descent-wrist": native(engine, SPIGOT, "descent-wrist"),
  "descent-phone": native(engine, SPIGOT, "descent-phone")
};

if (!failed) {
  for (var m = 0; m < KIT_LEVELS.length; m++) {
    Score.setAddress(Score.inlet(kitMix, m), "audio:/in/" + (m + 1));
    set(kitMix, 8 + m, KIT_LEVELS[m], "kit level " + (m + 1));
  }
  cable(kitMix, 0, kitBus, 0, "kit mix > kit bus left");
  cable(kitMix, 0, kitBus, 1, "kit mix > kit bus right");
  set(kitBus, "Gain 1", 1.0, "kit bus gain 1");
  set(kitBus, "Pan 1", 0.0, "kit bus pan 1");
  set(kitBus, "Gain 2", 1.0, "kit bus gain 2");
  set(kitBus, "Pan 2", 1.0, "kit bus pan 2");
  set(kitBus, "Gain 3", 0.0, "kit bus gain 3");
  set(kitBus, "Gain 4", 0.0, "kit bus gain 4");
  Score.setAddress(Score.outlet(kitBus, 0), KIT_BUS);
  Score.setAddress(Score.inlet(bass, 0), "audio:/in/5");

  var faders = [f1, f3, f4];
  for (var f = 0; f < faders.length; f++) set(faders[f], 1, 1.0, "fader gain");

  var buffers = [b1, b2, b3, b4];
  for (var b = 0; b < buffers.length; b++) {
    Score.setValue(Score.inlet(buffers[b], 2), 1.0);
    Score.setValue(Score.inlet(buffers[b], 3), 0.5);
    Score.setValue(Score.inlet(buffers[b], 5), (0.5 - 0.05) / 3.95);
  }

  Score.setAddress(Score.inlet(b1, 0), KIT_BUS);
  Score.setAddress(Score.inlet(b2, 0), KIT_BUS);
  Score.setAddress(Score.inlet(b4, 0), KIT_BUS);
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

  var silent = [kitMix, kitBus, bass, b1, b2, b3, b4, gran, hb, hu, f1, f3, f4];
  for (var p = 0; p < silent.length; p++) Score.setPropagate(Score.outlet(silent[p], 0), false);

  Score.setAddress(Score.inlet(conductor, "section"), "freeze:/section");
  Score.setAddress(Score.inlet(conductor, "panic"), "freeze:/panic");
  Score.setAddress(Score.inlet(conductor, "cmd"), "freeze:/cmd");
  Score.setAddress(Score.inlet(input, "cmd"), "freeze:/cmd");
  Score.setAddress(Score.inlet(input, "wrist rh ypr"), "amiwrist:/" + RIGHT_HAND + "/ypr");
  Score.setAddress(Score.inlet(input, "wrist lh ypr"), "amiwrist:/" + LEFT_HAND + "/ypr");
  Score.setAddress(Score.inlet(input, "phone orientation"), PHONE + "/orientation");
  Score.setAddress(Score.inlet(input, "phone region"), PHONE + "/region");
  cable(input, "rh ypr", conductor, "rh ypr", "input > conductor rh ypr");
  cable(input, "lh ypr", conductor, "lh ypr", "input > conductor lh ypr");
  cable(input, "info", conductor, "input", "input > conductor log");

  Score.setAddress(Score.inlet(phoneG, "in"), PHONE + "/accel");
  set(phoneG, "Expression", PHONE_TO_G, "phone accel to g");
  Score.setAddress(Score.inlet(gates["jab-rh-wrist"], "Input"), "amiwrist:/" + RIGHT_HAND + "/accl");
  Score.setAddress(Score.inlet(gates["jab-lh-wrist"], "Input"), "amiwrist:/" + LEFT_HAND + "/accl");
  cable(phoneG, 0, gates["jab-rh-phone"], "Input", "phone accel > rh gate");
  cable(phoneG, 0, gates["jab-lh-phone"], "Input", "phone accel > lh gate");
  Score.setAddress(Score.inlet(gates["descent-wrist"], "Input"), "amiwrist:/" + RIGHT_HAND + "/ypr@[1]");
  Score.setAddress(Score.inlet(gates["descent-phone"], "Input"), PHONE + "/orientation@[1]");
  var enable = {
    "jab-rh-wrist": "wrist on", "jab-lh-wrist": "wrist on", "descent-wrist": "wrist on",
    "jab-rh-phone": "phone rh on", "descent-phone": "phone rh on", "jab-lh-phone": "phone lh on"
  };
  for (var g in enable) cable(input, enable[g], gates[g], "Enabled", g + " enable");

  var jabs = [[jabRh, RIGHT_HAND, "rh"], [jabLh, LEFT_HAND, "lh"]];
  for (var j = 0; j < jabs.length; j++) {
    var jp = jabs[j][0], hand = jabs[j][2];
    cable(gates["jab-" + hand + "-wrist"], "Output", jp, "Acceleration 3D", hand + " wrist gate > jab");
    cable(gates["jab-" + hand + "-phone"], "Output", jp, "Acceleration 3D", hand + " phone gate > jab");
    set(jp, "Threshold", JAB.threshold, hand + " jab threshold");
    set(jp, "Window (samples)", JAB.window, hand + " jab window");
    set(jp, "Min interval (ms)", JAB.minInterval, hand + " jab interval");
    cable(jp, "Jab X", conductor, hand + " jab x", hand + " jab x");
    cable(jp, "Jab Y", conductor, hand + " jab y", hand + " jab y");
    cable(jp, "Jab Z", conductor, hand + " jab z", hand + " jab z");
  }

  cable(gates["descent-wrist"], "Output", descentRh, "Input", "wrist gate > descent");
  cable(gates["descent-phone"], "Output", descentRh, "Input", "phone gate > descent");
  set(descentRh, "Threshold", DESCENT.threshold, "descent threshold");
  set(descentRh, "Window (ms)", DESCENT.windowMs, "descent window");
  set(descentRh, "Smoothing (ms)", DESCENT.smoothMs, "descent smoothing");
  set(descentRh, "Min interval (ms)", DESCENT.minInterval, "descent interval");
  set(descentRh, "Direction", DESCENT.direction, "descent direction");
  cable(descentRh, "Sweep", conductor, "rh descent", "rh descent");
  Score.setAddress(Score.outlet(conductor, "log"), "freeze:/log");

  control(conductor, "b1 freeze", b1, 1);
  control(conductor, "b1 pitch", b1, 4);
  control(conductor, "b2 freeze", b2, 1);
  control(conductor, "b3 freeze", b3, 1);
  control(conductor, "b3 pitch", b3, 4);
  control(conductor, "b4 freeze", b4, 1);
  control(conductor, "b1 gain", f1, 1);
  control(conductor, "b3 gain", f3, 1);
  control(conductor, "b4 gain", f4, 1);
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
