package com.fretroom.practice;

/** One short, narrow-band tick per bass stroke in the P–A–M–I pattern. */
final class TremoloMetronome {
    private static final double TICK_HZ = 3500;

    static final int CALIBRATION_SECONDS = 2;
    static final int COUNT_IN_BEATS = 2;

    static double scoringStart(int bpm) {
        return CALIBRATION_SECONDS + COUNT_IN_BEATS * 60.0 / bpm;
    }

    static short[] track(int rate, int bpm, int practiceSeconds) {
        short[] audio = new short[(int) Math.ceil((scoringStart(bpm) + practiceSeconds) * rate)];
        int length = (int) Math.round(.032 * rate);
        short[] tick = new short[length];
        for (int i = 0; i < length; i++) {
            double envelope = Math.sin(Math.PI * i / (length - 1));
            tick[i] = (short) Math.round(7400 * envelope * envelope * Math.sin(2 * Math.PI * TICK_HZ * i / rate));
        }
        for (int beat = 0; ; beat++) {
            int start = CALIBRATION_SECONDS * rate + (int) Math.round(beat * 60.0 * rate / bpm);
            if (start >= audio.length) break;
            System.arraycopy(tick, 0, audio, start, Math.min(length, audio.length - start));
        }
        return audio;
    }

    /** Reject the speaker tick and its strongest overtone before onset detection.
     *  Keep timing continuous so guitar notes played on a beat can still be scored. */
    static final class ClickFilter {
        private final Biquad[] stages;
        ClickFilter(int rate) {
            stages = new Biquad[]{Biquad.highPass(rate, 75), Biquad.highPass(rate, 75),
                    Biquad.notch(rate, TICK_HZ), Biquad.notch(rate, TICK_HZ),
                    Biquad.notch(rate, TICK_HZ), Biquad.notch(rate, TICK_HZ * 2)};
        }
        void apply(short[] pcm, int count) {
            for (int i = 0; i < count; i++) {
                double value = pcm[i];
                for (Biquad stage : stages) value = stage.process(value);
                pcm[i] = (short) Math.round(Math.max(Short.MIN_VALUE, Math.min(Short.MAX_VALUE, value)));
            }
        }
    }

    private static final class Biquad {
        private final double b0, b1, a1, a2;
        private double z1, z2;
        Biquad(double b0, double b1, double a1, double a2) {
            this.b0 = b0;
            this.b1 = b1;
            this.a1 = a1;
            this.a2 = a2;
        }
        static Biquad notch(int rate, double hz) {
            double w = 2 * Math.PI * hz / rate;
            double alpha = Math.sin(w) / 2;
            double norm = 1 / (1 + alpha);
            double a1 = -2 * Math.cos(w) * norm;
            return new Biquad(norm, a1, a1, (1 - alpha) * norm);
        }
        // Speaker distortion can demodulate the tick into a low-frequency thump.
        static Biquad highPass(int rate, double hz) {
            double w = 2 * Math.PI * hz / rate;
            double alpha = Math.sin(w) / Math.sqrt(2);
            double norm = 1 / (1 + alpha);
            double b0 = (1 + Math.cos(w)) * .5 * norm;
            return new Biquad(b0, -2 * b0, -2 * Math.cos(w) * norm, (1 - alpha) * norm);
        }
        double process(double input) {
            double output = b0 * input + z1;
            z1 = b1 * input - a1 * output + z2;
            z2 = b0 * input - a2 * output;
            return output;
        }
    }
}
