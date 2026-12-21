using System.Text.Json;
using System.Text.Json.Serialization;

namespace FpsStudy.Rules.Data;

/// <summary>A data file is missing, malformed or out of range. The message names the file and every problem.</summary>
public sealed class DataError : Exception
{
    public DataError(string message) : base(message) { }
}

/// <summary>
/// How the study reads its data: JSON with // comments and trailing commas, camelCase keys, enums as camelCase
/// strings. Unknown keys are errors, so a typo in a tuning file fails loudly instead of being quietly ignored.
/// </summary>
public static class StudyJson
{
    public static readonly JsonSerializerOptions Options = new()
    {
        ReadCommentHandling = JsonCommentHandling.Skip,
        AllowTrailingCommas = true,
        PropertyNamingPolicy = JsonNamingPolicy.CamelCase,
        UnmappedMemberHandling = JsonUnmappedMemberHandling.Disallow,
        Converters = { new JsonStringEnumConverter(JsonNamingPolicy.CamelCase) },
    };

    public static T Parse<T>(string json, string fileName) where T : class
    {
        try
        {
            return JsonSerializer.Deserialize<T>(json, Options) ?? throw new DataError($"{fileName}: the file is empty.");
        }
        catch (JsonException e)
        {
            throw new DataError($"{fileName}: {e.Message}");
        }
    }
}

/// <summary>Collects range problems while a data set is validated, then throws them all at once.</summary>
public sealed class Checks
{
    private readonly List<string> _errors = new();

    public IReadOnlyList<string> Errors => _errors;

    public void Add(string message) => _errors.Add(message);

    public void True(bool ok, string message)
    {
        if (!ok) _errors.Add(message);
    }

    public void Positive(string at, float value)
    {
        if (!(value > 0)) _errors.Add($"{at} is {value}: it must be above 0.");
    }

    public void NotNegative(string at, float value)
    {
        if (!(value >= 0)) _errors.Add($"{at} is {value}: it must not be negative.");
    }

    public void Range(string at, float value, float min, float max)
    {
        if (!(value >= min && value <= max)) _errors.Add($"{at} is {value}: it must be from {min} to {max}.");
    }

    public void Fraction(string at, float value) => Range(at, value, 0, 1);

    public void Vec3(string at, float[] value)
    {
        if (value is not { Length: 3 }) _errors.Add($"{at} must be three numbers [x, y, z].");
    }

    public void ThrowIfAny(string what)
    {
        if (_errors.Count > 0) throw new DataError($"{what}:\n  " + string.Join("\n  ", _errors));
    }
}
