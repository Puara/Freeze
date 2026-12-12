import Score 1.0

Script {
  ValueInlet { id: signal; objectName: "Signal" }
  FloatSlider { id: amount; objectName: "Drop"; min: 0; max: 360; init: 54 }
  IntSpinBox { id: windowMs; objectName: "Window (ms)"; min: 10; max: 10000; init: 600 }
  IntSpinBox { id: smoothMs; objectName: "Smoothing (ms)"; min: 0; max: 5000; init: 120 }
  IntSpinBox { id: minInterval; objectName: "Min interval (ms)"; min: 0; max: 60000; init: 1500 }

  ValueOutlet { id: dropOut; objectName: "Drop" }
  ValueOutlet { id: smoothedOut; objectName: "Smoothed" }

  property var st: null

  function message(m) { return m !== null && typeof m === "object" && m.value !== undefined ? m.value : m; }

  function toNumber(v) {
    if (v === undefined || v === null) return NaN;
    if (typeof v === "object" && typeof v.length === "number") return v.length > 0 ? Number(v[0]) : NaN;
    return Number(v);
  }

  tick: function(token, state) {
    var t = 1000 * (token.date * state.model_to_physical) / state.sample_rate;
    if (st === null || t < st.t) st = { t: t, raw: NaN, smoothed: NaN, hist: [], last: -1e12 };
    var dt = Math.max(0, t - st.t);
    st.t = t;
    var samples = signal.values;
    for (var i = 0; i < samples.length; i++) {
      var x = toNumber(message(samples[i]));
      if (isFinite(x)) st.raw = x;
    }
    if (!isFinite(st.raw)) return;
    if (!isFinite(st.smoothed) || smoothMs.value <= 0) st.smoothed = st.raw;
    else st.smoothed += (st.raw - st.smoothed) * (1 - Math.exp(-dt / smoothMs.value));
    st.hist.push([t, st.smoothed]);
    while (st.hist.length > 0 && t - st.hist[0][0] > windowMs.value) st.hist.shift();
    if (samples.length > 0) smoothedOut.value = st.smoothed;
    if (t - st.last < minInterval.value) return;
    var top = -Infinity;
    for (var k = 0; k < st.hist.length; k++) top = Math.max(top, st.hist[k][1]);
    var fall = top - st.smoothed;
    if (fall < amount.value) return;
    st.last = t;
    st.hist = [];
    dropOut.value = fall;
  }
}
