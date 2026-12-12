var OUT = ROOT + "/freeze.score";

var engine = Score.find("Engine");
if (!engine) {
  console.log("FINALIZE ERROR: no Engine interval");
  Qt.exit(5);
} else {
  var n = Score.processes(engine);
  for (var i = 0; i < n; i++) {
    var p = Score.process(engine, i);
    console.log("PROCESS " + i + " inlets=" + Score.inlets(p) + " outlets=" + Score.outlets(p));
  }
  Score.saveAs(OUT);
  console.log("FINALIZE OK " + OUT);
  Qt.exit(0);
}
