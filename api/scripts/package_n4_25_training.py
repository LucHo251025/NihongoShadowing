"""Prepare private Kaggle artifacts for the N4 reading experiment."""
import json
from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED
from ..services.n4_artifacts import read_n4_text

PROJECT = Path(__file__).resolve().parents[2]
WORKSPACE = PROJECT.parent
DATA = PROJECT/'api/data/n4_25_training_drafts'
OUT = WORKSPACE/'dataTraining/exports'


def build():
    manifest = json.loads(read_n4_text(DATA/'manifest.json'))
    if manifest['unit_count'] != 25 or manifest['task'] != 'kanji_reading':
        raise ValueError('Unexpected dataset')
    OUT.mkdir(parents=True, exist_ok=True)
    archive = OUT/'n4-25-reading-private.zip'
    with ZipFile(archive,'w',compression=ZIP_DEFLATED) as z:
        for name in ('train.jsonl','validation.jsonl','test.jsonl','unit_outline.json','manifest.json'):
            z.writestr('data/'+name,read_n4_text(DATA/name).encode('utf-8'))
        for name in ('train.py','build_question_generation.py','requirements-colab.txt','__init__.py'):
            path=WORKSPACE/'dataTraining/learning'/name
            if path.exists(): z.write(path,'learning/'+name)
    text = '''import json, shutil, subprocess, sys
from pathlib import Path
import torch
assert torch.cuda.is_available(), "Chọn GPU trong Notebook Settings trước khi chạy."
expected = FINGERPRINT
matches = [p for p in Path('/kaggle/input').rglob('manifest.json')
           if json.loads(p.read_text()).get('dataset_fingerprint') == expected]
assert len(matches) == 1, 'Gắn đúng một bộ dữ liệu N4 25 bài vào Input.'
source = matches[0].parent.parent
work = Path('/kaggle/working/n4-25-reading')
shutil.copytree(source, work, dirs_exist_ok=True)
subprocess.run([sys.executable, '-m', 'pip', 'install', '-r', str(work/'learning/requirements-colab.txt')], check=True)
print('GPU:', torch.cuda.get_device_name(0), 'Bộ đọc N4:', expected)
subprocess.run([sys.executable, '-m', 'learning.train', '--data', 'data', '--output', 'adapter',
                '--epochs', '1', '--save-steps', '25', '--eval-samples', '0', '--allow-bootstrap'], cwd=work, check=True)
report = json.loads((work/'adapter/training_report.json').read_text())
assert report['training_completed'] and report['dataset_fingerprint'] == expected
print('Training phần luyện đọc hoàn tất:', shutil.make_archive('/kaggle/working/n4-25-reading-adapter', 'zip', work/'adapter'))
'''.replace('FINGERPRINT',repr(manifest['dataset_fingerprint']))
    intro = '# N4: thí nghiệm luyện đọc cho 25 nhóm\nChỉ huấn luyện đọc từ, chưa bao gồm ngữ pháp, kaiwa hay 25 bài hoàn chỉnh. Các câu sinh cần được duyệt trước khi xuất bản.\n'
    notebook = {'cells':[{'cell_type':'markdown','metadata':{},'source':intro.splitlines(keepends=True)},
                         {'cell_type':'code','metadata':{},'execution_count':None,'outputs':[], 'source':text.splitlines(keepends=True)}],
                'metadata':{'kernelspec':{'display_name':'Python 3','language':'python','name':'python3'},'language_info':{'name':'python'}},
                'nbformat':4,'nbformat_minor':5}
    path=OUT/'train-n4-25-reading-private.ipynb'
    path.write_text(json.dumps(notebook,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
    return archive,path


if __name__ == '__main__':
    print('\n'.join(map(str,build())))
