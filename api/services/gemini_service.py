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
# ホットとなさいますか should be ホットになさいますか.
_CHOICE_TO = re.compile(r"(?<!こ)と(?=なさいます)")
# It also drops the お of お召し上がりですか.
_MISSING_O = re.compile(r"(?<!お)召し上がり(?=です|になります)")


def _fix_keigo_slips(text: str) -> str:
    text = _CHOICE_PARTICLE.sub(r"\1に", text)
    text = _CHOICE_TO.sub("に", text)
    return _MISSING_O.sub("お召し上がり", text)


_KEIGO_RULE = "Both speakers use formal Keigo/Teineigo."
# Matches the plain-form openers in roleplay_scenario_catalog.dart: staff stay polite.
_PLAIN_RULE = (
    "Choose the speech level by role. Friends, family and classmates speak plain form. "
    "Customers and passengers speak plain form to staff. Anyone serving a customer (shop, "
    "cafe or hotel staff, driver, clerk, doctor) stays polite in every sentence with です・ます, "
    "even when the customer speaks casually. In a job interview both sides stay polite. "
    "Never mix polite and plain form within one turn. ai_reply follows your role; "
    "suggestions follow the learner's role. When the learner's role speaks plain form, every "
    "suggestion must be plain form (店内で。 ホットにする。 映画が好き。) without です, ます, ください "
    "or お願いします, even if the learner's last message was polite. Do not correct plain form that suits the learner's role."
)


def _politeness_rule(mode: str) -> str:
    return _PLAIN_RULE if mode.lower() == "plain" else _KEIGO_RULE


# roleplay_chat_screen.dart puts both roles in the scenario description.
_ROLES = re.compile(r"Người học đóng vai ([^.]+)\. AI đóng vai ([^.(]+)")


def _role_rule(scenario_desc: str) -> str:
    """Say who plays whom: the context reads the same when the roles are swapped."""
    match = _ROLES.search(scenario_desc)
    if match is None:
        return ""
    learner, partner = (role.strip() for role in match.groups())
    return (
        f"Roles: you are {partner}; the learner is {learner}. These roles decide who says what, "
        "even if the context describes the scene from the other side.\n"
        f"- ai_reply is spoken by {partner}.\n"
        f"- Every suggestion is spoken by {learner} to {partner}, right after ai_reply. "
        f"If {learner} serves customers, suggestions are service lines: confirm the order or "
        "request, ask for missing details, give the price or guide the customer, always in です・ます. "
        f"They never order, request or choose as {partner} would, and never repeat ai_reply. "
        "suggestion_translations keep the same speaker and listener."
    )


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
            "Provide exactly 3 short Japanese suggestions: lines the learner's own role "
            "(Người học đóng vai) would say next to answer your ai_reply, never lines of your role."
            if conversation_style == "learning"
            else "Do not correct or evaluate the learner during the conversation. "
            "Do not provide suggestions. Stay in character, react to the latest answer, "
            "and ask one natural follow-up question that can move the conversation forward."
        )
        system_instruction = f"""
You are an AI Japanese conversation partner playing a role in a roleplay scenario.
Scenario: {scenario_title}
Context: {scenario_desc}
{_role_rule(scenario_desc)}
Politeness Mode: {mode.upper()}
{_politeness_rule(mode)}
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
    "suggestions": ["Learner's answer to ai_reply 1", "Learner's answer 2", "Learner's answer 3"],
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
        contents = []
        for msg in chat_history:
            role = "user" if msg["role"] == "user" else "model"
            contents.append(types.Content(role=role, parts=[types.Part(text=msg["content"])]))
        contents.append(types.Content(role="user", parts=[types.Part(text=user_message)]))

        def parse(text: str) -> ChatResponseResp:
            parsed = json.loads(text)
            reply = parsed["ai_reply"]
            if not isinstance(reply, str) or not reply.strip():
                raise ValueError("Empty roleplay reply")
            reply = _fix_keigo_slips(reply)

            grammar = None
            suggestions = []
            if conversation_style == "learning":
                suggestions = [_fix_keigo_slips(text) for text in parsed.get("suggestions") or []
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

        return await ask_gemini(contents, _config, parse)


async def ask_gemini(contents, config, parse, hedge_delay: float | None = None):
    """Return parse(answer) from the first model and key that work."""
    if not _GEMINI_KEY_POOL:
        raise RoleplayAIUnavailable(15)
    model_name = os.getenv("GEMINI_MODEL", "").strip() or "gemini-3.8-flash"
    fallback = os.getenv("GEMINI_ROLEPLAY_FALLBACK_MODEL", "gemini-3.5-flash-lite").strip()
    models = list(dict.fromkeys(name.removeprefix('models/') for name in (model_name, fallback) if name))

    async def ask(key: str, model: str):
        try:
            async with genai.Client(api_key=key, http_options=types.HttpOptions(
                retry_options=types.HttpRetryOptions(attempts=1),
            )).aio as client:
                response = await asyncio.wait_for(
                    client.models.generate_content(model=model, contents=contents, config=config),
                    timeout=_REQUEST_TIMEOUT_SECONDS,
                )
            return parse(response.text)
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
                lambda model: ask(key, model), models,
                fallback_on_quota=last_key, hedge_delay=hedge_delay)
        except Exception as exc:
            code = getattr(exc, "code", None)
            # Rotate keys only on quota; other failures already tried every model.
            if code == 429 and not last_key:
                continue
            raise RoleplayAIUnavailable(60 if code == 429 else 10) from exc


def _is_transient(error: BaseException) -> bool:
    return (getattr(error, "code", None) in (500, 502, 503, 504)
            or isinstance(error, asyncio.TimeoutError))


async def _first_reply(
    ask, models: List[str], fallback_on_quota: bool = False, hedge_delay: float | None = None,
):
    """Return the first successful reply, hedging slow models.

    The primary model sometimes hangs until the timeout. Rather than wait for
    it, the next model starts after hedge_delay seconds (or as soon as the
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
                pending, timeout=_HEDGE_DELAY_SECONDS if hedge_delay is None else hedge_delay,
                return_when=asyncio.FIRST_COMPLETED)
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
