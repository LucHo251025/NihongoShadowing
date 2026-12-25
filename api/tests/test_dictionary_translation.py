import unittest

import httpx

from api.routers import dictionary


def _client(answer, sent):
    def handler(request):
        sent.append(request.url.params["q"])
        return httpx.Response(200, json=[[[line, ""] for line in answer]])

    return httpx.AsyncClient(transport=httpx.MockTransport(handler))


class DictionaryTranslationTests(unittest.IsolatedAsyncioTestCase):
    async def test_each_meaning_is_translated_on_its_own_line(self):
        sent = []
        async with _client(["ăn\n", "để tồn tại"], sent) as client:
            result = await dictionary._try_translate(client, ["to eat", "to subsist on"])
        self.assertEqual(sent, ["to eat\nto subsist on"])
        self.assertEqual(result, ["ăn", "tồn tại"])

    async def test_mismatched_lines_are_not_paired_with_the_wrong_meaning(self):
        async with _client(["ăn"], []) as client:
            self.assertIsNone(await dictionary._try_translate(client, ["to eat", "to live off"]))

    async def test_repeated_meanings_are_listed_once(self):
        raw = {"data": [{"senses": [{"english_definitions": ["to see", "to look", "to watch"]}]}]}
        async with _client(["để xem\n", "nhìn\n", "xem"], []) as client:
            entries, translated = await dictionary._parse_and_translate(raw, client)
        self.assertTrue(translated)
        self.assertEqual(entries[0]["senses"][0]["vi_definitions"], ["xem", "nhìn"])

    def test_only_the_extra_de_is_removed(self):
        tidy = dictionary._tidy_meaning
        self.assertEqual(tidy("to see", "để xem"), "xem")
        self.assertEqual(tidy("to keep an eye on", "để mắt tới"), "để mắt tới")
        self.assertEqual(tidy("to leave behind", "để lại"), "để lại")
        self.assertEqual(tidy("in order that", "để mà"), "để mà")


if __name__ == "__main__":
    unittest.main()
