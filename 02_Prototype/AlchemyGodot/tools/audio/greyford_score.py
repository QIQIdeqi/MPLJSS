"""Render the two field cues. Python 3 + NumPy, no samples or network.

Use --output outside the game audio directory to also reconstruct the legacy
V0.2.26 night cue. The live village now uses two synchronized Bridge Wind mixes.

Same beat rounding and eight-bar grid as the project's GenerateGameAudio.py
(337450a2). New scores and oscillators. One eighth note per cell, '_' ties
the previous note, '.' is a rest. MIDI pitch A4 = 69.
"""
from argparse import ArgumentParser
from pathlib import Path
import wave

import numpy as np

RATE = 44100
TAU = np.pi * 2
DM, G, C, BB, F = (50, 53, 57), (43, 47, 50), (48, 52, 55), (46, 50, 53), (41, 45, 48)
VILLAGE = (G, C, DM, G, F, C, G, DM)
FIELD = (DM, G, C, DM, BB, C, G, DM)

# Lanterns on the Sill. Pickups in pairs, an answering low voice at bar four.
NIGHT = (
    ". 71 _ 74 69 _ 67 _",
    "64 _ _ . 67 64 62 _",
    "65 _ 69 72 _ 69 . 67",
    "62 _ _ . . 59 62 64",
    "69 _ 67 . 65 _ 60 64",
    "67 _ _ 64 . 60 62 _",
    "59 _ 62 67 _ . 71 69",
    "65 _ 64 62 _ _ . .",
)
# Fireflies in the Reeds. A broken ascent, then space around the event sound.
EVENT = (
    "62 . 69 65 _ . 64 .",
    "67 62 . 59 _ . 62 64",
    "67 . 72 71 _ 67 64 _",
    ". 65 64 . 62 _ . .",
    "65 . 70 69 _ . 65 .",
    "64 67 . 72 _ . 71 67",
    "62 _ 59 62 69 _ 67 .",
    "65 62 . 69 _ . 57 .",
)
# Flint and Wick. Short pulse calls, two long responses, one half-bar breath.
SKIRMISH = (
    "69 _ 65 62 . 69 72 69",
    "71 . 67 62 _ 67 . 69",
    "72 _ 76 72 67 . 64 67",
    "65 _ _ 64 62 _ . 57",
    "62 65 . 70 _ 69 65 62",
    "64 67 . 72 _ 74 72 67",
    "71 _ 74 71 69 67 . 62",
    "65 64 62 _ _ . . .",
)
CUES = {
    "VillageNight": (104, VILLAGE, NIGHT, .148),
    "FieldEvent": (116, FIELD, EVENT, .157),
    "FieldSkirmish": (116, FIELD, SKIRMISH, .162),
}


def envelope(t, attack, release, decay=0.0):
    return np.minimum(1., t / attack) * np.minimum(1., (t[-1] - t) / release) * np.exp(-decay * t)


def voice(size, key, tone):
    t = np.arange(size) / RATE
    phase = TAU * (440. * 2. ** ((key - 69) / 12)) * t
    if tone == "bass":
        # Triangle with a low second harmonic that reads on small speakers.
        tri = sum(np.sin(n*phase) * (-1)**i / n**2 for i, n in enumerate(range(1, 12, 2)))
        return (tri + .19*np.sin(2*phase)) * envelope(t, .008, .067, .33)
    if tone == "air":
        mist = np.sin(phase) + .18*np.sin(2*phase) + .095*np.sin(3*phase)
        return mist * envelope(t, .125, .206, .08)
    if tone == "plink":
        pluck = np.sin(phase) + .35*np.sin(phase*2) + .13*np.sin(phase*5)*np.exp(-16*t)
        return pluck * envelope(t, .005, .068, 5.9)
    # Band-limited pulse with rounder sustained notes, low-pass by harmonic
    # decay. The narrow pulse is reserved for the quick answering figures.
    duty = {"reed": .48, "pipe": .31, "brass": .39}[tone]
    phase += np.sin(TAU*5.25*t)*np.minimum(.15, .6*t)
    y = sum(np.sin(n*np.pi*duty)/n * np.sin(n*phase) * np.exp(-.13*(n-1) - .38*n*t)
            for n in range(1, 10))
    attack = .058 if tone == "reed" else .011
    edge = .38 if tone == "reed" else .64
    soft = np.sin(phase) + .17*np.sin(phase*2) + .049*np.sin(phase*3)
    return (edge*y + (1-edge)*soft) * envelope(t, attack, .087, .54)


