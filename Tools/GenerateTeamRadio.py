"""Generate original race-engineer and race-control lines with ElevenLabs.

Required environment variables:
  ELEVENLABS_API_KEY
  ELEVENLABS_ENGINEER_VOICE_ID
  ELEVENLABS_CONTROL_VOICE_ID

Run from the repository root. Generated MP3 files are written to
Content/Audio/TeamRadio. Never commit an API key or place it in this script.
"""
import json
import os
import pathlib
import urllib.error
import urllib.request

API_KEY = os.environ.get("ELEVENLABS_API_KEY")
ENGINEER_VOICE = os.environ.get("ELEVENLABS_ENGINEER_VOICE_ID")
CONTROL_VOICE = os.environ.get("ELEVENLABS_CONTROL_VOICE_ID")

if not API_KEY or not ENGINEER_VOICE or not CONTROL_VOICE:
    raise SystemExit(
        "Missing ElevenLabs environment configuration. Set the API key and "
        "two selected voice IDs outside source control."
    )

OUTPUT_DIR = pathlib.Path("Content/Audio/TeamRadio")
OUTPUT_DIR.mkdir(parents=True, exist_ok=True)

LINES = [
    ("engineer", "engineer_box_box", "Box, box. Confirm the pit entry is clear."),
    ("engineer", "engineer_battery", "Overtake deployment is available. Use it on the next straight."),
    ("engineer", "engineer_gap", "You are within one second of the car ahead. Prepare the pass."),
    ("engineer", "engineer_yellow", "Yellow flag in sector two. Lift and be ready to slow."),
    ("engineer", "engineer_stay_out", "Stay out. Track position is more valuable right now."),
    ("engineer", "engineer_finish", "That's the chequered flag. P one. Brilliant drive."),
    ("control", "control_five_seconds", "Five seconds to the start."),
    ("control", "control_green", "The race is underway."),
    ("control", "control_safety_car", "Safety car deployed. Maintain your position."),
    ("control", "control_red_flag", "Red flag. The session is suspended."),
]

def generate(voice_id, text, output_path):
    endpoint = (
        "https://api.elevenlabs.io/v1/text-to-speech/"
        + voice_id
        + "?output_format=mp3_44100_128"
    )
    body = json.dumps({
        "text": text,
        "model_id": "eleven_v4",
    }).encode("utf-8")
    request = urllib.request.Request(
        endpoint,
        data=body,
        headers={
            "xi-api-key": API_KEY,
            "Content-Type": "application/json",
            "Accept": "audio/mpeg",
        },
        method="POST",
    )
    try:
        with urllib.request.urlopen(request, timeout=120) as response:
            audio = response.read()
    except urllib.error.HTTPError as error:
        detail = error.read().decode("utf-8", errors="replace")
        raise RuntimeError("ElevenLabs request failed: %s %s" % (error.code, detail))

    if not audio.startswith(b"ID3") and not audio.startswith(b"\xff\xfb"):
        raise RuntimeError("The API response was not a recognizable MP3: " + output_path.name)
    output_path.write_bytes(audio)
    print("Generated %s (%d bytes)" % (output_path, len(audio)))

for role, filename, text in LINES:
    voice_id = ENGINEER_VOICE if role == "engineer" else CONTROL_VOICE
    generate(voice_id, text, OUTPUT_DIR / (filename + ".mp3"))

print("Generated %d original team-radio clips." % len(LINES))
