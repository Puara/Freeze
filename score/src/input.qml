import Score 1.0

// Chooses where the gestures come from: the two AMIwrists, or one phone through
// puara-server standing for both hands. The "puara-server" toggle (or
// `/cmd input puara` and `/cmd input amiwrist`) picks the source. On the phone,
// touching the left or right half of the screen picks the hand, which stays
// selected until the other half is touched (`/cmd phone lh` and `/cmd phone rh`
// do the same). The three "on" outlets open the Spigots in front of the gesture
// processes, and the elevation and roll reach the conductor through "rh ypr"
// and "lh ypr".
Script {
  ValueInlet { id: cmdIn; objectName: "cmd" }
  ValueInlet { id: wristRh; objectName: "wrist rh ypr" }
  ValueInlet { id: wristLh; objectName: "wrist lh ypr" }
  ValueInlet { id: phoneOri; objectName: "phone orientation" }
  ValueInlet { id: phoneRegion; objectName: "phone region" }
  Toggle { id: usePhone; objectName: "puara-server"; checked: false }

  ValueOutlet { id: wristOn; objectName: "wrist on" }
  ValueOutlet { id: phoneRhOn; objectName: "phone rh on" }
  ValueOutlet { id: phoneLhOn; objectName: "phone lh on" }
  ValueOutlet { id: rhYpr; objectName: "rh ypr" }
  ValueOutlet { id: lhYpr; objectName: "lh ypr" }
  ValueOutlet { id: info; objectName: "info" }

  // puara-server numbers the regions left to right: with `split: columns`,
  // region 0 is the left half of the screen and region 1 the right half.
  property var cfg: ({ regions: { lh: 0, rh: 1 } })

  property var st: null

  function isList(v) { return v !== undefined && v !== null && typeof v === "object" && typeof v.length === "number"; }

  function note() {
    var args = [];
    for (var i = 0; i < arguments.length; i++) args.push(arguments[i]);
    if (st.logs.length < 16) st.logs.push(args);
  }

  function setPhone(on) {
    if (on === st.phone) return;
    st.phone = on;
    note("input", on ? "puara-server" : "amiwrist");
  }

  function setHand(hand) {
    if (hand === st.hand) return;
    st.hand = hand;
    note("phone", hand);
  }

  function command(v) {
    var a = isList(v) ? v : [v];
    var what = String(a[0]), arg = a.length > 1 ? String(a[1]) : "";
    if (what === "input" && (arg === "puara" || arg === "puara-server")) setPhone(true);
    else if (what === "input" && arg === "amiwrist") setPhone(false);
    else if (what === "phone" && (arg === "rh" || arg === "lh")) setHand(arg);
  }

  function region(v) {
    var r = Math.round(Number(isList(v) ? v[0] : v));
    if (r === cfg.regions.lh) setHand("lh");
    else if (r === cfg.regions.rh) setHand("rh");
  }

  tick: function(token, state) {
    var t = 1000 * (token.date * state.model_to_physical) / state.sample_rate;
    if (st === null || t < st.t) {
      st = { t: t, phone: false, hand: "rh", toggle: undefined, logs: [] };
      note("input", "amiwrist");
    }
    st.t = t;

    // The toggle and the command both switch the source: the last change wins.
    var tv = usePhone.value;
    if (typeof tv !== "undefined" && tv !== null && Boolean(tv) !== st.toggle) {
      st.toggle = Boolean(tv);
      setPhone(st.toggle);
    }
    if (typeof cmdIn.value !== "undefined") command(cmdIn.value);
    var regions = phoneRegion.values;
    for (var i = 0; i < regions.length; i++) region(regions[i].value !== undefined ? regions[i].value : regions[i]);

    wristOn.value = !st.phone;
    phoneRhOn.value = st.phone && st.hand === "rh";
    phoneLhOn.value = st.phone && st.hand === "lh";

    if (!st.phone) {
      if (typeof wristRh.value !== "undefined") rhYpr.value = wristRh.value;
      if (typeof wristLh.value !== "undefined") lhYpr.value = wristLh.value;
    } else if (typeof phoneOri.value !== "undefined") {
      (st.hand === "rh" ? rhYpr : lhYpr).value = phoneOri.value;
    }

    if (st.logs.length > 0) info.value = st.logs.shift();
  }
}
