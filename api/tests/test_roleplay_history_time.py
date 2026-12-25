import unittest
from datetime import datetime

from api.schemas.roleplay import SessionHistoryResp


class RoleplayHistoryTimeTest(unittest.TestCase):
    def test_naive_database_time_is_sent_as_utc(self):
        history = SessionHistoryResp(
            id=1, scenario_id=1, mode='plain', scenario_title='Cafe', message_count=2,
            created_at=datetime(2026, 12, 25, 15, 20),
            last_message_at=datetime(2026, 12, 25, 15, 21),
        ).model_dump(mode='json')

        self.assertEqual(history['created_at'], '2026-12-25T15:20:00Z')
        self.assertEqual(history['last_message_at'], '2026-12-25T15:21:00Z')


if __name__ == '__main__':
    unittest.main()
