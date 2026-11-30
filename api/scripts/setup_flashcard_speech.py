"""Download the pinned, Apache-2.0 Japanese phoneme model for local inference."""
import hashlib
from urllib.request import urlopen

from ..services.flashcard_speech import MODEL_DIR

SOURCE = ('https://huggingface.co/air-air/japanese-hubert-base-phoneme-ctc-v4-ONNX'
          '/resolve/a36617c5fbf7cfde02caa067716961c03cf4d87e/')
WEIGHT_SHA256 = '0151f5bd899a86aab0d34c06dba74689e60a95e6dce0a6642b6c005b74aef630'


def main():
    MODEL_DIR.mkdir(parents=True, exist_ok=True)
    for name in ('LICENSE', 'vocab.json', 'onnx/model_q4.onnx'):
        target = MODEL_DIR / name.split('/')[-1]
        with urlopen(SOURCE + name, timeout=60) as response:
            data = response.read(80_000_001)
        if len(data) > 80_000_000:
            raise ValueError(f'Unexpected model file size: {name}')
        if name.endswith('.onnx') and hashlib.sha256(data).hexdigest() != WEIGHT_SHA256:
            raise ValueError('Model checksum did not match')
        temporary = target.with_suffix(target.suffix + '.part')
        temporary.write_bytes(data)
        temporary.replace(target)
    print('Japanese flashcard speech model ready.')


if __name__ == '__main__':
    main()
