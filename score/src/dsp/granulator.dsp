declare name "Granulator";
import("stdfaust.lib");

N = 4;
maxdelay = 131072;

gain = hslider("gain", 0, 0, 2, 0.001) : si.smoo;
pitch = hslider("pitch", 0, -24, 24, 0.01) : si.smoo;
spread = hslider("spread", 3, 0, 12, 0.01);
dmin = hslider("grain min", 0.05, 0.01, 1, 0.001);
dmax = hslider("grain max", 0.3, 0.01, 2, 0.001);
swell = hslider("swell rate", 0.15, 0.01, 2, 0.001);
depth = hslider("swell depth", 0.8, 0, 1, 0.01);

semitones(s) = 2 ^ (s / 12);
rnd(i) = no.noises(2 * N + 1, i);
drift(i) = ba.sAndH(os.lf_imptrain(0.7 + 0.31 * i), rnd(i)) : si.smooth(ba.tau2pole(0.5));

grain(i, x) = x : de.fdelay(maxdelay, d) : *(w)
with {
  dur = dmin + (dmax - dmin) * (0.5 + 0.5 * drift(i));
  ph = ma.frac(os.lf_sawpos(1.0 / dur) + i / N);
  wrap = ph < ph';
  r = semitones(pitch + spread * ba.sAndH(wrap, rnd(N + i)));
  len = dur * ma.SR;
  d = max(0, (r - 1) * len) + 64 + (1 - r) * ph * len;
  w = sin(ma.PI * ph) ^ 2;
};

envelope = (1 - depth) + depth * (0.5 - 0.5 * cos(2 * ma.PI * os.lf_sawpos(swell * (1 + 0.5 * drift(2 * N)))));
pan(i) = (i % 2) * 0.6 + 0.2;
out = gain * envelope * 0.7;

process = + : *(0.5) <: par(i, N, grain(i) <: *(1 - pan(i)), *(pan(i))) :> *(out), *(out);
