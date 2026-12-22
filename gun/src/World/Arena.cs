using Godot;

namespace FpsStudy.World;

/// <summary>
/// What the gun needs to know of the world it is in: the sun, so the gun is lit from the same side and at the same
/// strength as everything else, and the air, so it takes the rest of the world's light too. (In the lab this is the
/// Range; here the game sets it from its own sky.)
/// </summary>
public sealed class Arena
{
    public DirectionalLight3D? Sun { get; set; }

    /// <summary>The world's environment: its sky, ambient light, exposure and colour grade, as they are right now.</summary>
    public Godot.Environment? Air { get; set; }
}
