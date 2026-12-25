package org.alasadfoundation.app;

import android.media.MediaCodec;
import android.media.MediaCodecInfo;
import android.media.MediaExtractor;
import android.media.MediaFormat;
import android.media.MediaMuxer;
import android.os.Handler;
import android.os.Looper;

import java.io.File;
import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import java.util.HashMap;
import java.util.Map;

import io.flutter.plugin.common.BinaryMessenger;
import io.flutter.plugin.common.MethodChannel;

/**
 * Re-encodes a lecture to mono AAC (.m4a) with the phone's own codecs, so uploads
 * are light without bundling an encoder. Same settings as the website's Admin:
 * mono, 44.1 kHz, 64 kbps. Channel "alasad/audio":
 *   probe {path}                        -> {durationMs}
 *   toAac {path, out, bitrate, rate}    -> {durationMs}; progress via "progress" calls (0..1)
 */
final class AudioSlimmer {
    private static final long TIMEOUT_US = 10_000;

    static void register(BinaryMessenger messenger) {
        final MethodChannel channel = new MethodChannel(messenger, "alasad/audio");
        final Handler main = new Handler(Looper.getMainLooper());
        channel.setMethodCallHandler((call, result) -> {
            final String path = call.argument("path");
            if ("probe".equals(call.method)) {
                new Thread(() -> {
                    try {
                        final long d = probe(path);
                        main.post(() -> result.success(map("durationMs", d)));
                    } catch (Exception e) {
                        main.post(() -> result.error("probe_failed", String.valueOf(e.getMessage()), null));
                    }
                }, "audio-probe").start();
            } else if ("toAac".equals(call.method)) {
                final String out = call.argument("out");
                final Integer bitrate = call.argument("bitrate");
                final Integer rate = call.argument("rate");
                new Thread(() -> {
                    try {
                        final long d = toAac(path, out, bitrate == null ? 64000 : bitrate, rate == null ? 44100 : rate,
                                p -> main.post(() -> channel.invokeMethod("progress", p)));
                        main.post(() -> result.success(map("durationMs", d)));
                    } catch (Throwable e) {
                        new File(out).delete();
                        main.post(() -> result.error("encode_failed", String.valueOf(e.getMessage()), null));
                    }
                }, "audio-encode").start();
            } else {
                result.notImplemented();
            }
        });
    }

    private interface Progress { void report(double p); }

    private static Map<String, Object> map(String k, Object v) {
        final Map<String, Object> m = new HashMap<>();
        m.put(k, v);
        return m;
    }

    private static int audioTrack(MediaExtractor ex) {
        for (int i = 0; i < ex.getTrackCount(); i++) {
            final String mime = ex.getTrackFormat(i).getString(MediaFormat.KEY_MIME);
            if (mime != null && mime.startsWith("audio/")) return i;
        }
        return -1;
    }

    static long probe(String path) throws Exception {
        final MediaExtractor ex = new MediaExtractor();
        try {
            ex.setDataSource(path);
            final int t = audioTrack(ex);
            if (t < 0) throw new IllegalStateException("No audio track");
            final MediaFormat f = ex.getTrackFormat(t);
            return f.containsKey(MediaFormat.KEY_DURATION) ? f.getLong(MediaFormat.KEY_DURATION) / 1000 : 0;
        } finally {
            ex.release();
        }
    }

