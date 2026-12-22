"""Synthetic local imports; these fixtures are not Godot/CI/network evidence."""
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import struct
import tempfile
import unittest
from unittest import mock

ROOT=Path(__file__).resolve().parents[1]
spec=importlib.util.spec_from_file_location('host_focus_inputs',ROOT/'tools/host_focus_inputs.py')
H=importlib.util.module_from_spec(spec);spec.loader.exec_module(H)


def text(value):
    value=value.encode()+b'\0';return struct.pack('<I',len(value))+value


class LocalInputTests(unittest.TestCase):
    def setUp(self):
        self.tmp=tempfile.TemporaryDirectory();self.addCleanup(self.tmp.cleanup)
        self.root=Path(self.tmp.name).resolve();self.commit='c'*40
        self.raw='assets/texture.png';self.target='.godot/imported/texture.png-'+'a'*32+'.ctex'
        self.md5=self.target.removesuffix('.ctex')+'.md5'
        self.put(self.raw,b'synthetic raw image; not decoded')
        self.put(self.target,b'GST2'+struct.pack('<III',1,4,4)+bytes(48))
        self.put('project.godot',b'config/version="0.5-dev"\n')
        self.put('assets/build_info.json',json.dumps({'source_commit':self.commit,'version':'0.5-dev','engine':'4.6.3'}).encode())
        self.put('.godot/uid_cache.bin',struct.pack('<IQI',1,7,len('res://'+self.raw))+('res://'+self.raw).encode())
        self.put('.godot/global_script_class_cache.cfg',b'list=[]\n')
        resource=b'RSRC'+struct.pack('<IIIII',0,0,4,6,6)+text('PackedScene')+struct.pack('<QIQ',0,2,9)+bytes(44)
        resource+=struct.pack('<II',0,1)+text('Texture2D')+text('res://'+self.raw)+struct.pack('<QI',7,0)
        self.put('assets/synthetic.res',resource)
        self.sidecar()
        self.md5_receipt()
        for name in ('import','reimport'):
            self.put('build/'+name+'.log',b'Godot Engine v4.6.3.stable.official.7d41c59c4\n')
        self.put('build/settlement-bake.log',b'OROM_SETTLEMENT_BAKE_OK\n')
        self.texture_report()
        self.source={'commit':self.commit,'tree':'d'*40,'files':{'project.godot':H.record((self.root/'project.godot').read_bytes())}}
        self.identity={'source_commit':self.commit,'repository':'Khayom1/orom-game','run_id':123,'run_attempt':1}

    def put(self,name,data):
        p=self.root/name;p.parent.mkdir(parents=True,exist_ok=True);p.write_bytes(data)

    def sidecar(self,dest=None):
        dest=dest or [self.target]
        paths='\n'.join(('path' if len(dest)==1 else 'path.'+str(i))+'='+json.dumps('res://'+p) for i,p in enumerate(dest))
        value='[remap]\nimporter="texture"\ntype="CompressedTexture2D"\n'+paths+'\nmetadata={\n"vram_texture": false\n}\n'
        value+='[deps]\nsource_file='+json.dumps('res://'+self.raw)+'\ndest_files='+json.dumps(['res://'+p for p in dest])+'\n[params]\ncompress/mode=0\ngenerator_parameters={\n"nested": {"array": [1,2]}\n}\n'
        self.put(self.raw+'.import',value.encode())

    def md5_receipt(self,dest=None):
        combined=b''.join((self.root/p).read_bytes() for p in (dest or [self.target]))
        self.put(self.md5,('source_md5="'+hashlib.md5((self.root/self.raw).read_bytes()).hexdigest()+'"\ndest_md5="'+hashlib.md5(combined).hexdigest()+'"\n').encode())

    def texture_report(self):
        files=[{'file':p.name,**H.record(p.read_bytes())} for p in sorted((self.root/'.godot/imported').glob('*.ctex'))]
        self.put('build/texture-cache.json',json.dumps({'schema':'orom-imported-texture-header-v1','passed':True,'count':len(files),'files':files}).encode())

    def snapshot(self):return H.snapshot(self.root,self.source,self.identity)
    def refuses(self):
        with self.assertRaises((ValueError,OSError,KeyError)):self.snapshot()

    def test_complete_synthetic_private_import_is_bound(self):
        value=self.snapshot()
        self.assertEqual(value['mode'],'ci-local-import')
        self.assertEqual(value['files'][self.raw],H.record((self.root/self.raw).read_bytes()))
        self.assertEqual(value['native_resources']['assets/synthetic.res']['dependencies'][0]['uid'],7)
        self.assertEqual(value['import_bindings'][self.raw+'.import']['destinations'],[self.target])
        self.assertEqual(value,self.snapshot())

    def test_changed_source_identity(self):self.identity['source_commit']='e'*40;self.refuses()
    def test_changed_tracked_project(self):self.put('project.godot',b'config/version="other"\n');self.refuses()
    def test_stale_generated_build_info(self):
        self.put('assets/build_info.json',json.dumps({'source_commit':'e'*40,'version':'0.5-dev','engine':'4.6.3'}).encode());self.refuses()
    def test_missing_uid_cache(self):(self.root/'.godot/uid_cache.bin').unlink();self.refuses()
    def test_foreign_uid_target(self):
        v=b'res://assets/foreign.png';self.put('.godot/uid_cache.bin',struct.pack('<IQI',1,7,len(v))+v);self.refuses()
    def test_missing_native_dependency(self):(self.root/self.raw).unlink();self.refuses()
    def test_bad_native_resource_version(self):
        p=self.root/'assets/synthetic.res';data=bytearray(p.read_bytes());struct.pack_into('<I',data,12,3);p.write_bytes(data);self.refuses()
    def test_truncated_compressed_resource(self):self.put('assets/synthetic.res',b'RSCC'+bytes(8));self.refuses()
    def test_wrong_texture_header(self):self.put(self.target,b'FAKE'+bytes(60));self.refuses()
    def test_zero_texture_dimensions(self):self.put(self.target,b'GST2'+struct.pack('<III',1,0,4)+bytes(48));self.refuses()
    def test_raw_bytes_changed_after_import(self):self.put(self.raw,b'other raw');self.refuses()
    def test_imported_bytes_changed_after_import(self):self.put(self.target,b'GST2'+struct.pack('<III',1,8,4)+bytes(48));self.refuses()
    def test_missing_import_destination(self):(self.root/self.target).unlink();self.refuses()
    def test_wrong_source_mapping(self):
        p=self.root/(self.raw+'.import');p.write_text(p.read_text().replace('source_file="res://assets/texture.png"','source_file="res://assets/build_info.json"'));self.refuses()
    def test_escape_in_remap(self):
        p=self.root/(self.raw+'.import');p.write_text(p.read_text().replace('path="res://.godot/','path="res://../.godot/'));self.refuses()
    def test_ini_defaults_cannot_supply_bindings(self):
        p=self.root/(self.raw+'.import');p.write_text('[DEFAULT]\nextra="x"\n'+p.read_text());self.refuses()
    def test_unknown_multiline_dictionary_rejected(self):
        p=self.root/(self.raw+'.import');p.write_text(p.read_text()+'unreviewed={\n"value":1\n}\n');self.refuses()
    def test_duplicate_import_key_rejected(self):
        p=self.root/(self.raw+'.import');p.write_text(p.read_text().replace('compress/mode=0','compress/mode=0\ncompress/mode=1'));self.refuses()
    def test_different_ordered_destination_md5_rejected(self):
        other=self.target.replace('.ctex','.etc2.ctex');first=self.target.replace('.ctex','.s3tc.ctex')
        (self.root/self.target).rename(self.root/first)
        self.put(other,b'GST2'+struct.pack('<III',1,8,8)+bytes(48))
        self.sidecar([first,other]);self.md5_receipt([first,other]);self.texture_report()
        self.snapshot()
        self.sidecar([other,first]);self.refuses()
    def test_missing_texture_report_entry(self):
        self.put('build/texture-cache.json',json.dumps({'schema':'orom-imported-texture-header-v1','passed':True,'count':0,'files':[]}).encode());self.refuses()
    def test_wrong_texture_report_hash(self):
        p=self.root/'build/texture-cache.json';v=json.loads(p.read_text());v['files'][0]['sha256']='0'*64;p.write_text(json.dumps(v));self.refuses()
    def test_import_errors_cannot_hide_under_a_banner(self):self.put('build/import.log',b'Godot Engine v4.6.3.stable.official.7d41c59c4\nERROR: broken\n');self.refuses()
    def test_old_engine_import_banner(self):self.put('build/reimport.log',b'Godot Engine v4.5.1.stable.official\n');self.refuses()
    def test_no_bake_completion(self):self.put('build/settlement-bake.log',b'started but interrupted\n');self.refuses()
    def test_leaf_symlink_even_to_identical_local_bytes(self):
        p=self.root/self.raw;copy=self.root/'copy.png';copy.write_bytes(p.read_bytes());p.unlink();p.symlink_to(copy);self.refuses()
    def test_parent_directory_symlink_rejected(self):
        real=self.root/'private-assets';(self.root/'assets').rename(real);(self.root/'assets').symlink_to(real,target_is_directory=True);self.refuses()
    def test_external_hardlink_rejected(self):
        p=self.root/self.raw;os.link(p,self.root/'extra-hardlink');self.refuses()
    def test_dangling_cache_symlink_rejected(self):
        p=self.root/self.target;p.unlink();p.symlink_to(self.root/'missing');self.refuses()
    def test_file_count_bound(self):
        with mock.patch.object(H,'MAX_FILES',2):self.refuses()
    def test_duplicate_json_is_not_last_value_wins(self):
        self.put('assets/build_info.json',b'{"source_commit":"'+self.commit.encode()+b'","source_commit":"bad"}');self.refuses()
    def test_change_during_binding_validation_is_not_hidden(self):
        original=H.read_regular;count=0
        def alter(root,name):
            nonlocal count
            if name==self.raw:
                count+=1
                if count==2:(self.root/self.raw).write_bytes(b'changed mid-snapshot')
            return original(root,name)
        with mock.patch.object(H,'read_regular',side_effect=alter):self.refuses()


