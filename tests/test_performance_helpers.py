import copy
import unittest

from tools.android_performance_test import observed_meter, observed_stall, popup_point, settings_point


class PerformanceHelpersTest(unittest.TestCase):
    def sample(self, fps=30.0, cap=30):
        return {'settings_visible': True,
                'settings_touch_points': {'show_fps': [500, 240], 'fps': [815, 200]},
                'settings_fps_popup': {'visible': True, 'position': [700, 220], 'size': [180, 120], 'item_count': 3},
                'performance_display': {'enabled': True, 'label_visible': True, 'frame_cap': cap,
                                        'timing_source': 'monotonic_rendering_server_frame_post_draw',
                                        'presentation_timing': False, 'warming': False,
                                        'window_intervals': 30, 'window_ms': 30000.0 / fps,
                                        'fps': fps, 'label_text': f'FPS: {fps:.1f}',
                                        'observed_intervals': 90, 'recent_slow_frames': [],
                                        'displayed_measurement': {'fps': fps, 'warming': False,
                                                                 'window_intervals': 30, 'window_ms': 30000.0 / fps,
                                                                 'observed_index': 90, 'draw_index': 100}}}

    def test_accepts_observed_rate_below_selected120(self):
        self.assertAlmostEqual(observed_meter(self.sample(1.5, 120), True, 120)['fps'], 1.5)

    def test_rejects_configured_cap_substituted_for_measurement(self):
        sample = self.sample(30, 120)
        sample['performance_display']['fps'] = 120
        with self.assertRaises(ValueError):
            observed_meter(sample, True, 120)

    def test_rejects_fake_visible_label_even_if_raw_counter_is_real(self):
        sample = self.sample(2.4, 120)
        sample['performance_display']['label_text'] = 'FPS: 120'
        with self.assertRaises(ValueError):
            observed_meter(sample, True, 120)

    def test_accepts_actual_older_display_snapshot_without_tolerance_relaxation(self):
        sample = self.sample(30)
        sample['performance_display'].update(fps=15.0, window_ms=2000.0, observed_intervals=91)
        observed_meter(sample, True, 30)
        sample['performance_display']['label_text'] = 'FPS: 15'
        with self.assertRaises(ValueError):
            observed_meter(sample, True, 30)

    def test_rejects_missing_future_or_false_display_measurement(self):
        for patch in [None, {'observed_index': 91}, {'fps': 120}, {'window_intervals': True}]:
            sample = self.sample(30)
            if patch is None:
                sample['performance_display'].pop('displayed_measurement')
            else:
                sample['performance_display']['displayed_measurement'].update(patch)
            with self.assertRaises(ValueError):
                observed_meter(sample, True, 30)

    def test_stall_requires_real_post_baseline_interval_not_a_large_window(self):
        sample = self.sample(3)
        self.assertIsNone(observed_stall(sample, 80))
        slow = {'interval_ms': 640.0, 'observed_index': 85, 'draw_index': 95, 'timestamp_usec': 9000000}
        later = {'interval_ms': 280.0, 'observed_index': 86, 'draw_index': 96, 'timestamp_usec': 9280000}
        sample['performance_display']['recent_slow_frames'] = [slow, later]
        self.assertEqual(observed_stall(sample, 80), slow)
        self.assertIsNone(observed_stall(sample, 85))

    def test_stall_rejects_nonfinite_unordered_or_unbounded_records(self):
        valid = {'interval_ms': 640.0, 'observed_index': 85, 'draw_index': 95, 'timestamp_usec': 9000000}
        for rows in [[dict(valid, interval_ms=float('nan'))],
                     [dict(valid, observed_index=True)], [dict(valid, observed_index=91)],
                     [dict(valid, interval_ms=20)], [valid, valid], [valid] * 9]:
            sample = self.sample(3)
            sample['performance_display']['recent_slow_frames'] = rows
            with self.assertRaises(ValueError):
                observed_stall(sample, 80)

    def test_rejects_invalid_window_and_fabricated_presentation_scope(self):
        for key, invalid in [('window_intervals', 0), ('window_intervals', 241),
                             ('window_ms', float('nan')), ('fps', float('inf')),
                             ('warming', True), ('presentation_timing', True)]:
            with self.subTest(key=key, invalid=invalid):
                sample = self.sample()
                sample['performance_display'][key] = invalid
                with self.assertRaises(ValueError):
                    observed_meter(sample, True, 30)

    def test_off_requires_actual_hidden_label_and_setting(self):
        sample = self.sample()
        sample['performance_display'].update(enabled=False, label_visible=False, warming=True)
        observed_meter(sample, False, 30)
        sample['performance_display']['label_visible'] = True
        with self.assertRaises(ValueError):
            observed_meter(sample, False, 30)

    def test_settings_target_requires_visible_real_geometry(self):
        sample = self.sample()
        self.assertEqual(settings_point(sample, 'show_fps'), (500.0, 240.0))
        sample['settings_visible'] = False
        with self.assertRaises(ValueError):
            settings_point(sample, 'show_fps')

    def test_settings_target_rejects_missing_nonfinite_or_outside(self):
        for point in [None, [float('nan'), 240], [-1, 240], [1290, 240], [500, 750]]:
            sample = self.sample()
            sample['settings_touch_points']['show_fps'] = point
            with self.assertRaises(ValueError):
                settings_point(sample, 'show_fps')

    def test_native_three_item_popup_centers_follow_observed_window(self):
        self.assertEqual([popup_point(self.sample(), index) for index in range(3)],
                         [(790.0, 240.0), (790.0, 280.0), (790.0, 320.0)])

    def test_popup_rejects_hidden_wrong_count_and_outside(self):
        for patch in [{'visible': False}, {'item_count': 2}, {'size': [180, -1]},
                      {'position': [1300, 0]}, {'position': [0, float('inf')]}]:
            sample = self.sample()
            sample['settings_fps_popup'].update(copy.deepcopy(patch))
            with self.assertRaises(ValueError):
                popup_point(sample, 2)


if __name__ == '__main__':
    unittest.main()
