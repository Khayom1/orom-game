import io
import unittest

from PIL import Image

from tools.android_phone_test import projected_point, verify_photo, verify_live_preview


class AndroidPhoneEvidenceTests(unittest.TestCase):
    def jpeg(self, uniform=False):
        picture = (Image.new('RGB', (640, 480), (20, 30, 40)) if uniform
                   else Image.linear_gradient('L').resize((640, 480)).convert('RGB'))
        output = io.BytesIO()
        picture.save(output, format='JPEG', quality=90)
        return output.getvalue()

    def test_actual_jpeg_dimensions_and_hash_are_verified(self):
        result = verify_photo({'file': 'OROM-123-0001.jpg', 'type': 'photo'}, self.jpeg())
        self.assertEqual((result['width'], result['height']), (640, 480))
        self.assertEqual(len(result['sha256']), 64)

    def test_uniform_camera_texture_is_not_photo_evidence(self):
        with self.assertRaisesRegex(ValueError, 'uniform'):
            verify_photo({'file': 'OROM-123-0001.jpg', 'type': 'photo'}, self.jpeg(uniform=True))

    def test_gallery_cannot_supply_outside_file_or_other_media_type(self):
        for item in ({'file': '../OROM-photo.jpg', 'type': 'photo'},
                     {'file': 'OROM-123.avi', 'type': 'video'},
                     {'file': 'OROM-123.jpg', 'type': 'photo'}):
            with self.subTest(item=item), self.assertRaises(ValueError):
                verify_photo(item, b'not a real captured file' * 100)

    def test_projection_requires_phone_focus_and_real_viewport_coordinates(self):
        self.assertEqual(projected_point({'phone_focus': True,
                                         'phone_touch_points': {'camera': [737.5, 594.1]}}, 'camera'),
                         (737.5, 594.1))
        for sample in ({'phone_focus': False, 'phone_touch_points': {'camera': [737, 594]}},
                       {'phone_focus': True, 'phone_touch_points': {'camera': [float('nan'), 20]}},
                       {'phone_focus': True, 'phone_touch_points': {'camera': [1300, 20]}},
                       {'phone_focus': True}):
            with self.subTest(sample=sample), self.assertRaises(ValueError):
                projected_point(sample, 'camera')

    def test_live_preview_rejects_black_screen_even_if_camera_file_exists(self):
        sample = {'phone_focus': True, 'phone_touch_points': {
            'gallery': [500, 620], 'shutter': [600, 620], 'home': [600, 700]}}
        output = io.BytesIO()
        Image.new('RGB', (1280, 720), (0, 0, 0)).save(output, format='PNG')
        with self.assertRaisesRegex(ValueError, 'black or uniform'):
            verify_live_preview(output.getvalue(), sample)

    def test_live_preview_uses_observed_screen_region(self):
        sample = {'phone_focus': True, 'rendered_frames': 42, 'phone_touch_points': {
            'gallery': [500, 620], 'shutter': [600, 620], 'home': [600, 700]}}
        output = io.BytesIO()
        Image.linear_gradient('L').resize((1280, 720)).convert('RGB').save(output, format='PNG')
        result = verify_live_preview(output.getvalue(), sample)
        self.assertEqual(result['rendered_frames'], 42)
        self.assertLess(result['actual_screen_bounds'][0], 500)
        self.assertGreater(max(result['rgb_standard_deviation']), 4)


if __name__ == '__main__':
    unittest.main()
