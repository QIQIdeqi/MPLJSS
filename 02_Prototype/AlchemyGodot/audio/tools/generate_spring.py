"""Greyford waterfall loop. Original procedural foley, Python standard library.

Run from any location with Python 3. No recording, sample pack or model weights.
Keep the short ripples in stereo-neutral mono, on the same bus as the footsteps.
"""
from array import array
from math import cos, exp, pi, sin, sqrt, tau
from pathlib import Path
from random import Random
import sys
import wave

RATE = 22050
DURATION = 14
CROSS = 2
OUTPUT = Path(__file__).resolve().parents[1] / "S_GreyfordSpring.wav"


def wash(rng, audio, level, low, high, roll):
    """A sheet of water breaking into several differently sized streams."""
    slow = fast = air = 0.0
    a = 1 - exp(-tau * high / RATE)
    b = 1 - exp(-tau * low / RATE)
    phase = rng.random() * tau
    for i in range(len(audio)):
        white = rng.uniform(-1.0, 1.0)
        fast += a * (white - fast)
        slow += b * (white - slow)
        air += a * (fast - slow - air)
        x = (i/RATE)*tau*roll + phase
        audio[i] += level*air*(.93 + .11*sin(x) + .055*sin(x*2.65) + .062*cos(1.42*x))


def ripple(rng, audio):
    """Short, slightly rising resonances from trapped air in the lower pool."""
    hz = 320 * 2**rng.uniform(0.0, 3.2)
    strength = .019 + .128*rng.random()**4
    duration = rng.uniform(.009, .036) * min(1.0, sqrt(700/hz))
    first = rng.randrange(len(audio))
    phase = rng.random()*tau
    for j in range(min(len(audio)-first, int(5*RATE*duration))):
        t = j/RATE
        phase += (tau*hz/RATE)*(1.0 - .29*exp(-t/.009))
        env = min(1.0, t*710) * exp(-t/duration)
        audio[first+j] += strength * env * (sin(phase) + .25*sin(phase*1.9))


def render():
    rng = Random("Two bridges, violets and a fine mist.")
    audio = [0.0] * (RATE*(DURATION+CROSS))
    # Rumble against the rock lip, the body of the fall and the high spray.
    wash(rng, audio, .86, 74, 415, .21)
    wash(rng, audio, .30, 300, 1690, .46)
    wash(rng, audio, .18, 1020, 5550, .81)
    wash(rng, audio, .082, 3870, 8280, 1.35)
    for _ in range(2410):
        ripple(rng, audio)
    # The last two seconds continue seamlessly from the tail of the body,
    # then crossfade at constant power back onto the original first seconds.
    n = RATE*DURATION
    for i in range(RATE*CROSS):
        t = i/(RATE*CROSS)*pi*.5
        audio[i] = cos(t)*audio[n+i] + sin(t)*audio[i]
    offset = sum(audio[:n])/n
    peak = max(abs(v-offset) for v in audio[:n])
    samples = array("h", (round((v-offset)*20100/peak) for v in audio[:n]))
    if sys.byteorder == "big":
        samples.byteswap()
    with wave.open(str(OUTPUT), "wb") as stream:
        stream.setparams((1, 2, RATE, 0, "NONE", "not compressed"))
        stream.writeframes(samples.tobytes())


if __name__ == "__main__":
    render()
