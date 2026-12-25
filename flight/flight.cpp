#include <algorithm>
#include <cmath>
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/godot.hpp>
#include <godot_cpp/variant/callable.hpp>
#include <godot_cpp/variant/quaternion.hpp>
#include <godot_cpp/variant/vector3.hpp>

using namespace godot;

namespace {
constexpr double MAX_THRUST = 3.0 * 9.81; // N/kg, even on a low-gravity surface.
constexpr double GEAR = 2.0;              // Contact height below the centre, metres.
constexpr double STEP = 1.0 / 120.0;

// Standard Godot builds expose float Vector3. Preserve sub-metre state between
// frames in the integrator, including during long, low-speed approaches.
struct Vec {
    double x = 0, y = 0, z = 0;
    Vec() = default;
    Vec(double a, double b, double c) : x(a), y(b), z(c) {}
    explicit Vec(Vector3 v) : Vec(v.x, v.y, v.z) {}
    Vector3 render() const { return Vector3(real_t(x), real_t(y), real_t(z)); }
    Vec operator+(Vec v) const { return {x + v.x, y + v.y, z + v.z}; }
    Vec operator-(Vec v) const { return {x - v.x, y - v.y, z - v.z}; }
    Vec operator*(double k) const { return {x * k, y * k, z * k}; }
    double dot(Vec v) const { return x * v.x + y * v.y + z * v.z; }
    double length() const { return std::sqrt(dot(*this)); }
};

// Allocate a single spherical thrust budget. With gravity compensation on,
// use only the remaining headroom along the requested acceleration vector.
Vec allocate(Vec command, double lift) {
    Vec base(0, std::clamp(lift, 0.0, MAX_THRUST), 0);
    const double demand = command.length();
    if (demand < 1e-10) return base;
    Vec axis = command * (1.0 / demand);
    const double along = axis.dot(base);
    const double free = std::sqrt(MAX_THRUST * MAX_THRUST - base.dot(base) + along * along) - along;
    return base + axis * std::min(demand, free);
}
} // namespace

class FlightDynamics : public RefCounted {
    GDCLASS(FlightDynamics, RefCounted)

    Vec pos{0, GEAR, 0}, vel;
    Quaternion attitude;
    Vector3 omega, thrust;
    double impact = 0;
    bool supported = true;
    bool landed = true;

    // In the stabilised mode the stick requests a body rate. In free rotation
    // it commands angular acceleration, so releasing it preserves spin.
    Quaternion rotate_body(double dt, Vector3 stick, bool stable) {
        const Vector3 rate(1.05f, 0.90f, 1.35f);
        const Vector3 authority(2.8f, 2.4f, 3.6f);
        const Vector3 start = omega;
        for (int i = 0; i < 3; ++i) {
            const real_t change = authority[i] * real_t(dt);
            const real_t input = std::clamp(stick[i], -1.0f, 1.0f);
            omega[i] += stable ? std::clamp(input * rate[i] - omega[i], -change, change)
                               : input * change;
        }
        const Vector3 mid = (start + omega) * 0.5f;
        const real_t speed = mid.length();
        if (speed < 1e-9f) return attitude;
        const Quaternion half(mid / speed, speed * real_t(0.5 * dt));
        const Quaternion centre = (attitude * half).normalized();
        attitude = (centre * half).normalized();
        return centre;
    }

    void contact(const Callable &ground) {
        const double floor = double(ground.call(pos.x, pos.z)) + GEAR;
        const bool touching = supported;
        supported = false;
        landed = false;
        if (pos.y > floor + 1e-6) return;
        pos.y = floor;
        // A central difference estimates the contact plane, even on a sloped
        // landing site. The normal impulse is inelastic, with Coulomb friction.
        constexpr double h = 0.5;
        Vec normal(double(ground.call(pos.x - h, pos.z)) - double(ground.call(pos.x + h, pos.z)),
                   2.0 * h,
                   double(ground.call(pos.x, pos.z - h)) - double(ground.call(pos.x, pos.z + h)));
        normal = normal * (1.0 / normal.length());
        const double approach = -vel.dot(normal);
        if (approach < -1e-5) return;
        supported = true;
        if (!touching) impact = std::max(impact, approach);
        vel = vel + normal * approach;
        const double speed = vel.length();
        const double friction = std::max(0.0, approach) * 0.65;
        if (speed <= std::max(friction, 0.001)) {
            vel = Vec();
            landed = true;
        } else {
            vel = vel * (1.0 - friction / speed);
            landed = speed < 0.4;
        }
    }

public:
    Vector3 get_pos() const { return pos.render(); }
    void set_pos(Vector3 v) { pos = Vec(v); supported = landed = false; }
    Vector3 get_vel() const { return vel.render(); }
    void set_vel(Vector3 v) { vel = Vec(v); }
    Quaternion get_attitude() const { return attitude; }
    void set_attitude(Quaternion q) { attitude = q.length_squared() > 1e-12f ? q.normalized() : Quaternion(); }
    Vector3 get_omega() const { return omega; }
    void set_omega(Vector3 v) { omega = v; }
    Vector3 get_thrust() const { return thrust; }
    bool get_landed() const { return landed; }
    void set_landed(bool v) { supported = landed = v; }
    double get_impact() const { return impact; }

