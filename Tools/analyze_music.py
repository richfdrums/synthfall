#!/usr/bin/env python3
"""Precompute beat times, band energy and key for every track in music/.

The game uses the result to pulse the scenery, judge on-beat drops and tune its
sound effects. Re-run after changing the soundtrack (needs numpy and ffmpeg):

    python3 Tools/analyze_music.py
"""
import base64, json, pathlib, subprocess
import numpy as np

ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT = ROOT / "Synthfall/Resources/tracks.json"
# Credits for files that carry no artist tag.
UNTAGGED_ARTISTS = {
    "Oblivious.mp3": "Nihilore",
    "Reaching+out+My+Hand+I'm+Running,+Chasing+your+Shadow.mp3": "Nihilore",
}
SR, HOP, WIN, ENV_FPS = 22050, 256, 2048, 30


def decode(path):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", str(path), "-ac", "1", "-ar", str(SR),
                          "-f", "f32le", "-"], check=True, capture_output=True).stdout
    return np.frombuffer(raw, np.float32)


def tag(path, name):
    return subprocess.run(["ffprobe", "-v", "error", "-show_entries", f"format_tags={name}",
                           "-of", "default=nw=1:nk=1", str(path)], capture_output=True, text=True).stdout.strip()


def spectrogram(x):
    x = np.pad(x, WIN // 2)  # centers frame i on sample i * HOP
    n = 1 + (len(x) - WIN) // HOP
    window, out = np.hanning(WIN), []
    for start in range(0, n, 2000):
        idx = np.arange(start, min(n, start + 2000))[:, None] * HOP + np.arange(WIN)
        out.append(np.abs(np.fft.rfft(x[idx] * window, axis=1)).astype(np.float32))
    return np.concatenate(out)


def onset_strength(S, freqs):
    edges = np.geomspace(40, 10000, 41)
    bands = np.stack([S[:, (freqs >= a) & (freqs < b)].sum(1) for a, b in zip(edges, edges[1:])], 1)
    flux = np.maximum(0, np.diff(np.log1p(bands), axis=0, prepend=0)).mean(1)
    flux[0] = 0
    k = int(SR / HOP)  # subtract the one-second local mean
    flux = np.maximum(0, flux - np.convolve(flux, np.ones(k) / k, "same"))
    return flux / (flux.std() + 1e-9)


def tempo(onset):
    fps = SR / HOP
    n = 2 * len(onset)
    ac = np.fft.irfft(np.abs(np.fft.rfft(onset, n)) ** 2)[: int(fps * 6)]
    bpms = np.arange(60, 180, 0.1)
    lag = 60 * fps / bpms
    grid = np.arange(len(ac))
    score = sum(np.interp(lag * m, grid, ac) for m in (1, 2, 4)) * np.exp(-0.5 * (np.log2(bpms / 110) / 0.6) ** 2)
    return float(bpms[score.argmax()])


def track_beats(onset, bpm, tightness=300):
    """Dynamic-programming beat tracker (Ellis, 2007)."""
    period = 60 * SR / HOP / bpm
    smooth = np.exp(-0.5 * (np.arange(-8, 9) / 2.5) ** 2)
    local = np.convolve(onset, smooth, "same")
    offs = np.arange(-int(2 * period), -int(period / 2))
    cost = -tightness * np.log(-offs / period) ** 2
    total, back = local.copy(), np.full(len(local), -1)
    for i in range(-offs[0], len(local)):
        c = total[i + offs] + cost
        j = c.argmax()
        total[i], back[i] = local[i] + c[j], i + offs[j]
    i = len(local) - int(period) + int(total[-int(period):].argmax())
    beats = []
    while i >= 0:
        beats.append(i)
        i = back[i]
    return np.array(beats[::-1]), local


def key(S, freqs):
    use = (freqs > 100) & (freqs < 2000)
    pc = np.round(12 * np.log2(freqs[use] / 440) + 9).astype(int) % 12
    chroma = np.array([S[:, use][:, pc == i].sum() for i in range(12)])
    major = [6.35, 2.23, 3.48, 2.33, 4.38, 4.09, 2.52, 5.19, 2.39, 3.66, 2.29, 2.88]
    minor = [6.33, 2.68, 3.52, 5.38, 2.60, 3.53, 2.54, 4.75, 3.98, 2.69, 3.34, 3.17]
    fits = [(np.corrcoef(np.roll(p, r), chroma)[0, 1], r, m) for r in range(12)
            for p, m in ((major, False), (minor, True))]
    _, root, is_minor = max(fits)
    return root, is_minor


def envelope(S, freqs):
    times = np.arange(0, len(S) * HOP / SR, 1 / ENV_FPS)
    cols = []
    for lo, hi in ((30, 160), (300, 2500), (4000, 10000)):
        e = np.sqrt((S[:, (freqs >= lo) & (freqs < hi)] ** 2).mean(1))
        e = np.interp(times, np.arange(len(S)) * HOP / SR, e)
        cols.append(np.clip(e / (np.percentile(e, 98) + 1e-9), 0, 1))
    return (np.stack(cols, 1) * 255).astype(np.uint8)


tracks = []
for path in sorted((ROOT / "music").glob("*.mp3")):
    S = spectrogram(decode(path))
    freqs = np.fft.rfftfreq(WIN, 1 / SR)
    onset = onset_strength(S, freqs)
    bpm = tempo(onset)
    beats, local = track_beats(onset, bpm)
    root, is_minor = key(S, freqs)
    names = "C C# D Eb E F F# G Ab A Bb B".split()
    gaps = np.diff(beats) * HOP / SR
    contrast = local[beats].mean() / local.mean()
    print(f"{path.name}: {bpm:.1f} bpm, {len(beats)} beats, beat gap {gaps.mean():.3f}±{gaps.std():.3f}s, "
          f"onset at beats {contrast:.1f}x average, key {names[root]} {'minor' if is_minor else 'major'}")
    tracks.append({
        "file": path.name,
        "title": tag(path, "title") or path.stem.replace("+", " "),
        "artist": tag(path, "artist") or UNTAGGED_ARTISTS.get(path.name, ""),
        "bpm": round(bpm, 1), "root": int(root), "minor": bool(is_minor),
        "beats": [round(float(b) * HOP / SR, 3) for b in beats],
        "envelopeFPS": ENV_FPS,
        "envelope": base64.b64encode(envelope(S, freqs).tobytes()).decode(),
    })
OUT.write_text(json.dumps(tracks, ensure_ascii=False))
print("wrote", OUT.relative_to(ROOT), OUT.stat().st_size // 1024, "KB")
