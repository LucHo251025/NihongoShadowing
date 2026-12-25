import asyncio
import json
import os
import re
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

# Seconds before the fallback model is started alongside a slow primary model.
_HEDGE_DELAY_SECONDS = float(os.getenv("GEMINI_ROLEPLAY_HEDGE_SECONDS", "2"))
_REQUEST_TIMEOUT_SECONDS = 20

# The fallback model sometimes writes どちらなさいますか or どちらにななさいますか.
_CHOICE_PARTICLE = re.compile(r"(どちら|どれ|どのサイズ)(?:に?な)?(?=なさいます)")


def _fix_choice_particle(text: str) -> str:
    return _CHOICE_PARTICLE.sub(r"\1に", text)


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
3. Learners copy your Japanese, so ai_reply and suggestions must be natural and
   grammatically correct. Check every particle before answering. In KEIGO,
   when offering a choice, write AとB、どちらになさいますか.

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
            temperature=0.4,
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

        async def ask(key: str, model: str) -> ChatResponseResp:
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
                        timeout=_REQUEST_TIMEOUT_SECONDS,
                    )
                parsed = json.loads(response.text)
                reply = parsed["ai_reply"]
                if not isinstance(reply, str) or not reply.strip():
                    raise ValueError("Empty roleplay reply")
                reply = _fix_choice_particle(reply)

                grammar = None
                suggestions = []
                if conversation_style == "learning":
                    suggestions = [_fix_choice_particle(text) for text in parsed.get("suggestions") or []
                                   if isinstance(text, str)]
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
            except asyncio.CancelledError:
                raise
            except Exception as exc:
                code = getattr(exc, "code", None)
                print(f"[roleplay] Gemini failure: {type(exc).__name__} ({code}) model={model}")
                raise

        for key_index, key in enumerate(_GEMINI_KEY_POOL):
            try:
                # Another key keeps the better model; on the last key use the fallback.
                last_key = key_index + 1 == len(_GEMINI_KEY_POOL)
                return await _first_reply(
                    lambda model: ask(key, model), models, fallback_on_quota=last_key)
            except Exception as exc:
                code = getattr(exc, "code", None)
                # Rotate keys only on quota; other failures already tried every model.
                if code == 429 and not last_key:
                    continue
                raise RoleplayAIUnavailable(60 if code == 429 else 10) from exc


def _is_transient(error: BaseException) -> bool:
    return (getattr(error, "code", None) in (500, 502, 503, 504)
            or isinstance(error, asyncio.TimeoutError))


async def _first_reply(ask, models: List[str], fallback_on_quota: bool = False):
    """Return the first successful reply, hedging slow models.

    The primary model sometimes hangs until the timeout. Rather than wait for
    it, the next model starts after _HEDGE_DELAY_SECONDS (or as soon as the
    current one fails transiently) and whichever answers first wins. Other
    errors, such as a bad key, stop at once: another model with the same key
    would fail the same way. Quota (429) is counted per model, so with
    fallback_on_quota the next model is tried as well.
    """
    def recoverable(error: BaseException) -> bool:
        return (_is_transient(error)
                or (fallback_on_quota and getattr(error, "code", None) == 429))

    pending: set[asyncio.Task] = set()
    errors: list[BaseException] = []

    def settle(done) -> object | None:
        for task in done:
            if task.exception() is None:
                return task
            errors.append(task.exception())
        return None

    try:
        for index, model in enumerate(models):
            pending.add(asyncio.create_task(ask(model)))
            if index + 1 == len(models):
                break
            done, pending = await asyncio.wait(
                pending, timeout=_HEDGE_DELAY_SECONDS, return_when=asyncio.FIRST_COMPLETED)
            winner = settle(done)
            if winner is not None:
                return winner.result()
            fatal = next((e for e in errors if not recoverable(e)), None)
            if fatal is not None:
                raise fatal
        while pending:
            done, pending = await asyncio.wait(pending, return_when=asyncio.FIRST_COMPLETED)
            winner = settle(done)
            if winner is not None:
                return winner.result()
            fatal = next((e for e in errors if not recoverable(e)), None)
            if fatal is not None:
                raise fatal
        raise errors[-1]
    finally:
        for task in pending:
            task.cancel()