    void step(double dt, Vector3 translation, Vector3 rotation, bool brake,
              Callable ground, double gravity, bool air, bool assist, bool stable) {
        impact = 0;
        thrust = Vector3();
        if (!(dt > 0) || !std::isfinite(dt) || !ground.is_valid()) return;
        // The finest height-field cells are two metres wide. At high speed,
        // sample every metre, up to 16 terrain queries per nominal tick.
        const int ticks = std::max(1, int(std::ceil(dt / STEP - 1e-7)));
        const double travel = dt * std::hypot(vel.x, vel.z);
        const int steps = int(std::clamp(std::ceil(travel), double(ticks), 16.0 * ticks));
        const double h = dt / steps;
        for (int i = 0; i < steps; ++i) {
            const Quaternion mid = rotate_body(h, rotation, stable);
            const Vec initial = vel;

            // Local surface model. Symmetric half steps use the analytic
            // solution for quadratic drag at frozen density (no reversal).
            // Sea-level density 1.225 kg/m³, scale height 8500 m, m/CdA 6000 kg/m².
            const double k = air ? (0.5 * 1.225 / 6000.0) * std::exp(-std::max(0.0, pos.y) / 8500.0) : 0;
            vel = vel * (1.0 / (1.0 + 0.5 * h * k * vel.length()));
            const Vec command = brake ? vel * (-1.0 / h)
                                      : Vec(mid.xform(translation.limit_length())) * MAX_THRUST;
            // Unload the thrusters on touchdown. Support then supplies the
            // normal force for skidding friction even in assisted flight.
            const bool resting = supported && command.length() < 1e-6;
            const Vec engine = allocate(command, !resting && (assist || brake) ? gravity : 0.0);
            thrust = mid.xform_inv(engine.render()) / real_t(MAX_THRUST);
            vel = vel + (engine - Vec(0, gravity, 0)) * h;
            vel = vel * (1.0 / (1.0 + 0.5 * h * k * vel.length()));
            pos = pos + (initial + vel) * (0.5 * h);
            contact(ground);
        }
    }

protected:
    static void _bind_methods() {
        ClassDB::bind_method(D_METHOD("get_pos"), &FlightDynamics::get_pos);
        ClassDB::bind_method(D_METHOD("set_pos", "value"), &FlightDynamics::set_pos);
        ClassDB::bind_method(D_METHOD("get_vel"), &FlightDynamics::get_vel);
        ClassDB::bind_method(D_METHOD("set_vel", "value"), &FlightDynamics::set_vel);
        ClassDB::bind_method(D_METHOD("get_attitude"), &FlightDynamics::get_attitude);
        ClassDB::bind_method(D_METHOD("set_attitude", "value"), &FlightDynamics::set_attitude);
        ClassDB::bind_method(D_METHOD("get_omega"), &FlightDynamics::get_omega);
        ClassDB::bind_method(D_METHOD("set_omega", "value"), &FlightDynamics::set_omega);
        ClassDB::bind_method(D_METHOD("get_thrust"), &FlightDynamics::get_thrust);
        ClassDB::bind_method(D_METHOD("get_landed"), &FlightDynamics::get_landed);
        ClassDB::bind_method(D_METHOD("set_landed", "value"), &FlightDynamics::set_landed);
        ClassDB::bind_method(D_METHOD("get_impact"), &FlightDynamics::get_impact);
        ClassDB::bind_method(D_METHOD("step", "dt", "translation", "rotation", "brake", "ground",
                                     "gravity", "air", "assist", "stable"), &FlightDynamics::step);
    }
};

static void initialize(ModuleInitializationLevel level) {
    if (level == MODULE_INITIALIZATION_LEVEL_SCENE) {
        GDREGISTER_CLASS(FlightDynamics);
    }
}

static void terminate(ModuleInitializationLevel) {}

extern "C" GDExtensionBool GDE_EXPORT flight_library_init(
        GDExtensionInterfaceGetProcAddress address, GDExtensionClassLibraryPtr library,
        GDExtensionInitialization *initialization) {
    GDExtensionBinding::InitObject init(address, library, initialization);
    init.register_initializer(initialize);
    init.register_terminator(terminate);
    init.set_minimum_library_initialization_level(MODULE_INITIALIZATION_LEVEL_SCENE);
    return init.init();
}
