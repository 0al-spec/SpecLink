"""Offline rejection tests for independent test identities and release pins."""

from copy import deepcopy
import unittest
from unittest.mock import patch
from uuid import uuid4

from argument_check import verify_arguments
from collect import FLAGS, digest, encode
from pilot import POSITION


def fixture_arguments(projection):
    """Synthetic sessions for projection tests only."""
    def trial(value):
        return dict(session=str(uuid4()), operation=str(uuid4()), media="clip-a", source="api",
                    apiMS=42_000, calls=1, inputMS=value)

    return dict(schemaVersion=1, test="PlayerResume.verifyResumeArgument", criterion=POSITION,
                passportDigest=projection["passportDigest"], projectionDigest=digest(encode(projection)),
                captures=[dict(deepcopy(row), status="passed", normal=trial(42_000), control=trial(0))
                          for row in projection["builds"]])


class ArgumentEvidenceTests(unittest.TestCase):
    def setUp(self):
        builds = [dict(source="1" * 40, configuration=name, flags=flags, build=digest(name.encode()))
                  for name, flags in FLAGS.items()]
        self.live = dict(session=str(uuid4()), operation=str(uuid4()),
                         observations=[dict(kind="command", positionMS=42_000)])
        self.projection = dict(passportDigest=digest(b"passport"), builds=builds, activations=[dict(run=self.live, scope=dict(rollout=str(uuid4()), activation=str(uuid4())))])
        self.arguments = fixture_arguments(self.projection)

    def reject(self, evidence):
        with self.assertRaises(ValueError):
            verify_arguments(self.projection, evidence)

    def test_replay_does_not_invoke_a_player(self):
        with patch("subprocess.run", side_effect=AssertionError):
            self.assertEqual(verify_arguments(self.projection, self.arguments), self.arguments)
        self.projection["activations"][0]["run"]["observations"].clear()
        self.reject(self.arguments)

    def test_a_passing_command_is_not_a_verification_trial(self):
        for field, value in [("normal", self.live["observations"][0]), ("build", self.arguments["captures"][0]["build"]),
                             ("configuration", "A"), ("source", "2" * 40), ("flags", FLAGS["A"])]:
            changed = deepcopy(self.arguments)
            changed["captures"][1][field] = value
            with self.subTest(field=field):
                self.reject(changed)

    def test_reject_a_changed_argument_a_missing_control_and_reused_operations(self):
        original = self.arguments["captures"][1]
        for section, field, value in [
            ("normal", "calls", True), ("normal", "calls", 2), ("normal", "inputMS", 0),
            ("normal", "operation", self.live["operation"]), ("control", "inputMS", 42_000),
            ("control", "apiMS", 0), ("control", "operation", original["normal"]["operation"].upper()),
            ("control", "session", original["normal"]["session"]), ("control", "firstFrame", 0)
        ]:
            changed = deepcopy(self.arguments)
            changed["captures"][1][section][field] = value
            with self.subTest(section=section, field=field, value=value):
                self.reject(changed)
        del self.arguments["captures"][1]["control"]
        self.reject(self.arguments)


if __name__ == "__main__":
    unittest.main()
