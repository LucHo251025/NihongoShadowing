"""Prepare a Kaggle notebook for the separate N4, N3 and N2 draft datasets."""
import json
from pathlib import Path

WORKSPACE = Path(__file__).resolve().parents[3]
OUTPUT = WORKSPACE / 'dataTraining/exports/train-kaiwa-n4-n3-n2-private.ipynb'


def code(source):
    return {'cell_type': 'code', 'execution_count': None, 'metadata': {},
            'outputs': [], 'source': source.splitlines(keepends=True)}


def build():
    intro = ('# N4 → N3 → N2: thí nghiệm sinh câu hỏi và kaiwa\n'
             'Chọn GPU miễn phí, bật Internet nếu cần tải model, thêm gói dữ liệu riêng tư '
             '`kaiwa-n4-n3-n2-combined-v1.zip` vào Input. Chạy từng cell theo thứ tự. '
             'Kết quả chỉ là thí nghiệm với dữ liệu chưa duyệt; không tự động xuất bản. '
             'Checkpoint cũ 110/221 thuộc dữ liệu khác và không được dùng để resume ở đây.\n')
    setup = '''import os
os.environ['CUDA_VISIBLE_DEVICES'] = '0'
from pathlib import Path
import json, subprocess, sys, shutil
import torch
assert torch.cuda.is_available(), "Chưa bật GPU. Hãy chọn accelerator GPU rồi chạy lại."
print("GPU:", torch.cuda.get_device_name(0))
expected = '34177566aa6838f18859f9d0fd797b3c7b1018590d737d49cfbbe98f1a133236'
manifests = [p for p in Path('/kaggle/input').rglob('manifest.json')
             if p.parent.name == 'N4' and p.parent.parent.name == 'data'
             and json.loads(p.read_text()).get('dataset_fingerprint') == expected]
sources = {p.parents[2].resolve() for p in manifests}
if len(sources) != 1:
    raise RuntimeError('Gắn đúng một bộ dữ liệu Kaiwa riêng tư vào Input trước khi chạy.')
source = sources.pop()
work = Path('/kaggle/working/kaiwa-n4-n3-n2')
shutil.copytree(source, work, dirs_exist_ok=True)
subprocess.run([sys.executable, '-m', 'pip', 'install', '-r', str(work / 'learning/requirements-colab.txt')], check=True)
print('Đã chuẩn bị dữ liệu. Chạy N4 trước.')
'''
    def train(level, prerequisite=None):
        guard = '' if prerequisite is None else (
            f"assert (work / 'models/{prerequisite}/training_report.json').is_file(), "
            f"'Cần hoàn thành {prerequisite} trước.'\n"
            f"assert json.loads((work / 'models/{prerequisite}/training_report.json').read_text())['training_completed']\n")
        return guard + f'''level = '{level}'
manifest = json.loads((work / 'data' / level / 'manifest.json').read_text())
print('Bắt đầu', level, manifest['counts'], 'dataset:', manifest['dataset_fingerprint'])
subprocess.run([sys.executable, '-m', 'learning.train', '--data', f'data/{{level}}',
                '--output', f'models/{{level}}', '--epochs', '2', '--save-steps', '25',
                '--eval-samples', '0', '--allow-bootstrap'], cwd=work, check=True)
report = json.loads((work / 'models' / level / 'training_report.json').read_text())
assert report['training_completed'] and not report['smoke_test_only']
assert report['dataset_fingerprint'] == manifest['dataset_fingerprint']
import shutil
output = shutil.make_archive(f'/kaggle/working/kaiwa-{{level}}-adapter', 'zip', work / 'models' / level)
print('Đã lưu:', output, '— lưu version/output của Kaggle để giữ artifact.')
'''
    notebook = {'cells': [
        {'cell_type': 'markdown', 'metadata': {}, 'source': intro.splitlines(keepends=True)},
        code(setup), code(train('N4')), code(train('N3', 'N4')), code(train('N2', 'N3')),
    ], 'metadata': {'kernelspec': {'display_name': 'Python 3', 'language': 'python', 'name': 'python3'},
                    'language_info': {'name': 'python'}}, 'nbformat': 4, 'nbformat_minor': 5}
    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    OUTPUT.write_text(json.dumps(notebook, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    return OUTPUT


if __name__ == '__main__':
    print(build())
