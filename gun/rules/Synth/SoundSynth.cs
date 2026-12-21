using FpsStudy.Rules.Util;

namespace FpsStudy.Rules.Synth;

/// <summary>Renders a <see cref="SoundRecipe"/> to mono samples (-1 to 1). The same recipe, variant and seed always give the same samples.</summary>
public static class SoundSynth
{
    /// <param name="recordings">Finds the recording a sample layer names (its path under godot/sounds); a layer whose recording it cannot find is silent.</param>
    public static float[] Render(string name, SoundRecipe recipe, int variant, int sampleRate, Func<string, Recording?>? recordings = null)
    {
        var rng = Rng.FromName(name, (ulong)variant * 7919UL + 17UL);
        float pitch = 1 + rng.Signed() * recipe.PitchJitter;

        float seconds = 0;
        foreach (var layer in recipe.Layers)
        {
            float length = layer.Type == LayerType.Sample ? Cut(layer, recordings?.Invoke(layer.File)).Seconds / (pitch * 0.95f) : layer.Length;
            seconds = MathF.Max(seconds, layer.At + (layer.Repeat - 1) * layer.RepeatGap * 1.15f + length);
        }
        var output = new float[Math.Max(1, (int)(seconds * sampleRate) + 1)];

        foreach (var layer in recipe.Layers)
        {
            var recording = layer.Type == LayerType.Sample ? recordings?.Invoke(layer.File) : null;
            float gain = layer.Gain;
            for (int rep = 0; rep < layer.Repeat; rep++)
            {
                // Repeats (bounces) shift slightly in pitch and time, as real bounces do.
                float jitter = rep == 0 ? 1 : 1 + rng.Signed() * 0.04f;
                float at = layer.At + rep * layer.RepeatGap * (rep == 0 ? 1 : 1 + rng.Signed() * 0.15f);
                AddLayer(output, layer, at, gain, pitch * jitter, sampleRate, rng, recording);
                gain *= layer.RepeatFalloff;
            }
        }

        Normalize(output, recipe.Gain);
        FadeEdges(output, sampleRate);
        return output;
    }

    /// <summary>The part of a recording a sample layer plays: its first sample and one past its last, and how long that is.</summary>
    private static (int Start, int End, float Seconds) Cut(SoundLayer l, Recording? r)
    {
        if (r is null || r.Samples.Length == 0) return (0, 0, 0);
        int start = Math.Clamp((int)(l.From * r.Rate), 0, r.Samples.Length);
        int end = l.To > 0 ? Math.Clamp((int)(l.To * r.Rate), start, r.Samples.Length) : r.Samples.Length;
        return (start, end, (float)(end - start) / r.Rate);
    }

