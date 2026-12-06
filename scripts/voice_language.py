#!/usr/bin/env python3
"""Voice-only startup language selection for the native macOS simulator."""
import json
import os
import fcntl
import time
import re
import subprocess
import sys
import tempfile
from pathlib import Path

LANGUAGES = {
    "en": "English is selected.",
    "te": "తెలుగు భాష ఎంపిక చేయబడింది.",
    "hi": "हिंदी भाषा चुनी गई है।",
}
PATTERNS = {
    "en": r"\b(?:english|inglish)\b|ఇంగ్లీష్|अंग्रेज़ी|अंग्रेजी",
    "te": r"\b(?:telugu|telgu|telegu|t elugu)\b|తెలుగు|तेलुगु",
    "hi": r"\b(?:hindi|hindee)\b|हिंदी|हिन्दी|హిందీ",
}

def parse_language(text):
    matches = [code for code, pattern in PATTERNS.items()
               if re.search(pattern, text.lower())]
    return matches[0] if len(matches) == 1 else None

def publish(path, message, selected=""):
    tmp = path.with_suffix(".tmp")
    tmp.write_text(json.dumps({"message": message, "selected": selected},
                              ensure_ascii=False), encoding="utf-8")
    tmp.replace(path)

def speak(text, code):
    from native_speech import open_audio_lock, installed_voices, play_request, GAP_SECONDS
    fd=open_audio_lock()
    try:
        fcntl.flock(fd,fcntl.LOCK_EX)
        # Child playback inherits lock if the startup helper is terminated.
        previous=os.environ.get("SMART_ASSIT_AUDIO_FD")
        os.environ["SMART_ASSIT_AUDIO_FD"]=str(fd)
        try:
            play_request({"language":code,"text":text},installed_voices())
            return True
        finally:
            if previous is None:
                os.environ.pop("SMART_ASSIT_AUDIO_FD",None)
            else:
                os.environ["SMART_ASSIT_AUDIO_FD"]=previous
            time.sleep(GAP_SECONDS)
    except Exception:
        return False
    finally:
        os.close(fd)

def main(path):
    try:
        import sounddevice as sd
        import speech_recognition as sr
        recognizer = sr.Recognizer()
        recognizer.operation_timeout = 8
        info = sd.query_devices(kind="input")
        rate = int(info["default_samplerate"])
        sd.check_input_settings(channels=1, dtype="int16", samplerate=rate)
    except Exception as exc:
        publish(path, "Microphone setup failed: " + str(exc))
        return 1
    for attempt in range(5):
        publish(path, "Listen to the question. Then say Telugu, English, or Hindi.")
        prompt = ("Welcome to Smart Assit. Please say Telugu, English, or Hindi after the tone."
                  if attempt == 0 else "I did not recognize the language. Please say Telugu, English, or Hindi after the tone.")
        speak(prompt, "en")
        try:
            subprocess.run(["/usr/bin/afplay", "/System/Library/Sounds/Tink.aiff"], timeout=3,
                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        except (OSError, subprocess.SubprocessError):
            pass
        publish(path, "Listening now. Say Telugu, English, or Hindi.")
        try:
            recording = sd.rec(int(rate * 5), samplerate=rate, channels=1, dtype="int16")
            sd.wait()
            audio = sr.AudioData(recording.tobytes(), rate, 2)
        except Exception as exc:
            publish(path, "Microphone unavailable. Check macOS permission: " + str(exc))
            return 1
        publish(path, "Recognizing your spoken language...")
        code = None
        try:
            for locale in ("en-IN", "te-IN", "hi-IN"):
                try:
                    transcript = recognizer.recognize_google(audio, language=locale)
                except sr.UnknownValueError:
                    continue
                code = parse_language(transcript)
                if code:
                    break
        except sr.RequestError as exc:
            publish(path, "Speech recognition unavailable. Check internet access: " + str(exc))
            speak("Speech recognition is unavailable. Please check your internet connection.", "en")
            return 1
        if code:
            confirmation = LANGUAGES[code]
            publish(path, confirmation)
            if speak(confirmation, code):
                publish(path, confirmation, code)
            else:
                publish(path, confirmation + " (Audio output unavailable. Install a matching voice.)", code)
            return 0
    publish(path, "No language recognized after five attempts. Restart the simulator and try again.")
    speak("No language recognized. Please restart Smart Assit and try again.", "en")
    return 1

if __name__ == "__main__":
    if len(sys.argv)==4 and sys.argv[1]=="--speak":
        raise SystemExit(0 if speak(sys.argv[3],sys.argv[2]) else 1)
    raise SystemExit(main(Path(sys.argv[1])))
