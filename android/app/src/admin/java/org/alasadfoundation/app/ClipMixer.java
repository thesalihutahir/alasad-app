package org.alasadfoundation.app;

import com.pedro.encoder.input.audio.CustomAudioEffect;

/**
 * Mixes a short sound (the intro's or the outro's) into the microphone's sound, so it is in the
 * stream and in the recording alike. Also mutes the microphone itself, so a muted microphone
 * still lets the sound through. PCM is 16-bit little-endian, the same rate and channels as the
 * microphone (44.1 kHz stereo).
 */
final class ClipMixer extends CustomAudioEffect {
    private volatile short[] clip;
    private volatile int pos;
    private volatile float gain = 0.9f;
    volatile boolean micMuted;

    /** Starts [pcm] from its beginning (replacing one that is playing). */
    void play(byte[] pcm, float gain) {
        final short[] s = new short[pcm.length / 2];
        for (int i = 0; i < s.length; i++) s[i] = (short) ((pcm[2 * i] & 0xff) | (pcm[2 * i + 1] << 8));
        this.gain = gain;
        pos = 0;
        clip = s;
    }

    void stop() {
        clip = null;
    }

    @Override
    public byte[] process(byte[] pcm) {
        final short[] c = clip;
        if (c == null && !micMuted) return pcm;
        final byte[] out = new byte[pcm.length];
        int p = pos;
        final float g = gain;
        for (int i = 0; i + 1 < pcm.length; i += 2) {
            int v = micMuted ? 0 : (short) ((pcm[i] & 0xff) | (pcm[i + 1] << 8));
            if (c != null && p < c.length) v += (int) (c[p++] * g);
            if (v > 32767) v = 32767;
            else if (v < -32768) v = -32768;
            out[i] = (byte) v;
            out[i + 1] = (byte) (v >> 8);
        }
        if (c != null) {
            if (p >= c.length) clip = null;
            else pos = p;
        }
        return out;
    }
}
