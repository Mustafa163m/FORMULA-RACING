import unittest

from run_agent import allowed, parse_result


class AgentSafetyTests(unittest.TestCase):
    def test_allows_project_source(self):
        self.assertTrue(allowed("Source/FormulaRacing/Vehicle.cpp"))
        self.assertTrue(allowed("Tools/BuildStarterCircuit.py"))
        self.assertTrue(allowed("GodotProject/scripts/race.gd"))

    def test_rejects_workflows_and_agent_files(self):
        self.assertFalse(allowed(".github/workflows/ai-agent.yml"))
        self.assertFalse(allowed("agent/run_agent.py"))

    def test_rejects_traversal_and_absolute_paths(self):
        self.assertFalse(allowed("../README.md"))
        self.assertFalse(allowed("/tmp/evil.py"))
        self.assertFalse(allowed("Tools/../../evil.py"))

    def test_rejects_unsupported_file_types(self):
        self.assertFalse(allowed("Source/FormulaRacing/payload.exe"))
        self.assertFalse(allowed("Source/FormulaRacing/data.uasset"))

    def test_accepts_valid_response(self):
        result = parse_result(
            '{"summary":"small fix","files":[{"path":"Tools/example.py","content":"print(1)"}]}'
        )
        self.assertEqual(result["summary"], "small fix")

    def test_rejects_out_of_scope_response(self):
        with self.assertRaises(SystemExit):
            parse_result(
                '{"summary":"bad","files":[{"path":".github/workflows/pwn.yml","content":"x"}]}'
            )


if __name__ == "__main__":
    unittest.main()
