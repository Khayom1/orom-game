import unittest
from tools.android.a35_presentation import MAX_FENCE,Window,actual_present_ns,summary,thermal_level
class A35(unittest.TestCase):
    def test_timestamp_column_zero_pending_and_dupes(self):
        s=f'16666666\n1 10 9\n2 10 11\n4 {MAX_FENCE} 5\n6 0 2\n7 20 44'
        self.assertEqual(actual_present_ns(s),[10,20])
    def test_missing_header_and_backwards(self):
        for x in ['', 'denied','16666\n1 40 9\n3 20 4','1234\n1 4']:
            with self.assertRaises(ValueError):actual_present_ns(x)
    def test_ring_coverage(self):
        w=Window([100,110]);w.append([100,110,120]);w.append([110,120,130]);self.assertEqual(w.samples,[120,130])
        with self.assertRaises(ValueError):w.append([140,150])
        with self.assertRaises(ValueError):Window([])
    def test_sustained_vs_average(self):
        series=[100_000_000+i*16_666_666 for i in range(601)]
        normal=summary(series,10);self.assertTrue(normal['frame_interval_gate_30'])
        delayed=series[:201]+[x+33_000_000 for x in series[201:]]
        bad=summary(delayed,10.033);self.assertGreater(bad['mean_fps'],50);self.assertFalse(bad['frame_interval_gate_30'])
        self.assertEqual(bad['intervals_slower_than_30fps'],1)
        self.assertFalse(summary(series,11)['frame_interval_gate_30'])
    def test_no_impossible_data(self):
        for s in [[3,2],[1,1],[2,MAX_FENCE],[0,2]]:
            with self.assertRaises(ValueError):summary(s,1)
    def test_thermal(self):
        self.assertEqual(thermal_level('Thermal Status: 2\n'),2)
        for raw in ['','Thermal Status: 76','unavailable']:
            with self.assertRaises(ValueError):thermal_level(raw)
if __name__=='__main__':unittest.main()
