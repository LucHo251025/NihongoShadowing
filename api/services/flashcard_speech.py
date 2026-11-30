"""Japanese phoneme assessment with the local HuBERT CTC model."""
import io
import json
import os
import wave
from functools import lru_cache
from importlib.util import find_spec
from pathlib import Path
from threading import Lock

MODEL_DIR = Path(os.getenv('FLASHCARD_SPEECH_MODEL_DIR') or
                 Path(__file__).resolve().parents[1] / '.flashcard-model')
_inference_lock = Lock()
_IGNORED = {'PAD', 'SOS', 'EOS', 'sil', 'pau'}


def available():
    return (
        all((MODEL_DIR / name).is_file() for name in ('model_q4.onnx', 'vocab.json'))
        and all(find_spec(name) is not None for name in ('onnxruntime', 'numpy', 'pyopenjtalk'))
    )


@lru_cache(maxsize=1)
def _model():
    import onnxruntime as ort

    vocab = json.loads((MODEL_DIR / 'vocab.json').read_text(encoding='utf-8'))
    options = ort.SessionOptions()
    options.intra_op_num_threads = 2
    session = ort.InferenceSession(str(MODEL_DIR / 'model_q4.onnx'),
                                   sess_options=options, providers=['CPUExecutionProvider'])
    return session, {index: token for token, index in vocab.items()}


def _phonemes(raw):
    result = []
    for token in raw:
        if token in _IGNORED:
            continue
        # Ignore vowel devoicing: it is a normal variation in Japanese.
        vowel = {'I': 'i', 'U': 'u'}.get(token, token)
        if vowel.endswith(':'):
            # Long vowels count as two units when comparing the sound sequence.
            result.extend([vowel[:-1], vowel[:-1]])
        else:
            result.append(vowel)
    return result


def _align_phonemes(expected, heard):
    costs = [list(range(len(heard) + 1))]
    for left_index, left in enumerate(expected, 1):
        previous = costs[-1]
        current = [left_index]
        for right_index, right in enumerate(heard, 1):
            current.append(min(previous[right_index] + 1, current[-1] + 1,
                               previous[right_index - 1] + (left != right)))
        costs.append(current)

    edits = []
    i, j = len(expected), len(heard)
    while i or j:
        if i and j and costs[i][j] == costs[i - 1][j - 1] + (expected[i - 1] != heard[j - 1]):
            if expected[i - 1] != heard[j - 1]:
                edit = {'kind': 'substitution', 'expected': expected[i - 1],
                        'heard': heard[j - 1], 'position': i}
                if i < len(expected) and j < len(heard) and expected[i] == heard[j]:
                    edit['next_sound'] = expected[i]
                edits.append(edit)
            i, j = i - 1, j - 1
        elif i and costs[i][j] == costs[i - 1][j] + 1:
            edits.append({'kind': 'omission', 'expected': expected[i - 1], 'position': i})
            i -= 1
        else:
            edits.append({'kind': 'insertion', 'heard': heard[j - 1], 'position': i})
            j -= 1
    return costs[-1][-1], list(reversed(edits))


def assess(audio, reference):
    import numpy as np
    import pyopenjtalk

    with wave.open(io.BytesIO(audio), 'rb') as clip:
        signal = np.frombuffer(clip.readframes(clip.getnframes()), dtype='<i2')
    samples = signal.astype(np.float32) / 32768
    # Trim leading/trailing quiet frames while keeping short consonants.
    block = 160
    padded = np.pad(samples, (0, -len(samples) % block)).reshape(-1, block)
    energy = np.sqrt(np.mean(padded ** 2, axis=1))
    if float(energy.max()) < .003:
        return {'status': 'no_speech'}
    active = np.flatnonzero(energy >= max(.002, float(energy.max()) * .04))
    left, right = int(active[0]) * block, (int(active[-1]) + 1) * block
    signal = np.pad(samples[max(0, left - block * 3):right + block * 3], 2400)

    with _inference_lock:
        session, vocab = _model()
        expected = _phonemes(pyopenjtalk.g2p(reference).split())
        logits = session.run(None, {'input_values': signal[None, :]})[0][0]
    ids = logits.argmax(axis=-1).tolist()
    decoded = [vocab[key] for i, key in enumerate(ids) if i == 0 or key != ids[i - 1]]
    heard = _phonemes(decoded)
    if not heard or all(token == 'UNK' for token in heard):
        return {'status': 'no_speech'}
    if not expected or 'UNK' in expected:
        raise ValueError('No usable phonemes for reference')
    distance, corrections = _align_phonemes(expected, heard)
    return {
        'status': 'scored',
        'accuracy': round(100 * (1 - distance / max(len(expected), len(heard)))),
        'matched': distance == 0,
        'source': 'local_phoneme_ai',
        'corrections': corrections,
    }
