import importlib.util
import unittest
from pathlib import Path

spec = importlib.util.spec_from_file_location("publish", Path(__file__).parents[1] / "tools/publish-test-channel.py")
publish = importlib.util.module_from_spec(spec)
spec.loader.exec_module(publish)


def draft(**changes):
    names = sorted(publish.PUBLIC) + ["W49-Web-preview.zip"]
    row = {"tag_name": "native-client-9", "draft": True, "target_commitish": "abc",
           "assets": [{"id": i, "name": n} for i, n in enumerate(names)]}
    row.update(changes)
    return row


class PublishPlanTest(unittest.TestCase):
    def test_private_assets_removed_before_publishing(self):
        row, extra = publish.plan([draft()], "native-client-9", "abc")
        self.assertEqual([a["name"] for a in row["assets"] if a["id"] in extra], ["W49-Web-preview.zip"])

    def test_refuses_other_commit_public_or_incomplete(self):
        for row in (draft(target_commitish="def"), draft(draft=False), draft(assets=[])):
            with self.assertRaises(ValueError):
                publish.plan([row], "native-client-9", "abc")


if __name__ == "__main__":
    unittest.main()