def percussion(kind, seed):
    t = np.arange(round(.205*RATE)) / RATE
    if kind == "kick":
        phase = TAU*(54*t + 3.5*(1-np.exp(-28*t)))
        return np.sin(phase) * envelope(t, .003, .042, 13)
    # A clocked noise register: seeded, stepped and filtered before the decay.
    stride = 12 if kind == "tap" else 5
    noise = np.random.default_rng(seed).uniform(-1, 1, len(t)//stride+1).repeat(stride)[:len(t)]
    noise = np.convolve(noise, np.ones(6)/6, mode="same")
    if kind == "tap":
        return (.74*noise + .26*np.sin(TAU*175*t)) * envelope(t, .002, .035, 20)
    return (noise - np.roll(noise, 4)) * envelope(t, .002, .022, 45)


def render(cue):
    bpm, chords, bars, level = CUES[cue]
    beat = round(RATE*60/bpm)
    track = np.zeros((beat*32, 2))
    night, action = bars is NIGHT, bars is SKIRMISH

    def mix(at, y, volume, pan=0.):
        start = round(at*beat) % len(track)
        stereo = y[:, None] * (volume * np.sqrt([(1-pan)/2, (1+pan)/2]))
        first = min(len(y), len(track)-start)
        track[start:start+first] += stereo[:first]
        track[:len(y)-first] += stereo[first:]

    def play(at, pitch, duration, tone, volume, pan=0.):
        mix(at, voice(round(duration*beat), pitch, tone), volume, pan)

    for bar, (chord, text) in enumerate(zip(chords, bars, strict=True)):
        start = bar*4
        root, third, fifth = chord
        cells = text.split()
        assert len(cells) == 8
        for step, value in enumerate(cells):
            if not value.isdigit():
                continue
            length = 1
            while step+length < 8 and cells[step+length] == "_":
                length += 1
            at = start + step/2
            tone = "reed" if night else "brass" if action else "pipe"
            lead = voice(round((length*.5 - (.04 if night else .105))*beat), int(value), tone)
            mix(at, lead, .190 if night else .193, .23)
            mix(at+.5, lead, .036 if night else .027, -.48)
        play(start, fifth, 4.18, "air", .116 if night else .091, .12)
        if night:
            play(start, root-12, 2.48, "bass", .181)
            play(start+2.5, fifth-12, 1.44, "bass", .132)
            arp = [(0, third), (1, fifth), (1.5, third), (2, root+12), (3, fifth), (3.5, root)]
            if bar in (3, 7):
                arp.pop(2)
        elif action:
            for at, pitch, length in [(0, root, .68), (.75, root, .55), (1.5, fifth, .38),
                                      (2, root, .82), (3, third, .37), (3.5, fifth, .42)]:
                play(start+at, pitch-12, length, "bass", .195)
            arp = [(.5, fifth), (1.25, root), (2.5, third), (3.5, fifth)]
        else:
            for at, pitch, length in [(0, root, .94), (1.5, fifth, .42), (2.5, root, .88)]:
                play(start+at, pitch-12, length, "bass", .186)
            arp = [(0, root), (.75, fifth), (1.5, third), (2, root), (2.5, fifth), (3.5, third)]
        for i, (at, pitch) in enumerate(arp):
            play(start+at, pitch+12, 1.33, "plink", .171 if i % 2 == 0 else .119, -.33)
        if night:
            if bar in (1, 3, 7):
                play(start+3.0, third+24, 1.5, "plink", .076, .52)
            continue
        for at in ((0, 1.5, 2.5) if action else (0, 2.5)):
            mix(start+at, percussion("kick", 0), .233 if action else .138)
        for at in ((1, 3) if action else (1.5,)):
            mix(start+at, percussion("tap", bar*8+int(at*2)), .085 if action else .051, .16)
        for at in ((.5, 1.75, 2.5, 3.5) if action else (.75, 3.5)):
            mix(start+at, percussion("tick", 91*bar+int(at*4)), .035, -.23)
    # Echoes cross the end seam. Match the original cue's headroom while
    # keeping the short notes clear of interface and battle transients.
    track += .082*np.roll(track[:, ::-1], round(.073*RATE), axis=0)
    track -= track.mean(axis=0)
    track *= level / np.sqrt(np.mean(track**2))
    return .82*np.tanh(track/.80)


def main():
    parser = ArgumentParser(description=__doc__)
    game_audio = Path(__file__).resolve().parents[2] / "audio"
    parser.add_argument("--output", type=Path, default=game_audio)
    out = parser.parse_args().output.resolve()
    out.mkdir(parents=True, exist_ok=True)
    for cue in CUES:
        if cue == "VillageNight" and out == game_audio.resolve():
            continue
        music = render(cue)
        with wave.open(str(out/("Music_"+cue+".wav")), "wb") as file:
            file.setparams((2, 2, RATE, len(music), "NONE", "PCM"))
            file.writeframes(np.rint(music*32767).astype("<i2").tobytes())
        print(cue, len(music), "frames", round(20*np.log10(abs(music).max()), 2), "dBFS")


if __name__ == "__main__":
    main()
