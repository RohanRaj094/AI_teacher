"""Modular Voice STT/TTS service with Windows SAPI local synthesis and graceful fallback."""

import base64
import platform
import subprocess
import tempfile
from pathlib import Path
from typing import Optional

import httpx

from app.core.config import get_settings
from app.core.exceptions import ExternalProviderError, ValidationAppError


class VoiceService:
    """Replaceable STT/TTS facade ensuring text mode always remains available."""

    def get_capabilities(self) -> dict:
        settings = get_settings()
        api_key = (settings.VOICE_API_KEY or settings.AI_API_KEY).strip()
        stt_prov = settings.STT_PROVIDER.lower()
        tts_prov = settings.TTS_PROVIDER.lower()

        stt_available = stt_prov == "openai_compatible" and bool(api_key)
        tts_available = (tts_prov == "openai_compatible" and bool(api_key)) or (
            tts_prov == "windows_sapi" and platform.system() == "Windows"
        )
        return {
            "stt_provider": stt_prov,
            "tts_provider": tts_prov,
            "stt_available": stt_available,
            "tts_available": tts_available,
            "fallback_mode": not (stt_available and tts_available),
            "message": (
                "Voice ready (local Windows TTS + client/text STT fallback)."
                if tts_available and not stt_available
                else "Full voice API active."
                if (stt_available and tts_available)
                else "Client/text fallback mode active."
            ),
        }

    async def transcribe_audio(
        self,
        filename: str,
        content_type: Optional[str],
        audio_bytes: bytes,
    ) -> dict:
        if not audio_bytes:
            raise ValidationAppError("Audio payload is empty.")

        settings = get_settings()
        api_key = (settings.VOICE_API_KEY or settings.AI_API_KEY).strip()
        if settings.STT_PROVIDER.lower() == "openai_compatible" and api_key:
            url = f"{settings.VOICE_BASE_URL.rstrip('/')}/audio/transcriptions"
            headers = {"Authorization": f"Bearer {api_key}"}
            files = {"file": (filename or "audio.wav", audio_bytes, content_type or "audio/wav")}
            data = {"model": "whisper-1"}
            try:
                async with httpx.AsyncClient(timeout=30) as client:
                    resp = await client.post(url, headers=headers, files=files, data=data)
                    resp.raise_for_status()
                    text = resp.json().get("text", "").strip()
                    return {
                        "transcript": text,
                        "provider": "openai_compatible",
                        "fallback_used": False,
                        "message": "Transcription complete.",
                    }
            except httpx.HTTPError as exc:
                raise ExternalProviderError(f"Speech-to-text API error: {exc}") from exc

        return {
            "transcript": "",
            "provider": "client_fallback",
            "fallback_used": True,
            "message": (
                "Server STT provider is not configured. Use browser/device speech recognition "
                "or type your question directly in the text box."
            ),
        }

    async def synthesize_speech(self, text: str, rate: int = 0) -> dict:
        settings = get_settings()
        api_key = (settings.VOICE_API_KEY or settings.AI_API_KEY).strip()
        tts_prov = settings.TTS_PROVIDER.lower()

        if tts_prov == "openai_compatible" and api_key:
            url = f"{settings.VOICE_BASE_URL.rstrip('/')}/audio/speech"
            headers = {
                "Authorization": f"Bearer {api_key}",
                "Content-Type": "application/json",
            }
            payload = {"model": "tts-1", "voice": "alloy", "input": text[:4000]}
            try:
                async with httpx.AsyncClient(timeout=30) as client:
                    resp = await client.post(url, headers=headers, json=payload)
                    resp.raise_for_status()
                    encoded = base64.b64encode(resp.content).decode("ascii")
                    return {
                        "mode": "audio_base64",
                        "mime_type": "audio/mpeg",
                        "audio_base64": encoded,
                        "text": text,
                        "provider": "openai_compatible",
                    }
            except httpx.HTTPError:
                pass

        if tts_prov == "windows_sapi" and platform.system() == "Windows":
            wav_b64 = self._windows_sapi_wav_base64(text, rate)
            if wav_b64:
                return {
                    "mode": "audio_base64",
                    "mime_type": "audio/wav",
                    "audio_base64": wav_b64,
                    "text": text,
                    "provider": "windows_sapi",
                }

        return {
            "mode": "client_tts",
            "mime_type": None,
            "audio_base64": None,
            "text": text,
            "provider": "client_fallback",
        }

    @staticmethod
    def _windows_sapi_wav_base64(text: str, rate: int) -> Optional[str]:
        safe_text = text.replace("\r", " ").replace("\n", " ")[:3500]
        try:
            with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as tmp_wav:
                wav_path = Path(tmp_wav.name)
            with tempfile.NamedTemporaryFile(mode="w", encoding="utf-8", suffix=".txt", delete=False) as tmp_txt:
                tmp_txt.write(safe_text)
                txt_path = Path(tmp_txt.name)

            ps_script = (
                "Add-Type -AssemblyName System.Speech; "
                "$s = New-Object System.Speech.Synthesis.SpeechSynthesizer; "
                f"$s.Rate = {int(rate)}; "
                f"$s.SetOutputToWaveFile('{str(wav_path)}'); "
                f"$t = Get-Content -Raw -Encoding UTF8 '{str(txt_path)}'; "
                "$s.Speak($t); "
                "$s.Dispose();"
            )
            proc = subprocess.run(
                ["powershell", "-NoProfile", "-Command", ps_script],
                capture_output=True,
                timeout=20,
                check=False,
            )
            if proc.returncode == 0 and wav_path.exists() and wav_path.stat().st_size > 44:
                return base64.b64encode(wav_path.read_bytes()).decode("ascii")
        except Exception:
            return None
        finally:
            try:
                wav_path.unlink(missing_ok=True)
            except Exception:
                pass
            try:
                txt_path.unlink(missing_ok=True)
            except Exception:
                pass
        return None
