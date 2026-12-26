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
        async with _client(["để xem, nhìn, Xem"], []) as client:
            entries, translated = await dictionary._parse_and_translate(raw, client)
        self.assertTrue(translated)
        self.assertEqual(entries[0]["senses"][0]["vi_definitions"], ["xem", "nhìn"])

    async def test_one_sense_is_translated_on_one_line_for_context(self):
        sent = []
        async with _client(["an toàn, ổn định\n", "rời đi\n", "dùng để đếm vật dài, mỏng"], sent) as client:
            result = await dictionary._translate_groups(client, [
                ["safe", "sound"], ["to leave (for)"], ["counter for long, thin objects"]])
        self.assertEqual(sent, ["safe, sound\nto leave\nused to count long, thin objects"])
        self.assertEqual(result, [["an toàn", "ổn định"], ["rời đi"], ["dùng để đếm vật dài, mỏng"]])

    async def test_failed_translation_keeps_english(self):
        raw = {"data": [{"senses": [{"english_definitions": ["safe", "sound"]}]}]}
        async with _client(["một\n", "hai"], []) as client:
            entries, translated = await dictionary._parse_and_translate(raw, client)
        self.assertFalse(translated)
        self.assertEqual(entries[0]["senses"][0]["vi_definitions"], ["safe", "sound"])

    def test_commas_inside_brackets_do_not_split_a_meaning(self):
        self.assertEqual(
            dictionary._split_meanings(["to hang up (e.g. a coat, a picture)", "to hang"],
                                       "treo lên (áo, tranh), treo"),
            ["treo lên (áo, tranh)", "treo"])

    def test_renting_is_not_confused_with_renting_out(self):
        split = dictionary._split_meanings
        self.assertEqual(split(["to rent", "to hire"], "cho thuê, thuê"), ["thuê"])
        self.assertEqual(split(["to rent out", "to hire out"], "cho thuê, cho thuê"), ["cho thuê"])

    def test_names_are_dropped_only_when_real_meanings_exist(self):
        noun = {"parts_of_speech": ["Noun"]}
        place = {"parts_of_speech": ["Place"]}
        wiki = {"parts_of_speech": ["Wikipedia definition"]}
        self.assertEqual(dictionary._dictionary_senses([noun, place, wiki]), [noun])
        self.assertEqual(dictionary._dictionary_senses([place, wiki]), [place, wiki])

    def test_vulgar_meanings_are_hidden(self):
        noun = {"parts_of_speech": ["Noun"], "tags": []}
        vulgar = {"parts_of_speech": ["Noun"], "tags": ["Slang", "Vulgar expression or word"]}
        wiki = {"parts_of_speech": ["Wikipedia definition"], "tags": []}
        clean = dictionary._without_vulgar
        self.assertEqual(clean([{"slug": "駅弁", "senses": [noun, vulgar, wiki]}]),
                         [{"slug": "駅弁", "senses": [noun, wiki]}])
        self.assertEqual(clean([{"senses": [vulgar]}, {"senses": [vulgar, wiki]}]), [])
        self.assertEqual(clean([{"senses": [wiki]}]), [{"senses": [wiki]}])

    def test_only_the_extra_de_is_removed(self):
        tidy = dictionary._tidy_meaning
        self.assertEqual(tidy("to see", "để xem"), "xem")
        self.assertEqual(tidy("to keep an eye on", "để mắt tới"), "để mắt tới")
        self.assertEqual(tidy("to leave behind", "để lại"), "để lại")
        self.assertEqual(tidy("in order that", "để mà"), "để mà")


if __name__ == "__main__":
    unittest.main()