    private static void AddLayer(float[] output, SoundLayer l, float at, float gain, float pitch, int rate, Rng rng, Recording? recording)
    {
        int start = (int)(at * rate);
        var cut = l.Type == LayerType.Sample ? Cut(l, recording) : default;
        if (l.Type == LayerType.Sample && cut.End <= cut.Start) return;
        // A recording is read faster for a higher take (and at its own rate): this many of its samples to one of ours.
        double step = l.Type == LayerType.Sample ? (double)recording!.Rate / rate * pitch : 1;
        int n = l.Type == LayerType.Sample ? Math.Max(1, (int)((cut.End - cut.Start) / step)) : Math.Max(1, (int)(l.Length * rate));
        var buffer = new float[n];
        float dt = 1f / rate;

        switch (l.Type)
        {
            case LayerType.Sample:
            {
                // Read between its samples through a windowed sinc, its cutoff lowered when reading faster (no aliasing).
                float cutoff = (float)Math.Min(1, 1 / step);
                for (int i = 0; i < n; i++) buffer[i] = Resampled(recording!.Samples, cut.Start, cut.End, cut.Start + i * step, cutoff);
                break;
            }
            case LayerType.Noise:
                for (int i = 0; i < n; i++) buffer[i] = rng.Signed();
                break;
            case LayerType.Tone:
            {
                double phase = 0;
                float f0 = l.Freq * pitch, f1 = (l.FreqEnd > 0 ? l.FreqEnd : l.Freq) * pitch;
                for (int i = 0; i < n; i++)
                {
                    float u = (float)i / n, t = i * dt;
                    float f = f0 * MathF.Pow(f1 / f0, u);
                    if (l.VibratoDepth > 0) f *= 1 + l.VibratoDepth * MathF.Sin(MathF.Tau * l.VibratoHz * t);
                    phase += f * dt;
                    buffer[i] = Oscillator(l.Wave, phase);
                }
                break;
            }
            case LayerType.Ring:
                for (int k = 0; k < l.Partials.Length; k++)
                {
                    float f = l.Partials[k] * pitch;
                    float amp = 1f / MathF.Sqrt(k + 1);
                    float decay = (l.Decay > 0 ? l.Decay : 0.2f) / (1 + 0.6f * k);
                    float offset = rng.NextFloat() * MathF.Tau;
                    for (int i = 0; i < n; i++)
                    {
                        float t = i * dt;
                        buffer[i] += amp * MathF.Sin(MathF.Tau * f * t + offset) * MathF.Exp(-t / decay);
                    }
                }
                break;
            case LayerType.Click:
            {
                // A short burst of noise rung through a resonant band-pass at the click's pitch.
                int burst = Math.Max(2, rate / 2000);
                for (int i = 0; i < Math.Min(burst, n); i++) buffer[i] = rng.Signed() * (1 - (float)i / burst);
                var resonator = Biquad.BandPass(l.Freq * pitch, MathF.Max(l.Q, 2f), rate);
                for (int i = 0; i < n; i++) buffer[i] = resonator.Process(buffer[i]) * 4f;
                break;
            }
        }

        if (l.Highpass > 0)
        {
            var hp = Biquad.HighPass(l.Highpass, 0.707f, rate);
            for (int i = 0; i < n; i++) buffer[i] = hp.Process(buffer[i]);
        }
        if (l.Lowpass > 0)
        {
            var lp = Biquad.LowPass(l.Lowpass, 0.707f, rate);
            for (int i = 0; i < n; i++) buffer[i] = lp.Process(buffer[i]);
        }
        if (l.Bandpass > 0)
        {
            var bp = Biquad.BandPass(l.Bandpass * pitch, l.Q, rate);
            for (int i = 0; i < n; i++) buffer[i] = bp.Process(buffer[i]);
        }

        float driveNorm = l.Drive > 0 ? MathF.Tanh(1 + l.Drive) : 1;
        int fade = Math.Min(n, Math.Max(1, rate / 400));
        bool recorded = l.Type == LayerType.Sample;
        int fadeIn = recorded ? Math.Min(n, Math.Max(1, rate / 1000)) : 0;
        for (int i = 0; i < n; i++)
        {
            float t = i * dt;
            float env = 1;
            if (!recorded)
            {
                // A recording brings its own envelope; only its cut ends are faded.
                env = l.Attack > 0 ? MathF.Min(1, t / l.Attack) : 1;
                if (l.Type != LayerType.Ring && l.Decay > 0) env *= MathF.Exp(-t / l.Decay);
                if (l.FlutterDepth > 0) env *= 1 - l.FlutterDepth * (0.5f + 0.5f * MathF.Sin(MathF.Tau * l.FlutterHz * t));
            }
            else if (i < fadeIn) env = (float)i / fadeIn;
            if (i >= n - fade) env *= (float)(n - i) / fade;
            float x = buffer[i] * env;
            if (l.Drive > 0) x = MathF.Tanh(x * (1 + l.Drive)) / driveNorm;
            int j = start + i;
            if (j >= 0 && j < output.Length) output[j] += x * gain;
        }
    }

    /// <summary>Lanczos window half-width, in the recording's samples at full cutoff.</summary>
    private const int Lobes = 6;

