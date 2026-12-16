#!/usr/bin/env python3
"""Unit tests for scripts/testflight-apple.py."""

from __future__ import annotations

import importlib.util
import unittest
from pathlib import Path

SCRIPT_PATH = Path(__file__).resolve().parent / "testflight-apple.py"
SPEC = importlib.util.spec_from_file_location("testflight_apple", SCRIPT_PATH)
assert SPEC is not None and SPEC.loader is not None
TF = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(TF)


class TestFlightAppleScriptTests(unittest.TestCase):
    def test_check_xctest_output_accepts_passing_suite(self) -> None:
        out = (
            "Test Suite 'All tests' passed at 2026-12-03 00:00:43.286.\n"
            "\t Executed 12 tests, with 0 failures (0 unexpected) in 0.958 (0.963) seconds\n"
        )
        self.assertEqual(TF.check_xctest_output(out, "macOS PhoneBoxTests"), (12, 0))

    def test_check_xctest_output_accepts_single_skipped_test_with_zero_failures(self) -> None:
        out = (
            "Test Suite 'PhoneBoxMacTests' passed at 2026-12-03 00:00:43.285.\n"
            "\t Executed 12 tests, with 1 test skipped and 0 failures (0 unexpected) in 0.020 (0.021) seconds\n"
            "Test Suite 'All tests' passed at 2026-12-03 00:00:43.286.\n"
            "\t Executed 12 tests, with 1 test skipped and 0 failures (0 unexpected) in 0.020 (0.022) seconds\n"
        )
        self.assertEqual(TF.check_xctest_output(out, "macOS PhoneBoxTests"), (12, 0))

    def test_check_xctest_output_accepts_multiple_skipped_tests_with_zero_failures(self) -> None:
        out = "\t Executed 12 tests, with 2 tests skipped and 0 failures (0 unexpected) in 0.020 (0.022) seconds\n"
        self.assertEqual(TF.check_xctest_output(out, "macOS PhoneBoxTests"), (12, 0))

    def test_check_xctest_output_rejects_failures_including_alongside_skips(self) -> None:
        for out in (
            "\t Executed 12 tests, with 1 failure (0 unexpected) in 0.1 (0.2) seconds\n",
            "\t Executed 12 tests, with 1 test skipped and 1 failure (0 unexpected) in 0.1 (0.2) seconds\n",
            "\t Executed 12 tests, with 0 failures (1 unexpected) in 0.1 (0.2) seconds\n",
            "\t Executed 0 tests, with 0 failures (0 unexpected) in 0.0 (0.0) seconds\n",
            "no xctest summary here",
        ):
            with self.assertRaises(RuntimeError):
                TF.check_xctest_output(out, "suite")

    def test_validate_version_arg(self) -> None:
        self.assertIsNone(TF.validate_version_arg(None, "--build-number"))
        self.assertEqual(TF.validate_version_arg("2", "--build-number"), "2")
        self.assertEqual(TF.validate_version_arg("0.1.0", "--marketing-version"), "0.1.0")
        for bad in ("", "v1", "1.2.3.4", "1.0-beta", "abc"):
            with self.assertRaises(ValueError):
                TF.validate_version_arg(bad, "--build-number")

    def test_system_first_env_puts_usr_bin_before_homebrew(self) -> None:
        env = TF.system_first_env({"PATH": "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/opt/homebrew/bin", "HOME": "/tmp"})
        self.assertEqual(env["PATH"], "/usr/bin:/bin:/usr/sbin:/sbin:/opt/homebrew/bin:/usr/local/bin")
        self.assertEqual(env["HOME"], "/tmp")


if __name__ == "__main__":
    unittest.main()
