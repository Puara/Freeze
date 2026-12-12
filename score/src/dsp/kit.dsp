declare name "Kit bus";
import("stdfaust.lib");

kick = hslider("1 kick", 0.3, 0, 2, 0.01) : si.smoo;
snare = hslider("2 snare", 1.0, 0, 2, 0.01) : si.smoo;
tom1 = hslider("3 tom 1", 0.8, 0, 2, 0.01) : si.smoo;
tom2 = hslider("4 tom 2", 0.8, 0, 2, 0.01) : si.smoo;
ftom = hslider("5 floor tom", 0.8, 0, 2, 0.01) : si.smoo;
ohr = hslider("6 overhead R", 0.5, 0, 2, 0.01) : si.smoo;
ohl = hslider("7 overhead L", 0.5, 0, 2, 0.01) : si.smoo;

process = *(kick), *(snare), *(tom1), *(tom2), *(ftom), *(ohr), *(ohl) :> _ <: _, _;