    /// <summary>
    /// The recording's level at <paramref name="at"/> (in its samples, between <paramref name="start"/> and
    /// <paramref name="end"/>): a Lanczos-windowed sinc, low-passed to <paramref name="cutoff"/> of its Nyquist, weights
    /// summed to one (so the cut's edges hold their level).
    /// </summary>
    private static float Resampled(float[] s, int start, int end, double at, float cutoff)
    {
        int reach = (int)Math.Ceiling(Lobes / cutoff);
        int centre = (int)Math.Floor(at);
        double sum = 0, weights = 0;
        for (int k = Math.Max(start, centre - reach + 1); k <= Math.Min(end - 1, centre + reach); k++)
        {
            double x = (at - k) * cutoff;
            if (Math.Abs(x) >= Lobes) continue;
            double w = Sinc(x) * Sinc(x / Lobes);
            sum += s[k] * w;
            weights += w;
        }
        return weights > 1e-9 ? (float)(sum / weights) : 0;
    }

    private static double Sinc(double x) => Math.Abs(x) < 1e-9 ? 1 : Math.Sin(Math.PI * x) / (Math.PI * x);

    private static float Oscillator(Wave wave, double phase)
    {
        double p = phase - Math.Floor(phase);
        return wave switch
        {
            Wave.Triangle => (float)(4 * Math.Abs(p - 0.5) - 1),
            Wave.Square => p < 0.5 ? 1f : -1f,
            Wave.Saw => (float)(2 * p - 1),
            _ => (float)Math.Sin(2 * Math.PI * p),
        };
    }

    private static void Normalize(float[] samples, float peakTarget)
    {
        float peak = 0;
        foreach (float s in samples) peak = MathF.Max(peak, MathF.Abs(s));
        if (peak < 1e-6f) return;
        float k = peakTarget / peak;
        for (int i = 0; i < samples.Length; i++) samples[i] *= k;
    }

    private static void FadeEdges(float[] samples, int rate)
    {
        int fade = Math.Min(samples.Length / 2, rate / 200);
        for (int i = 0; i < fade; i++) samples[samples.Length - 1 - i] *= (float)i / fade;
    }
}

/// <summary>A second-order filter (RBJ cookbook), transposed direct form II.</summary>
public struct Biquad
{
    private float _b0, _b1, _b2, _a1, _a2, _z1, _z2;

    public static Biquad LowPass(float freq, float q, int rate)
    {
        Prepare(freq, q, rate, out float cos, out float alpha);
        return Make((1 - cos) / 2, 1 - cos, (1 - cos) / 2, 1 + alpha, -2 * cos, 1 - alpha);
    }

    public static Biquad HighPass(float freq, float q, int rate)
    {
        Prepare(freq, q, rate, out float cos, out float alpha);
        return Make((1 + cos) / 2, -(1 + cos), (1 + cos) / 2, 1 + alpha, -2 * cos, 1 - alpha);
    }

    /// <summary>Band-pass with 0 dB peak gain.</summary>
    public static Biquad BandPass(float freq, float q, int rate)
    {
        Prepare(freq, q, rate, out float cos, out float alpha);
        return Make(alpha, 0, -alpha, 1 + alpha, -2 * cos, 1 - alpha);
    }

    public float Process(float x)
    {
        float y = _b0 * x + _z1;
        _z1 = _b1 * x - _a1 * y + _z2;
        _z2 = _b2 * x - _a2 * y;
        return y;
    }

    private static void Prepare(float freq, float q, int rate, out float cos, out float alpha)
    {
        float f = Math.Clamp(freq, 10f, rate * 0.45f);
        float w0 = MathF.Tau * f / rate;
        cos = MathF.Cos(w0);
        alpha = MathF.Sin(w0) / (2 * MathF.Max(0.05f, q));
    }

    private static Biquad Make(float b0, float b1, float b2, float a0, float a1, float a2) => new()
    {
        _b0 = b0 / a0,
        _b1 = b1 / a0,
        _b2 = b2 / a0,
        _a1 = a1 / a0,
        _a2 = a2 / a0,
    };
}
