declare name "Master";
import("stdfaust.lib");

gain = hslider("gain", 1, 0, 2, 0.001) : si.smoo;
mix = hslider("reverb mix", 0.25, 0, 1, 0.01) : si.smoo;
t60 = hslider("reverb time", 3, 0.5, 12, 0.1);

reverb = re.zita_rev1_stereo(60, 200, 6000, t60, t60 * 0.7, 48000);

process = _, _ <: (*(1 - mix), *(1 - mix)), (reverb : *(mix), *(mix)) :> *(gain), *(gain) : co.limiter_1176_R4_stereo;
