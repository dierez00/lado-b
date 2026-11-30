"""Build or verify the original ON AIR scripts using a locally installed Flite."""
import argparse
import ctypes
import json
import math
import struct
import wave
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
MANIFEST = ROOT / "backend/resources/radio_program.json"
AUDIO = ROOT / "frontend/assets/radio"


def clips():
    for station in json.loads(MANIFEST.read_text(encoding="utf-8")):
        for segment in station["segments"]:
            if segment["assetKey"]:
                yield segment["assetKey"], segment["transcript"]


def initialize_voice():
    engine = ctypes.CDLL("libflite.so.1", mode=ctypes.RTLD_GLOBAL)
    stock_voice = ctypes.CDLL("libflite_cmu_us_slt.so.1")
    engine.flite_init.restype = ctypes.c_int
    engine.flite_init()
    stock_voice.register_cmu_us_slt.argtypes = [ctypes.c_char_p]
    stock_voice.register_cmu_us_slt.restype = ctypes.c_void_p
    voice = stock_voice.register_cmu_us_slt(None)
    if not voice:
        raise RuntimeError("Flite could not initialize the stock CMU US SLT voice.")
    engine.flite_text_to_speech.argtypes = [ctypes.c_char_p, ctypes.c_void_p, ctypes.c_char_p]
    engine.flite_text_to_speech.restype = ctypes.c_float
    return engine, voice


def verify(path):
    with wave.open(str(path), "rb") as wav:
        if (wav.getnchannels(), wav.getsampwidth(), wav.getframerate()) != (1, 2, 16000):
            raise ValueError(f"{path.name}: expected mono 16-bit PCM at 16 kHz")
        samples = list(struct.iter_unpack("<h", wav.readframes(wav.getnframes())))
        seconds = len(samples) / wav.getframerate()
    peak = max(abs(sample[0]) for sample in samples)
    rms = math.sqrt(sum(sample[0] ** 2 for sample in samples) / len(samples))
    if not (2 < seconds < 45 and 600 < peak < 32767 and rms > 100):
        raise ValueError(f"{path.name}: invalid duration, level or peak")
    print(f"{path.name}: {seconds:.2f} s, peak {peak}, RMS {rms:.0f}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--verify", action="store_true", help="check existing files without loading Flite")
    args = parser.parse_args()
    engine, voice = initialize_voice() if not args.verify else (None, None)
    for key, script in clips():
        path = AUDIO / f"{key}.wav"
        if engine and engine.flite_text_to_speech(script.encode(), voice, str(path).encode()) <= 0:
            raise RuntimeError(f"Flite failed to create {path.name}")
        verify(path)


if __name__ == "__main__":
    main()
