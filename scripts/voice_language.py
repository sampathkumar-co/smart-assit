#!/usr/bin/env python3
"""Voice-only startup language selection for the native macOS simulator."""
import json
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
    # macOS local voices first; online TTS only when a matching voice is unavailable.
    try:
        voices = subprocess.check_output(["/usr/bin/say", "-v", "?"], text=True, timeout=10)
        matches = []
        for line in voices.splitlines():
            item = re.match(r"^(.+?)\s+([a-z]{2}_[A-Z]{2})\s+#", line)
            if item and item.group(2).startswith(code + "_"):
                matches.append((item.group(2) != code + "_IN", item.group(1).strip()))
        if matches:
            voice = sorted(matches)[0][1]
            subprocess.run(["/usr/bin/say", "-v", voice, text], check=True, timeout=25)
            return True
    except (OSError, subprocess.SubprocessError):
        pass
    try:
        from gtts import gTTS
        with tempfile.TemporaryDirectory() as folder:
            audio = str(Path(folder) / "speech.mp3")
            gTTS(text, lang=code, timeout=8).save(audio)
            subprocess.run(["/usr/bin/afplay", audio], check=True, timeout=25)
        return True
    except Exception:
        return False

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
