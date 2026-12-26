"""Static scope guards; these do not claim Godot or rendered contact acceptance."""
from pathlib import Path
import hashlib,json,re,unittest
ROOT=Path(__file__).resolve().parents[1]
PROTECTED={'game/character_visual.gd::_phone_finger_contacts': '07eb2b59802f90bd967f626c7d0a2cecf22d86c11d69458fec0cdfcc1ae47f37', 'game/character_visual.gd::_phone_thumb_pole': 'a0e35193345045ae79911d1666d2660cb0d40da6d4b551051ef5c6d88c1fd0b5', 'game/character_visual.gd::_place_digit': '104da5348c7518ae55fb2ad01c8822eada3964f390c20d58bcc90ad5de6c08fb', 'game/character_visual.gd::_stone_hand_basis': '63364bea0623dd24c8707459f524be760ecee1a1588a8ffdb05e3ead093c731b', 'game/character_visual.gd::_stone_grip_offset': '7770a841d51dd554015bdc9cdab437a91092c5f98b01c0468c7f2a517f1e7b4a', 'game/character_visual.gd::_stone_carry_pose': '7cf38f0a8521c6047ecc1e0a4678d46e387a3d8ee0136cc14d63a5ecfd3a4fb7', 'game/character_visual.gd::_pose_hand_basis': 'c8f99029919852342b7d18ea269463799905610f916fdb08f614d803e2779c11', 'game/character_visual.gd::_grip_fingers': '59a1b64fd4991d9ab5e9ff870a42845ceb8d2ab02aeddd7bca4670b34c97ddc6', 'game/character_visual.gd::_steering_reach_fits': '531a8cae8a8f85d32743d7c14ff9ed62547beb134e1e0cb289e27a4da593acbf', 'game/character_visual.gd::_support_steering_reach': '3af135c4d43be61a1b66ad2415c3f656e963be2bffd0a15d2f68df9e5b3ab56d', 'game/character_visual.gd::_reach_hand': '5b9d8b1821ebda316f4fcac87ab3cee7b1fb571231e5401c77070e595728a198', 'game/vehicle.gd::seat_transform': '8715a4fe2f11fd04d6e4614f7c7e86854bd7975971dbce2ec2d6086b7c38aeea', 'game/vehicle.gd::_integrate_forces': 'a3fbc11b299e10b4fcdf1bc8ead30410d2a2fbb52f20fa9c5090da56105c08b1', 'game/vehicle.gd::_update_visuals': 'b7faf9c52f72b02f98680285bbba76c705affec37819fc8b863c242f10a09155', 'game/vehicle.gd::safe_exit_position': 'b4472202af05d884bfd51c28cf3fc26b7ff9a1fc1d58997dc1cfcb99fe3aa562', 'game/product_world.gd::_phone_state': 'eba23c6053c5067a13e8b143e39cb6fe9e2777e4c196f6958a057b3c6da18be6', 'game/product_world.gd::_update_car_camera': 'bcbb6e687f085d272f6f20a7d63bd6ba14a09424b9b8e027866afbe5ce1f429b', 'game/rural_driver.gd::begin_trip': 'e835ea9e5ecac850a917328c294719b959ff17dac98dfaa7fc2ff672f3aea190', 'game/rural_driver.gd::recover_seated': 'b7e2e49cf4b603d161f5e351d2930a1da9226e64c3fb57a7fb5f3f193fa5e9ff'}
def function_body(source,name):
    match=re.search(r"^func "+re.escape(name)+r"\(",source,re.M)
    if match is None:raise ValueError(name)
    following=re.search(r"^func ",source[match.end():],re.M)
    return source[match.start():match.end()+following.start()] if following else source[match.start():]
class SteeringGripScope(unittest.TestCase):
    def test_non_driving_contacts_physics_support_and_lifecycle_unchanged(self):
        for key,expected in PROTECTED.items():
            path,name=key.split("::")
            with self.subTest(path=path,method=name):
                source = function_body((ROOT/path).read_text(), name)
                if name == '_update_car_camera':
                    # The later view switch snaps on the first exterior frame.
                    # Require that exact change and keep the old whole-body pin.
                    for revised, original in [('focus: bool, snap:=false)', 'focus: bool)'),
                                              ('if interior or snap else', 'if interior else')]:
                        self.assertEqual(source.count(revised), 1)
                        source = source.replace(revised, original)
                self.assertEqual(hashlib.sha256(source.encode()).hexdigest(),expected)
    def test_all_three_driver_roles_pass_real_frame_and_bases(self):
        product=(ROOT/'game/product_world.gd').read_text()
        driver=(ROOT/'game/rural_driver.gd').read_text()
        for call in ['vehicle.steering_hand_bases(),true,vehicle.steering_grip_frame()', 'remote_car.steering_hand_bases(),true,remote_car.steering_grip_frame()']:
            self.assertEqual(product.count(call),1)
        self.assertEqual(driver.count('vehicle.steering_hand_bases(),true,vehicle.steering_grip_frame()'),1)
    def test_fishing_and_carry_use_existing_explicit_opt_out(self):
        for path in ['game/resident_activity.gd','game/rural_carry_visual.gd']:
            text=(ROOT/path).read_text()
            self.assertRegex(text,r'set_driving_pose\([^\n]*false\)')
    def test_wrap_requires_explicit_steering_basis(self):
        text=(ROOT/'game/character_visual.gd').read_text()
        self.assertIn('if _drive_is_steering and _grip_bases.size()==2:',text)
        self.assertEqual(text.count('_steering_finger_contacts(rig,bones,'),2)
        body=function_body(text,'_steering_finger_contacts')
        self.assertIn('_place_digit(',body)
        for forbidden in ['set_bone_pose_scale','set_bone_pose_position','visible','queue_free','stretch']:
            self.assertNotIn(forbidden,body)
    def test_original_wrist_and_cabin_gates_are_retained_verbatim(self):
        expected={'qa/steering_quality_contacts.gd': 'f7d9eb5aac0bd5b24e46ed52332a588342fc17ee8008ceb620161d6cbde37885', 'qa/cabin_quality_capture.gd': 'd4aec85d1fe2deb8cff8e81c6f702fd6f35467d0094e060cf933725897aec359'}
        for path,digest in expected.items():
            self.assertEqual(hashlib.sha256((ROOT/path).read_bytes()).hexdigest(),digest)
    def test_native_oracle_reads_actual_rim_and_weighted_skin(self):
        text=(ROOT/'qa/steering_grip_quality_test.gd').read_text()
        self.assertIn('mesh.mesh.surface_get_arrays(surface)',text)
        self.assertIn('HandSkin.world_point(rig,vertex)',text)
        self.assertIn('HandSkin.palm_surface(avatar,side,vertices)',text)
        self.assertIn('closest_triangle(point,triangle.a,triangle.b,triangle.c)',text)
        self.assertNotIn('radial*(.175',text)
        self.assertIn('metric.inside_2mm==0',text)
        self.assertIn('metric.palm_near_6mm>=3',text)
        self.assertIn('float(metric.digits[key].distance_m)<.008',text)
        sources=json.loads(re.search(r'^const SOURCES := (\[.*\])$',text,re.M).group(1))
        for path in ['game/character_visual.gd','game/vehicle.gd','game/product_world.gd','game/rural_driver.gd','qa/hand_skin.gd','assets/vehicles/sarband_4x4.glb']:
            self.assertIn(path,sources)
if __name__=='__main__':unittest.main()
