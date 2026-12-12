import Score 1.0

Script {
  ValueInlet { id: accl; objectName: "Acceleration 3D" }
  FloatSlider { id: threshold; objectName: "Threshold"; min: 0; max: 50; init: 5 }
  IntSpinBox { id: windowSize; objectName: "Window (samples)"; min: 2; max: 200; init: 10 }
  IntSpinBox { id: minInterval; objectName: "Min interval (ms)"; min: 0; max: 10000; init: 0 }

  ValueOutlet { id: output3d; objectName: "Output 3D" }
  ValueOutlet { id: jabX; objectName: "Jab X" }
  ValueOutlet { id: jabY; objectName: "Jab Y" }
  ValueOutlet { id: jabZ; objectName: "Jab Z" }

  property var axes: null
  property real lastT: -1

  function isList(v) { return v !== undefined && v !== null && typeof v === "object" && typeof v.length === "number"; }
  function toVec(v) {
    if (v === undefined || v === null) return null;
    if (typeof v.x === "number") return [v.x, v.y, v.z];
    if (isList(v) && v.length >= 3) return [Number(v[0]), Number(v[1]), Number(v[2])];
    return null;
  }

  function message(m) { return m !== null && typeof m === "object" && m.value !== undefined ? m.value : m; }

  function newAxis() {
    return { win: [], previous: 0, armed: true, active: false, direction: 0, intensity: 0, last: 0, value: 0 };
  }

  function step(a, x, t) {
    var thr = threshold.value, size = Math.max(2, Math.round(windowSize.value)), gap = Math.round(minInterval.value);
    var trigger = false;
    a.win.push(x);
    while (a.win.length > size) a.win.shift();
    var lo = Math.min.apply(null, a.win), hi = Math.max.apply(null, a.win);
    var range = hi - lo;
    if (a.armed) {
      if (range > thr) {
        trigger = true;
        a.direction = x >= hi ? 1 : (x <= lo ? -1 : (x >= a.previous ? 1 : -1));
        a.intensity = range;
        a.last = t;
        a.armed = false;
        a.active = true;
      }
    } else {
      if (a.active && range > a.intensity) a.intensity = range;
      if (range <= thr) a.active = false;
      if (!a.active && (gap === 0 || t - a.last >= gap)) a.armed = true;
    }
    a.previous = x;
    a.value = a.active ? a.direction * range : 0;
    return trigger;
  }

  tick: function(token, state) {
    var t = 1000 * (token.date * state.model_to_physical) / state.sample_rate;
    if (axes === null || t < lastT) axes = [newAxis(), newAxis(), newAxis()];
    lastT = t;
    var outs = [jabX, jabY, jabZ];
    var samples = accl.values;
    var changed = false;
    for (var i = 0; i < samples.length; i++) {
      var v = toVec(message(samples[i]));
      if (v === null) continue;
      changed = true;
      for (var ax = 0; ax < 3; ax++) {
        if (step(axes[ax], v[ax], t)) outs[ax].value = axes[ax].direction * axes[ax].intensity;
      }
    }
    if (changed) output3d.value = [axes[0].value, axes[1].value, axes[2].value];
  }
}