class CIIdentityTests(unittest.TestCase):
    def setUp(self):
        self.temp=tempfile.TemporaryDirectory();self.addCleanup(self.temp.cleanup)
        self.root=Path(self.temp.name).resolve();self.commit='a'*40
        self.env={'GITHUB_ACTIONS':'true','GITHUB_REPOSITORY':'Khayom1/orom-game','GITHUB_WORKSPACE':str(self.root),
                  'OROM_CHECKOUT_SOURCE':self.commit,'GITHUB_RUN_ID':'123','GITHUB_RUN_ATTEMPT':'2','GITHUB_SHA':'b'*40}
    def identity(self):return H.ci_identity(self.root,self.commit,self.root,self.env)
    def test_actual_checkout_head_can_differ_from_pr_merge_sha(self):self.assertEqual(self.identity()['source_commit'],self.commit)
    def test_another_repository(self):
        self.env['GITHUB_REPOSITORY']='other/repository'
        with self.assertRaises(ValueError):self.identity()
    def test_missing_or_ambiguous_identifiers(self):
        for field in ('GITHUB_RUN_ID','GITHUB_RUN_ATTEMPT'):
            for value in ('','0','-1','1.0','01','true','9'*20):
                with self.subTest(field=field,value=value),self.assertRaises(ValueError):
                    env={**self.env,field:value};H.ci_identity(self.root,self.commit,self.root,env)
    def test_wrong_checked_out_source(self):
        self.env['OROM_CHECKOUT_SOURCE']=self.env['GITHUB_SHA']
        with self.assertRaises(ValueError):self.identity()
    def test_another_controller_checkout(self):
        with self.assertRaises(ValueError):H.ci_identity(self.root,self.commit,self.root/'other',self.env)
    def test_no_ci_context(self):
        self.env['GITHUB_ACTIONS']='false'
        with self.assertRaises(ValueError):self.identity()
    def test_workspace_mismatch(self):
        self.env['GITHUB_WORKSPACE']=str(self.root/'other')
        with self.assertRaises(ValueError):self.identity()


if __name__=='__main__':unittest.main()
