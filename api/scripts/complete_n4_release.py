"""Finish the authorized local N4 teaching release after verified Colab import."""
import argparse
from datetime import datetime, timezone
import json
from pathlib import Path
import time

from sqlalchemy.orm import Session
from ..database import engine
from .install_n4_kaiwa import install


def finish(receipt_path, result_path):
    imported = json.loads(receipt_path.read_text(encoding='utf-8'))
    advanced = imported.get('releases', {}).get('n4-n3-n2')
    if not advanced or not advanced.get('run_id'):
        raise ValueError('The imported bundle does not contain N4–N2 results')
    if engine.url.get_backend_name() != 'mysql' or engine.url.host not in {'localhost','127.0.0.1','::1'}:
        raise ValueError('This release targets local MySQL only')
    if engine.url.database != 'nihongo_demo':
        raise ValueError('Unexpected local database')
    with Session(engine) as db:
        result = install(db, advanced['run_id'])
    result.update(
        completed_at=datetime.now(timezone.utc).isoformat(),
        generated_questions_status='imported_private_drafts_pending_language_review',
        generated_questions_published=0,
        study_lessons_provenance='assistant_authored',
        git_merge_performed=False,
    )
    result_path.write_text(json.dumps(result,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
    return result


if __name__ == '__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('--receipt',type=Path,required=True)
    parser.add_argument('--result',type=Path,required=True)
    parser.add_argument('--wait-minutes',type=int,default=240)
    args=parser.parse_args()
    deadline=time.monotonic()+args.wait_minutes*60
    print('Waiting for the verified N4–N2 import receipt',flush=True)
    while not args.receipt.is_file():
        if time.monotonic()>=deadline:
            raise TimeoutError('Verified Colab import did not arrive. No N4 course was published.')
        time.sleep(20)
    print(json.dumps(finish(args.receipt,args.result),ensure_ascii=False),flush=True)
