from copy import deepcopy
import unittest

from verify import HERE, Invalid, find, parse, validate


class LedgerControls(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.ledger = parse((HERE/"ledger.json").read_bytes())

    def altered(self, model, field, source, **new):
        x=deepcopy(self.ledger)
        row=next(r for r in x["rows"] if r["model_key"]==model)
        find(row,field,source).update(new)
        return x

    def check_mutant(self, why, *args, **kwargs):
        with self.assertRaisesRegex(Invalid, why):
            validate(self.altered(*args,**kwargs))

    def test_current_public_ledger(self):
        receipt=validate(self.ledger,byte_check=True)
        self.assertEqual(receipt["models"],4)
        self.assertGreater(receipt["claims"],150)

    def test_unit_swap(self):
        self.check_mutant("unit mismatch","opel_astra_g","power","opel_pl_2007",unit="bhp")

    def test_diesel_axle_is_not_petrol(self):
        self.check_mutant("wrong Prado petrol","toyota_prado_120","final_drive","toyota_ncf_ratio",value=3.909)

    def test_bench_speed_is_not_factory_speed(self):
        self.check_mutant("193 km/h","toyota_prado_120","speed_max","toyota_ncf_ratio",value=193)

    def test_pre_revision_fuel_must_not_replace_january_retail(self):
        self.check_mutant("bad imperial MPG","toyota_prado_120","fuel_combined_uk_mpg","toyota_euro_iv",value=22.2)

    def test_oem_claim_source_cannot_be_secondary(self):
        self.check_mutant("secondary was promoted","mercedes_s_class_1999","acceleration_0_100","mb_secondary_test",status="exact")

    def test_unknown_distance_cannot_be_filled_without_evidence(self):
        self.check_mutant("unknown must stay held","daewoo_nexia","stopping_distance_100_0",None,value=41)

    def test_duplicate_and_non_finite_json_rejected(self):
        for raw in (b'{"a":1,"a":2}', b'{"a":NaN}', b'{"a":Infinity}'):
            with self.assertRaises(Invalid):
                parse(raw)

    def test_undocumented_trim_mutation_refused_even_valid_type(self):
        mutant=self.altered("opel_astra_g","power","opel_pl_2007",value=77)
        with self.assertRaisesRegex(Invalid,"reviewed transcription changed"):
            validate(mutant,byte_check=True)

    def test_frozen_bytes_are_cryptographically_pinned(self):
        with self.assertRaisesRegex(Invalid,"failed pin"):
            validate(self.ledger,frozen_raw=b'{"models":{}}')


if __name__=="__main__":
    unittest.main()
