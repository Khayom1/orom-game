import copy
import hashlib
import io
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

SCOPE="j3-122-condition-envelope"
ROOT=Path(__file__).resolve().parents[3]
MOD=ROOT/"prototypes"/"jarvis3"/SCOPE/"condition_envelope.py"
DEFAULT=ROOT.parent/"j3-119-vehicle-condition"/"prototypes"/"jarvis3"/"j3-119-vehicle-condition"/"vehicle_condition.py"
SOURCE=Path(os.environ.get("OROM_CONDITION_MODULE", str(DEFAULT))).resolve()
sys.path.insert(0,str(MOD.parent))
import condition_envelope as e

class EnvelopeTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.codec=e.load_codec(SOURCE.read_bytes())

    def setUp(self):
        self.ids=["fixture:zeta","fixture:alpha","fixture:x-test"]
        self.rows=[self.codec.module.new_state("fixture:zeta","farm_pickup",fuel_ml=30_000),
                   self.codec.module.new_state("fixture:alpha"),
                   self.codec.module.new_state("fixture:x-test","district_minibus",fuel_ml=24_000)]
        self.rows[2]["extensions"]={"labels":["sample.geo","safe-frozen"],"comment":"Мошини озмоишӣ"}
        self.fixture=dict(schema=e.FIXTURE_SCHEMA,origin=e.ORIGIN,dataset_id="fixture:lr122.v1",
                          fixture_revision=4,vehicle_order=self.ids[:],records=copy.deepcopy(self.rows))
        self.store=self.migrate(self.fixture)

    def migrate(self,v):
        return e.migrate_fixture(v,self.codec,expected_fixture_revision=v["fixture_revision"],
                                 expected_fixture_sha256=e.digest(v))

    def edit(self, row, field="body", value=6200):
        r=copy.deepcopy(row); r["components"][field]=value
        return dict(vehicle_id=row["vehicle_id"], expected_record_sha256=e.digest(row), replacement=r)

    def batch(self, *edits):
        return dict(schema=e.BATCH_SCHEMA,origin=e.ORIGIN,dataset_id=self.fixture["dataset_id"],
                    expected_storage_revision=self.store["payload"]["storage_revision"],
                    expected_payload_sha256=self.store["payload_sha256"],
                    edit_order=[x["vehicle_id"] for x in edits],edits=list(edits))

    def test_exact_new_envelope_stable_order_and_round_trip(self):
        env=self.store
        p=env["payload"]
        self.assertEqual(p["vehicle_order"],self.ids)
        self.assertEqual(p["records"],self.rows)
        self.assertEqual(p["storage_revision"],0)
        self.assertIsNone(p["parent_payload_sha256"])
        self.assertEqual(p["source_fixture_revision"],4)
        self.assertEqual(p["source_fixture_sha256"],e.digest(self.fixture))
        self.assertEqual(p["producer"],e.PRODUCER)
        wire=e.wire(env)
        self.assertEqual(e.wire(e.open_envelope(e.decode(wire),self.codec,
                                               expected_payload_sha256=env["payload_sha256"],
                                               expected_storage_revision=0)),wire)
        self.assertEqual(self.migrate(self.fixture),env)

    def test_fixture_external_digest_and_revision_both_checked(self):
        for revision,pin,reason in (
            (5,e.digest(self.fixture),"STALE_OR_WRONG_FIXTURE_REVISION"),
            (True,e.digest(self.fixture),"INVALID_EXPECTED_FIXTURE_REVISION"),
            (4,"0"*64,"FIXTURE_INDEPENDENT_PIN_CONFLICT"),
            (4,"A"*64,"INVALID_DIGEST_PIN"),
            (4,None,"INVALID_DIGEST_PIN"),
        ):
            with self.subTest(reason=reason),self.assertRaisesRegex(e.Hold,reason):
                e.migrate_fixture(self.fixture,self.codec,expected_fixture_revision=revision,expected_fixture_sha256=pin)

    def test_actual_oromworld_never_upgraded(self):
        for data in (b"OROMWORLD2junk",b"\xef\xbb\xbf  OROMWORLD2",b'"OROMWORLD2"',
                     b'{"format":"OROMWORLD2","records":[]}',b'{"schema":"OROMWORLD3"}',
                     b'{"magic":"OROMWORLD2"}'):
            with self.subTest(data=data),self.assertRaisesRegex(e.Hold,"REAL_OROMWORLD_FORMAT_UNSUPPORTED"):
                e.decode(data)

    def test_schema_change_not_normalized(self):
        for k,v,n in (("schema","orom.synthetic-condition-fixture/1","UNKNOWN_SCHEMA"),
                      ("origin","NATIVE_REPLAY","NOT_SYNTHETIC_ORIGIN"),("dataset_id","world-real","NON_SYNTHETIC_DATASET_ID")):
            with self.subTest(k=k),self.assertRaisesRegex(e.Hold,n):
                self.migrate({**self.fixture,k:v})
        changed=copy.deepcopy(self.fixture); changed["records"][1]["schema_version"]=2
        with self.assertRaisesRegex(e.Hold,"UNKNOWN_CONDITION_SCHEMA"): self.migrate(changed)
        unknown=copy.deepcopy(self.store); unknown["payload"]["schema"]="orom.synthetic-condition-envelope/2"
        unknown=e.seal(unknown["payload"])
        with self.assertRaisesRegex(e.Hold,"UNKNOWN_SCHEMA"): e.open_envelope(unknown,self.codec)

    def test_known_partial_record_does_not_get_minimal_defaults(self):
        for k in e.RECORD_FIELDS:
            changed=copy.deepcopy(self.fixture); del changed["records"][1][k]
            with self.subTest(k=k),self.assertRaisesRegex(e.Hold,"PARTIAL_CONDITION_RECORD_NO_DEFAULTS"):
                self.migrate(changed)

    def test_partial_structure_never_returns_envelope(self):
        changed=copy.deepcopy(self.fixture); changed.pop("vehicle_order")
        with self.assertRaisesRegex(e.Hold,"PARTIAL_OR_EXTRA_STRUCTURAL_FIELDS"): self.migrate(changed)
        changed=copy.deepcopy(self.fixture); changed["records"].pop()
        with self.assertRaisesRegex(e.Hold,"PARTIAL_OR_OVERSIZED_RECORDS"): self.migrate(changed)
        with self.assertRaisesRegex(e.Hold,"PARTIAL_OR_UNKNOWN_ENVELOPE"):
            e.open_envelope({"payload":self.store["payload"]},self.codec)

    def test_invalid_complete_condition_and_unknown_extensions_hold(self):
        change=copy.deepcopy(self.fixture); change["records"][0]["components"]["brakes"]=True
        with self.assertRaisesRegex(e.Hold,"INVALID_PINNED_CONDITION_PAYLOAD"): self.migrate(change)
        change=copy.deepcopy(self.fixture); change["records"][0]["unsupported_future_field"]=4
        with self.assertRaisesRegex(e.Hold,"UNKNOWN_CONDITION_RECORD_FIELDS"): self.migrate(change)
        change=copy.deepcopy(self.fixture); change["records"][0]["extensions"]={"customDoNotInterpret":4}
        with self.assertRaisesRegex(e.Hold,"UNKNOWN_CONDITION_EXTENSION_SHAPE"): self.migrate(change)
        change=copy.deepcopy(self.fixture); change["records"][0]["extensions"]={"labels":["valid",True]}
        with self.assertRaisesRegex(e.Hold,"UNKNOWN_CONDITION_EXTENSION_SHAPE"): self.migrate(change)

    def test_no_rights_or_device_claims_even_hidden_in_records(self):
        for key in ("device_id","deviceID","driverEligibility","driving_rights","native_result",
                    "approval","user_save","owner","permission"):
            for depth in (0,1):
                change=copy.deepcopy(self.fixture)
                if depth: change["records"][0]["extensions"]={key:True}
                else: change[key]=True
                with self.subTest(key=key,depth=depth),self.assertRaisesRegex(e.Hold,"RIGHTS_DEVICE_OR_ACTUAL_SAVE_FIELD_UNSUPPORTED"):
                    self.migrate(change)

    def test_reject_duplicate_missing_and_out_of_order_identity(self):
        for ids,reason in ((["fixture:alpha","fixture:zeta","fixture:x-test"],"VEHICLE_ORDER_OR_ID_MISMATCH"),
                           (["fixture:zeta","fixture:zeta","fixture:x-test"],"DUPLICATE_VEHICLE_ID"),
                           (["fixture:zeta","fixture:w","fixture:x-test"],"VEHICLE_ORDER_OR_ID_MISMATCH"),
                           (["fixture:zeta","beach","fixture:x-test"],"NON_SYNTHETIC_VEHICLE_ID")):
            with self.subTest(ids=ids),self.assertRaisesRegex(e.Hold,reason):
                self.migrate({**self.fixture,"vehicle_order":ids})

    def test_bounded_syntax_duplicate_nonfinite_and_encoding(self):
        for raw,code in ((b'{"a":1,"a":2}',"DUPLICATE_KEY"),(b'{"a":1.0}',"FLOAT_OR_NONFINITE_NOT_ALLOWED"),
                         (b'{"a":Infinity}',"FLOAT_OR_NONFINITE_NOT_ALLOWED"),(b'{"a":9007199254740992}',"INTEGER_LIMIT"),
                         (b'{"a":"\xff"}',"BAD_JSON"),(b'{"a":"\\ud800"}',"BAD_UTF8"),
                         (b'['*(e.MAX_BYTES+1),"INPUT_LIMIT"),(b'['+b'0,'*100+b'0]',"OBJECT_REQUIRED"),
                         (b'{"a":'+b'['*15+b'0'+b']'*15+b'}',"NESTING_LIMIT")):
            with self.subTest(code=code),self.assertRaisesRegex(e.Hold,code): e.decode(raw)

    def test_source_preimage_rejects_even_harmless_tamper(self):
        with self.assertRaisesRegex(e.Hold,"UNPINNED_CONDITION_PRODUCER"):
            e.load_codec(SOURCE.read_bytes()+b"\n")
        with self.assertRaisesRegex(e.Hold,"PRODUCER_SIZE_OR_TYPE"): e.load_codec(b"0"*131_073)
        self.assertEqual(hashlib.sha256(SOURCE.read_bytes()).hexdigest(),e.PRODUCER["sha256"])

    def test_payload_hash_and_independent_revision_checks_differ(self):
        change=copy.deepcopy(self.store); change["payload"]["records"][2]["odometer_m"]=100
        with self.assertRaisesRegex(e.Hold,"CORRUPT_PAYLOAD_CHECKSUM"): e.open_envelope(change,self.codec)
        resealed=e.seal(change["payload"])
        with self.assertRaisesRegex(e.Hold,"STALE_OR_CONFLICTING_PAYLOAD_PIN"):
            e.open_envelope(resealed,self.codec,expected_payload_sha256=self.store["payload_sha256"],expected_storage_revision=0)
        with self.assertRaisesRegex(e.Hold,"STALE_OR_WRONG_ENVELOPE_REVISION"):
            e.open_envelope(self.store,self.codec,expected_storage_revision=1)

    def test_malformed_lineage_or_unknown_producer_claim_refuses(self):
        for key,val,reason in (("producer",{}, "UNKNOWN_PRODUCER_VERSION"),("parent_payload_sha256","0"*64,"INVALID_GENESIS_PARENT"),
                               ("source_fixture_sha256","BAD","INVALID_DIGEST_PIN")):
            state=copy.deepcopy(self.store["payload"]); state[key]=val
            with self.subTest(key=key),self.assertRaisesRegex(e.Hold,reason):
                e.open_envelope(e.seal(state),self.codec)

    def test_successful_atomic_batch_keeps_untouched_bytes_and_parent_and_exact_id_order(self):
        a=self.edit(self.rows[0],"brakes",8950)
        b=self.edit(self.rows[2],"tires",9350)
        before=e.wire(self.store)
        result=e.apply_batch(self.store,self.batch(a,b),self.codec)
        self.assertEqual(e.wire(self.store),before)
        self.assertEqual(result["payload"]["storage_revision"],1)
        self.assertEqual(result["payload"]["parent_payload_sha256"],self.store["payload_sha256"])
        self.assertEqual(result["payload"]["vehicle_order"],self.ids)
        self.assertEqual(result["payload"]["records"],[a["replacement"],self.rows[1],b["replacement"]])
        self.assertEqual(e.wire(result["payload"]["records"][1]),e.wire(self.rows[1]))
        self.assertEqual(e.open_envelope(result,self.codec),result)

    def test_all_or_none_rejects_invalid_second_edit_after_valid_first(self):
        a=self.edit(self.rows[0])
        b=self.edit(self.rows[2]); b["replacement"]["schema_version"]=99
        before=e.wire(self.store)
        batch=self.batch(a,b)
        with self.assertRaisesRegex(e.Hold,"UNKNOWN_CONDITION_SCHEMA"): e.apply_batch(self.store,batch,self.codec)
        self.assertEqual(e.wire(self.store),before)
        self.assertEqual(self.store["payload"]["records"][0],self.rows[0])
        self.assertEqual(batch["edits"][1],b)

    def test_incomplete_batch_duplicate_and_reordered_edits(self):
        a,b=self.edit(self.rows[0]),self.edit(self.rows[2])
        items=[({**self.batch(a,b),"edits":[a]},"PARTIAL_OR_OVERSIZED_TRANSACTION"),
               (self.batch(a,a),"DUPLICATE_TRANSACTION_ID"),
               (self.batch(b,a),"TRANSACTION_ORDER_OR_ID_CONFLICT"),
               ({**self.batch(a,b),"edits":[b,a]},"EDIT_ORDER_OR_ID_CONFLICT")]
        for batch,code in items:
            with self.subTest(code=code),self.assertRaisesRegex(e.Hold,code): e.apply_batch(self.store,batch,self.codec)

    def test_replay_and_conflicting_batches_cannot_be_applied_to_current(self):
        a,b=self.batch(self.edit(self.rows[0])),self.batch(self.edit(self.rows[2]))
        nxt=e.apply_batch(self.store,a,self.codec)
        for attempted in (a,b):
            with self.assertRaisesRegex(e.Hold,"STALE_OR_WRONG_ENVELOPE_REVISION"): e.apply_batch(nxt,attempted,self.codec)
        stale_revision_retag={**b,"expected_storage_revision":1}
        with self.assertRaisesRegex(e.Hold,"STALE_OR_CONFLICTING_PAYLOAD_PIN"):
            e.apply_batch(nxt,stale_revision_retag,self.codec)
        stale_record={**a,"expected_storage_revision":1,"expected_payload_sha256":nxt["payload_sha256"]}
        with self.assertRaisesRegex(e.Hold,"STALE_OR_CONFLICTING_RECORD_PIN"):
            e.apply_batch(nxt,stale_record,self.codec)

    def test_producer_identity_layout_noop_and_cursor_regressions(self):
        for key,v,n in (("vehicle_id","fixture:other","REPLACEMENT_ID_CONFLICT"),
                        ("profile","rural_hatch","VEHICLE_LAYOUT_CONFLICT"),
                        ("tank_ml",69_000,"VEHICLE_LAYOUT_CONFLICT"),
                        ("odometer_m",1,"CONDITION_CURSOR_REGRESSION_OR_CONFLICT")):
            edit=self.edit(self.rows[0]); edit["replacement"][key]=v
            with self.subTest(key=key),self.assertRaisesRegex(e.Hold,n):
                e.apply_batch(self.store,self.batch(edit),self.codec)
        edit=self.edit(self.rows[0],"body",10_000)
        with self.assertRaisesRegex(e.Hold,"NO_OP_EDIT"): e.apply_batch(self.store,self.batch(edit),self.codec)

    def test_real_telemetry_source_can_form_detached_replacement(self):
        row=self.rows[0]
        advanced=self.codec.module.advance(row,dict(sample_id=1,duration_s=600,distance_m=8000,
                                                   engine_on_s=600,powered_distance_m=8000))["state"]
        edit=dict(vehicle_id=row["vehicle_id"],expected_record_sha256=e.digest(row),replacement=advanced)
        next_=e.apply_batch(self.store,self.batch(edit),self.codec)
        self.assertEqual(next_["payload"]["records"][0]["odometer_m"],8000)
        self.assertEqual(next_["payload"]["records"][0]["last_sample_id"],1)
        self.assertEqual(next_["payload"]["records"][0],advanced)
        self.assertLess(next_["payload"]["records"][0]["fuel_ml"],row["fuel_ml"])

    def test_native_binary_body_never_read_by_regular_file_guard(self):
        class Spy(io.BytesIO):
            def __init__(self, data):
                super().__init__(data)
                self.requests=[]
            def read(self,n=-1):
                self.requests.append(n)
                return super().read(n)
        magic=b"OROMWORLD2"
        native_header=magic+b"header bytes to 46".ljust(36,b" ")
        hidden_tail=b"\xff\x00trailing undisclosed fake native data"
        for pad in (b"",b" "*3,b" "*25,b"\xef\xbb\xbf",b" \xef\xbb\xbf\n",b'"'):
            with self.subTest(pad=pad):
                data=Spy(pad+native_header+hidden_tail)
                with self.assertRaisesRegex(e.Hold,"REAL_OROMWORLD_FORMAT_UNSUPPORTED"):
                    e._bounded_reader(data,e.MAX_BYTES)
                self.assertLessEqual(data.tell(),len(pad)+len(magic))
                self.assertEqual(data.requests[0],10)
                self.assertTrue(all(n==1 for n in data.requests[1:]))
                if not pad: self.assertEqual(data.requests,[10])
        data=Spy(b" "*130+native_header+hidden_tail)
        with self.assertRaisesRegex(e.Hold,"AMBIGUOUS_LEADING_PREFIX"):
            e._bounded_reader(data,e.MAX_BYTES)
        self.assertEqual(data.tell(),128)
        with self.assertRaisesRegex(e.Hold,"READ_ONLY_REGULAR_FILE_REQUIRED"):
            e.load("-")

    def test_public_cli_all_or_none_and_legacy_hold(self):
        exe=[sys.executable, "-IOB" if sys.flags.optimize else "-IB",str(MOD),"--condition-module",str(SOURCE)]
        with tempfile.TemporaryDirectory() as tmp:
            f=Path(tmp)/"synthetic.json"; f.write_bytes(e.wire(self.fixture))
            args=[*exe,"migrate-synthetic",str(f),"--expected-revision","4","--expected-sha256",e.digest(self.fixture)]
            out=subprocess.run(args,capture_output=True,check=True)
            self.assertEqual(e.decode(out.stdout),self.store)
            self.assertEqual(f.read_bytes(),e.wire(self.fixture))
            f.write_bytes(b"OROMWORLD2\nnot parsed as JSON")
            rejected=subprocess.run(args,capture_output=True,check=False)
            self.assertEqual(rejected.returncode,2); self.assertEqual(rejected.stdout,b"")
            self.assertEqual(json.loads(rejected.stderr)["reason"],"REAL_OROMWORLD_FORMAT_UNSUPPORTED")
            self.assertEqual(f.read_bytes(),b"OROMWORLD2\nnot parsed as JSON")
            # A misdirected codec path must also stop at the native header.
            wrong_codec=[*exe[:-1],str(f),"migrate-synthetic",str(f),"--expected-revision",
                         "4","--expected-sha256",e.digest(self.fixture)]
            blocked=subprocess.run(wrong_codec,capture_output=True,check=False)
            self.assertEqual(blocked.returncode,2); self.assertEqual(blocked.stdout,b"")
            self.assertEqual(json.loads(blocked.stderr)["reason"],"REAL_OROMWORLD_FORMAT_UNSUPPORTED")
            current=Path(tmp)/"candidate.json"; current.write_bytes(e.wire(self.store))
            tx=Path(tmp)/"transaction.json"; tx.write_bytes(e.wire(self.batch(self.edit(self.rows[0]))))
            app=subprocess.run([*exe,"apply-synthetic",str(current),str(tx)],capture_output=True,check=True)
            next_=e.decode(app.stdout)
            self.assertEqual(next_["payload"]["storage_revision"],1)
            self.assertEqual(current.read_bytes(),e.wire(self.store))
            self.assertEqual(len(set(Path(tmp).iterdir())),3)


if __name__=="__main__":
    unittest.main(verbosity=2)
