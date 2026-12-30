from pydantic import AfterValidator, BaseModel
from typing import Annotated, List, Optional
from datetime import datetime, timezone
from enum import Enum

def _mark_utc(value: datetime) -> datetime:
    return value if value.tzinfo else value.replace(tzinfo=timezone.utc)

# The database stores naive UTC; without the offset clients read it as local time.
UtcDatetime = Annotated[datetime, AfterValidator(_mark_utc)]

class RoleplayMode(str, Enum):
    keigo = "keigo"
    plain = "plain"

class ConversationStyle(str, Enum):
    natural = "natural"
    learning = "learning"

class GrammarCorrectionSchema(BaseModel):
    error: str
    correction: str
    explanation: str

class ReviewImprovement(BaseModel):
    original: str
    better: str
    translation: str = ""
    explanation: str = ""

class SessionReviewResp(BaseModel):
    praise: str
    improvements: List[ReviewImprovement] = []
    next_step: str

class RoleplayScenarioBase(BaseModel):
    title: str
    description: Optional[str] = None
    icon_url: Optional[str] = None

class RoleplayScenarioResp(RoleplayScenarioBase):
    id: int

    class Config:
        from_attributes = True

class SessionCreateReq(BaseModel):
    scenario_id: int
    mode: RoleplayMode = RoleplayMode.keigo

class SessionModeUpdateReq(BaseModel):
    mode: RoleplayMode

class SessionResp(BaseModel):
    id: int
    scenario_id: int
    mode: RoleplayMode
    created_at: UtcDatetime

    class Config:
        from_attributes = True

class ChatRequestReq(BaseModel):
    session_id: int
    message: str
    conversation_style: ConversationStyle = ConversationStyle.learning

class ChatResponseResp(BaseModel):
    ai_reply: str
    reading: Optional[str] = None
    reply_translation: Optional[str] = None
    suggestion_translations: List[str] = []
    suggestions: List[str] = []
    grammar_correction: Optional[GrammarCorrectionSchema] = None

class RoleplayMessageResp(BaseModel):
    id: int
    session_id: int
    role: str
    content: str
    grammar_correction: Optional[GrammarCorrectionSchema] = None
    suggestions: Optional[List[str]] = None
    created_at: UtcDatetime

    class Config:
        from_attributes = True

class SessionHistoryResp(BaseModel):
    id: int
    scenario_id: int
    mode: RoleplayMode
    scenario_title: str
    scenario_description: Optional[str] = None
    message_count: int
    last_message: Optional[str] = None
    last_role: Optional[str] = None
    created_at: UtcDatetime
    last_message_at: Optional[UtcDatetime] = None

class SessionHistoryDetailResp(BaseModel):
    id: int
    scenario_id: int
    mode: RoleplayMode
    scenario_title: str
    scenario_description: Optional[str] = None
    created_at: UtcDatetime
    messages: List[RoleplayMessageResp] = []
    review: Optional[SessionReviewResp] = None
