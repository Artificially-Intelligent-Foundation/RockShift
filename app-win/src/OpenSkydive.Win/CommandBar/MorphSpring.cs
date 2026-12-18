namespace OpenSkydive.CommandBar;

/// <summary>
/// The SwiftUI spring <c>.spring(duration:bounce:)</c> integrated per frame: stiffness (2π/duration)², damping
/// 4π(1 − bounce)/duration on a unit mass. With Reduce Motion it is a 0.12 s ease-in-out, as GlassDropdown.swift.
/// </summary>
sealed class MorphSpring
{
    public double Value { get; private set; }
    public double Target { get; private set; }
    double velocity, duration = 0.42, bounce = 0.22;
    bool eased;
    double easeFrom, easeTime;

    public bool Settled => Value == Target && velocity == 0;

    public void To(double target, double springDuration, double springBounce, bool reduceMotion)
    {
        Target = target;
        duration = springDuration;
        bounce = springBounce;
        eased = reduceMotion;
        easeFrom = Value;
        easeTime = 0;
    }

    public void Snap(double value) { Value = Target = value; velocity = 0; }

    /// <summary>Advances by <paramref name="dt"/> seconds (capped, so a stalled frame does not jump).</summary>
    public void Step(double dt)
    {
        dt = Math.Clamp(dt, 0, 1 / 20.0);
        if (eased)
        {
            easeTime += dt;
            var t = Math.Min(1, easeTime / 0.12);
            Value = easeFrom + (Target - easeFrom) * t * t * (3 - 2 * t);
            if (t >= 1) { Value = Target; velocity = 0; }
            return;
        }
        var k = Math.Pow(2 * Math.PI / duration, 2);
        var c = 4 * Math.PI * (1 - bounce) / duration;
        const int steps = 8;
        var h = dt / steps;
        for (var i = 0; i < steps; i++)
        {
            var a = -k * (Value - Target) - c * velocity;
            velocity += a * h;
            Value += velocity * h;
        }
        if (Math.Abs(Value - Target) < 0.0015 && Math.Abs(velocity) < 0.02) { Value = Target; velocity = 0; }
    }
}
