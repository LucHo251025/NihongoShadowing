import asyncio
import json
import os
from typing import List

from google import genai
from google.genai import types
from pykakasi import kakasi

from ..schemas.roleplay import ChatResponseResp, GrammarCorrectionSchema


_main_key = os.getenv("GEMINI_API_KEY", "")
_raw_keys = os.getenv("GEMINI_API_KEYS", "")
_GEMINI_KEY_POOL = [key.strip() for key in _raw_keys.split(",") if key.strip()]

if _main_key and _main_key not in _GEMINI_KEY_POOL:
    _GEMINI_KEY_POOL.insert(0, _main_key)

_reading_converter = kakasi()


class RoleplayAIUnavailable(Exception):
    def __init__(self, retry_after_seconds: int):
        super().__init__("Roleplay AI is temporarily unavailable.")
        self.retry_after_seconds = retry_after_seconds


class RoleplayAIService:
    @staticmethod
    async def generate_reply(
        scenario_title: str,
        scenario_desc: str,
        mode: str,
        chat_history: List[dict],
        user_message: str,
        conversation_style: str = "learning",
    ) -> ChatResponseResp:
        learning_instructions = (
            "Check the learner's latest sentence for grammar, word choice and the "
            "required politeness. For a clear mistake, provide one correction with "
            "the original Japanese fragment, the corrected Japanese and a brief "
            "Vietnamese explanation. For example, "
            "くださいでした in a request should be corrected to ください. "
            "Return null for grammar_correction when the sentence is already appropriate. "
            "Provide exactly 3 short Japanese suggestions for the next turn."
            if conversation_style == "learning"
            else "Do not correct or evaluate the learner during the conversation. "
            "Do not provide suggestions. Stay in character, react to the latest answer, "
            "and ask one natural follow-up question that can move the conversation forward."
        )
        system_instruction = f"""
You are an AI Japanese conversation partner playing a role in a roleplay scenario.
Scenario: {scenario_title}
Context: {scenario_desc}
Politeness Mode: {mode.upper()}
(If mode is KEIGO, you and the user MUST communicate in formal Keigo/Teineigo. If mode is PLAIN, you both MUST communicate in casual/plain form.)
Practice Style: {conversation_style.upper()}

Your tasks:
1. Reply naturally in character. Carry forward facts from earlier turns (order,
   size, takeaway or dine-in). Ask only for information that is still missing.
2. {learning_instructions}

You MUST completely adhere to the following JSON structure. Output only valid JSON without any markdown block formatting code. For natural style, suggestions must be an empty array and grammar_correction must be null. For learning style, suggestions must have exactly 3 items; grammar_correction must be null or an object.
{{
    "ai_reply": "Your in-character conversational response in Japanese.",
    "reply_translation": "A concise Vietnamese translation of ai_reply.",
    "suggestion_translations": ["Vietnamese translations in the same order as suggestions; empty for natural style"],
    "suggestions": ["Next sentence 1", "Next sentence 2", "Next sentence 3"],
    "grammar_correction": {{
        "error": "The wrongly phrased part of the user's sentence",
        "correction": "The corrected Japanese phrase",
        "explanation": "Short explanation in Vietnamese of why it was wrong."
    }}
}}
"""

        _config = types.GenerateContentConfig(
            system_instruction=system_instruction,
            response_mime_type="application/json",
            temperature=0.7,
        )
        model_name = os.getenv("GEMINI_MODEL", "").strip() or "gemini-3.8-flash"
        fallback = os.getenv("GEMINI_ROLEPLAY_FALLBACK_MODEL", "gemini-3.5-flash-lite").strip()
        models = list(dict.fromkeys(name.removeprefix('models/') for name in (model_name, fallback) if name))


        contents = []
        for msg in chat_history:
            role = "user" if msg["role"] == "user" else "model"
            contents.append(types.Content(role=role, parts=[types.Part(text=msg["content"])]))
        contents.append(types.Content(role="user", parts=[types.Part(text=user_message)]))

        if not _GEMINI_KEY_POOL:
            raise RoleplayAIUnavailable(15)

        attempts = [(key, model) for key in _GEMINI_KEY_POOL for model in models]
        for index, (key, model) in enumerate(attempts):
            try:
                async with genai.Client(api_key=key, http_options=types.HttpOptions(
                    retry_options=types.HttpRetryOptions(attempts=1),
                )).aio as client:
                    response = await asyncio.wait_for(
                        client.models.generate_content(
                            model=model,
                            contents=contents,
                            config=_config,
                        ),
                        timeout=20,
                    )
                parsed = json.loads(response.text)
                reply = parsed["ai_reply"]
                if not isinstance(reply, str) or not reply.strip():
                    raise ValueError("Empty roleplay reply")

                grammar = None
                suggestions = []
                if conversation_style == "learning":
                    suggestions = parsed.get("suggestions") or []
                    if parsed.get("grammar_correction"):
                        grammar = GrammarCorrectionSchema(**parsed["grammar_correction"])

                reading = "".join(part["hira"] for part in _reading_converter.convert(reply))
                return ChatResponseResp(
                    ai_reply=reply,
                    reading=reading if reading != reply else None,
                    reply_translation=parsed.get("reply_translation"),
                    suggestion_translations=parsed.get("suggestion_translations") or [] if suggestions else [],
                    suggestions=suggestions,
                    grammar_correction=grammar,
                )
            except Exception as exc:
                code = getattr(exc, "code", None)
                print(f"[roleplay] Gemini failure: {type(exc).__name__} ({code}) model={model}")
                # Switch models for transient outages; rotate keys only on quota.
                if (code in (500, 502, 503, 504) or isinstance(exc, asyncio.TimeoutError)) and index + 1 < len(attempts) and attempts[index + 1][0] == key:
                    continue
                if code == 429:
                    next_key = next((i for i in range(index + 1, len(attempts)) if attempts[i][0] != key), None)
                    if next_key is not None:
                        # Skip the remaining models for this exhausted key.
                        attempts[index + 1:next_key] = []
                        continue
                raise RoleplayAIUnavailable(60 if code == 429 else 10) from exc
