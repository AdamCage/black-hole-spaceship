"""CPU regression for the Schwarzschild lab. Run with python tests/optics.py.

Static observers outside the photon sphere, radii in Schwarzschild units.
The capture cone is measured without disk emission/opacity. This is a binary64
copy of the shader equations, not a GPU readback or a colour test.
Analytic cone: Perlick & Tsupko, https://arxiv.org/pdf/2105.07101#page=4
"""
import math as m
from pathlib import Path
import re

shader = (Path(__file__).resolve().parents[1] / "visual/celestial.gdshader").read_text(encoding="utf-8")
lens = shader.split("vec3 lens(vec3 ray)")[1].split("void sky()")[0]
STEPS = int(re.search(r"for\s*\(int i=0;i<(\d+);", lens)[1])
H = float(re.search(r"float h\s*=\s*([0-9.]+);", lens)[1])
CUT = float(re.search(r"sn\*distance_rs>([0-9.]+)", lens)[1])
SIGN = {"+": 1, "-": -1}[re.search(r"ray\s*([+-])\s*\(dir-ray\*mu\)", lens)[1]]
compact = re.sub(r"\s+", "", lens)
SERIES = re.search(r"invb\*\(([0-9.]+)\+invb\*\(([0-9.]+)\+([0-9.]+)\*invb\)\)", compact)
if "du=h*(v+h*(a1+a2+a3)/6.0)" not in compact or "v+=h*(a1+2.0*a2+2.0*a3+a4)/6.0" not in compact:
    raise ValueError("Update the CPU copy of the shader integration scheme.")
BC = 1.5 * m.sqrt(3.0)
RADII = (1.52, 2.0, 4.3, 12.0, 30.0, 253.3)


def trace(r, angle):
    """Unwrapped azimuth at infinity, or None for capture/iteration cutoff."""
    sn, mu, u = m.sin(angle), m.cos(angle), 1 / r
    if sn * r > CUT and r > 30:
        bend = u * (1 + mu) / sn
        if SERIES:
            a, b, c = map(float, SERIES.groups())
            invb = u * m.sqrt(1 - u) / sn
            bend = m.tan(bend + invb * (invb * (a + invb * (b + c * invb)) - u))
        return m.pi - angle + SIGN * m.atan(bend)
    if sn < 1e-5:
        return None
    v, h = u * m.sqrt(1 - u) * mu / sn, H
    for i in range(STEPS):
        a = u * (1.5 * u - 1)
        p = u + 0.5 * h * v
        b = p * (1.5 * p - 1)
        p = u + 0.5 * h * (v + 0.5 * h * a)
        c = p * (1.5 * p - 1)
        p = u + h * (v + 0.5 * h * b)
        d = p * (1.5 * p - 1)
        du = h * (v + h * (a + b + c) / 6)
        v += h * (a + 2 * b + 2 * c + d) / 6
        if u + du <= 0:
            return (i - u / du) * h
        u += du
        if u >= 1:
            return None
    return None


def reference(r, impact, n=1024):
    """Independent quadrature of (du/dphi)^2 = 1/b² - u² + u³.

    At closest approach u=p, substitute u=p*(1-t²) to cancel the singularity.
    Integrate from the turning point to both the observer and infinity.
    """
    lo, hi = 0.0, 2 / 3
    for _ in range(60):
        mid = (lo + hi) / 2
        if mid**2 * (1 - mid) < 1 / impact**2:
            lo = mid
        else:
            hi = mid
    p = (lo + hi) / 2

    def integral(limit):
        total = 0.0
        for i in range(n + 1):
            w = 1 - (i * limit / n)**2
            weight = 1 if i in (0, n) else 4 if i % 2 else 2
            total += 2 * weight / m.sqrt(1 + w - p * (1 + w + w*w))
        return total * limit / (3 * n)

    return integral(1) + integral(m.sqrt(1 - 1 / (r * p)))


def check():
    print(f"CPU double, disk off, h={H}, steps={STEPS}. Angles in degrees.")
    print("r/Rs     exact diameter    numeric diameter   rel. error")
    errors, diameters, outer, convergence = [], [], [], []
    for r in RADII:
        scale = m.sqrt(1 - 1 / r) / r
        exact = 2 * m.asin(BC * scale)
        lo, hi = 0.0, m.pi / 2
        for _ in range(48):
            mid = (lo + hi) / 2
            if trace(r, mid) is None:
                lo = mid
            else:
                hi = mid
        diameters.append(abs((lo + hi) / exact - 1))
        print(f"{r:6.2f} {m.degrees(exact):17.8f} {m.degrees(lo+hi):18.8f} {diameters[-1]:12.5%}")
        assert trace(r, 0.99 * exact / 2) is None
        for factor in (1.0001, 1.001, 1.01, 1.1, 1.5, 2, 3, 4, 6, 6.5, 8, 12, 24, 50):
            impact = factor * BC
            if impact * scale >= 1:
                continue
            angle = m.asin(impact * scale)
            value = trace(r, angle)
            assert value is not None, (r, factor)
            ref = reference(r, impact)
            convergence.append(abs(ref - reference(r, impact, 512)))
            group = outer if r > 30 and m.sin(angle) * r > CUT else errors
            group.append(m.degrees(abs(value - ref)))
    oblique = []
    for r in (30.01, 50, 100, 253.3):
        angle = m.asin((CUT + 1e-5) / r)
        impact = m.sin(angle) * r / m.sqrt(1 - 1 / r)
        outer.append(m.degrees(abs(trace(r, angle) - reference(r, impact))))
        for deg in (40, 50, 60, 75, 89):
            angle = m.radians(deg)
            impact = m.sin(angle) * r / m.sqrt(1 - 1 / r)
            oblique.append(m.degrees(abs(trace(r, angle) - reference(r, impact))))
    for name, values in (("RK4", errors), ("weak field", outer), ("oblique weak field", oblique)):
        print(f"{name}: {len(values)} rays, max {max(values):.7f} deg, mean {sum(values)/len(values):.7f} deg")
    print(f"Reference convergence (512 vs 1024): {max(convergence):.3g} rad")
    assert max(convergence) < 1e-8
    assert max(diameters) < 0.0002
    assert max(errors) < 0.06
    assert max(outer) < 0.02, "Check the sign and series at the weak-field boundary."
    assert max(oblique) < 0.07


if __name__ == "__main__":
    check()
