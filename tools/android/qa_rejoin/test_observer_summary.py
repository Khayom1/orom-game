"""Exercise trace summarization with artificial rows; does not spawn Godot."""
import json,pathlib,unittest,runpy,tempfile
p=pathlib.Path(__file__).resolve().parent
read=runpy.run_path(str(p/'run_observed.py'))['read_role']
def row(event,elapsed_ms,world=0,**props):
 return 'REJOIN_TRACE '+json.dumps(dict(event=event,elapsed_ms=elapsed_ms,world=world,stage='world',max_frame_gap_since_row_ms=0,**props))
class Trace(unittest.TestCase):
 def test_repeated_positive_counters_are_not_a_second_world_pose(self):
  m={'mounted':True,'remote':True,'session_active':True}
  lines=[row('stock_menu_join_requested',50),row('poll',80,17),row('poll',90,17,**m,pose_rx=13,car_rx=5),row('poll',100,17,**m,pose_rx=14,car_rx=5),row('poll',102,17,**m,pose_rx=14,car_rx=6),row('stock_menu_join_requested',200),row('poll',203,101,**m,pose_rx=99,car_rx=21),row('poll',211,101,**m,pose_rx=99,car_rx=21),'C9_NATIVE guest 25/25']
  with tempfile.TemporaryDirectory() as tmp:
   f=pathlib.Path(tmp)/'synthetic';f.write_text('\n'.join(lines));result=read(f,'guest')
  a,b=result['worlds']
  self.assertEqual(a['join_to_mount_ms'],40)
  self.assertEqual(a['join_to_actual_new_pose_and_car_ms'],52)
  self.assertEqual(a['postmount_new_pose_and_car_since_world_ms'],22)
  self.assertEqual(b['join_to_mount_ms'],3)
  self.assertIsNone(b['postmount_new_pose_and_car_ms'])
  self.assertEqual(result['verdict'],('25','25'))
  self.assertEqual(result['sample_count'],8)
  self.assertEqual(len(result['actual_rejoin_events']),2)
if __name__=='__main__':unittest.main()
