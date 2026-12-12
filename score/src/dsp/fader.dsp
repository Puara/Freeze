declare name "FADER_NAME";
import("stdfaust.lib");

gain = hslider("gain", 1, 0, 2, 0.001) : si.smoo;

process = *(gain), *(gain);