    static long toAac(String path, String out, int bitrate, int outRate, Progress progress) throws Exception {
        final MediaExtractor ex = new MediaExtractor();
        MediaCodec decoder = null, encoder = null;
        MediaMuxer muxer = null;
        boolean muxerStarted = false;
        try {
            ex.setDataSource(path);
            final int track = audioTrack(ex);
            if (track < 0) throw new IllegalStateException("No audio track");
            ex.selectTrack(track);
            final MediaFormat inFmt = ex.getTrackFormat(track);
            final long durationUs = inFmt.containsKey(MediaFormat.KEY_DURATION) ? inFmt.getLong(MediaFormat.KEY_DURATION) : 0;

            decoder = MediaCodec.createDecoderByType(inFmt.getString(MediaFormat.KEY_MIME));
            decoder.configure(inFmt, null, null, 0);
            decoder.start();

            final MediaFormat encFmt = MediaFormat.createAudioFormat(MediaFormat.MIMETYPE_AUDIO_AAC, outRate, 1);
            encFmt.setInteger(MediaFormat.KEY_AAC_PROFILE, MediaCodecInfo.CodecProfileLevel.AACObjectLC);
            encFmt.setInteger(MediaFormat.KEY_BIT_RATE, bitrate);
            encFmt.setInteger(MediaFormat.KEY_MAX_INPUT_SIZE, 64 * 1024);
            encoder = MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_AUDIO_AAC);
            encoder.configure(encFmt, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE);
            encoder.start();

            muxer = new MediaMuxer(out, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4);
            int muxTrack = -1;

            final MediaCodec.BufferInfo dInfo = new MediaCodec.BufferInfo();
            final MediaCodec.BufferInfo eInfo = new MediaCodec.BufferInfo();
            boolean inputDone = false, decodeDone = false, encodeDone = false, encInputDone = false;
            int srcRate = inFmt.getInteger(MediaFormat.KEY_SAMPLE_RATE);
            int srcChannels = inFmt.getInteger(MediaFormat.KEY_CHANNEL_COUNT);
            boolean floatPcm = false;

            // Mono samples waiting to go to the encoder, and the resampler's position.
            short[] pending = new short[0];
            int pendingLen = 0;
            double resamplePos = 0;
            long samplesOut = 0;
            float lastSample = 0;
            double lastReported = -1;

            while (!encodeDone) {
                // 1. Feed the decoder.
                if (!inputDone) {
                    final int i = decoder.dequeueInputBuffer(TIMEOUT_US);
                    if (i >= 0) {
                        final ByteBuffer buf = decoder.getInputBuffer(i);
                        final int n = ex.readSampleData(buf, 0);
                        if (n < 0) {
                            decoder.queueInputBuffer(i, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM);
                            inputDone = true;
                        } else {
                            decoder.queueInputBuffer(i, 0, n, ex.getSampleTime(), 0);
                            ex.advance();
                        }
                    }
                }

                // 2. Take PCM from the decoder, mix to mono and resample.
                if (!decodeDone) {
                    final int o = decoder.dequeueOutputBuffer(dInfo, TIMEOUT_US);
                    if (o == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                        final MediaFormat f = decoder.getOutputFormat();
                        srcRate = f.getInteger(MediaFormat.KEY_SAMPLE_RATE);
                        srcChannels = f.getInteger(MediaFormat.KEY_CHANNEL_COUNT);
                        floatPcm = f.containsKey(MediaFormat.KEY_PCM_ENCODING) && f.getInteger(MediaFormat.KEY_PCM_ENCODING) == 4;
                    } else if (o >= 0) {
                        final ByteBuffer pcm = decoder.getOutputBuffer(o);
                        if (dInfo.size > 0 && pcm != null) {
                            pcm.position(dInfo.offset).limit(dInfo.offset + dInfo.size);
                            pcm.order(ByteOrder.nativeOrder());
                            final int bytesPer = floatPcm ? 4 : 2;
                            final int frames = dInfo.size / (bytesPer * srcChannels);
                            final float[] mono = new float[frames];
                            for (int fr = 0; fr < frames; fr++) {
                                float sum = 0;
                                for (int c = 0; c < srcChannels; c++) {
                                    sum += floatPcm ? pcm.getFloat() : pcm.getShort() / 32768f;
                                }
                                mono[fr] = sum / srcChannels;
                            }
                            // Linear resampling to outRate.
                            final double step = (double) srcRate / outRate;
                            final int maxOut = (int) Math.ceil((frames + 1) / step) + 2;
                            if (pending.length < pendingLen + maxOut) {
                                final short[] grown = new short[(pendingLen + maxOut) * 2];
                                System.arraycopy(pending, 0, grown, 0, pendingLen);
                                pending = grown;
                            }
                            while (resamplePos < frames) {
                                final int idx = (int) Math.floor(resamplePos);
                                final double frac = resamplePos - idx;
                                final float s0 = idx == 0 ? lastSample : mono[idx - 1];
                                final float s1 = mono[Math.min(idx, frames - 1)];
                                float v = (float) (s0 + (s1 - s0) * frac);
                                if (v > 1f) v = 1f;
                                if (v < -1f) v = -1f;
                                pending[pendingLen++] = (short) (v * 32767);
                                resamplePos += step;
                            }
                            resamplePos -= frames;
                            if (frames > 0) lastSample = mono[frames - 1];
                        }
                        decoder.releaseOutputBuffer(o, false);
                        if ((dInfo.flags & MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0) decodeDone = true;
                    }
                }

                // 3. Feed the encoder with what we have (or end of stream).
                if (!encInputDone && (pendingLen > 0 || decodeDone)) {
                    final int i = encoder.dequeueInputBuffer(TIMEOUT_US);
                    if (i >= 0) {
                        final ByteBuffer in = encoder.getInputBuffer(i);
                        in.clear();
                        in.order(ByteOrder.nativeOrder());
                        final int room = in.remaining() / 2;
                        final int n = Math.min(room, pendingLen);
                        for (int k = 0; k < n; k++) in.putShort(pending[k]);
                        System.arraycopy(pending, n, pending, 0, pendingLen - n);
                        pendingLen -= n;
                        final long pts = samplesOut * 1_000_000L / outRate;
                        samplesOut += n;
                        final boolean last = decodeDone && pendingLen == 0;
                        encoder.queueInputBuffer(i, 0, n * 2, pts, last ? MediaCodec.BUFFER_FLAG_END_OF_STREAM : 0);
                        if (last) encInputDone = true;
                    }
                }

                // 4. Write encoded AAC to the .m4a file.
                final int e = encoder.dequeueOutputBuffer(eInfo, TIMEOUT_US);
                if (e == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                    muxTrack = muxer.addTrack(encoder.getOutputFormat());
                    muxer.start();
                    muxerStarted = true;
                } else if (e >= 0) {
                    final ByteBuffer enc = encoder.getOutputBuffer(e);
                    if ((eInfo.flags & MediaCodec.BUFFER_FLAG_CODEC_CONFIG) != 0) eInfo.size = 0;
                    if (eInfo.size > 0 && muxerStarted && enc != null) {
                        enc.position(eInfo.offset).limit(eInfo.offset + eInfo.size);
                        muxer.writeSampleData(muxTrack, enc, eInfo);
                        if (durationUs > 0) {
                            final double p = Math.min(1.0, eInfo.presentationTimeUs / (double) durationUs);
                            if (p - lastReported >= 0.01) {
                                lastReported = p;
                                progress.report(p);
                            }
                        }
                    }
                    encoder.releaseOutputBuffer(e, false);
                    if ((eInfo.flags & MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0) encodeDone = true;
                }
            }
            return durationUs / 1000;
        } finally {
            try { if (decoder != null) { decoder.stop(); decoder.release(); } } catch (Exception ignored) {}
            try { if (encoder != null) { encoder.stop(); encoder.release(); } } catch (Exception ignored) {}
            try { if (muxer != null) { if (muxerStarted) muxer.stop(); muxer.release(); } } catch (Exception ignored) {}
            ex.release();
        }
    }
}
