"""Both official transports are constrained to the checked-in animal pin."""
import hashlib
import io
import unittest
from unittest.mock import patch

from tools import fetch_wildlife as builder


class WildlifeSourceTests(unittest.TestCase):
    def test_exact_official_fallback_never_substitutes_any_texture(self):
        data = b'exact test content'
        pin = ('Assets/sample.tga', hashlib.sha256(data).hexdigest())
        with patch.object(builder, 'SOURCES', [pin]), patch.object(
            builder.urllib.request, 'urlopen',
            side_effect=[io.BytesIO(b'wrong body'), io.BytesIO(data)]
        ) as load:
            self.assertEqual(builder.fetch_source(*pin), data)
        first, second = [call.args[0] for call in load.call_args_list]
        self.assertEqual(first.full_url, builder.BASE + pin[0])
        self.assertTrue(second.full_url.endswith('/' + pin[0] + '?ref=' + builder.REVISION))
        self.assertEqual(second.get_header('Accept'), 'application/vnd.github.raw+json')

    def test_exact_pin_is_required_on_both_routes(self):
        pin = builder.SOURCES[0]
        with patch.object(builder.urllib.request, 'urlopen', side_effect=[io.BytesIO(b'z'), io.BytesIO(b'y')]):
            with self.assertRaises(RuntimeError):
                builder.fetch_source(*pin)
        with self.assertRaises(ValueError):
            builder.fetch_source('repository_not_allowed.txt', '0' * 64)
