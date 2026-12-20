import unittest

from observer import RECEIPT, START, inspect_prompt

HEADERS = """Selected spec node: SG-SPEC-9001 — Prepare a receipt
Would execute prompt for: SG-SPEC-9001
"""
DOCUMENT = f"""{START}

Spec node ID: SG-SPEC-9001
Title: Prepare a receipt
Current status: outlined
Current maturity: 0.00

Goal:
List the returned items.

Allowed paths:
- specs/nodes/SG-SPEC-9001.yaml

Expected outputs:
- (not specified)
"""


class PromptTests(unittest.TestCase):
    def test_expected_document(self):
        check = inspect_prompt(HEADERS + DOCUMENT, RECEIPT)
        self.assertEqual(check["headers"], [RECEIPT.id, RECEIPT.id])
        self.assertEqual(check["differences"], [])

    def test_matching_headers_do_not_hide_a_different_field(self):
        for old, new, field in (
            ("ID: SG-SPEC-9001", "ID: SG-SPEC-9002", "id"),
            ("Prepare a receipt", "Prepare a shipment", "title"),
            ("returned items.", "returned items.\nPrint a label.", "goal"),
            ("9001.yaml", "9001.yaml\n- specs/nodes/SG-SPEC-9002.yaml", "path"),
        ):
            with self.subTest(field=field):
                check = inspect_prompt(HEADERS + DOCUMENT.replace(old, new), RECEIPT)
                self.assertEqual(check["differences"], [field])

    def test_incomplete_or_ambiguous_document(self):
        for body in (
            "",
            DOCUMENT + DOCUMENT,
            DOCUMENT + "Spec node ID: SG-SPEC-9001\n",
            DOCUMENT.replace("Title: Prepare a receipt", ""),
            DOCUMENT.replace("List the returned items.", ""),
            DOCUMENT.replace("Goal:", "Goal:\nGoal:"),
            DOCUMENT.replace("Allowed paths:", ""),
            DOCUMENT.replace("Expected outputs:", "Goal:"),
        ):
            with self.subTest(body=body), self.assertRaises(ValueError):
                inspect_prompt(HEADERS + body, RECEIPT)
