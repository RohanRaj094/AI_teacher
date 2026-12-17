"""Voice STT and TTS routes."""

from fastapi import APIRouter, Depends, File, UploadFile

from app.api.deps import get_current_user
from app.models.user import User
from app.schemas.domain import STTResponse, TTSRequest, TTSResponse, VoiceCapabilitiesResponse
from app.services.voice.voice_service import VoiceService

router = APIRouter(prefix="/voice", tags=["Voice Interaction"])


@router.get("/capabilities", response_model=VoiceCapabilitiesResponse)
def get_voice_capabilities(_current_user: User = Depends(get_current_user)) -> VoiceCapabilitiesResponse:
    return VoiceCapabilitiesResponse(**VoiceService().get_capabilities())


@router.post("/stt", response_model=STTResponse)
async def speech_to_text(
    audio: UploadFile = File(...),
    _current_user: User = Depends(get_current_user),
) -> STTResponse:
    data = await audio.read()
    res = await VoiceService().transcribe_audio(
        filename=audio.filename or "audio.wav",
        content_type=audio.content_type,
        audio_bytes=data,
    )
    return STTResponse(**res)


@router.post("/tts", response_model=TTSResponse)
async def text_to_speech(
    req: TTSRequest,
    _current_user: User = Depends(get_current_user),
) -> TTSResponse:
    res = await VoiceService().synthesize_speech(text=req.text, rate=req.rate)
    return TTSResponse(**res)
