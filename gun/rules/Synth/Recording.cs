using System.Buffers.Binary;
using System.Text;
using FpsStudy.Rules.Data;

namespace FpsStudy.Rules.Synth;

/// <summary>
/// A recording a sound recipe can play as one of its layers (<see cref="LayerType.Sample"/>): mono samples (-1 to 1) at
/// the file's own rate. Decoded from a .wav file: PCM at 8, 16, 24 or 32 bits or 32-bit float, any number of channels
/// (mixed down to mono, as every sound here is).
/// </summary>
public sealed class Recording
{
    public float[] Samples { get; }
    public int Rate { get; }
    public float Seconds => (float)Samples.Length / Rate;

    public Recording(float[] samples, int rate)
    {
        Samples = samples;
        Rate = rate;
    }

    /// <summary>The recording in a .wav file's bytes; <paramref name="name"/> names it in errors.</summary>
    public static Recording FromWav(byte[] bytes, string name)
    {
        if (bytes.Length < 12 || Tag(bytes, 0) != "RIFF" || Tag(bytes, 8) != "WAVE")
            throw new DataError($"{name} is not a .wav file (no RIFF/WAVE header).");
        int format = 0, channels = 0, rate = 0, bits = 0, dataAt = -1, dataLength = 0;
        for (int at = 12; at + 8 <= bytes.Length;)
        {
            string id = Tag(bytes, at);
            long size = BinaryPrimitives.ReadUInt32LittleEndian(bytes.AsSpan(at + 4));
            int body = at + 8;
            if (id == "fmt " && body + 16 <= bytes.Length)
            {
                format = BinaryPrimitives.ReadUInt16LittleEndian(bytes.AsSpan(body));
                channels = BinaryPrimitives.ReadUInt16LittleEndian(bytes.AsSpan(body + 2));
                rate = BinaryPrimitives.ReadInt32LittleEndian(bytes.AsSpan(body + 4));
                bits = BinaryPrimitives.ReadUInt16LittleEndian(bytes.AsSpan(body + 14));
                // WAVE_FORMAT_EXTENSIBLE: the real format is the first two bytes of its sub-format.
                if (format == 0xFFFE && size >= 26 && body + 26 <= bytes.Length)
                    format = BinaryPrimitives.ReadUInt16LittleEndian(bytes.AsSpan(body + 24));
            }
            else if (id == "data")
            {
                dataAt = body;
                dataLength = (int)Math.Min(size, bytes.Length - body); // a streamed file may claim more than it holds
                break;
            }
            at = (int)Math.Min(int.MaxValue, body + size + (size & 1)); // chunks are word-aligned
        }
        bool pcm = format == 1 && bits is 8 or 16 or 24 or 32;
        bool floats = format == 3 && bits == 32;
        if (!pcm && !floats) throw new DataError($"{name}: only PCM (8, 16, 24 or 32 bits) or 32-bit float .wav files are read (this is format {format}, {bits} bits).");
        if (channels < 1 || rate < 4000 || rate > 384000) throw new DataError($"{name}: {channels} channels at {rate} Hz is not a recording this can read.");
        if (dataAt < 0) throw new DataError($"{name} has no audio (no data chunk).");

        int width = bits / 8, frame = width * channels, frames = dataLength / frame;
        var samples = new float[frames];
        var data = bytes.AsSpan(dataAt);
        for (int i = 0; i < frames; i++)
        {
            float sum = 0;
            for (int ch = 0; ch < channels; ch++)
            {
                var s = data.Slice(i * frame + ch * width, width);
                sum += floats ? BinaryPrimitives.ReadSingleLittleEndian(s) : bits switch
                {
                    8 => (s[0] - 128) / 128f,
                    16 => BinaryPrimitives.ReadInt16LittleEndian(s) / 32768f,
                    24 => (s[0] | s[1] << 8 | (sbyte)s[2] << 16) / 8388608f,
                    _ => BinaryPrimitives.ReadInt32LittleEndian(s) / 2147483648f,
                };
            }
            samples[i] = sum / channels;
        }
        return new Recording(samples, rate);
    }

    private static string Tag(byte[] bytes, int at) => Encoding.ASCII.GetString(bytes, at, 4);
}
