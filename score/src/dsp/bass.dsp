declare name "Low tom resonator";
import("stdfaust.lib");

freq = hslider("freq", 90, 30, 400, 0.1) : si.smoo;
focus = hslider("focus", 20, 0.5, 100, 0.1) : si.smoo;
gain = hslider("gain", 1, 0, 8, 0.01) : si.smoo;

process = fi.resonbp(freq, focus, gain) <: _, _;
