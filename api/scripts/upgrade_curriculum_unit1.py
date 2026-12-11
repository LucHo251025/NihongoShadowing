"""Apply the reviewed v1 -> v2 quiz update without deleting learner history."""
from sqlalchemy.orm import Session
from database import Base, engine
from scripts.seed_curriculum import seed

if __name__ == "__main__":
    Base.metadata.create_all(engine)
    with Session(engine) as db:
        print(seed(db, upgrade=True))
