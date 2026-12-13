"""Download and extract the RAVDESS speech corpus for training.

    python prepare_ravdess.py

RAVDESS is licensed CC BY-NC-SA 4.0 (non-commercial). It is used here for a
research/demo build; see README.md for what to do before a commercial release.
The raw audio is written to ``voice_model/data/`` and is git-ignored.
"""

from __future__ import annotations

import os
import shutil
import urllib.request
import zipfile

URL = "https://zenodo.org/records/1188976/files/Audio_Speech_Actors_01-24.zip"

BASE = os.path.dirname(os.path.abspath(__file__))
DATA = os.path.join(BASE, "data")
ARCHIVE = os.path.join(DATA, "_download", "ravdess.zip")


def main() -> None:
    os.makedirs(os.path.dirname(ARCHIVE), exist_ok=True)
    if not os.path.exists(ARCHIVE):
        print(f"downloading {URL}")
        with urllib.request.urlopen(URL) as response, open(ARCHIVE, "wb") as handle:
            shutil.copyfileobj(response, handle)
        print(f"saved {ARCHIVE} ({os.path.getsize(ARCHIVE) / 1024 / 1024:.0f} MB)")
    else:
        print(f"using cached {ARCHIVE}")

    print("extracting…")
    with zipfile.ZipFile(ARCHIVE) as archive:
        archive.extractall(DATA)

    wavs = []
    for root, _dirs, files in os.walk(DATA):
        wavs.extend(os.path.join(root, name) for name in files if name.endswith(".wav"))
    print(f"found {len(wavs)} WAV files under {DATA}")
    if not wavs:
        raise SystemExit("Extraction produced no WAV files.")


if __name__ == "__main__":
    main()
