import io
import unittest

from PIL import Image

from tools.android_phone_test import AndroidPhoneTest, phone_focus_ready, projected_point, verify_photo, verify_live_preview


def focus_sample(frame, hold, *, first=False, pending=False, focused=False, contact=False):
    return {'phone_open': True, 'phone_focus': focused, 'phone_focus_pending': pending,
            'phone_contact_ready': contact, 'phone_hold_weight': hold, 'player_first_person': first,
            'rendered_frames': frame, 'physics_frames': 184 + (frame - 22) * 8}


class ObservedCameraHarness(AndroidPhoneTest):
    """Replay the measured slow-render state sequence for helper logic only."""
    def __init__(self, initial, observations):
        self.latest = initial
        self.observations = iter(observations)
        self.actions = []

    def replay(self, action, *point):
        self.actions.append(action)

    def wait(self, name, predicate=lambda _: True, timeout=30, fresh=True):
        for observation in self.observations:
            self.latest = observation
            if predicate(observation):
                return observation
        raise TimeoutError('No matching actual-state fixture: ' + name)


class AndroidPhoneTransitionTests(unittest.TestCase):
    def slow_frames(self):
        # The first three weights and eight physics steps/rendered frame were
        # reproduced from the failed native Android sequence. Without its third
        # cancelling tap, the unchanged product settles at the following frame.
        return [focus_sample(23, .595, first=True),
                focus_sample(24, .913, first=True, pending=True),
                focus_sample(25, 1.0, first=True, pending=True, contact=True),
                focus_sample(26, 1.0, first=True, focused=True, contact=True)]

    def test_slow_render_waits_for_pending_contact_without_third_cancel_tap(self):
        harness = ObservedCameraHarness(focus_sample(22, .278), self.slow_frames())
        self.assertEqual(harness.reach_phone_focus('slow'), 2)
        self.assertEqual(harness.actions, ['camera', 'camera'])
        self.assertTrue(phone_focus_ready(harness.latest))

    def test_existing_pending_request_is_waited_without_new_camera_input(self):
        frames = self.slow_frames()
        harness = ObservedCameraHarness(frames[1], frames[2:])
        self.assertEqual(harness.reach_phone_focus('pending'), 0)
        self.assertEqual(harness.actions, [])

    def test_unready_geometry_times_out_without_cancelling_pending(self):
        harness = ObservedCameraHarness(focus_sample(22, .278), self.slow_frames()[:2])
        with self.assertRaises(TimeoutError):
            harness.reach_phone_focus('unready')
        self.assertEqual(harness.actions, ['camera', 'camera'])

    def test_focus_boolean_without_contact_cannot_pass(self):
        initial = focus_sample(25, 1, first=True, focused=True)
        harness = ObservedCameraHarness(initial, [])
        with self.assertRaises(TimeoutError):
            harness.reach_phone_focus('blocked')
        self.assertEqual(harness.actions, [])

    def test_missing_readonly_contact_observation_is_rejected(self):
        sample = focus_sample(22, .278)
        del sample['phone_contact_ready']
        harness = ObservedCameraHarness(sample, [])
        with self.assertRaises(ValueError):
            harness.reach_phone_focus('missing')
        self.assertEqual(harness.actions, [])

    def test_new_physics_frame_without_camera_transition_is_not_acknowledgement(self):
        harness = ObservedCameraHarness(focus_sample(22, .278), [focus_sample(23, .595)])
        with self.assertRaises(TimeoutError):
            harness.reach_phone_focus('not-delivered')
        self.assertEqual(harness.actions, ['camera'])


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
