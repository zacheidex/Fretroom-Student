package com.fretroom.practice;

import javax.sound.sampled.*;
import java.io.File;

/** Add the actual generated click to a known microphone recording before detection. */
public final class MetronomeProbe {
    private static double leak(short[] ticks, double sample) {
        if (sample < 0 || sample + 1 >= ticks.length) return 0;
        int i = (int) sample;
        double v = (ticks[i] + (ticks[i + 1] - ticks[i]) * (sample - i)) / 32768.0;
        return v + .32 * v * v + .18 * v * v * v;
    }
    public static void main(String[] args) throws Exception {
        int bpm = Integer.parseInt(args[1]), rate = Integer.parseInt(args[2]);
        double gain = Double.parseDouble(args[3]);
        short[] ticks = TremoloMetronome.track(24000, bpm, 35);
        // Calibration is silent, each beat contains a tick, remainder is silent.
        int beats = 0;
        for (int i = 0; i < ticks.length; i++) {
            int beat = (int) Math.floor((i - 48000) * bpm / (60.0 * 24000));
            int start = 48000 + (int) Math.round(beat * 60.0 * 24000 / bpm);
            if (beat < 0 || i - start >= 768) {
                if (ticks[i] != 0) throw new AssertionError("Tick outside beat");
            } else if (i - start == 385) {
                if (Math.abs(ticks[i]) < 1000) throw new AssertionError("Missing tick");
                beats++;
            }
        }
        if (beats != (int) (2 + Math.ceil(35 * bpm / 60.0))) throw new AssertionError("Beat count");

        short[] recorded;
        try (AudioInputStream in = AudioSystem.getAudioInputStream(new File(args[0]))) {
            int sourceRate = (int) in.getFormat().getSampleRate();
            byte[] bytes = in.readAllBytes();
            recorded = new short[(int) Math.floor(bytes.length / 2.0 * rate / sourceRate)];
            for (int i = 0; i < recorded.length; i++) {
                int at = 2 * (int)((long) i * sourceRate / rate);
                recorded[i] = (short)((bytes[at] & 255) | (bytes[at+1] << 8));
            }
        }
        TremoloMetronome.ClickFilter filter = new TremoloMetronome.ClickFilter(rate);
        PulseAnalyzer detector = new PulseAnalyzer(rate, bpm, 4, TremoloMetronome.scoringStart(bpm), true, f -> {});
        int offset = (int) Math.round((TremoloMetronome.scoringStart(bpm) - 1.30) * rate);
        int end = recorded.length + offset; // First note exactly on the first scored beat.
        short[] chunk = new short[rate / 100];
        for (int pos = 0; pos < end; pos += chunk.length) {
            int n = Math.min(end - pos, chunk.length);
            for (int i = 0; i < n; i++) {
                int sample = pos + i, guitar = sample - offset;
                double at = sample * 24000.0 / rate;
                double leakage = leak(ticks, at) + .4 * leak(ticks, at - .027 * 24000) + .18 * leak(ticks, at - .081 * 24000);
                double mix = (guitar < 0 || guitar >= recorded.length ? 0 : recorded[guitar]) + 32768 * gain * leakage;
                chunk[i] = (short)Math.round(Math.max(-32768, Math.min(32767, mix)));
            }
            filter.apply(chunk, n);
            detector.accept(chunk, n);
        }
        System.out.println(detector.hitTimes());
    }
}
