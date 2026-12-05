"""Render the original terrain foley used by Lilita. Run with the Python standard library."""

from array import array
import math
from pathlib import Path
import random
import wave

RATE = 44100
OUTPUT = Path(__file__).resolve().parents[1] / "footsteps"


def noise(buffer, rng, start, duration, level, low, high, attack=0.1):
    """Band-limited friction with a soft attack and irregular envelope."""
    first = int(start * RATE)
    size = min(int(duration * RATE), len(buffer) - first)
    fast = slow = movement = 0.0
    a = 1 - math.exp(-math.tau * high / RATE)
    b = 1 - math.exp(-math.tau * low / RATE)
    for i in range(size):
        sample = rng.uniform(-1, 1)
        fast += a * (sample - fast)
        slow += b * (sample - slow)
        movement = 0.994 * movement + 0.006 * sample
        t = i / size
        envelope = min(1.0, t / attack) * (1 - t) ** 2 * (0.8 + 3 * movement)
        buffer[first + i] += level * envelope * (fast - slow)


def knock(buffer, start, frequency, decay, level, sweep=0.0):
    first = int(start * RATE)
    phase = 0.0
    size = min(len(buffer) - first, int(decay * RATE * 7))
    for i in range(size):
        t = i / RATE
        phase += math.tau * frequency * (1 + sweep * math.exp(-t * 50)) / RATE
        envelope = min(1, t * 650) * math.exp(-t / decay)
        buffer[first + i] += level * envelope * math.sin(phase)


def render(surface, variant):
    rng = random.Random(f"Lilita boot: {surface} {variant}")
    buffer = [0.0] * int(RATE * 0.49)
    pitch = rng.uniform(0.93, 1.07)
    toe = rng.uniform(0.066, 0.086)
    # A shared heel/toe rhythm keeps the boot recognizable as its surroundings change.
    knock(buffer, 0, 76 * pitch, 0.020, 0.21, 0.56)
    noise(buffer, rng, 0, 0.070, 0.85, 90, 760)
    knock(buffer, toe, 94 * pitch, 0.013, 0.11, 0.35)
    if surface == "grass":
        noise(buffer, rng, 0.007, 0.16, 0.68, 650, 3900, 0.18)
        noise(buffer, rng, toe, 0.17, 0.42, 1500, 6200, 0.20)
        for _ in range(16):
            noise(buffer, rng, rng.uniform(0.018, 0.17), rng.uniform(0.003, 0.012),
                  rng.uniform(0.13, 0.32), 970, 6700)
    elif surface == "dirt":
        noise(buffer, rng, 0.0, 0.12, 1.18, 100, 1500)
        noise(buffer, rng, toe, 0.10, 0.62, 240, 2400)
        for _ in range(12):
            noise(buffer, rng, rng.uniform(0.004, 0.11), 0.008, 0.24, 380, 3300)
    elif surface == "wood":
        for hit, strength in ((0, 1.0), (toe, 0.43)):
            for hz, decay, amplitude in ((157, 0.046, 0.32), (333, 0.035, 0.20),
                                          (601, 0.024, 0.12), (1080, 0.012, 0.055)):
                knock(buffer, hit, hz * pitch, decay, amplitude * strength)
            noise(buffer, rng, hit, 0.044, 0.55 * strength, 300, 4200)
    elif surface == "stone":
        for hit, strength in ((0, 1.0), (toe, 0.64)):
            noise(buffer, rng, hit, 0.022, 1.9 * strength, 400, 7200, 0.028)
            knock(buffer, hit, 663 * pitch, 0.009, 0.19 * strength)
            knock(buffer, hit, 1677 * pitch, 0.005, 0.13 * strength)
        noise(buffer, rng, toe + 0.008, 0.06, 0.35, 600, 3400)
    elif surface == "snow":
        noise(buffer, rng, 0, 0.225, 0.93, 230, 2700, 0.30)
        noise(buffer, rng, toe + 0.023, 0.165, 0.62, 630, 4300, 0.19)
        for _ in range(42):
            noise(buffer, rng, rng.uniform(0.019, 0.189), rng.uniform(0.002, 0.008),
                  rng.uniform(0.16, 0.47), 700, 5500)
    elif surface == "water":
        noise(buffer, rng, 0, 0.14, 1.26, 180, 3600, 0.08)
        noise(buffer, rng, 0.024, 0.18, 0.99, 820, 7000, 0.19)
        for _ in range(17):
            when = rng.uniform(0.029, 0.30)
            hz = rng.uniform(380, 1850)
            knock(buffer, when, hz, rng.uniform(0.009, 0.021), rng.uniform(0.04, 0.14), -0.46)
            noise(buffer, rng, when, 0.012, 0.24, 700, 6300)
    # Keep texture-specific dynamics, leave headroom, and remove the unused silent tail.
    last = max(i for i, sample in enumerate(buffer) if abs(sample) > 0.00016)
    buffer = buffer[:last + 1 + int(RATE * 0.008)]
    gain = 0.74 / max(abs(sample) for sample in buffer)
    pcm = array("h", (round(sample * gain * 32767) for sample in buffer))
    with wave.open(str(OUTPUT / f"{surface}_{variant}.wav"), "wb") as out:
        out.setparams((1, 2, RATE, 0, "NONE", "not compressed"))
        out.writeframes(pcm.tobytes())


if __name__ == "__main__":
    OUTPUT.mkdir(parents=True, exist_ok=True)
    for material in ("grass", "dirt", "wood", "stone", "snow", "water"):
        for take in ("a", "b"):
            render(material, take)
