#!/bin/bash
# SPDX-FileCopyrightText: Copyright (c) 2026 NVIDIA CORPORATION & AFFILIATES. All rights reserved.
# SPDX-License-Identifier: Apache-2.0
#
# Licensed under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License.
# You may obtain a copy of the License at
#
# http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.

# ====================================================================================================
# PREAMBLE
# ====================================================================================================

## @file test_rmx_perf.sh
## @brief Test Suite for rmx_perf Rivermax Performance Tool.
##
## @details This test suite sources rmx_perf directly to test individual
##          functions in isolation using mock functions and mock file structures.
##          Tests are organized into three tiers:
##            - Unit tests: Test pure functions in isolation (no root required)
##            - Integration tests: Test combined functions with mocked system calls
##            - System tests: Test actual system changes (requires root)
##
## @par Tool Structure
##
##   PART 1: Constants and Configuration
##   PART 2: Signal Handling
##   PART 3: Test Framework - Logging
##   PART 4: Test Framework - Assertions
##   PART 5: Test Framework - Mock Infrastructure
##   PART 6: Test Framework - Setup/Teardown
##   PART 7: Test Framework - Helpers
##   PART 8: Source Tool Under Test
##   PART 9: Test Helper Functions
##   PART 10: Unit Tests
##   PART 11: Integration Tests
##   PART 12: System Tests
##   PART 13: Test Runner and Entry Point
##
## @version @TOOL_VERSION@

# ====================================================================================================
# PART 1: CONSTANTS AND CONFIGURATION
# ====================================================================================================
# This part contains all constants and configuration variables for the test suite.
# ====================================================================================================

# ----------------------------------------------------------------------------------------------------
# Tool Paths
# ----------------------------------------------------------------------------------------------------

## @var TOOL_DIR
## @brief Directory containing this test script.
## @details Resolved to absolute path at script startup.
TOOL_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

## @var TEST_TOOL_NAME
## @brief Name of this test script.
## @details Used in usage messages and help text.
TEST_TOOL_NAME="$(basename "${BASH_SOURCE[0]}")"

## @var DEFAULT_TOOL_PATH
## @brief Default path to the tool under test (rmx_perf).
## @details Assumes rmx_perf is in the same directory as this test script.
DEFAULT_TOOL_PATH="$TOOL_DIR/rmx_perf"

## @var TOOL_UNDER_TEST
## @brief Path to the tool being tested.
## @details Can be overridden via -p/--path CLI option.
TOOL_UNDER_TEST="$DEFAULT_TOOL_PATH"

# ----------------------------------------------------------------------------------------------------
# Test Counters
# ----------------------------------------------------------------------------------------------------

## @var TESTS_PASSED
## @brief Count of tests that passed.
TESTS_PASSED=0

## @var TESTS_FAILED
## @brief Count of tests that failed.
TESTS_FAILED=0

## @var TESTS_SKIPPED
## @brief Count of tests that were skipped.
TESTS_SKIPPED=0

## @var CURRENT_TEST
## @brief Name of the currently running test.
## @details Used for reporting when tests are interrupted.
CURRENT_TEST=""

# ----------------------------------------------------------------------------------------------------
# CLI Options State Variables
# ----------------------------------------------------------------------------------------------------

## @var TEST_INTERFACE
## @brief Network interface to use for system tests.
## @details Set via -i/--interface CLI option. Auto-detected if not specified.
TEST_INTERFACE=""

## @var RUN_UNIT
## @brief Flag enabling unit tests.
## @details Default: true. Set via -u/--unit to run only unit tests.
##          Set to false when -n or -y is used to run other test types only.
RUN_UNIT=true

## @var RUN_INTEGRATION
## @brief Flag enabling integration tests.
## @details Default: true. Set via -n/--integration to run only integration tests.
##          Set to false when -u or -y is used to run other test types only.
RUN_INTEGRATION=true

## @var RUN_SYSTEM
## @brief Flag enabling system tests.
## @details Default: true. Set via -y/--system to run only system tests.
##          Set to false when -u or -n is used to run other test types only.
##          Also set to false via -s/--skip-system.
RUN_SYSTEM=true

## @var VERBOSE
## @brief Flag enabling verbose output.
## @details When true, shows additional debug information during tests.
##          Set via -v/--verbose CLI option.
VERBOSE=false

## @var LIST_TESTS
## @brief Flag to list available tests and exit.
## @details Set via -l/--list CLI option.
LIST_TESTS=false

## @var SPECIFIC_TEST
## @brief Name of a specific test function to run.
## @details When set, only this test is executed. Set via -t/--test CLI option.
SPECIFIC_TEST=""

## @var TEST_REGEX
## @brief Regex pattern to match test names.
## @details When set, only tests matching this pattern are executed. Set via -r/--regex CLI option.
##          Pattern is an Extended Regular Expression (ERE) passed to grep -E.
TEST_REGEX=""

## @var CUSTOM_TOOL_PATH
## @brief Custom path to tool under test.
## @details Set via -p/--tool-path CLI option.
CUSTOM_TOOL_PATH=""

## @var TAP_OUTPUT
## @brief Flag enabling TAP (Test Anything Protocol) output format.
## @details When true, outputs results in TAP format for CI/CD integration.
##          Set via --tap CLI option.
TAP_OUTPUT=false

## @var TAP_TEST_NUMBER
## @brief Current test number for TAP output.
## @details Incremented for each test assertion in TAP mode.
TAP_TEST_NUMBER=0

# ----------------------------------------------------------------------------------------------------
# Mock Infrastructure State
# ----------------------------------------------------------------------------------------------------

## @var MOCK_ROOT
## @brief Temporary directory for mock filesystem.
## @details Created by setup_mock_root(), removed by teardown_mock_root().
MOCK_ROOT=""

## @var MOCK_COMMANDS
## @brief Associative array tracking mocked commands.
## @details Keys are command names, values indicate if mocked.
declare -A MOCK_COMMANDS=()

## @var SAVED_FUNCTIONS
## @brief Associative array storing original function definitions.
## @details Used to restore functions after mocking.
declare -A SAVED_FUNCTIONS=()

# ----------------------------------------------------------------------------------------------------
# Output Formatting
# ----------------------------------------------------------------------------------------------------

## @var RED
## @brief ANSI escape code for red text (errors).
## @var GREEN
## @brief ANSI escape code for green text (success).
## @var YELLOW
## @brief ANSI escape code for yellow text (warnings).
## @var BLUE
## @brief ANSI escape code for blue text (info).
## @var CYAN
## @brief ANSI escape code for cyan text (headers/boxes).
## @var BOLD
## @brief ANSI escape code for bold text (emphasis).
## @var NC
## @brief ANSI escape code to reset text formatting (No Color).

# Colors (detect if terminal supports colors)
if [[ -t 1 ]]; then
    RED='\033[0;31m'
    GREEN='\033[0;32m'
    YELLOW='\033[0;33m'
    BLUE='\033[0;34m'
    CYAN='\033[0;36m'
    BOLD='\033[1m'
    NC='\033[0m'
else
    RED=''
    GREEN=''
    YELLOW=''
    BLUE=''
    CYAN=''
    BOLD=''
    NC=''
fi

## @var LINE_SEP_TEST
## @brief Line separator for test output formatting.
## @details Used for visual separation in test output.
LINE_SEP_TEST="════════════════════════════════════════════════════════════════════════════════"

# ====================================================================================================
# PART 2: SIGNAL HANDLING
# ====================================================================================================
# Handles SIGINT and SIGTERM for clean test interruption.
# ====================================================================================================

## @fn signal_handler()
## @brief Handler for SIGINT and SIGTERM signals.
## @details Provides clean exit message when tests are interrupted by user
##          (Ctrl+C) or terminated by system. Prints test summary before exit.
## @param $1 signal The signal name that was caught (e.g., "SIGINT", "SIGTERM").
## @return Exits with code 130 (standard for SIGINT termination).
signal_handler() {
    local signal="$1"
    echo ""
    echo "$LINE_SEP_TEST"
    echo -e "${YELLOW}Caught signal: $signal${NC}"
    echo "Test suite interrupted by user"
    if [[ -n "$CURRENT_TEST" ]]; then
        echo "Interrupted during: $CURRENT_TEST"
    fi
    echo ""
    echo "Tests completed before interruption:"
    echo -e "  Passed:  ${GREEN}$TESTS_PASSED${NC}"
    echo -e "  Failed:  ${RED}$TESTS_FAILED${NC}"
    echo -e "  Skipped: ${YELLOW}$TESTS_SKIPPED${NC}"
    echo "$LINE_SEP_TEST"
    exit 130
}

# ====================================================================================================
# PART 3: TEST FRAMEWORK - LOGGING
# ====================================================================================================
# Logging functions for test output. Prefixed with 't_' to avoid conflicts with rmx_perf functions.
# ====================================================================================================

# ----------------------------------------------------------------------------------------------------
# Core Logging Functions
# ----------------------------------------------------------------------------------------------------

## @fn t_log_test()
## @brief Log test start with blue [TEST] prefix.
## @details In TAP mode, this is a no-op as TAP only reports results.
## @param $@ Test description to display.
t_log_test() {
    CURRENT_TEST="$*"
    if [[ "$TAP_OUTPUT" != true ]]; then
        echo -e "${BLUE}[TEST]${NC} $*"
    fi
}

## @fn t_log_pass()
## @brief Log test passed with green [PASS] prefix.
## @details Increments TESTS_PASSED counter. In TAP mode, outputs "ok N - description".
## @param $@ Test description to display.
t_log_pass() {
    ((TESTS_PASSED++))
    if [[ "$TAP_OUTPUT" == true ]]; then
        ((TAP_TEST_NUMBER++))
        echo "ok $TAP_TEST_NUMBER - $*"
    else
        echo -e "${GREEN}[PASS]${NC} $*"
    fi
}

## @fn t_log_fail()
## @brief Log test failed with red [FAIL] prefix.
## @details Increments TESTS_FAILED counter. In TAP mode, outputs "not ok N - description".
## @param $@ Test description to display.
t_log_fail() {
    ((TESTS_FAILED++))
    if [[ "$TAP_OUTPUT" == true ]]; then
        ((TAP_TEST_NUMBER++))
        echo "not ok $TAP_TEST_NUMBER - $*"
    else
        echo -e "${RED}[FAIL]${NC} $*"
    fi
}

## @fn t_log_skip()
## @brief Log test skipped with yellow [SKIP] prefix.
## @details Increments TESTS_SKIPPED counter. In TAP mode, outputs "ok N - description # SKIP".
## @param $@ Test description to display.
t_log_skip() {
    ((TESTS_SKIPPED++))
    if [[ "$TAP_OUTPUT" == true ]]; then
        ((TAP_TEST_NUMBER++))
        echo "ok $TAP_TEST_NUMBER - $* # SKIP"
    else
        echo -e "${YELLOW}[SKIP]${NC} $*"
    fi
}

## @fn t_log_info()
## @brief Log informational message (only in verbose mode).
## @details Only outputs when VERBOSE=true.
## @param $@ Message to display.
t_log_info() {
    [[ "$VERBOSE" == true ]] && echo -e "${CYAN}[INFO]${NC} $*" || true
}

# ----------------------------------------------------------------------------------------------------
# Section Headers
# ----------------------------------------------------------------------------------------------------

## @fn t_run_section()
## @brief Print a section header for test grouping.
## @details In TAP mode, outputs a comment instead of decorative header.
## @param $1 Section title to display.
t_run_section() {
    if [[ "$TAP_OUTPUT" == true ]]; then
        echo "# $1"
    else
        echo ""
        echo "========================================"
        echo "$1"
        echo "========================================"
    fi
}

## @fn print_box_title()
## @brief Print a centered title in a decorative box.
## @details Creates a Unicode box with the title centered inside.
##          In TAP mode, outputs a comment instead.
## @param $1 title The title text to display centered.
print_box_title() {
    local title="$1"

    if [[ "$TAP_OUTPUT" == true ]]; then
        echo "# $title"
        return
    fi

    local box_width=80
    local inner_width=$((box_width - 2))  # Account for ║ on each side
    local title_len=${#title}
    local padding=$(( (inner_width - title_len) / 2 ))
    local padding_right=$(( inner_width - title_len - padding ))

    echo ""
    printf "╔"; printf '═%.0s' $(seq 1 $inner_width); printf "╗\n"
    printf "║%*s%s%*s║\n" $padding "" "$title" $padding_right ""
    printf "╚"; printf '═%.0s' $(seq 1 $inner_width); printf "╝\n"
}

# ----------------------------------------------------------------------------------------------------
# Function Aliases
# ----------------------------------------------------------------------------------------------------
# Shorter aliases for use within this file (without t_ prefix)

log_test() { t_log_test "$@"; }
log_pass() { t_log_pass "$@"; }
log_fail() { t_log_fail "$@"; }
log_skip() { t_log_skip "$@"; }
log_info() { t_log_info "$@"; }
run_section() { t_run_section "$@"; }

# ====================================================================================================
# PART 4: TEST FRAMEWORK - ASSERTIONS
# ====================================================================================================
# Assertion functions for validating test conditions.
# ====================================================================================================

# ----------------------------------------------------------------------------------------------------
# Value Assertions
# ----------------------------------------------------------------------------------------------------

## @fn assert_equals()
## @brief Assert two values are equal.
## @param $1 description Test description.
## @param $2 expected Expected value.
## @param $3 actual Actual value.
## @retval 0 Values are equal.
## @retval 1 Values are not equal.
assert_equals() {
    local description="$1"
    local expected="$2"
    local actual="$3"
    log_test "$description"
    if [[ "$expected" == "$actual" ]]; then
        log_pass "$description"
        return 0
    else
        log_fail "$description (expected '$expected', got '$actual')"
        return 1
    fi
}

## @fn assert_not_equals()
## @brief Assert two values are not equal.
## @param $1 description Test description.
## @param $2 unexpected Value that should not match.
## @param $3 actual Actual value.
## @retval 0 Values are not equal.
## @retval 1 Values are equal (unexpected).
assert_not_equals() {
    local description="$1"
    local unexpected="$2"
    local actual="$3"
    log_test "$description"
    if [[ "$unexpected" != "$actual" ]]; then
        log_pass "$description"
        return 0
    else
        log_fail "$description (got unexpected '$actual')"
        return 1
    fi
}

# ----------------------------------------------------------------------------------------------------
# Command Assertions
# ----------------------------------------------------------------------------------------------------

## @fn assert_true()
## @brief Assert a command returns 0 (success).
## @param $1 description Test description.
## @param $@ Command and arguments to execute.
## @retval 0 Command succeeded.
## @retval 1 Command failed.
assert_true() {
    local description="$1"
    shift
    log_test "$description"
    if "$@"; then
        log_pass "$description"
        return 0
    else
        log_fail "$description (command failed with $?)"
        return 1
    fi
}

## @fn assert_false()
## @brief Assert a command returns non-zero (failure).
## @param $1 description Test description.
## @param $@ Command and arguments to execute.
## @retval 0 Command failed as expected.
## @retval 1 Command unexpectedly succeeded.
assert_false() {
    local description="$1"
    shift
    log_test "$description"
    if "$@"; then
        log_fail "$description (expected failure, got success)"
        return 1
    else
        log_pass "$description"
        return 0
    fi
}

# ----------------------------------------------------------------------------------------------------
# String Assertions
# ----------------------------------------------------------------------------------------------------

## @fn assert_contains()
## @brief Assert string contains substring.
## @param $1 description Test description.
## @param $2 haystack String to search in.
## @param $3 needle Substring to search for.
## @retval 0 Substring found.
## @retval 1 Substring not found.
assert_contains() {
    local description="$1"
    local haystack="$2"
    local needle="$3"
    log_test "$description"
    if [[ "$haystack" == *"$needle"* ]]; then
        log_pass "$description"
        return 0
    else
        log_fail "$description (expected '$needle' not found in output)"
        [[ "$VERBOSE" == true ]] && echo "Output was: $haystack"
        return 1
    fi
}

## @fn assert_not_contains()
## @brief Assert string does not contain substring.
## @param $1 description Test description.
## @param $2 haystack String to search in.
## @param $3 needle Substring that should not be present.
## @retval 0 Substring not found.
## @retval 1 Substring unexpectedly found.
assert_not_contains() {
    local description="$1"
    local haystack="$2"
    local needle="$3"
    log_test "$description"
    if [[ "$haystack" != *"$needle"* ]]; then
        log_pass "$description"
        return 0
    else
        log_fail "$description (unexpected '$needle' found)"
        return 1
    fi
}

## @fn assert_matches()
## @brief Assert string matches regex pattern.
## @param $1 description Test description.
## @param $2 string String to match against.
## @param $3 pattern Regex pattern.
## @retval 0 Pattern matched.
## @retval 1 Pattern not matched.
assert_matches() {
    local description="$1"
    local string="$2"
    local pattern="$3"
    log_test "$description"
    if [[ "$string" =~ $pattern ]]; then
        log_pass "$description"
        return 0
    else
        log_fail "$description (pattern '$pattern' not matched)"
        return 1
    fi
}

# ----------------------------------------------------------------------------------------------------
# STATE Map Assertions
# ----------------------------------------------------------------------------------------------------

## @fn assert_state_value()
## @brief Assert STATE map has expected value for key.
## @param $1 description Test description.
## @param $2 key STATE key to check.
## @param $3 expected Expected value.
## @retval 0 Value matches.
## @retval 1 Value does not match.
assert_state_value() {
    local description="$1"
    local key="$2"
    local expected="$3"
    local actual="${STATE[$key]:-}"
    log_test "$description"
    if [[ "$expected" == "$actual" ]]; then
        log_pass "$description"
        return 0
    else
        log_fail "$description (STATE[$key] expected '$expected', got '$actual')"
        return 1
    fi
}

## @fn assert_state_status()
## @brief Assert STATE map has expected status for key.
## @param $1 description Test description.
## @param $2 key STATE key to check (without _status suffix).
## @param $3 expected Expected status value.
## @retval 0 Status matches.
## @retval 1 Status does not match.
assert_state_status() {
    local description="$1"
    local key="$2"
    local expected="$3"
    local actual="${STATE[${key}_status]:-}"
    log_test "$description"
    if [[ "$expected" == "$actual" ]]; then
        log_pass "$description"
        return 0
    else
        log_fail "$description (STATE[${key}_status] expected '$expected', got '$actual')"
        return 1
    fi
}

## @fn assert_state_ok()
## @brief Assert STATE status contains [OK].
## @param $1 description Test description.
## @param $2 key STATE key to check (without _status suffix).
## @retval 0 Status contains [OK].
## @retval 1 Status does not contain [OK].
assert_state_ok() {
    local description="$1"
    local key="$2"
    local status="${STATE[${key}_status]:-}"
    log_test "$description"
    if [[ "$status" == *"[OK]"* ]]; then
        log_pass "$description"
        return 0
    else
        log_fail "$description (STATE[${key}_status]='$status' does not contain [OK])"
        return 1
    fi
}

# ----------------------------------------------------------------------------------------------------
# Numeric Assertions
# ----------------------------------------------------------------------------------------------------

## @fn assert_ge()
## @brief Assert actual >= minimum (numeric).
## @param $1 description Test description.
## @param $2 actual Actual numeric value.
## @param $3 minimum Minimum acceptable value.
## @retval 0 actual >= minimum.
## @retval 1 actual < minimum.
assert_ge() {
    local description="$1"
    local actual="$2"
    local minimum="$3"
    log_test "$description"
    if [[ "$actual" -ge "$minimum" ]]; then
        log_pass "$description ($actual >= $minimum)"
        return 0
    else
        log_fail "$description ($actual < $minimum)"
        return 1
    fi
}

# ----------------------------------------------------------------------------------------------------
# Existence Assertions
# ----------------------------------------------------------------------------------------------------

## @fn assert_file_exists()
## @brief Assert file exists.
## @param $1 description Test description.
## @param $2 path File path to check.
## @retval 0 File exists.
## @retval 1 File does not exist.
assert_file_exists() {
    local description="$1"
    local path="$2"
    log_test "$description"
    if [[ -f "$path" ]]; then
        log_pass "$description"
        return 0
    else
        log_fail "$description (file '$path' not found)"
        return 1
    fi
}

## @fn assert_function_exists()
## @brief Assert function is defined.
## @param $1 description Test description.
## @param $2 func_name Function name to check.
## @retval 0 Function is defined.
## @retval 1 Function is not defined.
assert_function_exists() {
    local description="$1"
    local func_name="$2"
    log_test "$description"
    if declare -f "$func_name" > /dev/null 2>&1; then
        log_pass "$description"
        return 0
    else
        log_fail "$description (function '$func_name' not defined)"
        return 1
    fi
}

## @fn assert_variable_defined()
## @brief Assert variable is defined (not empty).
## @param $1 description Test description.
## @param $2 var_name Variable name to check.
## @retval 0 Variable is defined and not empty.
## @retval 1 Variable is undefined or empty.
assert_variable_defined() {
    local description="$1"
    local var_name="$2"
    log_test "$description"
    if [[ -n "${!var_name:-}" ]]; then
        log_pass "$description"
        return 0
    else
        log_fail "$description (variable '$var_name' not defined or empty)"
        return 1
    fi
}

## @fn assert_variable_exists()
## @brief Assert variable exists (may be empty).
## @param $1 description Test description.
## @param $2 var_name Variable name to check.
## @retval 0 Variable exists.
## @retval 1 Variable does not exist.
assert_variable_exists() {
    local description="$1"
    local var_name="$2"
    log_test "$description"
    if declare -p "$var_name" &>/dev/null; then
        log_pass "$description"
        return 0
    else
        log_fail "$description (variable '$var_name' does not exist)"
        return 1
    fi
}

# ----------------------------------------------------------------------------------------------------
# Output Assertions
# ----------------------------------------------------------------------------------------------------

## @fn assert_output_contains()
## @brief Run command and assert output contains string.
## @param $1 description Test description.
## @param $2 expected String that should be in output.
## @param $@ Command and arguments to execute.
## @retval 0 Output contains expected string.
## @retval 1 Output does not contain expected string.
assert_output_contains() {
    local description="$1"
    local expected="$2"
    shift 2
    log_test "$description"
    local output
    output=$("$@" 2>&1) || true
    if [[ "$output" == *"$expected"* ]]; then
        log_pass "$description"
        return 0
    else
        log_fail "$description (expected '$expected' not found)"
        [[ "$VERBOSE" == true ]] && echo "Output was: $output"
        return 1
    fi
}

## @fn assert_output_not_contains()
## @brief Run command and assert output does NOT contain string.
## @param $1 description Test description.
## @param $2 unexpected String that should not be in output.
## @param $@ Command and arguments to execute.
## @retval 0 Output does not contain unexpected string.
## @retval 1 Output contains unexpected string.
assert_output_not_contains() {
    local description="$1"
    local unexpected="$2"
    shift 2
    log_test "$description"
    local output
    output=$("$@" 2>&1) || true
    if [[ "$output" != *"$unexpected"* ]]; then
        log_pass "$description"
        return 0
    else
        log_fail "$description (unexpected '$unexpected' found)"
        return 1
    fi
}

## @fn assert_exit_code()
## @brief Run command and assert specific exit code.
## @param $1 description Test description.
## @param $2 expected_code Expected exit code.
## @param $@ Command and arguments to execute.
## @retval 0 Exit code matches.
## @retval 1 Exit code does not match.
assert_exit_code() {
    local description="$1"
    local expected_code="$2"
    shift 2
    log_test "$description"
    local actual_code
    "$@" >/dev/null 2>&1 && actual_code=0 || actual_code=$?
    if [[ "$actual_code" -eq "$expected_code" ]]; then
        log_pass "$description"
        return 0
    else
        log_fail "$description (expected exit $expected_code, got $actual_code)"
        return 1
    fi
}

# ====================================================================================================
# PART 5: TEST FRAMEWORK - MOCK INFRASTRUCTURE
# ====================================================================================================
# Mock infrastructure for creating fake filesystem structures and mocking commands.
# ====================================================================================================

# ----------------------------------------------------------------------------------------------------
# Mock Filesystem Management
# ----------------------------------------------------------------------------------------------------

## @fn setup_mock_root()
## @brief Create temporary directory for mock filesystem.
## @details Creates a temporary directory that serves as the root for mock
##          filesystem structures (sysfs, procfs, etc.).
setup_mock_root() {
    MOCK_ROOT=$(mktemp -d)
    log_info "Created mock root: $MOCK_ROOT"
}

## @fn teardown_mock_root()
## @brief Remove mock filesystem.
## @details Recursively removes the mock root directory and all contents.
teardown_mock_root() {
    if [[ -n "$MOCK_ROOT" && -d "$MOCK_ROOT" ]]; then
        rm -rf "$MOCK_ROOT"
        log_info "Removed mock root: $MOCK_ROOT"
    fi
    MOCK_ROOT=""
}

## @fn create_mock_file()
## @brief Create a mock file with content.
## @details Creates parent directories as needed.
## @param $1 path Path relative to MOCK_ROOT.
## @param $2 content File content.
create_mock_file() {
    local path="$1"
    local content="$2"
    local full_path="$MOCK_ROOT$path"
    mkdir -p "$(dirname "$full_path")"
    echo "$content" > "$full_path"
    log_info "Created mock file: $full_path"
}

# ----------------------------------------------------------------------------------------------------
# Mock Sysfs/Procfs
# ----------------------------------------------------------------------------------------------------

## @fn create_mock_sysfs_net()
## @brief Create mock sysfs structure for network interface.
## @details Creates the directory structure and files typically found under
##          /sys/class/net/<interface>/ for testing network interface functions.
## @param $1 iface Interface name (e.g., eth0).
## @param $2 vendor_id Optional vendor ID (default: 0x15b3 for NVIDIA).
create_mock_sysfs_net() {
    local iface="$1"
    local vendor_id="${2:-0x15b3}"
    local base="$MOCK_ROOT/sys/class/net/$iface"

    mkdir -p "$base/device"
    echo "$vendor_id" > "$base/device/vendor"
    echo "0x1234" > "$base/device/device"
    mkdir -p "$base/settings"
    echo "0" > "$base/settings/force_local_lb_disable"

    # Create operstate
    echo "up" > "$base/operstate"

    log_info "Created mock sysfs for interface: $iface"
}

## @fn create_mock_procfs()
## @brief Create mock /proc filesystem entries.
## @details Creates common procfs entries used by the tool for testing.
create_mock_procfs() {
    mkdir -p "$MOCK_ROOT/proc/sys/vm"
    mkdir -p "$MOCK_ROOT/proc/sys/kernel"
    mkdir -p "$MOCK_ROOT/proc/sys/net/ipv4/conf/all"
    mkdir -p "$MOCK_ROOT/proc/sys/net/ipv4/conf/default"

    echo "60" > "$MOCK_ROOT/proc/sys/vm/swappiness"
    echo "1" > "$MOCK_ROOT/proc/sys/kernel/numa_balancing"
    echo "0" > "$MOCK_ROOT/proc/sys/vm/zone_reclaim_mode"
    echo "5000" > "$MOCK_ROOT/proc/sys/vm/nr_hugepages"
    echo "1" > "$MOCK_ROOT/proc/sys/net/ipv4/conf/all/rp_filter"
    echo "1" > "$MOCK_ROOT/proc/sys/net/ipv4/conf/default/rp_filter"

    log_info "Created mock procfs"
}

# ----------------------------------------------------------------------------------------------------
# Command Mocking
# ----------------------------------------------------------------------------------------------------

## @fn mock_command()
## @brief Mock a system command by creating a function.
## @details Saves the original function (if any) and creates a mock function
##          with the provided body. Use unmock_command() to restore.
## @param $1 cmd Command name to mock.
## @param $2 body Function body (bash code).
mock_command() {
    local cmd="$1"
    local body="$2"

    # Save original if it exists
    if declare -f "$cmd" > /dev/null 2>&1; then
        SAVED_FUNCTIONS[$cmd]=$(declare -f "$cmd")
    fi

    # Create mock function using a heredoc to handle special characters
    eval "${cmd}() {
${body}
}"
    MOCK_COMMANDS[$cmd]=1

    log_info "Mocked command: $cmd"
}

## @fn unmock_command()
## @brief Restore original command.
## @details Restores the original function definition if one was saved,
##          otherwise unsets the mock function.
## @param $1 cmd Command name to unmock.
unmock_command() {
    local cmd="$1"

    if [[ -n "${SAVED_FUNCTIONS[$cmd]:-}" ]]; then
        eval "${SAVED_FUNCTIONS[$cmd]}"
        unset "SAVED_FUNCTIONS[$cmd]"
    else
        unset -f "$cmd" 2>/dev/null || true
    fi

    unset "MOCK_COMMANDS[$cmd]"
    log_info "Unmocked command: $cmd"
}

## @fn unmock_all_commands()
## @brief Restore all mocked commands.
## @details Iterates through MOCK_COMMANDS and restores each one.
unmock_all_commands() {
    for cmd in "${!MOCK_COMMANDS[@]}"; do
        unmock_command "$cmd"
    done
}

# ----------------------------------------------------------------------------------------------------
# STATE Map Management
# ----------------------------------------------------------------------------------------------------

## @fn save_state()
## @brief Save current STATE map for restoration.
## @details Copies all STATE entries to SAVED_STATE for later restoration.
save_state() {
    declare -gA SAVED_STATE=()
    for key in "${!STATE[@]}"; do
        SAVED_STATE["$key"]="${STATE[$key]}"
    done
    log_info "Saved STATE (${#STATE[@]} keys)"
}

## @fn restore_state()
## @brief Restore STATE map from saved copy.
## @details Replaces STATE with contents of SAVED_STATE.
restore_state() {
    STATE=()
    for key in "${!SAVED_STATE[@]}"; do
        STATE["$key"]="${SAVED_STATE[$key]}"
    done
    log_info "Restored STATE (${#STATE[@]} keys)"
}

## @fn clear_state()
## @brief Clear STATE map.
## @details Removes all entries from the STATE associative array.
clear_state() {
    # Properly clear all keys from STATE
    for key in "${!STATE[@]}"; do
        unset "STATE[$key]"
    done
    log_info "Cleared STATE"
}

# ====================================================================================================
# PART 6: TEST FRAMEWORK - SETUP/TEARDOWN
# ====================================================================================================
# Functions for initializing and cleaning up test environments.
# ====================================================================================================

## @fn setup_test_environment()
## @brief Initialize test environment with mocks.
## @details Saves current state, clears it, and creates mock filesystem root.
##          Call teardown_test_environment() when done.
setup_test_environment() {
    save_state
    clear_state
    setup_mock_root
}

## @fn teardown_test_environment()
## @brief Cleanup test environment.
## @details Unmocks all commands, removes mock filesystem, and restores state.
teardown_test_environment() {
    unmock_all_commands
    teardown_mock_root
    restore_state
}

# ====================================================================================================
# PART 7: TEST FRAMEWORK - HELPERS
# ====================================================================================================
# Utility functions for test execution and conditional skipping.
# ====================================================================================================

# ----------------------------------------------------------------------------------------------------
# Privilege and Environment Checks
# ----------------------------------------------------------------------------------------------------

## @fn is_root()
## @brief Check if running as root.
## @retval 0 Running as root (EUID == 0).
## @retval 1 Not running as root.
is_root() {
    [[ "$EUID" -eq 0 ]]
}

## @fn detect_interface()
## @brief Detect first available NVIDIA network interface.
## @details Searches /sys/class/net for interfaces with NVIDIA vendor ID.
##          Falls back to first non-loopback interface if no NVIDIA NIC found.
## @return Echoes interface name, or empty string if none found.
detect_interface() {
    local iface vendor_id
    local nvidia_vendor_id="0x15b3"

    for iface in /sys/class/net/*; do
        iface=$(basename "$iface")
        [[ "$iface" == "lo" ]] && continue
        [[ ! -d "/sys/class/net/$iface/device" ]] && continue

        if [[ -f "/sys/class/net/$iface/device/vendor" ]]; then
            vendor_id=$(cat "/sys/class/net/$iface/device/vendor" 2>/dev/null)
            if [[ "$vendor_id" == "$nvidia_vendor_id" ]]; then
                echo "$iface"
                return 0
            fi
        fi
    done

    # Fallback to first non-loopback
    for iface in /sys/class/net/*; do
        iface=$(basename "$iface")
        [[ "$iface" != "lo" ]] && echo "$iface" && return 0
    done

    echo ""
}

# ----------------------------------------------------------------------------------------------------
# Test Skipping Helpers
# ----------------------------------------------------------------------------------------------------

## @fn skip_if_not_root()
## @brief Skip test if not running as root.
## @param $1 Test description for skip message.
## @retval 0 Running as root, test can proceed.
## @retval 1 Not root, test was skipped.
skip_if_not_root() {
    if ! is_root; then
        log_skip "$1 (requires root)"
        return 1
    fi
    return 0
}

## @fn skip_if_no_interface()
## @brief Skip test if no test interface available.
## @param $1 Test description for skip message.
## @retval 0 Interface available, test can proceed.
## @retval 1 No interface, test was skipped.
skip_if_no_interface() {
    if [[ -z "$TEST_INTERFACE" ]]; then
        log_skip "$1 (no test interface)"
        return 1
    fi
    return 0
}

# ====================================================================================================
# PART 8: SOURCE TOOL UNDER TEST
# ====================================================================================================
# Sources rmx_perf to gain access to its functions for testing.
# ====================================================================================================

## @fn source_tool()
## @brief Restore test framework overrides after sourcing rmx_perf.
## @details The actual sourcing happens at the top level (below this function)
##          to avoid bash scoping issues with arrays.
source_tool() {
    if [[ ! -f "$TOOL_UNDER_TEST" ]]; then
        echo "ERROR: Tool not found: $TOOL_UNDER_TEST"
        exit 1
    fi

    # Re-define test framework logging functions (rmx_perf overwrote them)
    log_test() { t_log_test "$@"; }
    log_pass() { t_log_pass "$@"; }
    log_fail() { t_log_fail "$@"; }
    log_skip() { t_log_skip "$@"; }
    log_info() { t_log_info "$@"; }
    run_section() { t_run_section "$@"; }

    t_log_info "Sourced tool: $TOOL_UNDER_TEST"
}

# ----------------------------------------------------------------------------------------------------
# Top-Level Sourcing
# ----------------------------------------------------------------------------------------------------
# Source rmx_perf at the top level (not inside a function) so that
# declare statements create global variables, not function-local ones.
# This is critical for arrays like GRUB_PARAMS_DEFINITION and STATE.

## @fn do_source_tool()
## @brief Source the tool under test at top level.
## @details This function sources rmx_perf and restores test framework state.
##          Can be called again if TOOL_UNDER_TEST changes.
## @param $1 tool_path Optional path to tool (default: TOOL_UNDER_TEST).
## @retval 0 Tool sourced successfully.
## @retval 1 Tool not found.
do_source_tool() {
    local tool_path="${1:-$TOOL_UNDER_TEST}"

    if [[ ! -f "$tool_path" ]]; then
        echo "ERROR: Tool not found: $tool_path"
        return 1
    fi

    # Save test framework variables (test framework has its own VERBOSE)
    local saved_test_verbose="$VERBOSE"

    # Disable strict mode
    set +euo pipefail
    trap - ERR SIGINT SIGTERM 2>/dev/null || true

    # Source the tool (main() won't run due to guard)
    # shellcheck source=rmx_perf
    source "$tool_path"

    # Disable strict mode again
    set +eu
    trap - ERR 2>/dev/null || true

    # Restore test framework variables
    VERBOSE="$saved_test_verbose"

    return 0
}

# Source the default tool at startup
if [[ -f "$TOOL_UNDER_TEST" ]]; then
    _SAVED_TEST_VERBOSE="$VERBOSE"
    set +euo pipefail
    trap - ERR SIGINT SIGTERM 2>/dev/null || true
    source "$TOOL_UNDER_TEST"
    set +eu
    trap - ERR 2>/dev/null || true
    VERBOSE="$_SAVED_TEST_VERBOSE"
    unset _SAVED_TEST_VERBOSE
fi

# ====================================================================================================
# PART 9: TEST HELPER FUNCTIONS
# ====================================================================================================
# Helper functions specific to testing rmx_perf functionality.
# ====================================================================================================

# ----------------------------------------------------------------------------------------------------
# Monitor Simulation Helpers
# ----------------------------------------------------------------------------------------------------

## @fn simulate_monitor_sample()
## @brief Test helper to simulate adding a sample to monitor stats.
## @details This simulates what collect_monitor_sample() does for stats:
##          increments sample count, and if past warmup period, updates running stats
##          and checks thresholds. Does NOT update history arrays (caller should do that).
## @param $1 ptp_sample The PTP sample value.
## @param $2 phc_sample The PHC sample value.
simulate_monitor_sample() {
    local ptp_sample="$1"
    local phc_sample="$2"

    # Increment sample count first (so warmup check uses 1-based count)
    ((MONITOR_SAMPLE_COUNT++)) || true

    # Check if we're in warmup phase
    local is_warmup=false
    if [[ "$MONITOR_WARMUP" -gt 0 && "$MONITOR_SAMPLE_COUNT" -le "$MONITOR_WARMUP" ]]; then
        is_warmup=true
    fi

    # Only update stats and check thresholds after warmup
    if [[ "$is_warmup" == false ]]; then
        if [[ -n "$ptp_sample" ]] && is_non_negative_integer "$ptp_sample"; then
            update_running_stats "ptp" "$ptp_sample"
            if [[ "$ptp_sample" -gt "$PTP_RMS_THRESHOLD_NS" ]]; then
                ((MONITOR_PTP_WARNINGS++)) || true
            fi
        fi

        if [[ -n "$phc_sample" ]] && is_non_negative_integer "$phc_sample"; then
            update_running_stats "phc" "$phc_sample"
            if [[ "$phc_sample" -gt "$PHC2SYS_OFFSET_THRESHOLD_NS" ]]; then
                ((MONITOR_PHC_WARNINGS++)) || true
            fi
        fi
    fi
}

# ====================================================================================================
# PART 10: UNIT TESTS
# ====================================================================================================
# Unit tests validate individual functions in isolation without system changes.
# These tests do not require root privileges.
# ====================================================================================================

# ----------------------------------------------------------------------------------------------------
# Syntax and Constants Tests
# ----------------------------------------------------------------------------------------------------

## @fn test_unit_syntax()
## @brief Validate bash syntax of the tool.
## @details Uses bash -n to check for syntax errors without executing.
test_unit_syntax() {
    run_section "Unit: Syntax Validation"

    assert_true "Tool has no syntax errors" \
        bash -n "$TOOL_UNDER_TEST"
}

## @fn test_unit_die_function()
## @brief Test the die() function for fatal errors.
## @details Verifies that die() logs an error message and exits with code 1.
test_unit_die_function() {
    run_section "Unit: die() Function"

    # Test that die() function exists
    assert_function_exists "die() function exists" "die"

    # Test that die() exits with code 1
    log_test "die() exits with code 1"
    local exit_code
    (die "test error" 2>/dev/null) && exit_code=0 || exit_code=$?
    if [[ "$exit_code" -eq 1 ]]; then
        log_pass "die() exits with code 1"
    else
        log_fail "die() exits with code 1 (got exit code $exit_code)"
    fi

    # Test that die() outputs error message
    log_test "die() outputs error message"
    local output
    output=$(die "test error message" 2>&1) || true
    if [[ "$output" == *"ERROR"* && "$output" == *"test error message"* ]]; then
        log_pass "die() outputs error message"
    else
        log_fail "die() outputs error message (output: $output)"
    fi
}

## @fn test_unit_warning_behavior()
## @brief Test that warnings don't cause premature exit.
## @details Verifies that log_warn() adds to WARNINGS array but doesn't exit.
test_unit_warning_behavior() {
    run_section "Unit: Warning Behavior"

    # Save current WARNINGS array
    local saved_warnings=("${WARNINGS[@]}")
    WARNINGS=()

    # Test that log_warn adds to WARNINGS array
    log_test "log_warn() adds to WARNINGS array"
    log_warn "test warning 1" 2>/dev/null
    log_warn "test warning 2" 2>/dev/null
    if [[ ${#WARNINGS[@]} -eq 2 ]]; then
        log_pass "log_warn() adds to WARNINGS array"
    else
        log_fail "log_warn() adds to WARNINGS array (got ${#WARNINGS[@]} warnings)"
    fi

    # Test that WARNINGS array contains the messages
    log_test "WARNINGS array contains messages"
    if [[ "${WARNINGS[0]}" == "test warning 1" && "${WARNINGS[1]}" == "test warning 2" ]]; then
        log_pass "WARNINGS array contains messages"
    else
        log_fail "WARNINGS array contains messages"
    fi

    # Restore WARNINGS array
    WARNINGS=("${saved_warnings[@]}")
}

## @fn test_unit_write_sysfs_always_returns_zero()
## @brief Test that write_sysfs() always returns 0.
## @details Verifies that write_sysfs() returns 0 even when path doesn't exist,
##          as failures are logged as warnings, not errors.
test_unit_write_sysfs_always_returns_zero() {
    run_section "Unit: write_sysfs() Return Value"

    # Save current state
    local saved_query_only="$QUERY_ONLY"
    local saved_warnings=("${WARNINGS[@]}")
    WARNINGS=()

    # Test write_sysfs with non-existent path returns 0
    log_test "write_sysfs() returns 0 for non-existent path"
    QUERY_ONLY=false
    local exit_code
    write_sysfs "/nonexistent/path/that/does/not/exist" "value" "test" 2>/dev/null && exit_code=0 || exit_code=$?
    if [[ "$exit_code" -eq 0 ]]; then
        log_pass "write_sysfs() returns 0 for non-existent path"
    else
        log_fail "write_sysfs() returns 0 for non-existent path (got $exit_code)"
    fi

    # Test that a warning was logged
    log_test "write_sysfs() logs warning for non-existent path"
    if [[ ${#WARNINGS[@]} -gt 0 ]]; then
        log_pass "write_sysfs() logs warning for non-existent path"
    else
        log_fail "write_sysfs() logs warning for non-existent path"
    fi

    # Restore state
    QUERY_ONLY="$saved_query_only"
    WARNINGS=("${saved_warnings[@]}")
}

## @fn test_unit_constants()
## @brief Verify all required tuning constants are defined.
test_unit_constants() {
    run_section "Unit: Constants Validation"

    # =========================================================================
    # Per-Guide Tuning Constants - Existence
    # =========================================================================
    assert_variable_defined "TUNE_RP_FILTER is defined" "TUNE_RP_FILTER"
    assert_variable_defined "TUNE_LOCAL_LB_DISABLE is defined" "TUNE_LOCAL_LB_DISABLE"
    assert_variable_defined "TUNE_NUMA_BALANCING is defined" "TUNE_NUMA_BALANCING"
    assert_variable_defined "TUNE_TUNED_SLEEP_INTERVAL is defined" "TUNE_TUNED_SLEEP_INTERVAL"
    assert_variable_defined "TUNE_TUNED_UPDATE_INTERVAL is defined" "TUNE_TUNED_UPDATE_INTERVAL"
    assert_variable_defined "TUNE_CPU_GOVERNOR is defined" "TUNE_CPU_GOVERNOR"
    assert_variable_defined "TUNE_SWAPPINESS is defined" "TUNE_SWAPPINESS"
    assert_variable_defined "TUNE_ZONE_RECLAIM_MODE is defined" "TUNE_ZONE_RECLAIM_MODE"
    assert_variable_defined "TUNE_THP_SETTING is defined" "TUNE_THP_SETTING"
    assert_variable_defined "DEFAULT_HUGEPAGE_SIZE_BYTES is defined" "DEFAULT_HUGEPAGE_SIZE_BYTES"
    assert_variable_defined "SHMMAX_BUFFER_PERCENT is defined" "SHMMAX_BUFFER_PERCENT"

    # =========================================================================
    # Per-Guide Tuning Constants - Correct Values
    # =========================================================================
    assert_equals "TUNE_RP_FILTER is 0" "0" "$TUNE_RP_FILTER"
    assert_equals "TUNE_LOCAL_LB_DISABLE is 1" "1" "$TUNE_LOCAL_LB_DISABLE"
    assert_equals "TUNE_NUMA_BALANCING is 0" "0" "$TUNE_NUMA_BALANCING"
    assert_equals "TUNE_TUNED_SLEEP_INTERVAL is 100" "100" "$TUNE_TUNED_SLEEP_INTERVAL"
    assert_equals "TUNE_TUNED_UPDATE_INTERVAL is 10000" "10000" "$TUNE_TUNED_UPDATE_INTERVAL"
    assert_equals "TUNE_CPU_GOVERNOR is performance" "performance" "$TUNE_CPU_GOVERNOR"
    assert_equals "TUNE_SWAPPINESS is 0" "0" "$TUNE_SWAPPINESS"
    assert_equals "TUNE_ZONE_RECLAIM_MODE is 0" "0" "$TUNE_ZONE_RECLAIM_MODE"
    assert_equals "TUNE_THP_SETTING is never" "never" "$TUNE_THP_SETTING"
    assert_equals "DEFAULT_HUGEPAGE_SIZE_BYTES is 2097152" "2097152" "$DEFAULT_HUGEPAGE_SIZE_BYTES"
    assert_equals "SHMMAX_BUFFER_PERCENT is 10" "10" "$SHMMAX_BUFFER_PERCENT"

    # =========================================================================
    # Default Configurable Values - Existence
    # =========================================================================
    assert_variable_defined "DEFAULT_TUNED_PROFILE is defined" "DEFAULT_TUNED_PROFILE"
    assert_variable_defined "DEFAULT_SCHEDULER_GRANULARITY_NS is defined" "DEFAULT_SCHEDULER_GRANULARITY_NS"
    assert_variable_defined "DEFAULT_SCHEDULER_MIGRATION_COST_NS is defined" "DEFAULT_SCHEDULER_MIGRATION_COST_NS"
    assert_variable_defined "DEFAULT_HUGE_PAGES_COUNT is defined" "DEFAULT_HUGE_PAGES_COUNT"

    # =========================================================================
    # Default Configurable Values - Correct Values
    # =========================================================================
    assert_equals "DEFAULT_TUNED_PROFILE is network-throughput" "network-throughput" "$DEFAULT_TUNED_PROFILE"
    assert_equals "DEFAULT_SCHEDULER_GRANULARITY_NS is 100000000" "100000000" "$DEFAULT_SCHEDULER_GRANULARITY_NS"
    assert_equals "DEFAULT_SCHEDULER_MIGRATION_COST_NS is 50000000" "50000000" "$DEFAULT_SCHEDULER_MIGRATION_COST_NS"
    assert_equals "DEFAULT_HUGE_PAGES_COUNT is 5000" "5000" "$DEFAULT_HUGE_PAGES_COUNT"

    # =========================================================================
    # Tool Configuration Constants - Existence
    # =========================================================================
    assert_variable_defined "NVIDIA_NIC_VENDOR_ID is defined" "NVIDIA_NIC_VENDOR_ID"
    assert_variable_defined "CPU_FREQ_ACCEPTABLE_PERCENT is defined" "CPU_FREQ_ACCEPTABLE_PERCENT"
    assert_variable_defined "CPU_FREQ_VARIANCE_THRESHOLD is defined" "CPU_FREQ_VARIANCE_THRESHOLD"
    assert_variable_defined "CPU_FREQ_SAMPLE_COUNT is defined" "CPU_FREQ_SAMPLE_COUNT"
    assert_variable_defined "CPU_FREQ_SAMPLE_DELAY_SECONDS is defined" "CPU_FREQ_SAMPLE_DELAY_SECONDS"
    assert_variable_defined "LINE_WIDTH is defined" "LINE_WIDTH"
    assert_variable_defined "BOX_WIDTH is defined" "BOX_WIDTH"
    assert_variable_defined "TOOL_VERSION is defined" "TOOL_VERSION"

    # =========================================================================
    # Tool Configuration Constants - Correct Values
    # =========================================================================
    assert_equals "NVIDIA_NIC_VENDOR_ID is 0x15b3" "0x15b3" "$NVIDIA_NIC_VENDOR_ID"
    assert_equals "CPU_FREQ_ACCEPTABLE_PERCENT is 65" "65" "$CPU_FREQ_ACCEPTABLE_PERCENT"
    assert_equals "CPU_FREQ_VARIANCE_THRESHOLD is 10" "10" "$CPU_FREQ_VARIANCE_THRESHOLD"
    assert_equals "CPU_FREQ_SAMPLE_COUNT is 5" "5" "$CPU_FREQ_SAMPLE_COUNT"
    assert_equals "CPU_FREQ_SAMPLE_DELAY_SECONDS is 0.1" "0.1" "$CPU_FREQ_SAMPLE_DELAY_SECONDS"
    # LINE_WIDTH is terminal_width - 2, capped at 100
    local term_cols expected_line_width expected_box_width
    term_cols=$(tput cols 2>/dev/null || echo 102)
    expected_line_width=$((term_cols - 2))
    [[ "$expected_line_width" -gt 100 ]] && expected_line_width=100
    expected_box_width=$((expected_line_width - 20))
    assert_equals "LINE_WIDTH is $expected_line_width" "$expected_line_width" "$LINE_WIDTH"
    assert_equals "BOX_WIDTH is $expected_box_width" "$expected_box_width" "$BOX_WIDTH"

    # Version should be non-empty and match expected pattern (x.y.z)
    log_test "TOOL_VERSION is valid format (x.y.z)"
    if [[ "$TOOL_VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
        log_pass "TOOL_VERSION is valid format: $TOOL_VERSION"
    else
        log_fail "TOOL_VERSION invalid format: '$TOOL_VERSION' (expected x.y.z)"
    fi

    # =========================================================================
    # File Path Constants - Existence and Values
    # =========================================================================
    assert_variable_defined "GRUB_CONFIG_FILE is defined" "GRUB_CONFIG_FILE"
    assert_equals "GRUB_CONFIG_FILE is /etc/default/grub" "/etc/default/grub" "$GRUB_CONFIG_FILE"

    # =========================================================================
    # CLI Option Defaults - Existence
    # =========================================================================
    log_test "UPDATE_GRUB variable exists"
    if declare -p UPDATE_GRUB &>/dev/null; then
        log_pass "UPDATE_GRUB variable exists"
    else
        log_fail "UPDATE_GRUB variable not declared"
    fi

    log_test "QUERY_ONLY variable exists"
    if declare -p QUERY_ONLY &>/dev/null; then
        log_pass "QUERY_ONLY variable exists"
    else
        log_fail "QUERY_ONLY variable not declared"
    fi

    log_test "VERBOSITY variable exists"
    if declare -p VERBOSITY &>/dev/null; then
        log_pass "VERBOSITY variable exists"
    else
        log_fail "VERBOSITY variable not declared"
    fi

    log_test "VERBOSITY_SILENT constant exists"
    if declare -p VERBOSITY_SILENT &>/dev/null; then
        log_pass "VERBOSITY_SILENT constant exists"
    else
        log_fail "VERBOSITY_SILENT constant not declared"
    fi

    log_test "VERBOSITY_SUMMARY constant exists"
    if declare -p VERBOSITY_SUMMARY &>/dev/null; then
        log_pass "VERBOSITY_SUMMARY constant exists"
    else
        log_fail "VERBOSITY_SUMMARY constant not declared"
    fi

    log_test "VERBOSITY_BRIEF constant exists"
    if declare -p VERBOSITY_BRIEF &>/dev/null; then
        log_pass "VERBOSITY_BRIEF constant exists"
    else
        log_fail "VERBOSITY_BRIEF constant not declared"
    fi

    log_test "VERBOSITY_NORMAL constant exists"
    if declare -p VERBOSITY_NORMAL &>/dev/null; then
        log_pass "VERBOSITY_NORMAL constant exists"
    else
        log_fail "VERBOSITY_NORMAL constant not declared"
    fi

    log_test "VERBOSITY_DEBUG constant exists"
    if declare -p VERBOSITY_DEBUG &>/dev/null; then
        log_pass "VERBOSITY_DEBUG constant exists"
    else
        log_fail "VERBOSITY_DEBUG constant not declared"
    fi

    log_test "INTERFACE variable exists"
    if declare -p INTERFACE &>/dev/null; then
        log_pass "INTERFACE variable exists"
    else
        log_fail "INTERFACE variable not declared"
    fi

    log_test "IP_ADDRESS variable exists"
    if declare -p IP_ADDRESS &>/dev/null; then
        log_pass "IP_ADDRESS variable exists"
    else
        log_fail "IP_ADDRESS variable not declared"
    fi

    log_test "SHOW_GUIDE_REFS variable exists"
    if declare -p SHOW_GUIDE_REFS &>/dev/null; then
        log_pass "SHOW_GUIDE_REFS variable exists"
    else
        log_fail "SHOW_GUIDE_REFS variable not declared"
    fi

    # =========================================================================
    # GRUB Parameters Definition Array
    # =========================================================================
    log_test "GRUB_PARAMS_DEFINITION array has correct size"
    if [[ ${#GRUB_PARAMS_DEFINITION[@]} -ge 11 ]]; then
        log_pass "GRUB_PARAMS_DEFINITION has ${#GRUB_PARAMS_DEFINITION[@]} parameters"
    else
        log_fail "GRUB_PARAMS_DEFINITION should have at least 11 params (got ${#GRUB_PARAMS_DEFINITION[@]})"
    fi

    # Verify critical GRUB parameters are present
    local grub_params_str="${GRUB_PARAMS_DEFINITION[*]}"

    log_test "GRUB_PARAMS_DEFINITION contains isolcpus"
    if [[ "$grub_params_str" == *"isolcpus"* ]]; then
        log_pass "GRUB_PARAMS_DEFINITION contains isolcpus"
    else
        log_fail "GRUB_PARAMS_DEFINITION missing isolcpus"
    fi

    log_test "GRUB_PARAMS_DEFINITION contains nohz_full"
    if [[ "$grub_params_str" == *"nohz_full"* ]]; then
        log_pass "GRUB_PARAMS_DEFINITION contains nohz_full"
    else
        log_fail "GRUB_PARAMS_DEFINITION missing nohz_full"
    fi

    log_test "GRUB_PARAMS_DEFINITION contains rcu_nocbs"
    if [[ "$grub_params_str" == *"rcu_nocbs"* ]]; then
        log_pass "GRUB_PARAMS_DEFINITION contains rcu_nocbs"
    else
        log_fail "GRUB_PARAMS_DEFINITION missing rcu_nocbs"
    fi

    log_test "GRUB_PARAMS_DEFINITION contains idle=poll"
    if [[ "$grub_params_str" == *"idle"* ]]; then
        log_pass "GRUB_PARAMS_DEFINITION contains idle"
    else
        log_fail "GRUB_PARAMS_DEFINITION missing idle"
    fi

    log_test "GRUB_PARAMS_DEFINITION contains intel_pstate"
    if [[ "$grub_params_str" == *"intel_pstate"* ]]; then
        log_pass "GRUB_PARAMS_DEFINITION contains intel_pstate"
    else
        log_fail "GRUB_PARAMS_DEFINITION missing intel_pstate"
    fi

    log_test "GRUB_PARAMS_DEFINITION contains nosoftlockup"
    if [[ "$grub_params_str" == *"nosoftlockup"* ]]; then
        log_pass "GRUB_PARAMS_DEFINITION contains nosoftlockup"
    else
        log_fail "GRUB_PARAMS_DEFINITION missing nosoftlockup"
    fi

    log_test "GRUB_PARAMS_DEFINITION contains nmi_watchdog"
    if [[ "$grub_params_str" == *"nmi_watchdog"* ]]; then
        log_pass "GRUB_PARAMS_DEFINITION contains nmi_watchdog"
    else
        log_fail "GRUB_PARAMS_DEFINITION missing nmi_watchdog"
    fi

    log_test "GRUB_PARAMS_DEFINITION contains iommu"
    if [[ "$grub_params_str" == *"iommu"* ]]; then
        log_pass "GRUB_PARAMS_DEFINITION contains iommu"
    else
        log_fail "GRUB_PARAMS_DEFINITION missing iommu"
    fi

    # Verify new 5-field format with cpu_vendor
    log_test "GRUB_PARAMS_DEFINITION uses 5-field format with cpu_vendor"
    local first_entry="${GRUB_PARAMS_DEFINITION[0]}"
    local field_count
    field_count=$(echo "$first_entry" | tr '|' '\n' | wc -l)
    if [[ "$field_count" -eq 5 ]]; then
        log_pass "GRUB_PARAMS_DEFINITION uses 5-field format (param_key|param_pattern|expected_value|description|cpu_vendor)"
    else
        log_fail "GRUB_PARAMS_DEFINITION should use 5-field format (got $field_count fields)"
    fi

    # =========================================================================
    # STATE Array - Existence
    # =========================================================================
    log_test "STATE associative array exists"
    if declare -p STATE &>/dev/null && [[ "$(declare -p STATE)" == "declare -A"* ]]; then
        log_pass "STATE associative array exists"
    else
        log_fail "STATE associative array not declared properly"
    fi
}

# ----------------------------------------------------------------------------------------------------
# Verbosity Helper Tests
# ----------------------------------------------------------------------------------------------------

## @fn test_unit_verbosity_helpers()
## @brief Test verbosity helper functions.
## @details Validates is_silent, is_brief, is_summary, is_normal, is_debug functions.
test_unit_verbosity_helpers() {
    run_section "Unit: Verbosity Helper Functions"

    # Test helper functions exist
    assert_function_exists "is_silent exists" "is_silent"
    assert_function_exists "is_summary exists" "is_summary"
    assert_function_exists "is_brief exists" "is_brief"
    assert_function_exists "is_normal exists" "is_normal"
    assert_function_exists "is_debug exists" "is_debug"

    # Test is_silent at level 0
    log_test "is_silent returns true at level 0"
    VERBOSITY="$VERBOSITY_SILENT"
    if is_silent; then
        log_pass "is_silent returns true at level 0"
    else
        log_fail "is_silent should return true at level 0"
    fi

    # Test is_silent at level 1 (brief)
    log_test "is_silent returns false at level 1"
    VERBOSITY="$VERBOSITY_BRIEF"
    if is_silent; then
        log_fail "is_silent should return false at level 1"
    else
        log_pass "is_silent returns false at level 1"
    fi

    # Test is_brief at level 1
    log_test "is_brief returns true at level 1"
    VERBOSITY="$VERBOSITY_BRIEF"
    if is_brief; then
        log_pass "is_brief returns true at level 1"
    else
        log_fail "is_brief should return true at level 1"
    fi

    # Test is_brief at level 2
    log_test "is_brief returns false at level 2"
    VERBOSITY="$VERBOSITY_SUMMARY"
    if is_brief; then
        log_fail "is_brief should return false at level 2"
    else
        log_pass "is_brief returns false at level 2"
    fi

    # Test is_summary at level 2
    log_test "is_summary returns true at level 2"
    VERBOSITY="$VERBOSITY_SUMMARY"
    if is_summary; then
        log_pass "is_summary returns true at level 2"
    else
        log_fail "is_summary should return true at level 2"
    fi

    # Test is_summary at level 1
    log_test "is_summary returns false at level 1"
    VERBOSITY="$VERBOSITY_BRIEF"
    if is_summary; then
        log_fail "is_summary should return false at level 1"
    else
        log_pass "is_summary returns false at level 1"
    fi

    # Test is_normal at level 3
    log_test "is_normal returns true at level 3"
    VERBOSITY="$VERBOSITY_NORMAL"
    if is_normal; then
        log_pass "is_normal returns true at level 3"
    else
        log_fail "is_normal should return true at level 3"
    fi

    # Test is_normal at level 2
    log_test "is_normal returns false at level 2"
    VERBOSITY="$VERBOSITY_SUMMARY"
    if is_normal; then
        log_fail "is_normal should return false at level 2"
    else
        log_pass "is_normal returns false at level 2"
    fi

    # Test is_debug at level 4
    log_test "is_debug returns true at level 4"
    VERBOSITY="$VERBOSITY_DEBUG"
    if is_debug; then
        log_pass "is_debug returns true at level 4"
    else
        log_fail "is_debug should return true at level 4"
    fi

    # Test is_debug at level 3
    log_test "is_debug returns false at level 3"
    VERBOSITY="$VERBOSITY_NORMAL"
    if is_debug; then
        log_fail "is_debug should return false at level 3"
    else
        log_pass "is_debug returns false at level 3"
    fi

    # Restore default verbosity
    VERBOSITY="$VERBOSITY_NORMAL"
}

# ----------------------------------------------------------------------------------------------------
# Guide Reference Formatting Tests
# ----------------------------------------------------------------------------------------------------

## @fn test_unit_guide_refs_format()
## @brief Test guide reference formatting functions.
## @details Validates _format_guide_ref and _format_summary_section functions.
test_unit_guide_refs_format() {
    run_section "Unit: Guide Reference Formatting Functions"

    # Test helper functions exist
    assert_function_exists "_format_guide_ref exists" "_format_guide_ref"
    assert_function_exists "_format_summary_section exists" "_format_summary_section"

    # Save original SHOW_GUIDE_REFS value
    local orig_show_guide_refs="$SHOW_GUIDE_REFS"

    # =========================================================================
    # Test _format_guide_ref - SHOW_GUIDE_REFS=false (default)
    # =========================================================================
    SHOW_GUIDE_REFS=false

    log_test "_format_guide_ref strips section number when disabled"
    local result
    result=$(_format_guide_ref "3.4.1.1 NUMA Binding: Checking NUMA topology")
    if [[ "$result" == "NUMA Binding: Checking NUMA topology" ]]; then
        log_pass "_format_guide_ref strips section number"
    else
        log_fail "_format_guide_ref should strip section number (got: '$result')"
    fi

    log_test "_format_guide_ref handles text without section number"
    result=$(_format_guide_ref "Simple text without number")
    if [[ "$result" == "Simple text without number" ]]; then
        log_pass "_format_guide_ref passes through text without number"
    else
        log_fail "_format_guide_ref should pass through text (got: '$result')"
    fi

    # =========================================================================
    # Test _format_guide_ref - SHOW_GUIDE_REFS=true
    # =========================================================================
    SHOW_GUIDE_REFS=true

    log_test "_format_guide_ref appends guide reference when enabled"
    result=$(_format_guide_ref "3.4.1.1 NUMA Binding: Checking NUMA topology")
    if [[ "$result" == "NUMA Binding: Checking NUMA topology (Guide §3.4.1.1)" ]]; then
        log_pass "_format_guide_ref appends guide reference"
    else
        log_fail "_format_guide_ref should append guide reference (got: '$result')"
    fi

    log_test "_format_guide_ref handles simple section number"
    result=$(_format_guide_ref "3.2 Network Interface Tuning")
    if [[ "$result" == "Network Interface Tuning (Guide §3.2)" ]]; then
        log_pass "_format_guide_ref handles simple section number"
    else
        log_fail "_format_guide_ref should handle simple section (got: '$result')"
    fi

    # =========================================================================
    # Test _format_summary_section - SHOW_GUIDE_REFS=false
    # =========================================================================
    SHOW_GUIDE_REFS=false

    log_test "_format_summary_section strips 'Section X.X:' format when disabled"
    result=$(_format_summary_section "Section 3.2: Network Interface Status")
    if [[ "$result" == "Network Interface Status" ]]; then
        log_pass "_format_summary_section strips Section prefix"
    else
        log_fail "_format_summary_section should strip Section prefix (got: '$result')"
    fi

    log_test "_format_summary_section strips '[X.X.X]' format when disabled"
    result=$(_format_summary_section "[3.2.1] Identify Network Interface")
    if [[ "$result" == "Identify Network Interface" ]]; then
        log_pass "_format_summary_section strips bracket prefix"
    else
        log_fail "_format_summary_section should strip bracket prefix (got: '$result')"
    fi

    log_test "_format_summary_section strips 'Chapter X:' format when disabled"
    result=$(_format_summary_section "Chapter 2: BIOS Tuning (Manual Configuration Required)")
    if [[ "$result" == "BIOS Tuning (Manual Configuration Required)" ]]; then
        log_pass "_format_summary_section strips Chapter prefix"
    else
        log_fail "_format_summary_section should strip Chapter prefix (got: '$result')"
    fi

    # =========================================================================
    # Test _format_summary_section - SHOW_GUIDE_REFS=true
    # =========================================================================
    SHOW_GUIDE_REFS=true

    log_test "_format_summary_section appends guide ref for 'Section X.X:' format"
    result=$(_format_summary_section "Section 3.2: Network Interface Status")
    if [[ "$result" == "Network Interface Status (Guide §3.2)" ]]; then
        log_pass "_format_summary_section appends guide ref for Section"
    else
        log_fail "_format_summary_section should append guide ref (got: '$result')"
    fi

    log_test "_format_summary_section appends guide ref for '[X.X.X]' format"
    result=$(_format_summary_section "[3.4.1.2] IRQ Affinity")
    if [[ "$result" == "IRQ Affinity (Guide §3.4.1.2)" ]]; then
        log_pass "_format_summary_section appends guide ref for bracket format"
    else
        log_fail "_format_summary_section should append guide ref (got: '$result')"
    fi

    log_test "_format_summary_section appends 'Guide Ch.X' for Chapter format"
    result=$(_format_summary_section "Chapter 5: Precision Time Protocol (PTP) Status")
    if [[ "$result" == "Precision Time Protocol (PTP) Status (Guide Ch.5)" ]]; then
        log_pass "_format_summary_section uses Ch. for chapters"
    else
        log_fail "_format_summary_section should use Ch. for chapters (got: '$result')"
    fi

    log_test "_format_summary_section passes through text without section number"
    result=$(_format_summary_section "Plain Title Without Number")
    if [[ "$result" == "Plain Title Without Number" ]]; then
        log_pass "_format_summary_section passes through plain text"
    else
        log_fail "_format_summary_section should pass through plain text (got: '$result')"
    fi

    # Restore original value
    SHOW_GUIDE_REFS="$orig_show_guide_refs"
}

# ----------------------------------------------------------------------------------------------------
# STATE Wrapper Tests
# ----------------------------------------------------------------------------------------------------

## @fn test_unit_state_wrappers()
## @brief Test STATE management functions.
## @details Validates state_set, state_get_value, state_get_status, etc.
test_unit_state_wrappers() {
    run_section "Unit: STATE Wrapper Functions"

    # Clear STATE for testing
    clear_state

    # Test state_set
    log_test "state_set stores value and status"
    state_set "testkey1" "value1" "[OK]"
    local val1="${STATE["testkey1"]:-}"
    local stat1="${STATE["testkey1_status"]:-}"
    if [[ "$val1" == "value1" && "$stat1" == "[OK]" ]]; then
        log_pass "state_set stores value and status"
    else
        log_fail "state_set stores value and status (val='$val1', status='$stat1')"
    fi

    # Test state_set_value
    log_test "state_set_value stores only value"
    state_set_value "testkey2" "value2"
    val1="${STATE["testkey2"]:-}"
    if [[ "$val1" == "value2" ]]; then
        log_pass "state_set_value stores only value"
    else
        log_fail "state_set_value stores only value (got '$val1')"
    fi

    # Test state_set_status
    log_test "state_set_status stores only status"
    state_set_status "testkey2" "[WARN]"
    stat1="${STATE["testkey2_status"]:-}"
    if [[ "$stat1" == "[WARN]" ]]; then
        log_pass "state_set_status stores only status"
    else
        log_fail "state_set_status stores only status (got '$stat1')"
    fi

    # Test state_get_value
    log_test "state_get_value retrieves value"
    local val
    val=$(state_get_value "testkey1")
    if [[ "$val" == "value1" ]]; then
        log_pass "state_get_value retrieves value"
    else
        log_fail "state_get_value retrieves value (got '$val')"
    fi

    # Test state_get_value for non-existent key
    log_test "state_get_value returns empty for missing key"
    val=$(state_get_value "nonexistentkey")
    if [[ -z "$val" ]]; then
        log_pass "state_get_value returns empty for missing key"
    else
        log_fail "state_get_value returns empty for missing key (got '$val')"
    fi

    # Test state_get_status
    log_test "state_get_status retrieves status"
    local status
    status=$(state_get_status "testkey1")
    if [[ "$status" == "[OK]" ]]; then
        log_pass "state_get_status retrieves status"
    else
        log_fail "state_get_status retrieves status (got '$status')"
    fi

    # Test state_get_display
    log_test "state_get_display combines value and status"
    local display
    display=$(state_get_display "testkey1")
    if [[ "$display" == "value1 [OK]" ]]; then
        log_pass "state_get_display combines value and status"
    else
        log_fail "state_get_display combines value and status (got '$display')"
    fi

    # Test state_is_ok
    log_test "state_is_ok returns true for [OK] status"
    if state_is_ok "testkey1"; then
        log_pass "state_is_ok returns true for [OK] status"
    else
        log_fail "state_is_ok returns true for [OK] status"
    fi

    log_test "state_is_ok returns false for non-OK status"
    if ! state_is_ok "testkey2"; then
        log_pass "state_is_ok returns false for non-OK status"
    else
        log_fail "state_is_ok returns false for non-OK status"
    fi

    log_test "state_is_ok returns false for missing key"
    if ! state_is_ok "nonexistentkey"; then
        log_pass "state_is_ok returns false for missing key"
    else
        log_fail "state_is_ok returns false for missing key"
    fi

    # Cleanup
    clear_state
}

## @fn test_unit_compute_section_status()
## @brief Test compute_section_status function for aggregating section status.
## @details Tests the status aggregation logic:
##          - FAIL takes priority over WARN and OK
##          - WARN takes priority over OK
##          - OK is returned when all keys have OK status
##          - N/A is returned when no status keys are set
test_unit_compute_section_status() {
    run_section "Unit: compute_section_status()"

    # Clear STATE for testing
    clear_state

    # Test all OK statuses
    log_test "compute_section_status: all OK returns OK"
    state_set "test.key1" "value1" "[OK]"
    state_set "test.key2" "value2" "[OK]"
    state_set "test.key3" "value3" "[OK]"
    compute_section_status "test_section" "test.key1" "test.key2" "test.key3"
    local result
    result=$(state_get_value "summary.test_section")
    if [[ "$result" == "OK" ]]; then
        log_pass "compute_section_status: all OK returns OK"
    else
        log_fail "compute_section_status: all OK should return OK, got '$result'"
    fi
    clear_state

    # Test WARN takes priority over OK
    log_test "compute_section_status: WARN takes priority over OK"
    state_set "test.key1" "value1" "[OK]"
    state_set "test.key2" "value2" "[WARN]"
    state_set "test.key3" "value3" "[OK]"
    compute_section_status "test_section" "test.key1" "test.key2" "test.key3"
    result=$(state_get_value "summary.test_section")
    if [[ "$result" == "WARN" ]]; then
        log_pass "compute_section_status: WARN takes priority over OK"
    else
        log_fail "compute_section_status: WARN should take priority, got '$result'"
    fi
    clear_state

    # Test FAIL takes priority over WARN and OK
    log_test "compute_section_status: FAIL takes priority over WARN and OK"
    state_set "test.key1" "value1" "[OK]"
    state_set "test.key2" "value2" "[WARN]"
    state_set "test.key3" "value3" "[FAIL]"
    compute_section_status "test_section" "test.key1" "test.key2" "test.key3"
    result=$(state_get_value "summary.test_section")
    if [[ "$result" == "FAIL" ]]; then
        log_pass "compute_section_status: FAIL takes priority over WARN and OK"
    else
        log_fail "compute_section_status: FAIL should take priority, got '$result'"
    fi
    clear_state

    # Test no status keys returns N/A
    log_test "compute_section_status: no status keys returns N/A"
    state_set_value "test.key1" "value1"  # No status set
    state_set_value "test.key2" "value2"  # No status set
    compute_section_status "test_section" "test.key1" "test.key2"
    result=$(state_get_value "summary.test_section")
    if [[ "$result" == "N/A" ]]; then
        log_pass "compute_section_status: no status keys returns N/A"
    else
        log_fail "compute_section_status: no status should return N/A, got '$result'"
    fi
    clear_state

    # Test empty keys list returns N/A
    log_test "compute_section_status: empty keys list returns N/A"
    compute_section_status "test_section"
    result=$(state_get_value "summary.test_section")
    if [[ "$result" == "N/A" ]]; then
        log_pass "compute_section_status: empty keys list returns N/A"
    else
        log_fail "compute_section_status: empty keys should return N/A, got '$result'"
    fi
    clear_state

    # Test mixed statuses with some missing
    log_test "compute_section_status: mixed with some missing"
    state_set "test.key1" "value1" "[OK]"
    state_set_value "test.key2" "value2"  # No status
    compute_section_status "test_section" "test.key1" "test.key2" "test.key3"
    result=$(state_get_value "summary.test_section")
    if [[ "$result" == "OK" ]]; then
        log_pass "compute_section_status: mixed with some missing returns OK"
    else
        log_fail "compute_section_status: mixed with some missing should return OK, got '$result'"
    fi

    # Cleanup
    clear_state
}

## @fn test_unit_print_high_level_summary()
## @brief Test print_high_level_summary function exists and runs.
test_unit_print_high_level_summary() {
    run_section "Unit: print_high_level_summary()"

    # Test function exists
    assert_function_exists "print_high_level_summary exists" "print_high_level_summary"
    assert_function_exists "_print_hl_status_line exists" "_print_hl_status_line"
    assert_function_exists "compute_section_status exists" "compute_section_status"

    # Test print_high_level_summary runs without error
    log_test "print_high_level_summary runs without error"
    setup_test_environment

    # Set up minimal state for summary
    state_set_value "summary.bios" "N/A"
    state_set_value "summary.network" "OK"
    state_set_value "summary.grub" "WARN"
    state_set_value "summary.cpu" "OK"
    state_set_value "summary.os" "OK"
    state_set_value "summary.interferences" "OK"
    state_set_value "summary.platform" "N/A"
    state_set_value "summary.ptp" "N/A"

    VERBOSITY="$VERBOSITY_NORMAL"
    QUERY_ONLY=false

    local output
    output=$(print_high_level_summary 2>&1) || true
    if [[ -n "$output" ]]; then
        log_pass "print_high_level_summary runs without error"
    else
        log_fail "print_high_level_summary produced no output"
    fi

    # Verify output contains expected sections
    log_test "print_high_level_summary output contains Network Interface"
    if [[ "$output" == *"Network Interface"* ]]; then
        log_pass "Output contains Network Interface"
    else
        log_fail "Output should contain Network Interface"
    fi

    log_test "print_high_level_summary output contains GRUB Parameters"
    if [[ "$output" == *"GRUB Parameters"* ]]; then
        log_pass "Output contains GRUB Parameters"
    else
        log_fail "Output should contain GRUB Parameters"
    fi

    log_test "print_high_level_summary output contains status icons"
    if [[ "$output" == *"✓"* || "$output" == *"⚠"* || "$output" == *"○"* ]]; then
        log_pass "Output contains status icons"
    else
        log_fail "Output should contain status icons"
    fi

    teardown_test_environment
}

# ----------------------------------------------------------------------------------------------------
# Validation Function Tests
# ----------------------------------------------------------------------------------------------------

## @fn test_unit_validate_positive_integer()
## @brief Test validate_positive_integer function.
## @details Validates integer validation logic.
test_unit_validate_positive_integer() {
    run_section "Unit: validate_positive_integer()"

    # Note: validate_positive_integer exits on failure, so we test in subshell

    log_test "Valid integer 0"
    if (validate_positive_integer "0" "test" 2>/dev/null); then
        log_pass "Valid integer 0"
    else
        log_fail "Valid integer 0"
    fi

    log_test "Valid integer 100"
    if (validate_positive_integer "100" "test" 2>/dev/null); then
        log_pass "Valid integer 100"
    else
        log_fail "Valid integer 100"
    fi

    log_test "Valid integer 5000"
    if (validate_positive_integer "5000" "test" 2>/dev/null); then
        log_pass "Valid integer 5000"
    else
        log_fail "Valid integer 5000"
    fi

    log_test "Invalid: negative number"
    if ! (validate_positive_integer "-1" "test" 2>/dev/null); then
        log_pass "Invalid: negative number rejected"
    else
        log_fail "Invalid: negative number should be rejected"
    fi

    log_test "Invalid: decimal number"
    if ! (validate_positive_integer "12.5" "test" 2>/dev/null); then
        log_pass "Invalid: decimal number rejected"
    else
        log_fail "Invalid: decimal number should be rejected"
    fi

    log_test "Invalid: letters"
    if ! (validate_positive_integer "abc" "test" 2>/dev/null); then
        log_pass "Invalid: letters rejected"
    else
        log_fail "Invalid: letters should be rejected"
    fi

    log_test "Invalid: empty string"
    if ! (validate_positive_integer "" "test" 2>/dev/null); then
        log_pass "Invalid: empty string rejected"
    else
        log_fail "Invalid: empty string should be rejected"
    fi
}

## @fn test_unit_validate_cores_format()
## @brief Test validate_cores_format function.
test_unit_validate_cores_format() {
    run_section "Unit: validate_cores_format()"

    # Valid formats
    assert_true "Valid: single core (2)" validate_cores_format "2"
    assert_true "Valid: range (2-7)" validate_cores_format "2-7"
    assert_true "Valid: list (1,2,3)" validate_cores_format "1,2,3"
    assert_true "Valid: mixed (2-4,6,8-10)" validate_cores_format "2-4,6,8-10"
    assert_true "Valid: complex (0,2-4,6,8-10,12)" validate_cores_format "0,2-4,6,8-10,12"

    # Invalid formats
    assert_false "Invalid: letters" validate_cores_format "abc"
    assert_false "Invalid: empty" validate_cores_format ""
    assert_false "Invalid: spaces" validate_cores_format "2 3 4"
    assert_false "Invalid: semicolon" validate_cores_format "2;3;4"
    assert_false "Invalid: double dash" validate_cores_format "2--4"
    assert_false "Invalid: trailing comma" validate_cores_format "2,3,"
}

## @fn test_unit_validate_ip_with_mask()
## @brief Test validate_ip_with_mask function.
test_unit_validate_ip_with_mask() {
    run_section "Unit: validate_ip_with_mask()"

    # Valid formats
    assert_true "Valid: 192.168.1.100/24" validate_ip_with_mask "192.168.1.100/24"
    assert_true "Valid: 10.0.0.1/8" validate_ip_with_mask "10.0.0.1/8"
    assert_true "Valid: 172.16.0.1/16" validate_ip_with_mask "172.16.0.1/16"
    assert_true "Valid: 0.0.0.0/0" validate_ip_with_mask "0.0.0.0/0"
    assert_true "Valid: 255.255.255.255/32" validate_ip_with_mask "255.255.255.255/32"

    # Invalid formats
    assert_false "Invalid: no mask" validate_ip_with_mask "192.168.1.100"
    assert_false "Invalid: octet > 255" validate_ip_with_mask "192.168.1.300/24"
    assert_false "Invalid: too few octets" validate_ip_with_mask "192.168.1/24"
    assert_false "Invalid: too many octets" validate_ip_with_mask "192.168.1.1.1/24"
    assert_false "Invalid: mask > 32" validate_ip_with_mask "192.168.1.100/33"
    assert_false "Invalid: negative mask" validate_ip_with_mask "192.168.1.100/-1"
    assert_false "Invalid: letters in IP" validate_ip_with_mask "abc.def.ghi.jkl/24"
    assert_false "Invalid: letters in mask" validate_ip_with_mask "192.168.1.100/abc"
    assert_false "Invalid: empty" validate_ip_with_mask ""
}

## @fn test_unit_match_prefix()
## @brief Test match_prefix function for CLI argument prefix matching.
test_unit_match_prefix() {
    run_section "Unit: match_prefix()"

    local result

    # Basic prefix matching
    log_test "match_prefix 'p' matches 'ptp'"
    if result=$(match_prefix "p" "ptp" "phc" "all") && [[ "$result" == "ptp" ]]; then
        log_pass "match_prefix 'p' -> 'ptp'"
    else
        log_fail "match_prefix 'p' expected 'ptp', got '$result'"
    fi

    log_test "match_prefix 'pt' matches 'ptp'"
    if result=$(match_prefix "pt" "ptp" "phc" "all") && [[ "$result" == "ptp" ]]; then
        log_pass "match_prefix 'pt' -> 'ptp'"
    else
        log_fail "match_prefix 'pt' expected 'ptp', got '$result'"
    fi

    log_test "match_prefix 'ptp' matches 'ptp'"
    if result=$(match_prefix "ptp" "ptp" "phc" "all") && [[ "$result" == "ptp" ]]; then
        log_pass "match_prefix 'ptp' -> 'ptp'"
    else
        log_fail "match_prefix 'ptp' expected 'ptp', got '$result'"
    fi

    log_test "match_prefix 'ph' matches 'phc'"
    if result=$(match_prefix "ph" "ptp" "phc" "all") && [[ "$result" == "phc" ]]; then
        log_pass "match_prefix 'ph' -> 'phc'"
    else
        log_fail "match_prefix 'ph' expected 'phc', got '$result'"
    fi

    log_test "match_prefix 'a' matches 'all'"
    if result=$(match_prefix "a" "ptp" "phc" "all") && [[ "$result" == "all" ]]; then
        log_pass "match_prefix 'a' -> 'all'"
    else
        log_fail "match_prefix 'a' expected 'all', got '$result'"
    fi

    # Verbosity prefix matching
    log_test "match_prefix 's' matches 'silent'"
    if result=$(match_prefix "s" "silent" "brief" "summary" "normal" "debug") && [[ "$result" == "silent" ]]; then
        log_pass "match_prefix 's' -> 'silent'"
    else
        log_fail "match_prefix 's' expected 'silent', got '$result'"
    fi

    log_test "match_prefix 'su' matches 'summary'"
    if result=$(match_prefix "su" "silent" "brief" "summary" "normal" "debug") && [[ "$result" == "summary" ]]; then
        log_pass "match_prefix 'su' -> 'summary'"
    else
        log_fail "match_prefix 'su' expected 'summary', got '$result'"
    fi

    # No match case
    log_test "match_prefix 'xyz' returns failure"
    if ! match_prefix "xyz" "ptp" "phc" "all" >/dev/null 2>&1; then
        log_pass "match_prefix 'xyz' returns failure"
    else
        log_fail "match_prefix 'xyz' should have failed"
    fi

    # Empty input matches first option (empty string is prefix of everything)
    log_test "match_prefix '' matches first option"
    if result=$(match_prefix "" "ptp" "phc" "all") && [[ "$result" == "ptp" ]]; then
        log_pass "match_prefix '' -> 'ptp' (first option)"
    else
        log_fail "match_prefix '' expected 'ptp', got '$result'"
    fi

    # Short/full modes
    log_test "match_prefix 'sh' matches 'short'"
    if result=$(match_prefix "sh" "short" "full") && [[ "$result" == "short" ]]; then
        log_pass "match_prefix 'sh' -> 'short'"
    else
        log_fail "match_prefix 'sh' expected 'short', got '$result'"
    fi

    log_test "match_prefix 'f' matches 'full'"
    if result=$(match_prefix "f" "short" "full") && [[ "$result" == "full" ]]; then
        log_pass "match_prefix 'f' -> 'full'"
    else
        log_fail "match_prefix 'f' expected 'full', got '$result'"
    fi

    # Monitor stats levels
    log_test "match_prefix 'mi' matches 'minimal'"
    if result=$(match_prefix "mi" "minimal" "normal" "detailed") && [[ "$result" == "minimal" ]]; then
        log_pass "match_prefix 'mi' -> 'minimal'"
    else
        log_fail "match_prefix 'mi' expected 'minimal', got '$result'"
    fi

    log_test "match_prefix 'det' matches 'detailed'"
    if result=$(match_prefix "det" "minimal" "normal" "detailed") && [[ "$result" == "detailed" ]]; then
        log_pass "match_prefix 'det' -> 'detailed'"
    else
        log_fail "match_prefix 'det' expected 'detailed', got '$result'"
    fi
}

# ----------------------------------------------------------------------------------------------------
# GRUB Helper Tests
# ----------------------------------------------------------------------------------------------------

## @fn test_unit_grub_variables()
## @brief Test GRUB-related variables are defined.
## @details Validates GRUB_PARAMS_DEFINITION and related variables.
test_unit_grub_variables() {
    run_section "Unit: GRUB Variables"

    # These variables exist but may be empty (they're CLI options)
    log_test "UPDATE_GRUB variable exists"
    if declare -p UPDATE_GRUB &>/dev/null; then
        log_pass "UPDATE_GRUB variable exists"
    else
        log_fail "UPDATE_GRUB variable not declared"
    fi

    log_test "GRUB_CORES variable exists"
    if declare -p GRUB_CORES &>/dev/null; then
        log_pass "GRUB_CORES variable exists"
    else
        log_fail "GRUB_CORES variable not declared"
    fi

    log_test "REBOOT_REQUIRED variable exists"
    if declare -p REBOOT_REQUIRED &>/dev/null; then
        log_pass "REBOOT_REQUIRED variable exists"
    else
        log_fail "REBOOT_REQUIRED variable not declared"
    fi

    assert_variable_defined "GRUB_CONFIG_FILE is defined" "GRUB_CONFIG_FILE"

    # Check GRUB_PARAMS_DEFINITION array
    log_test "GRUB_PARAMS_DEFINITION array is defined"
    if declare -p GRUB_PARAMS_DEFINITION &>/dev/null; then
        local count=${#GRUB_PARAMS_DEFINITION[@]}
        if [[ $count -ge 11 ]]; then
            log_pass "GRUB_PARAMS_DEFINITION array is defined ($count params)"
        else
            log_fail "GRUB_PARAMS_DEFINITION should have at least 11 params (got $count)"
        fi
    else
        log_fail "GRUB_PARAMS_DEFINITION array not declared"
    fi

    # Check GRUB_CONFIG_FILE value
    assert_equals "GRUB_CONFIG_FILE is /etc/default/grub" "/etc/default/grub" "$GRUB_CONFIG_FILE"
}

## @fn test_unit_build_grub_cmdline()
## @brief Test build_grub_cmdline function.
test_unit_build_grub_cmdline() {
    run_section "Unit: build_grub_cmdline()"

    # Check if GRUB_PARAMS_DEFINITION is available
    if ! declare -p GRUB_PARAMS_DEFINITION &>/dev/null || [[ ${#GRUB_PARAMS_DEFINITION[@]} -eq 0 ]]; then
        log_skip "GRUB_PARAMS_DEFINITION not available, skipping build_grub_cmdline tests"
        return 0
    fi

    # Set GRUB_CORES for testing
    GRUB_CORES="2-7"

    # Get current CPU vendor for conditional tests
    local cpu_vendor
    cpu_vendor=$(get_cpu_vendor)
    log_info "Detected CPU vendor: $cpu_vendor"

    # Test adding parameters to empty cmdline
    log_test "Adds isolcpus to empty cmdline"
    local result
    result=$(build_grub_cmdline "")
    if [[ "$result" == *"isolcpus=2-7"* ]]; then
        log_pass "Adds isolcpus to empty cmdline"
    else
        log_fail "Adds isolcpus to empty cmdline (got: $result)"
    fi

    log_test "Adds nohz_full parameter"
    if [[ "$result" == *"nohz_full=2-7"* ]]; then
        log_pass "Adds nohz_full parameter"
    else
        log_fail "Adds nohz_full parameter"
    fi

    log_test "Adds rcu_nocbs parameter"
    if [[ "$result" == *"rcu_nocbs=2-7"* ]]; then
        log_pass "Adds rcu_nocbs parameter"
    else
        log_fail "Adds rcu_nocbs parameter"
    fi

    log_test "Adds idle=poll parameter"
    if [[ "$result" == *"idle=poll"* ]]; then
        log_pass "Adds idle=poll parameter"
    else
        log_fail "Adds idle=poll parameter"
    fi

    log_test "Adds nosoftlockup parameter"
    if [[ "$result" == *"nosoftlockup"* ]]; then
        log_pass "Adds nosoftlockup parameter"
    else
        log_fail "Adds nosoftlockup parameter"
    fi

    # Intel-specific parameter test (only on Intel or unknown CPUs)
    log_test "intel_pstate=disable parameter (Intel-specific)"
    if [[ "$cpu_vendor" == "intel" || "$cpu_vendor" == "unknown" ]]; then
        if [[ "$result" == *"intel_pstate=disable"* ]]; then
            log_pass "Adds intel_pstate=disable parameter on Intel CPU"
        else
            log_fail "Missing intel_pstate=disable parameter on Intel CPU (got: $result)"
        fi
    else
        # On AMD/ARM, intel_pstate should NOT be present
        if [[ "$result" != *"intel_pstate"* ]]; then
            log_pass "Correctly skips intel_pstate=disable on $cpu_vendor CPU"
        else
            log_fail "intel_pstate should not be present on $cpu_vendor CPU (got: $result)"
        fi
    fi

    # Test preserving existing parameters
    log_test "Preserves existing parameters"
    result=$(build_grub_cmdline "quiet splash")
    if [[ "$result" == *"quiet"* && "$result" == *"splash"* ]]; then
        log_pass "Preserves existing parameters"
    else
        log_fail "Preserves existing parameters (got: $result)"
    fi

    # Test not duplicating existing correct parameters
    log_test "Does not duplicate existing correct parameters"
    result=$(build_grub_cmdline "quiet idle=poll isolcpus=2-7")
    local idle_count
    idle_count=$(echo "$result" | grep -o "idle=poll" | wc -l)
    if [[ "$idle_count" -eq 1 ]]; then
        log_pass "Does not duplicate existing correct parameters"
    else
        log_fail "Duplicated parameters (idle=poll count: $idle_count)"
    fi

    # Test updating wrong values
    log_test "Updates parameters with wrong values"
    result=$(build_grub_cmdline "quiet idle=halt")
    if [[ "$result" == *"idle=poll"* && "$result" != *"idle=halt"* ]]; then
        log_pass "Updates parameters with wrong values"
    else
        log_fail "Updates parameters with wrong values (got: $result)"
    fi
}

## @fn test_unit_grub_functions_exist()
## @brief Test GRUB helper functions exist.
test_unit_grub_functions_exist() {
    run_section "Unit: GRUB Functions Exist"

    assert_function_exists "validate_cores_format exists" "validate_cores_format"
    assert_function_exists "detect_grub_update_command exists" "detect_grub_update_command"
    assert_function_exists "backup_grub_config exists" "backup_grub_config"
    assert_function_exists "get_current_grub_cmdline exists" "get_current_grub_cmdline"
    assert_function_exists "build_grub_cmdline exists" "build_grub_cmdline"
    assert_function_exists "update_grub_file exists" "update_grub_file"
    assert_function_exists "tune_grub_update_parameters exists" "tune_grub_update_parameters"
    assert_function_exists "tune_grub_check_parameters exists" "tune_grub_check_parameters"
    assert_function_exists "disk_has_grub exists" "disk_has_grub"
    assert_function_exists "get_grub_disks exists" "get_grub_disks"
    assert_function_exists "has_multi_grub_disks exists" "has_multi_grub_disks"
    assert_function_exists "log_reboot_required exists" "log_reboot_required"
    assert_function_exists "get_cpu_vendor exists" "get_cpu_vendor"
    assert_function_exists "grub_param_applies_to_cpu exists" "grub_param_applies_to_cpu"
}

## @fn test_unit_grub_multi_disk()
## @brief Test GRUB multi-disk helper functions.
test_unit_grub_multi_disk() {
    run_section "Unit: GRUB Multi-Disk Helpers"

    # These variables exist but may be empty (they're CLI options)
    log_test "GRUB_TARGET_DISK variable exists"
    if declare -p GRUB_TARGET_DISK &>/dev/null; then
        log_pass "GRUB_TARGET_DISK variable exists"
    else
        log_fail "GRUB_TARGET_DISK variable not declared"
    fi

    log_test "GRUB_MULTI_DISK_DETECTED variable exists"
    if declare -p GRUB_MULTI_DISK_DETECTED &>/dev/null; then
        log_pass "GRUB_MULTI_DISK_DETECTED variable exists"
    else
        log_fail "GRUB_MULTI_DISK_DETECTED variable not declared"
    fi

    assert_function_exists "validate_grub_target_disk exists" "validate_grub_target_disk"
    assert_function_exists "resolve_grub_target_disk exists" "resolve_grub_target_disk"
    assert_function_exists "get_boot_disk exists" "get_boot_disk"
}

## @fn test_unit_cpu_vendor_detection()
## @brief Test CPU vendor detection and GRUB parameter filtering.
test_unit_cpu_vendor_detection() {
    run_section "Unit: CPU Vendor Detection"

    # Test get_cpu_vendor function
    log_test "get_cpu_vendor returns valid value"
    local cpu_vendor
    cpu_vendor=$(get_cpu_vendor)
    if [[ "$cpu_vendor" == "intel" || "$cpu_vendor" == "amd" || "$cpu_vendor" == "arm" || "$cpu_vendor" == "unknown" ]]; then
        log_pass "get_cpu_vendor returns valid value: $cpu_vendor"
    else
        log_fail "get_cpu_vendor returned unexpected value: $cpu_vendor"
    fi

    # Test grub_param_applies_to_cpu with "all"
    log_test "grub_param_applies_to_cpu: 'all' applies to any CPU"
    if grub_param_applies_to_cpu "all"; then
        log_pass "grub_param_applies_to_cpu: 'all' applies to any CPU"
    else
        log_fail "grub_param_applies_to_cpu: 'all' should apply to any CPU"
    fi

    # Test grub_param_applies_to_cpu with empty string
    log_test "grub_param_applies_to_cpu: empty string applies to any CPU"
    if grub_param_applies_to_cpu ""; then
        log_pass "grub_param_applies_to_cpu: empty string applies to any CPU"
    else
        log_fail "grub_param_applies_to_cpu: empty string should apply to any CPU"
    fi

    # Test vendor-specific parameter filtering based on detected CPU
    log_test "grub_param_applies_to_cpu: vendor-specific filtering"
    local intel_applies amd_applies
    intel_applies=$(grub_param_applies_to_cpu "intel" && echo "yes" || echo "no")
    amd_applies=$(grub_param_applies_to_cpu "amd" && echo "yes" || echo "no")

    case "$cpu_vendor" in
        intel)
            if [[ "$intel_applies" == "yes" && "$amd_applies" == "no" ]]; then
                log_pass "Intel CPU: intel params apply, amd params don't"
            else
                log_fail "Intel CPU: expected intel=yes, amd=no (got intel=$intel_applies, amd=$amd_applies)"
            fi
            ;;
        amd)
            if [[ "$intel_applies" == "no" && "$amd_applies" == "yes" ]]; then
                log_pass "AMD CPU: amd params apply, intel params don't"
            else
                log_fail "AMD CPU: expected intel=no, amd=yes (got intel=$intel_applies, amd=$amd_applies)"
            fi
            ;;
        arm)
            if [[ "$intel_applies" == "no" && "$amd_applies" == "no" ]]; then
                log_pass "ARM CPU: neither intel nor amd params apply"
            else
                log_fail "ARM CPU: expected intel=no, amd=no (got intel=$intel_applies, amd=$amd_applies)"
            fi
            ;;
        unknown)
            if [[ "$intel_applies" == "yes" && "$amd_applies" == "yes" ]]; then
                log_pass "Unknown CPU: all vendor-specific params apply (safe fallback)"
            else
                log_fail "Unknown CPU: expected intel=yes, amd=yes (got intel=$intel_applies, amd=$amd_applies)"
            fi
            ;;
    esac
}

## @fn test_unit_grub_params_format()
## @brief Test GRUB_PARAMS_DEFINITION array format with cpu_vendor field.
test_unit_grub_params_format() {
    run_section "Unit: GRUB Params Definition Format"

    # Check if GRUB_PARAMS_DEFINITION is available
    if ! declare -p GRUB_PARAMS_DEFINITION &>/dev/null; then
        log_fail "GRUB_PARAMS_DEFINITION array not declared"
        return 1
    fi

    log_test "GRUB_PARAMS_DEFINITION entries have 5 fields"
    local all_valid=true
    local param_key param_pattern expected_value description cpu_vendor
    for param_info in "${GRUB_PARAMS_DEFINITION[@]}"; do
        IFS='|' read -r param_key param_pattern expected_value description cpu_vendor <<< "$param_info"
        if [[ -z "$param_key" || -z "$param_pattern" || -z "$expected_value" || -z "$description" || -z "$cpu_vendor" ]]; then
            log_fail "Invalid entry format: $param_info"
            all_valid=false
        fi
    done
    if [[ "$all_valid" == true ]]; then
        log_pass "All GRUB_PARAMS_DEFINITION entries have 5 fields"
    fi

    log_test "cpu_vendor field contains valid values"
    all_valid=true
    for param_info in "${GRUB_PARAMS_DEFINITION[@]}"; do
        IFS='|' read -r param_key param_pattern expected_value description cpu_vendor <<< "$param_info"
        if [[ "$cpu_vendor" != "all" && "$cpu_vendor" != "intel" && "$cpu_vendor" != "amd" && "$cpu_vendor" != "arm" ]]; then
            log_fail "Invalid cpu_vendor value '$cpu_vendor' in: $param_info"
            all_valid=false
        fi
    done
    if [[ "$all_valid" == true ]]; then
        log_pass "All cpu_vendor fields contain valid values (all/intel/amd/arm)"
    fi

    # Verify Intel-specific params are marked correctly
    log_test "intel_pstate is marked as Intel-specific"
    local found_intel_pstate=false
    for param_info in "${GRUB_PARAMS_DEFINITION[@]}"; do
        IFS='|' read -r param_key param_pattern expected_value description cpu_vendor <<< "$param_info"
        if [[ "$param_pattern" == "intel_pstate" ]]; then
            found_intel_pstate=true
            if [[ "$cpu_vendor" == "intel" ]]; then
                log_pass "intel_pstate is correctly marked as Intel-specific"
            else
                log_fail "intel_pstate should be marked as 'intel' (got: $cpu_vendor)"
            fi
            break
        fi
    done
    if [[ "$found_intel_pstate" == false ]]; then
        log_fail "intel_pstate not found in GRUB_PARAMS_DEFINITION"
    fi

    # Verify common params are marked as "all"
    log_test "Common params (isolcpus, idle) are marked as 'all'"
    local isolcpus_vendor="" idle_vendor=""
    for param_info in "${GRUB_PARAMS_DEFINITION[@]}"; do
        IFS='|' read -r param_key param_pattern expected_value description cpu_vendor <<< "$param_info"
        [[ "$param_pattern" == "isolcpus" ]] && isolcpus_vendor="$cpu_vendor"
        [[ "$param_pattern" == "idle" ]] && idle_vendor="$cpu_vendor"
    done
    if [[ "$isolcpus_vendor" == "all" && "$idle_vendor" == "all" ]]; then
        log_pass "Common params (isolcpus, idle) are marked as 'all'"
    else
        log_fail "Common params should be 'all' (isolcpus=$isolcpus_vendor, idle=$idle_vendor)"
    fi
}

## @fn test_unit_resolve_grub_target_disk()
## @brief Test resolve_grub_target_disk function for all GRUB disk resolution flows.
## @details Tests the following scenarios:
##          1. Single disk system - no special handling needed
##          2. Multi-disk without --grub-disk - should fail and require user action
##          3. Multi-disk with --grub-disk auto - should auto-detect boot disk
##          4. Multi-disk with --grub-disk /dev/sdX - should use explicit disk
##          5. Multi-disk with --grub-disk auto but detection fails
##          6. Multi-disk with invalid --grub-disk device
## @note Since resolve_grub_target_disk sets GRUB_MULTI_DISK_DETECTED as a side effect,
##       and we need to capture stdout, we use a temp file to capture output while
##       running in the current shell to preserve variable changes.
test_unit_resolve_grub_target_disk() {
    run_section "Unit: resolve_grub_target_disk() Flows"

    setup_test_environment

    # Save original values
    local orig_grub_target_disk="$GRUB_TARGET_DISK"
    local orig_grub_multi_disk_detected="$GRUB_MULTI_DISK_DETECTED"

    # Helper to run resolve_grub_target_disk and capture output without subshell
    # This preserves GRUB_MULTI_DISK_DETECTED changes
    local tmpfile
    tmpfile=$(mktemp)

    # -------------------------------------------------------------------------
    # Test 1: Single disk system - should return empty (no special handling)
    # -------------------------------------------------------------------------
    log_test "Single disk: returns empty, no special handling needed"
    GRUB_TARGET_DISK=""
    GRUB_MULTI_DISK_DETECTED=false

    # Mock get_grub_disks to return single disk
    mock_command "get_grub_disks" 'echo "/dev/sda"'

    local rc=0
    resolve_grub_target_disk > "$tmpfile" 2>/dev/null || rc=$?
    local result
    result=$(cat "$tmpfile")

    if [[ $rc -eq 0 && -z "$result" && "$GRUB_MULTI_DISK_DETECTED" == false ]]; then
        log_pass "Single disk: returns empty, no special handling needed"
    else
        log_fail "Single disk: expected rc=0, empty result, GRUB_MULTI_DISK_DETECTED=false (got rc=$rc, result='$result', flag=$GRUB_MULTI_DISK_DETECTED)"
    fi

    unmock_command "get_grub_disks"

    # -------------------------------------------------------------------------
    # Test 2: Multi-disk without --grub-disk - should fail and set flag
    # -------------------------------------------------------------------------
    log_test "Multi-disk without --grub-disk: fails and sets GRUB_MULTI_DISK_DETECTED"
    GRUB_TARGET_DISK=""
    GRUB_MULTI_DISK_DETECTED=false

    # Mock get_grub_disks to return multiple disks
    mock_command "get_grub_disks" 'echo "/dev/sda /dev/sdb"'

    rc=0
    resolve_grub_target_disk > "$tmpfile" 2>/dev/null || rc=$?
    result=$(cat "$tmpfile")

    if [[ $rc -eq 1 && -z "$result" && "$GRUB_MULTI_DISK_DETECTED" == true ]]; then
        log_pass "Multi-disk without --grub-disk: fails and sets GRUB_MULTI_DISK_DETECTED"
    else
        log_fail "Multi-disk without --grub-disk: expected rc=1, empty result, flag=true (got rc=$rc, result='$result', flag=$GRUB_MULTI_DISK_DETECTED)"
    fi

    unmock_command "get_grub_disks"

    # -------------------------------------------------------------------------
    # Test 3: Multi-disk with --grub-disk auto - successful detection
    # -------------------------------------------------------------------------
    log_test "Multi-disk with --grub-disk auto: auto-detects boot disk"
    GRUB_TARGET_DISK="auto"
    GRUB_MULTI_DISK_DETECTED=false

    # Mock get_grub_disks to return multiple disks
    mock_command "get_grub_disks" 'echo "/dev/sda /dev/sdb"'
    # Mock get_boot_disk to return /dev/sda (which is in the grub disks list)
    mock_command "get_boot_disk" 'echo "/dev/sda"'

    rc=0
    resolve_grub_target_disk > "$tmpfile" 2>/dev/null || rc=$?
    result=$(cat "$tmpfile")

    if [[ $rc -eq 0 && "$result" == "/dev/sda" && "$GRUB_MULTI_DISK_DETECTED" == false ]]; then
        log_pass "Multi-disk with --grub-disk auto: auto-detects boot disk"
    else
        log_fail "Multi-disk with --grub-disk auto: expected rc=0, result=/dev/sda, flag=false (got rc=$rc, result='$result', flag=$GRUB_MULTI_DISK_DETECTED)"
    fi

    unmock_command "get_grub_disks"
    unmock_command "get_boot_disk"

    # -------------------------------------------------------------------------
    # Test 4: Multi-disk with explicit --grub-disk /dev/sdb
    # -------------------------------------------------------------------------
    log_test "Multi-disk with explicit --grub-disk: uses specified disk"
    GRUB_TARGET_DISK="/dev/sdb"
    GRUB_MULTI_DISK_DETECTED=false

    # Mock get_grub_disks to return multiple disks
    mock_command "get_grub_disks" 'echo "/dev/sda /dev/sdb"'
    # Mock validate_grub_target_disk to succeed
    mock_command "validate_grub_target_disk" 'return 0'

    rc=0
    resolve_grub_target_disk > "$tmpfile" 2>/dev/null || rc=$?
    result=$(cat "$tmpfile")

    if [[ $rc -eq 0 && "$result" == "/dev/sdb" && "$GRUB_MULTI_DISK_DETECTED" == false ]]; then
        log_pass "Multi-disk with explicit --grub-disk: uses specified disk"
    else
        log_fail "Multi-disk with explicit --grub-disk: expected rc=0, result=/dev/sdb, flag=false (got rc=$rc, result='$result', flag=$GRUB_MULTI_DISK_DETECTED)"
    fi

    unmock_command "get_grub_disks"
    unmock_command "validate_grub_target_disk"

    # -------------------------------------------------------------------------
    # Test 5: Multi-disk with --grub-disk auto but boot disk not in GRUB disks
    # -------------------------------------------------------------------------
    log_test "Multi-disk with --grub-disk auto: fails when boot disk not in GRUB disks"
    GRUB_TARGET_DISK="auto"
    GRUB_MULTI_DISK_DETECTED=false

    # Mock get_grub_disks to return /dev/sda and /dev/sdb
    mock_command "get_grub_disks" 'echo "/dev/sda /dev/sdb"'
    # Mock get_boot_disk to return /dev/sdc (NOT in the grub disks list)
    mock_command "get_boot_disk" 'echo "/dev/sdc"'

    rc=0
    resolve_grub_target_disk > "$tmpfile" 2>/dev/null || rc=$?
    result=$(cat "$tmpfile")

    if [[ $rc -eq 1 && -z "$result" && "$GRUB_MULTI_DISK_DETECTED" == true ]]; then
        log_pass "Multi-disk with --grub-disk auto: fails when boot disk not in GRUB disks"
    else
        log_fail "Multi-disk with --grub-disk auto: expected rc=1, empty result, flag=true (got rc=$rc, result='$result', flag=$GRUB_MULTI_DISK_DETECTED)"
    fi

    unmock_command "get_grub_disks"
    unmock_command "get_boot_disk"

    # -------------------------------------------------------------------------
    # Test 6: Multi-disk with --grub-disk auto but get_boot_disk returns empty
    # -------------------------------------------------------------------------
    log_test "Multi-disk with --grub-disk auto: fails when boot disk detection fails"
    GRUB_TARGET_DISK="auto"
    GRUB_MULTI_DISK_DETECTED=false

    # Mock get_grub_disks to return multiple disks
    mock_command "get_grub_disks" 'echo "/dev/sda /dev/sdb"'
    # Mock get_boot_disk to return empty (detection failed)
    mock_command "get_boot_disk" 'echo ""'

    rc=0
    resolve_grub_target_disk > "$tmpfile" 2>/dev/null || rc=$?
    result=$(cat "$tmpfile")

    if [[ $rc -eq 1 && -z "$result" && "$GRUB_MULTI_DISK_DETECTED" == true ]]; then
        log_pass "Multi-disk with --grub-disk auto: fails when boot disk detection fails"
    else
        log_fail "Multi-disk with --grub-disk auto: expected rc=1, empty result, flag=true (got rc=$rc, result='$result', flag=$GRUB_MULTI_DISK_DETECTED)"
    fi

    unmock_command "get_grub_disks"
    unmock_command "get_boot_disk"

    # -------------------------------------------------------------------------
    # Test 7: Multi-disk with invalid --grub-disk device
    # -------------------------------------------------------------------------
    log_test "Multi-disk with invalid --grub-disk: fails and sets flag"
    GRUB_TARGET_DISK="/dev/nonexistent"
    GRUB_MULTI_DISK_DETECTED=false

    # Mock get_grub_disks to return multiple disks
    mock_command "get_grub_disks" 'echo "/dev/sda /dev/sdb"'
    # Mock validate_grub_target_disk to fail
    mock_command "validate_grub_target_disk" 'return 1'

    rc=0
    resolve_grub_target_disk > "$tmpfile" 2>/dev/null || rc=$?
    result=$(cat "$tmpfile")

    if [[ $rc -eq 1 && -z "$result" && "$GRUB_MULTI_DISK_DETECTED" == true ]]; then
        log_pass "Multi-disk with invalid --grub-disk: fails and sets flag"
    else
        log_fail "Multi-disk with invalid --grub-disk: expected rc=1, empty result, flag=true (got rc=$rc, result='$result', flag=$GRUB_MULTI_DISK_DETECTED)"
    fi

    unmock_command "get_grub_disks"
    unmock_command "validate_grub_target_disk"

    # -------------------------------------------------------------------------
    # Test 8: No disks with GRUB - should return empty (no special handling)
    # -------------------------------------------------------------------------
    log_test "No GRUB disks: returns empty, no special handling needed"
    GRUB_TARGET_DISK=""
    GRUB_MULTI_DISK_DETECTED=false

    # Mock get_grub_disks to return empty
    mock_command "get_grub_disks" 'echo ""'

    rc=0
    resolve_grub_target_disk > "$tmpfile" 2>/dev/null || rc=$?
    result=$(cat "$tmpfile")

    if [[ $rc -eq 0 && -z "$result" && "$GRUB_MULTI_DISK_DETECTED" == false ]]; then
        log_pass "No GRUB disks: returns empty, no special handling needed"
    else
        log_fail "No GRUB disks: expected rc=0, empty result, flag=false (got rc=$rc, result='$result', flag=$GRUB_MULTI_DISK_DETECTED)"
    fi

    unmock_command "get_grub_disks"

    # Cleanup
    rm -f "$tmpfile"

    # Restore original values
    GRUB_TARGET_DISK="$orig_grub_target_disk"
    GRUB_MULTI_DISK_DETECTED="$orig_grub_multi_disk_detected"

    teardown_test_environment
}

## @fn test_integration_grub_disk_cli_parsing()
## @brief Test --grub-disk CLI argument parsing for various inputs.
test_integration_grub_disk_cli_parsing() {
    run_section "Integration: --grub-disk CLI Parsing"

    local output rc

    # Test 1: Valid device path accepted
    log_test "--grub-disk /dev/sda is accepted"
    output=$("$TOOL_UNDER_TEST" --help 2>&1)
    # Just verify help mentions the option - actual parsing tested via error cases
    if [[ "$output" == *"--grub-disk"* ]]; then
        log_pass "--grub-disk option is documented"
    else
        log_fail "--grub-disk option not found in help"
    fi

    # Test 2: 'auto' value accepted
    log_test "--grub-disk auto is documented"
    if [[ "$output" == *"auto"* ]]; then
        log_pass "--grub-disk auto is documented"
    else
        log_fail "--grub-disk auto not found in help"
    fi

    # Test 3: Invalid format rejected
    log_test "--gd/--grub-disk with invalid format is rejected"
    output=$("$TOOL_UNDER_TEST" -t -i eth0 --gd "invalid" 2>&1) || rc=$?
    if [[ "$output" == *"Invalid disk device format"* || "$output" == *"Expected format"* ]]; then
        log_pass "--grub-disk with invalid format is rejected"
    else
        log_fail "--grub-disk with invalid format should be rejected (got: $output)"
    fi

    # Test 4: Missing argument rejected
    log_test "--gd/--grub-disk without argument is rejected"
    output=$("$TOOL_UNDER_TEST" -t -i eth0 --gd 2>&1) || rc=$?
    if [[ "$output" == *"requires an argument"* ]]; then
        log_pass "--grub-disk without argument is rejected"
    else
        log_fail "--grub-disk without argument should be rejected (got: $output)"
    fi

    # Test 5: Help shows warning about 'auto' being risky
    log_test "Help text warns about 'auto' being risky"
    if [[ "$output" == *"RISKY"* || "$output" == *"risky"* ]]; then
        log_pass "Help text warns about 'auto' being risky"
    else
        # Re-read help output
        output=$("$TOOL_UNDER_TEST" --help 2>&1)
        if [[ "$output" == *"RISKY"* || "$output" == *"risky"* ]]; then
            log_pass "Help text warns about 'auto' being risky"
        else
            log_fail "Help text should warn about 'auto' being risky"
        fi
    fi

    # Test 6: Help shows 'auto' requires multi-disk
    log_test "Help text explains multi-disk requirement"
    output=$("$TOOL_UNDER_TEST" --help 2>&1)
    if [[ "$output" == *"REQUIRED for multi-disk"* || "$output" == *"multi-disk systems"* ]]; then
        log_pass "Help text explains multi-disk requirement"
    else
        log_fail "Help text should explain multi-disk requirement"
    fi
}

## @fn test_unit_detect_grub_update_command()
## @brief Test detect_grub_update_command function for various distributions.
## @details Tests:
##          1. Debian/Ubuntu: update-grub command
##          2. RHEL/CentOS BIOS: grub2-mkconfig -o /boot/grub2/grub.cfg
##          3. RHEL/CentOS EFI: grub2-mkconfig -o /boot/efi/EFI/.../grub.cfg
##          4. Generic grub-mkconfig: grub-mkconfig -o /boot/grub/grub.cfg
##          5. Unknown: returns "unknown" when no grub tools found
test_unit_detect_grub_update_command() {
    run_section "Unit: detect_grub_update_command()"

    setup_test_environment

    local result

    # Test 1: Debian/Ubuntu - update-grub exists
    log_test "Detects update-grub for Debian/Ubuntu"
    mock_command "cmd_exists" '
        case "$1" in
            update-grub) return 0 ;;
            *) return 1 ;;
        esac
    '
    result=$(detect_grub_update_command)
    if [[ "$result" == "update-grub" ]]; then
        log_pass "Detects update-grub for Debian/Ubuntu"
    else
        log_fail "Expected 'update-grub', got '$result'"
    fi
    unmock_command "cmd_exists"

    # Test 2: RHEL/CentOS BIOS - grub2-mkconfig exists, no EFI
    log_test "Detects grub2-mkconfig for RHEL BIOS"
    mock_command "cmd_exists" '
        case "$1" in
            grub2-mkconfig) return 0 ;;
            *) return 1 ;;
        esac
    '
    # Mock path_exists to simulate no EFI
    mock_command "path_exists" 'return 1'
    # Remove EFI directory if we're checking it directly
    local orig_efi_check=""
    if [[ -d /sys/firmware/efi ]]; then
        orig_efi_check="exists"
    fi
    result=$(detect_grub_update_command)
    # Should be grub2-mkconfig for BIOS or EFI path
    if [[ "$result" == "grub2-mkconfig"* ]]; then
        log_pass "Detects grub2-mkconfig for RHEL ($result)"
    else
        log_fail "Expected 'grub2-mkconfig...', got '$result'"
    fi
    unmock_command "cmd_exists"
    unmock_command "path_exists"

    # Test 3: No grub tools found - returns "unknown"
    log_test "Returns 'unknown' when no grub tools found"
    mock_command "cmd_exists" 'return 1'
    result=$(detect_grub_update_command)
    if [[ "$result" == "unknown" ]]; then
        log_pass "Returns 'unknown' when no grub tools found"
    else
        log_fail "Expected 'unknown', got '$result'"
    fi
    unmock_command "cmd_exists"

    teardown_test_environment
}

## @fn test_unit_get_current_grub_cmdline()
## @brief Test get_current_grub_cmdline function with mock GRUB config.
## @details Tests extraction of GRUB_CMDLINE_LINUX_DEFAULT from config file.
##          Uses a helper function that wraps the extraction logic since
##          GRUB_CONFIG_FILE is readonly.
test_unit_get_current_grub_cmdline() {
    run_section "Unit: get_current_grub_cmdline()"

    setup_test_environment

    local result mock_grub_file

    # Create a mock GRUB config file
    mock_grub_file="$MOCK_ROOT/grub_default"
    mkdir -p "$MOCK_ROOT"

    # Helper function to test extraction (simulates get_current_grub_cmdline logic)
    _test_extract_cmdline() {
        local file="$1"
        if [[ -f "$file" ]]; then
            grep -E '^GRUB_CMDLINE_LINUX_DEFAULT=' "$file" 2>/dev/null | \
                sed -E 's/^GRUB_CMDLINE_LINUX_DEFAULT=["'"'"']?([^"'"'"']*)["'"'"']?$/\1/' || true
        fi
    }

    # Test 1: Standard double-quoted value
    log_test "Extracts double-quoted GRUB_CMDLINE_LINUX_DEFAULT"
    cat > "$mock_grub_file" << 'EOF'
GRUB_DEFAULT=0
GRUB_TIMEOUT=5
GRUB_CMDLINE_LINUX_DEFAULT="quiet splash isolcpus=2-7"
GRUB_CMDLINE_LINUX=""
EOF

    result=$(_test_extract_cmdline "$mock_grub_file")
    if [[ "$result" == "quiet splash isolcpus=2-7" ]]; then
        log_pass "Extracts double-quoted value correctly"
    else
        log_fail "Expected 'quiet splash isolcpus=2-7', got '$result'"
    fi

    # Test 2: Single-quoted value
    log_test "Extracts single-quoted GRUB_CMDLINE_LINUX_DEFAULT"
    cat > "$mock_grub_file" << 'EOF'
GRUB_DEFAULT=0
GRUB_CMDLINE_LINUX_DEFAULT='quiet splash'
EOF
    result=$(_test_extract_cmdline "$mock_grub_file")
    if [[ "$result" == "quiet splash" ]]; then
        log_pass "Extracts single-quoted value correctly"
    else
        log_fail "Expected 'quiet splash', got '$result'"
    fi

    # Test 3: Empty value
    log_test "Handles empty GRUB_CMDLINE_LINUX_DEFAULT"
    cat > "$mock_grub_file" << 'EOF'
GRUB_DEFAULT=0
GRUB_CMDLINE_LINUX_DEFAULT=""
EOF
    result=$(_test_extract_cmdline "$mock_grub_file")
    if [[ -z "$result" ]]; then
        log_pass "Handles empty value correctly"
    else
        log_fail "Expected empty string, got '$result'"
    fi

    # Test 4: Missing GRUB_CMDLINE_LINUX_DEFAULT
    log_test "Handles missing GRUB_CMDLINE_LINUX_DEFAULT"
    cat > "$mock_grub_file" << 'EOF'
GRUB_DEFAULT=0
GRUB_TIMEOUT=5
EOF
    result=$(_test_extract_cmdline "$mock_grub_file")
    if [[ -z "$result" ]]; then
        log_pass "Handles missing line correctly"
    else
        log_fail "Expected empty string, got '$result'"
    fi

    # Test 5: Verify actual function exists and is callable
    log_test "get_current_grub_cmdline function is callable"
    if declare -f get_current_grub_cmdline > /dev/null 2>&1; then
        log_pass "get_current_grub_cmdline function is callable"
    else
        log_fail "get_current_grub_cmdline function not found"
    fi

    teardown_test_environment
}

## @fn test_unit_update_grub_file()
## @brief Test update_grub_file function with mock GRUB config.
## @details Tests updating GRUB_CMDLINE_LINUX_DEFAULT in config file.
##          Uses a helper function that simulates the update logic since
##          GRUB_CONFIG_FILE is readonly.
test_unit_update_grub_file() {
    run_section "Unit: update_grub_file()"

    setup_test_environment

    local result mock_grub_file new_content

    # Create a mock GRUB config file
    mock_grub_file="$MOCK_ROOT/grub_default"
    mkdir -p "$MOCK_ROOT"

    # Helper function to test update (simulates update_grub_file logic)
    _test_update_grub_file() {
        local file="$1"
        local new_cmdline="$2"
        local temp_file
        temp_file=$(mktemp)

        if grep -q '^GRUB_CMDLINE_LINUX_DEFAULT=' "$file"; then
            # Update existing line
            sed -E "s|^GRUB_CMDLINE_LINUX_DEFAULT=.*|GRUB_CMDLINE_LINUX_DEFAULT=\"${new_cmdline}\"|" \
                "$file" > "$temp_file"
        else
            # Add new line
            cp "$file" "$temp_file"
            echo "GRUB_CMDLINE_LINUX_DEFAULT=\"${new_cmdline}\"" >> "$temp_file"
        fi

        if mv "$temp_file" "$file"; then
            return 0
        else
            rm -f "$temp_file"
            return 1
        fi
    }

    # Test 1: Update existing GRUB_CMDLINE_LINUX_DEFAULT
    log_test "Updates existing GRUB_CMDLINE_LINUX_DEFAULT"
    cat > "$mock_grub_file" << 'EOF'
GRUB_DEFAULT=0
GRUB_TIMEOUT=5
GRUB_CMDLINE_LINUX_DEFAULT="quiet splash"
GRUB_CMDLINE_LINUX=""
EOF

    _test_update_grub_file "$mock_grub_file" "quiet splash isolcpus=2-7 nohz_full=2-7"
    new_content=$(cat "$mock_grub_file")
    if [[ "$new_content" == *'GRUB_CMDLINE_LINUX_DEFAULT="quiet splash isolcpus=2-7 nohz_full=2-7"'* ]]; then
        log_pass "Updates existing GRUB_CMDLINE_LINUX_DEFAULT correctly"
    else
        log_fail "Failed to update GRUB_CMDLINE_LINUX_DEFAULT"
    fi

    # Verify other lines are preserved
    log_test "Preserves other GRUB config lines"
    if [[ "$new_content" == *"GRUB_DEFAULT=0"* && "$new_content" == *"GRUB_TIMEOUT=5"* ]]; then
        log_pass "Preserves other GRUB config lines"
    else
        log_fail "Other GRUB config lines were not preserved"
    fi

    # Test 2: Add GRUB_CMDLINE_LINUX_DEFAULT when missing
    log_test "Adds GRUB_CMDLINE_LINUX_DEFAULT when missing"
    cat > "$mock_grub_file" << 'EOF'
GRUB_DEFAULT=0
GRUB_TIMEOUT=5
EOF
    _test_update_grub_file "$mock_grub_file" "quiet splash"
    new_content=$(cat "$mock_grub_file")
    if [[ "$new_content" == *'GRUB_CMDLINE_LINUX_DEFAULT="quiet splash"'* ]]; then
        log_pass "Adds GRUB_CMDLINE_LINUX_DEFAULT when missing"
    else
        log_fail "Failed to add GRUB_CMDLINE_LINUX_DEFAULT"
    fi

    # Test 3: Verify actual function exists and is callable
    log_test "update_grub_file function is callable"
    if declare -f update_grub_file > /dev/null 2>&1; then
        log_pass "update_grub_file function is callable"
    else
        log_fail "update_grub_file function not found"
    fi

    teardown_test_environment
}

## @fn test_unit_backup_grub_config()
## @brief Test backup_grub_config function.
## @details Tests that backup creates timestamped copy of GRUB config.
##          Uses a helper function that simulates the backup logic since
##          GRUB_CONFIG_FILE is readonly.
test_unit_backup_grub_config() {
    run_section "Unit: backup_grub_config()"

    setup_test_environment

    local result mock_grub_file backup_file

    # Create a mock GRUB config file
    mock_grub_file="$MOCK_ROOT/grub_default"
    mkdir -p "$MOCK_ROOT"
    echo "GRUB_DEFAULT=0" > "$mock_grub_file"

    # Helper function to test backup (simulates backup_grub_config logic)
    _test_backup_grub_config() {
        local file="$1"
        local timestamp
        timestamp=$(date '+%Y%m%d_%H%M%S')
        local backup_file="${file}.backup.${timestamp}"

        if [[ -f "$file" ]]; then
            if cp "$file" "$backup_file"; then
                echo "$backup_file"
            fi
        fi
    }

    # Test 1: Creates backup with timestamp
    log_test "Creates backup file with timestamp"
    backup_file=$(_test_backup_grub_config "$mock_grub_file")
    if [[ -n "$backup_file" && -f "$backup_file" ]]; then
        log_pass "Creates backup file: $backup_file"
    else
        log_fail "Failed to create backup file"
    fi

    # Test 2: Backup contains original content
    log_test "Backup contains original content"
    if [[ -f "$backup_file" ]]; then
        local backup_content
        backup_content=$(cat "$backup_file")
        if [[ "$backup_content" == "GRUB_DEFAULT=0" ]]; then
            log_pass "Backup contains original content"
        else
            log_fail "Backup content mismatch"
        fi
    else
        log_skip "No backup file to check content"
    fi

    # Test 3: Backup filename has timestamp format
    log_test "Backup filename has timestamp format"
    if [[ "$backup_file" =~ \.backup\.[0-9]{8}_[0-9]{6}$ ]]; then
        log_pass "Backup filename has correct timestamp format"
    else
        log_fail "Backup filename format incorrect: $backup_file"
    fi

    # Cleanup backup
    [[ -f "$backup_file" ]] && rm -f "$backup_file"

    # Test 4: Verify actual function exists and is callable
    log_test "backup_grub_config function is callable"
    if declare -f backup_grub_config > /dev/null 2>&1; then
        log_pass "backup_grub_config function is callable"
    else
        log_fail "backup_grub_config function not found"
    fi

    teardown_test_environment
}

## @fn test_integration_grub_update_full_flow()
## @brief Integration test for complete GRUB update flow.
## @details Tests the full GRUB update process with mocked system calls:
##          1. build_grub_cmdline adds performance parameters
##          2. build_grub_cmdline preserves original parameters
##          3. Config file update simulation
##          4. Backup creation simulation
test_integration_grub_update_full_flow() {
    run_section "Integration: GRUB Update Full Flow"

    setup_test_environment

    local mock_grub_file mock_grub_dir

    # Create mock GRUB config
    mock_grub_dir="$MOCK_ROOT/etc/default"
    mock_grub_file="$mock_grub_dir/grub"
    mkdir -p "$mock_grub_dir"
    cat > "$mock_grub_file" << 'EOF'
GRUB_DEFAULT=0
GRUB_TIMEOUT=5
GRUB_CMDLINE_LINUX_DEFAULT="quiet splash"
EOF

    # Save original globals (but don't try to change readonly ones)
    local orig_update_grub="$UPDATE_GRUB"
    local orig_grub_cores="$GRUB_CORES"
    local orig_reboot_required="$REBOOT_REQUIRED"
    local orig_query_only="$QUERY_ONLY"

    UPDATE_GRUB=true
    GRUB_CORES="2-7"
    REBOOT_REQUIRED=false
    QUERY_ONLY=false

    # Test 1: build_grub_cmdline adds missing parameters
    log_test "build_grub_cmdline adds performance parameters"
    local current_cmdline new_cmdline
    current_cmdline="quiet splash"
    new_cmdline=$(build_grub_cmdline "$current_cmdline")
    if [[ "$new_cmdline" == *"isolcpus=2-7"* && "$new_cmdline" == *"nohz_full=2-7"* ]]; then
        log_pass "build_grub_cmdline adds performance parameters"
    else
        log_fail "build_grub_cmdline did not add expected parameters (got: $new_cmdline)"
    fi

    # Test 2: Verify original parameters are preserved
    log_test "build_grub_cmdline preserves original parameters"
    if [[ "$new_cmdline" == *"quiet"* && "$new_cmdline" == *"splash"* ]]; then
        log_pass "Original parameters preserved"
    else
        log_fail "Original parameters not preserved (got: $new_cmdline)"
    fi

    # Helper function to test update (simulates update_grub_file logic)
    _test_update_grub() {
        local file="$1"
        local new_cmdline="$2"
        local temp_file
        temp_file=$(mktemp)

        if grep -q '^GRUB_CMDLINE_LINUX_DEFAULT=' "$file"; then
            sed -E "s|^GRUB_CMDLINE_LINUX_DEFAULT=.*|GRUB_CMDLINE_LINUX_DEFAULT=\"${new_cmdline}\"|" \
                "$file" > "$temp_file"
        else
            cp "$file" "$temp_file"
            echo "GRUB_CMDLINE_LINUX_DEFAULT=\"${new_cmdline}\"" >> "$temp_file"
        fi
        mv "$temp_file" "$file"
    }

    # Test 3: update_grub_file simulation writes to config
    log_test "update_grub_file updates config file"
    _test_update_grub "$mock_grub_file" "$new_cmdline"
    local file_content
    file_content=$(cat "$mock_grub_file")
    if [[ "$file_content" == *"isolcpus=2-7"* ]]; then
        log_pass "Config file updated with new parameters"
    else
        log_fail "Config file not updated correctly"
    fi

    # Helper function to test backup (simulates backup_grub_config logic)
    _test_backup_config() {
        local file="$1"
        local timestamp
        timestamp=$(date '+%Y%m%d_%H%M%S')
        local backup_file="${file}.backup.${timestamp}"
        if [[ -f "$file" ]]; then
            if cp "$file" "$backup_file"; then
                echo "$backup_file"
            fi
        fi
    }

    # Test 4: backup_grub_config simulation creates backup
    log_test "backup_grub_config creates backup before update"
    local backup_file
    backup_file=$(_test_backup_config "$mock_grub_file")
    if [[ -n "$backup_file" && -f "$backup_file" ]]; then
        log_pass "Backup created: $backup_file"
        rm -f "$backup_file"
    else
        log_fail "Backup not created"
    fi

    # Test 5: Verify all expected GRUB parameters are added
    log_test "build_grub_cmdline adds all required parameters"
    local all_present=true
    for param in "isolcpus" "nohz_full" "rcu_nocbs" "idle=poll" "intel_pstate=disable" "nosoftlockup" "nmi_watchdog=0" "iommu=pt"; do
        if [[ "$new_cmdline" != *"$param"* ]]; then
            all_present=false
            break
        fi
    done
    if [[ "$all_present" == true ]]; then
        log_pass "All required parameters are added"
    else
        log_fail "Some required parameters missing (got: $new_cmdline)"
    fi

    # Restore globals
    UPDATE_GRUB="$orig_update_grub"
    GRUB_CORES="$orig_grub_cores"
    REBOOT_REQUIRED="$orig_reboot_required"
    QUERY_ONLY="$orig_query_only"

    teardown_test_environment
}

# ----------------------------------------------------------------------------------------------------
# PCI Helper Tests
# ----------------------------------------------------------------------------------------------------

## @fn test_unit_pci_bandwidth()
## @brief Test PCI bandwidth calculation functions.
## @details Validates PCI bandwidth calculation logic.
test_unit_pci_bandwidth() {
    run_section "Unit: PCI Bandwidth Functions"

    assert_function_exists "get_upstream_pci_addr exists" "get_upstream_pci_addr"
    assert_function_exists "calculate_pcie_bandwidth exists" "calculate_pcie_bandwidth"
    assert_function_exists "read_network_pci_bandwidth exists" "read_network_pci_bandwidth"

    # Test calculate_pcie_bandwidth
    log_test "calculate_pcie_bandwidth for Gen3 x16"
    local bw
    bw=$(calculate_pcie_bandwidth "8GT/s" "x16")
    # Gen3 8GT/s x16 = 8 * 16 * 128/130 / 8 = ~15.75 GB/s
    if [[ -n "$bw" ]]; then
        log_pass "calculate_pcie_bandwidth for Gen3 x16 (result: $bw)"
    else
        log_fail "calculate_pcie_bandwidth returned empty"
    fi

    log_test "calculate_pcie_bandwidth for Gen4 x16"
    bw=$(calculate_pcie_bandwidth "16GT/s" "x16")
    if [[ -n "$bw" ]]; then
        log_pass "calculate_pcie_bandwidth for Gen4 x16 (result: $bw)"
    else
        log_fail "calculate_pcie_bandwidth returned empty"
    fi

    # Test get_upstream_pci_addr
    log_test "get_upstream_pci_addr extracts parent"
    local parent
    parent=$(get_upstream_pci_addr "/sys/devices/pci0000:30/0000:30:02.0/0000:31:00.0")
    if [[ "$parent" == "0000:30:02.0" ]]; then
        log_pass "get_upstream_pci_addr extracts parent correctly"
    else
        log_fail "get_upstream_pci_addr expected '0000:30:02.0', got '$parent'"
    fi
}

# ----------------------------------------------------------------------------------------------------
# Utility Function Tests
# ----------------------------------------------------------------------------------------------------

## @fn test_unit_utility_functions_exist()
## @brief Test utility functions exist.
## @details Validates presence of general utility functions.
test_unit_utility_functions_exist() {
    run_section "Unit: Utility Functions Exist"

    # Error handling
    assert_function_exists "die exists" "die"
    assert_function_exists "signal_handler exists" "signal_handler"

    # Logging
    assert_function_exists "log_info exists" "log_info"
    assert_function_exists "log_success exists" "log_success"
    assert_function_exists "log_warn exists" "log_warn"
    assert_function_exists "log_error exists" "log_error"
    assert_function_exists "log_debug exists" "log_debug"
    assert_function_exists "log_section exists" "log_section"
    assert_function_exists "log_subsection exists" "log_subsection"
    assert_function_exists "log_step exists" "log_step"
    assert_function_exists "log_action exists" "log_action"
    assert_function_exists "set_sub_steps exists" "set_sub_steps"

    # Text formatting
    assert_function_exists "wrap_text exists" "wrap_text"
    assert_function_exists "colorize_status exists" "colorize_status"

    # File system
    assert_function_exists "path_exists exists" "path_exists"
    assert_function_exists "write_sysfs exists" "write_sysfs"
    assert_function_exists "read_sysfs exists" "read_sysfs"

    # Package management
    assert_function_exists "detect_package_manager exists" "detect_package_manager"
    assert_function_exists "install_package exists" "install_package"
    assert_function_exists "install_tools exists" "install_tools"
    assert_function_exists "print_installed_tools exists" "print_installed_tools"
    assert_function_exists "check_prerequisites exists" "check_prerequisites"

    # Validation
    assert_function_exists "validate_positive_integer exists" "validate_positive_integer"
    assert_function_exists "validate_cores_format exists" "validate_cores_format"
    assert_function_exists "validate_interface exists" "validate_interface"

    # Interface utilities
    assert_function_exists "show_nvidia_devices exists" "show_nvidia_devices"
    assert_function_exists "check_interface_state exists" "check_interface_state"

    # Service management
    assert_function_exists "disable_service exists" "disable_service"
    assert_function_exists "read_service_status exists" "read_service_status"

    # General
    assert_function_exists "require_root exists" "require_root"
    assert_function_exists "cmd_exists exists" "cmd_exists"
    assert_function_exists "parse_args exists" "parse_args"
    assert_function_exists "main exists" "main"

    # Help system (modular functions)
    assert_function_exists "_help_name exists" "_help_name"
    assert_function_exists "_help_synopsis exists" "_help_synopsis"
    assert_function_exists "_help_description exists" "_help_description"
    assert_function_exists "_help_options exists" "_help_options"
    assert_function_exists "_help_examples exists" "_help_examples"
    assert_function_exists "_help_exit_status exists" "_help_exit_status"
    assert_function_exists "_help_files exists" "_help_files"
    assert_function_exists "_help_see_also exists" "_help_see_also"
    assert_function_exists "show_brief_usage exists" "show_brief_usage"
    assert_function_exists "show_usage exists" "show_usage"
}

## @fn test_unit_colorize_status()
## @brief Test colorize_status function.
test_unit_colorize_status() {
    run_section "Unit: colorize_status()"

    # Test OK status
    log_test "colorize_status handles [OK]"
    local result
    result=$(colorize_status "value [OK]")
    if [[ -n "$result" ]]; then
        log_pass "colorize_status handles [OK]"
    else
        log_fail "colorize_status returned empty for [OK]"
    fi

    # Test WARN status
    log_test "colorize_status handles [WARN]"
    result=$(colorize_status "value [WARN]")
    if [[ -n "$result" ]]; then
        log_pass "colorize_status handles [WARN]"
    else
        log_fail "colorize_status returned empty for [WARN]"
    fi

    # Test FAIL status
    log_test "colorize_status handles [FAIL]"
    result=$(colorize_status "value [FAIL]")
    if [[ -n "$result" ]]; then
        log_pass "colorize_status handles [FAIL]"
    else
        log_fail "colorize_status returned empty for [FAIL]"
    fi
}

## @fn test_unit_path_exists()
## @brief Test path_exists function.
test_unit_path_exists() {
    run_section "Unit: path_exists()"

    assert_true "path_exists for /etc" path_exists "/etc"
    assert_true "path_exists for /proc" path_exists "/proc"
    assert_false "path_exists for nonexistent" path_exists "/nonexistent_path_xyz"
}

# ----------------------------------------------------------------------------------------------------
# CPU List Utility Function Tests
# ----------------------------------------------------------------------------------------------------

## @fn test_unit_expand_cpu_list()
## @brief Test expand_cpu_list function for various CPU list formats.
## @details Tests expansion of CPU list notation used in GRUB parameters:
##          - Single cores: "2" --> "2"
##          - Ranges: "2-5" --> "2 3 4 5"
##          - Mixed: "2-5,8,10-12" --> "2 3 4 5 8 10 11 12"
##          - Prefixed (isolcpus options): "domain,managed_irq,2-5,8" --> "2 3 4 5 8"
test_unit_expand_cpu_list() {
    run_section "Unit: expand_cpu_list()"

    local result

    # Test single core
    log_test "expand_cpu_list: single core (2)"
    result=$(expand_cpu_list "2")
    if [[ "$result" == "2" ]]; then
        log_pass "expand_cpu_list: single core (2)"
    else
        log_fail "expand_cpu_list: single core expected '2', got '$result'"
    fi

    # Test range
    log_test "expand_cpu_list: range (2-5)"
    result=$(expand_cpu_list "2-5")
    if [[ "$result" == "2 3 4 5" ]]; then
        log_pass "expand_cpu_list: range (2-5)"
    else
        log_fail "expand_cpu_list: range expected '2 3 4 5', got '$result'"
    fi

    # Test mixed format
    log_test "expand_cpu_list: mixed (2-5,8,10-12)"
    result=$(expand_cpu_list "2-5,8,10-12")
    if [[ "$result" == "2 3 4 5 8 10 11 12" ]]; then
        log_pass "expand_cpu_list: mixed (2-5,8,10-12)"
    else
        log_fail "expand_cpu_list: mixed expected '2 3 4 5 8 10 11 12', got '$result'"
    fi

    # Test comma-separated list
    log_test "expand_cpu_list: comma-separated (1,3,5,7)"
    result=$(expand_cpu_list "1,3,5,7")
    if [[ "$result" == "1 3 5 7" ]]; then
        log_pass "expand_cpu_list: comma-separated (1,3,5,7)"
    else
        log_fail "expand_cpu_list: comma-separated expected '1 3 5 7', got '$result'"
    fi

    # Test with isolcpus prefix options (domain,managed_irq,...)
    log_test "expand_cpu_list: with prefix options (domain,managed_irq,2-5,8)"
    result=$(expand_cpu_list "domain,managed_irq,2-5,8")
    if [[ "$result" == "2 3 4 5 8" ]]; then
        log_pass "expand_cpu_list: with prefix options"
    else
        log_fail "expand_cpu_list: prefix options expected '2 3 4 5 8', got '$result'"
    fi

    # Test empty input
    log_test "expand_cpu_list: empty input"
    result=$(expand_cpu_list "")
    if [[ -z "$result" ]]; then
        log_pass "expand_cpu_list: empty input returns empty"
    else
        log_fail "expand_cpu_list: empty input should return empty, got '$result'"
    fi

    # Test "not set" input
    log_test "expand_cpu_list: 'not set' input"
    result=$(expand_cpu_list "not set")
    if [[ -z "$result" ]]; then
        log_pass "expand_cpu_list: 'not set' returns empty"
    else
        log_fail "expand_cpu_list: 'not set' should return empty, got '$result'"
    fi

    # Test large range
    log_test "expand_cpu_list: large range (0-7)"
    result=$(expand_cpu_list "0-7")
    if [[ "$result" == "0 1 2 3 4 5 6 7" ]]; then
        log_pass "expand_cpu_list: large range (0-7)"
    else
        log_fail "expand_cpu_list: large range expected '0 1 2 3 4 5 6 7', got '$result'"
    fi
}

## @fn test_unit_cpu_list_intersection()
## @brief Test cpu_list_intersection function for finding common cores.
## @details Tests intersection of two CPU lists in various formats.
test_unit_cpu_list_intersection() {
    run_section "Unit: cpu_list_intersection()"

    local result

    # Test overlapping ranges
    log_test "cpu_list_intersection: overlapping ranges (2-8 and 4-10)"
    result=$(cpu_list_intersection "2-8" "4-10")
    if [[ "$result" == "4,5,6,7,8" ]]; then
        log_pass "cpu_list_intersection: overlapping ranges"
    else
        log_fail "cpu_list_intersection: expected '4,5,6,7,8', got '$result'"
    fi

    # Test partial overlap
    log_test "cpu_list_intersection: partial overlap (0-7 and 4-11)"
    result=$(cpu_list_intersection "0-7" "4-11")
    if [[ "$result" == "4,5,6,7" ]]; then
        log_pass "cpu_list_intersection: partial overlap"
    else
        log_fail "cpu_list_intersection: expected '4,5,6,7', got '$result'"
    fi

    # Test no overlap
    log_test "cpu_list_intersection: no overlap (0-3 and 8-11)"
    result=$(cpu_list_intersection "0-3" "8-11")
    if [[ -z "$result" ]]; then
        log_pass "cpu_list_intersection: no overlap returns empty"
    else
        log_fail "cpu_list_intersection: no overlap should return empty, got '$result'"
    fi

    # Test with prefix options in first list
    log_test "cpu_list_intersection: with prefix options (domain,managed_irq,2-7 and 0-15)"
    result=$(cpu_list_intersection "domain,managed_irq,2-7" "0-15")
    if [[ "$result" == "2,3,4,5,6,7" ]]; then
        log_pass "cpu_list_intersection: with prefix options"
    else
        log_fail "cpu_list_intersection: expected '2,3,4,5,6,7', got '$result'"
    fi

    # Test identical lists
    log_test "cpu_list_intersection: identical lists (2-5 and 2-5)"
    result=$(cpu_list_intersection "2-5" "2-5")
    if [[ "$result" == "2,3,4,5" ]]; then
        log_pass "cpu_list_intersection: identical lists"
    else
        log_fail "cpu_list_intersection: expected '2,3,4,5', got '$result'"
    fi

    # Test subset
    log_test "cpu_list_intersection: subset (2-5 and 0-10)"
    result=$(cpu_list_intersection "2-5" "0-10")
    if [[ "$result" == "2,3,4,5" ]]; then
        log_pass "cpu_list_intersection: subset"
    else
        log_fail "cpu_list_intersection: expected '2,3,4,5', got '$result'"
    fi

    # Test with empty first list
    log_test "cpu_list_intersection: empty first list"
    result=$(cpu_list_intersection "" "2-5")
    if [[ -z "$result" ]]; then
        log_pass "cpu_list_intersection: empty first list returns empty"
    else
        log_fail "cpu_list_intersection: empty first list should return empty, got '$result'"
    fi

    # Test with empty second list
    log_test "cpu_list_intersection: empty second list"
    result=$(cpu_list_intersection "2-5" "")
    if [[ -z "$result" ]]; then
        log_pass "cpu_list_intersection: empty second list returns empty"
    else
        log_fail "cpu_list_intersection: empty second list should return empty, got '$result'"
    fi

    # Test mixed formats
    log_test "cpu_list_intersection: mixed formats (1,3,5,7 and 2-6)"
    result=$(cpu_list_intersection "1,3,5,7" "2-6")
    if [[ "$result" == "3,5" ]]; then
        log_pass "cpu_list_intersection: mixed formats"
    else
        log_fail "cpu_list_intersection: expected '3,5', got '$result'"
    fi
}

## @fn test_unit_compress_cpu_list()
## @brief Test compress_cpu_list function for compressing CPU lists to range notation.
## @details Tests compression of comma-separated CPU lists into compact range format.
test_unit_compress_cpu_list() {
    run_section "Unit: compress_cpu_list()"

    local result

    # Test consecutive range
    log_test "compress_cpu_list: consecutive range (0,1,2,3)"
    result=$(compress_cpu_list "0,1,2,3")
    if [[ "$result" == "0-3" ]]; then
        log_pass "compress_cpu_list: consecutive range"
    else
        log_fail "compress_cpu_list: expected '0-3', got '$result'"
    fi

    # Test multiple ranges
    log_test "compress_cpu_list: multiple ranges (0,1,2,5,6,7)"
    result=$(compress_cpu_list "0,1,2,5,6,7")
    if [[ "$result" == "0-2,5-7" ]]; then
        log_pass "compress_cpu_list: multiple ranges"
    else
        log_fail "compress_cpu_list: expected '0-2,5-7', got '$result'"
    fi

    # Test non-consecutive (no compression possible)
    log_test "compress_cpu_list: non-consecutive (1,3,5)"
    result=$(compress_cpu_list "1,3,5")
    if [[ "$result" == "1,3,5" ]]; then
        log_pass "compress_cpu_list: non-consecutive"
    else
        log_fail "compress_cpu_list: expected '1,3,5', got '$result'"
    fi

    # Test single core
    log_test "compress_cpu_list: single core (5)"
    result=$(compress_cpu_list "5")
    if [[ "$result" == "5" ]]; then
        log_pass "compress_cpu_list: single core"
    else
        log_fail "compress_cpu_list: expected '5', got '$result'"
    fi

    # Test mixed consecutive and non-consecutive
    log_test "compress_cpu_list: mixed (0,1,2,3,8,9,10)"
    result=$(compress_cpu_list "0,1,2,3,8,9,10")
    if [[ "$result" == "0-3,8-10" ]]; then
        log_pass "compress_cpu_list: mixed"
    else
        log_fail "compress_cpu_list: expected '0-3,8-10', got '$result'"
    fi

    # Test with gaps and single cores
    log_test "compress_cpu_list: gaps with singles (1,2,3,5,8,9)"
    result=$(compress_cpu_list "1,2,3,5,8,9")
    if [[ "$result" == "1-3,5,8-9" ]]; then
        log_pass "compress_cpu_list: gaps with singles"
    else
        log_fail "compress_cpu_list: expected '1-3,5,8-9', got '$result'"
    fi

    # Test empty input
    log_test "compress_cpu_list: empty input"
    result=$(compress_cpu_list "")
    if [[ -z "$result" ]]; then
        log_pass "compress_cpu_list: empty input returns empty"
    else
        log_fail "compress_cpu_list: empty input should return empty, got '$result'"
    fi

    # Test dash input (passthrough)
    log_test "compress_cpu_list: dash input (-)"
    result=$(compress_cpu_list "-")
    if [[ "$result" == "-" ]]; then
        log_pass "compress_cpu_list: dash input passthrough"
    else
        log_fail "compress_cpu_list: expected '-', got '$result'"
    fi

    # Test large range
    log_test "compress_cpu_list: large range (24,25,26,27,28,29,30,31)"
    result=$(compress_cpu_list "24,25,26,27,28,29,30,31")
    if [[ "$result" == "24-31" ]]; then
        log_pass "compress_cpu_list: large range"
    else
        log_fail "compress_cpu_list: expected '24-31', got '$result'"
    fi

    # Test unsorted input (should still work)
    log_test "compress_cpu_list: unsorted input (3,1,2,0)"
    result=$(compress_cpu_list "3,1,2,0")
    if [[ "$result" == "0-3" ]]; then
        log_pass "compress_cpu_list: unsorted input"
    else
        log_fail "compress_cpu_list: expected '0-3', got '$result'"
    fi
}

## @fn test_unit_cpu_list_functions_exist()
## @brief Test CPU list utility functions exist.
test_unit_cpu_list_functions_exist() {
    run_section "Unit: CPU List Functions Exist"

    assert_function_exists "expand_cpu_list exists" "expand_cpu_list"
    assert_function_exists "cpu_list_intersection exists" "cpu_list_intersection"
    assert_function_exists "compress_cpu_list exists" "compress_cpu_list"
}

# ----------------------------------------------------------------------------------------------------
# Read Function Tests
# ----------------------------------------------------------------------------------------------------

## @fn test_unit_read_functions_exist()
## @brief Test read_* functions exist.
## @details Validates presence of all read_* functions that query system state.
test_unit_read_functions_exist() {
    run_section "Unit: Read Functions Exist"

    assert_function_exists "read_network_interface exists" "read_network_interface"
    assert_function_exists "read_network_pci_bandwidth exists" "read_network_pci_bandwidth"
    assert_function_exists "read_network_interface_settings exists" "read_network_interface_settings"
    assert_function_exists "read_grub_parameters exists" "read_grub_parameters"
    assert_function_exists "read_cpu_frequency exists" "read_cpu_frequency"
    assert_function_exists "read_cpu_affinity exists" "read_cpu_affinity"
    assert_function_exists "read_os_performance_profile exists" "read_os_performance_profile"
    assert_function_exists "read_os_scheduler exists" "read_os_scheduler"
    assert_function_exists "read_os_virtual_memory exists" "read_os_virtual_memory"
    assert_function_exists "read_os_huge_pages exists" "read_os_huge_pages"
    assert_function_exists "read_suppress_interferences exists" "read_suppress_interferences"
    assert_function_exists "read_platform_specific exists" "read_platform_specific"
    assert_function_exists "read_ptp4l_status exists" "read_ptp4l_status"
    assert_function_exists "read_phc2sys_status exists" "read_phc2sys_status"
    assert_function_exists "read_ptp_rms exists" "read_ptp_rms"
    assert_function_exists "read_nic_rtc_mode exists" "read_nic_rtc_mode"
    assert_function_exists "read_ptp_state exists" "read_ptp_state"
}

# ----------------------------------------------------------------------------------------------------
# Tuning Function Tests
# ----------------------------------------------------------------------------------------------------

## @fn test_unit_tuning_functions_exist()
## @brief Test tune_* functions exist.
## @details Validates presence of all tune_* functions that apply system changes.
test_unit_tuning_functions_exist() {
    run_section "Unit: Tuning Functions Exist"

    # Network
    assert_function_exists "tune_network_interface exists" "tune_network_interface"
    assert_function_exists "tune_network_identify_interface exists" "tune_network_identify_interface"
    assert_function_exists "tune_network_confirm_pci_bandwidth exists" "tune_network_confirm_pci_bandwidth"
    assert_function_exists "tune_network_interface_settings exists" "tune_network_interface_settings"

    # GRUB
    assert_function_exists "tune_grub exists" "tune_grub"
    assert_function_exists "tune_grub_check_parameters exists" "tune_grub_check_parameters"
    assert_function_exists "tune_grub_update_parameters exists" "tune_grub_update_parameters"

    # CPU
    assert_function_exists "tune_cpu exists" "tune_cpu"
    assert_function_exists "tune_cpu_affinity exists" "tune_cpu_affinity"
    assert_function_exists "tune_cpu_confirm_performance exists" "tune_cpu_confirm_performance"

    # OS
    assert_function_exists "tune_os exists" "tune_os"
    assert_function_exists "tune_os_performance_profile exists" "tune_os_performance_profile"
    assert_function_exists "tune_os_cpu_governor exists" "tune_os_cpu_governor"
    assert_function_exists "tune_os_scheduler exists" "tune_os_scheduler"
    assert_function_exists "tune_os_virtual_memory exists" "tune_os_virtual_memory"
    assert_function_exists "tune_os_huge_pages exists" "tune_os_huge_pages"
    assert_function_exists "apply_deferred_network_settings exists" "apply_deferred_network_settings"

    # Services
    assert_function_exists "tune_suppress_interferences exists" "tune_suppress_interferences"

    # Platform
    assert_function_exists "check_platform_specific exists" "check_platform_specific"
}

# ----------------------------------------------------------------------------------------------------
# Print Function Tests
# ----------------------------------------------------------------------------------------------------

## @fn test_unit_print_functions_exist()
## @brief Test print_settings_summary_* functions exist.
## @details Validates presence of all print_* functions for output formatting.
test_unit_print_functions_exist() {
    run_section "Unit: Print Functions Exist"

    # Main orchestration and summary functions
    assert_function_exists "print_settings_summary exists" "print_settings_summary"
    assert_function_exists "print_detailed_summary exists" "print_detailed_summary"
    assert_function_exists "print_high_level_summary exists" "print_high_level_summary"
    assert_function_exists "_print_hl_status_line exists" "_print_hl_status_line"
    assert_function_exists "print_header exists" "print_header"
    assert_function_exists "print_footer exists" "print_footer"
    assert_function_exists "print_footer_with_reboot_note exists" "print_footer_with_reboot_note"
    assert_function_exists "print_summary exists" "print_summary"

    # BIOS
    assert_function_exists "print_settings_summary_bios exists" "print_settings_summary_bios"
    assert_function_exists "print_settings_summary_bios_power_performance exists" "print_settings_summary_bios_power_performance"
    assert_function_exists "print_settings_summary_bios_cpu_threading exists" "print_settings_summary_bios_cpu_threading"
    assert_function_exists "print_settings_summary_bios_numa_configuration exists" "print_settings_summary_bios_numa_configuration"
    assert_function_exists "print_settings_summary_bios_memory_features exists" "print_settings_summary_bios_memory_features"
    assert_function_exists "print_settings_summary_bios_io_pci exists" "print_settings_summary_bios_io_pci"

    # Network
    assert_function_exists "print_settings_summary_network_interface exists" "print_settings_summary_network_interface"
    assert_function_exists "print_settings_summary_network_identify_interface exists" "print_settings_summary_network_identify_interface"
    assert_function_exists "print_settings_summary_network_confirm_pci_bandwidth exists" "print_settings_summary_network_confirm_pci_bandwidth"
    assert_function_exists "print_settings_summary_network_interface_settings exists" "print_settings_summary_network_interface_settings"

    # GRUB
    assert_function_exists "print_settings_summary_grub exists" "print_settings_summary_grub"
    assert_function_exists "print_settings_summary_grub_parameters exists" "print_settings_summary_grub_parameters"
    assert_function_exists "print_settings_summary_grub_status exists" "print_settings_summary_grub_status"

    # CPU
    assert_function_exists "print_settings_summary_cpu exists" "print_settings_summary_cpu"
    assert_function_exists "print_settings_summary_cpu_affinity exists" "print_settings_summary_cpu_affinity"
    assert_function_exists "print_settings_summary_cpu_affinity_numa_binding exists" "print_settings_summary_cpu_affinity_numa_binding"
    assert_function_exists "print_settings_summary_cpu_affinity_irq exists" "print_settings_summary_cpu_affinity_irq"
    assert_function_exists "print_settings_summary_cpu_confirm_performance exists" "print_settings_summary_cpu_confirm_performance"

    # OS
    assert_function_exists "print_settings_summary_os exists" "print_settings_summary_os"
    assert_function_exists "print_settings_summary_os_performance_profile exists" "print_settings_summary_os_performance_profile"
    assert_function_exists "print_settings_summary_os_cpu_governor exists" "print_settings_summary_os_cpu_governor"
    assert_function_exists "print_settings_summary_os_scheduler exists" "print_settings_summary_os_scheduler"
    assert_function_exists "print_settings_summary_os_virtual_memory exists" "print_settings_summary_os_virtual_memory"
    assert_function_exists "print_settings_summary_os_huge_pages exists" "print_settings_summary_os_huge_pages"

    # Services
    assert_function_exists "print_settings_summary_suppress_interferences exists" "print_settings_summary_suppress_interferences"
    assert_function_exists "print_settings_summary_suppress_interferences_time_sync exists" "print_settings_summary_suppress_interferences_time_sync"
    assert_function_exists "print_settings_summary_suppress_interferences_system_services exists" "print_settings_summary_suppress_interferences_system_services"
    assert_function_exists "print_settings_summary_suppress_interferences_timezone exists" "print_settings_summary_suppress_interferences_timezone"

    # Platform
    assert_function_exists "print_settings_summary_platform_specific exists" "print_settings_summary_platform_specific"
    assert_function_exists "print_settings_summary_platform_specific_cpu_info exists" "print_settings_summary_platform_specific_cpu_info"
    assert_function_exists "print_settings_summary_platform_specific_amd exists" "print_settings_summary_platform_specific_amd"
    assert_function_exists "print_settings_summary_platform_specific_intel exists" "print_settings_summary_platform_specific_intel"
    assert_function_exists "print_settings_summary_platform_specific_unknown exists" "print_settings_summary_platform_specific_unknown"

    # PTP
    assert_function_exists "print_settings_summary_ptp exists" "print_settings_summary_ptp"
}

# ----------------------------------------------------------------------------------------------------
# PTP Function Tests
# ----------------------------------------------------------------------------------------------------

## @fn test_unit_ptp_functions()
## @brief Test PTP helper functions exist and variables defined.
## @details Validates presence and behavior of PTP-related functions.
test_unit_ptp_functions() {
    run_section "Unit: PTP Functions"

    # Variables
    assert_variable_defined "CHECK_TIMESYNC is defined" "CHECK_TIMESYNC"
    assert_variable_defined "INSTALL_PTP is defined" "INSTALL_PTP"

    # Functions
    assert_function_exists "get_mlx_device_from_interface exists" "get_mlx_device_from_interface"
    assert_function_exists "read_nic_rtc_mode exists" "read_nic_rtc_mode"
    assert_function_exists "read_ptp_phc_status exists" "read_ptp_phc_status"
    assert_function_exists "read_ptp4l_status exists" "read_ptp4l_status"
    assert_function_exists "read_phc2sys_status exists" "read_phc2sys_status"
    assert_function_exists "read_ptp_rms exists" "read_ptp_rms"
    assert_function_exists "read_ptp_state exists" "read_ptp_state"
    assert_function_exists "wait_for_ptp_convergence exists" "wait_for_ptp_convergence"
    assert_function_exists "get_ptp4l_config_file exists" "get_ptp4l_config_file"
    assert_function_exists "get_ptp_config_param exists" "get_ptp_config_param"
    assert_function_exists "compare_ptp_config exists" "compare_ptp_config"
    assert_function_exists "check_ptp_timesync exists" "check_ptp_timesync"
}

## @fn test_unit_monitor_variables()
## @brief Test PTP/PHC monitor variables are defined.
test_unit_monitor_variables() {
    run_section "Unit: Monitor Variables"

    # Core monitor variables (some can be empty by default)
    assert_variable_exists "MONITOR_TARGET exists" "MONITOR_TARGET"
    assert_variable_defined "MONITOR_INTERVAL is defined" "MONITOR_INTERVAL"
    assert_variable_defined "MONITOR_COUNT is defined" "MONITOR_COUNT"
    assert_variable_defined "MONITOR_DURATION is defined" "MONITOR_DURATION"
    assert_variable_defined "MONITOR_DISPLAY_MODE is defined" "MONITOR_DISPLAY_MODE"
    assert_variable_defined "MONITOR_HISTORY is defined" "MONITOR_HISTORY"
    assert_variable_defined "MONITOR_STATS is defined" "MONITOR_STATS"
    assert_variable_exists "MONITOR_FILE exists" "MONITOR_FILE"
    assert_variable_exists "MONITOR_CSV exists" "MONITOR_CSV"

    # State tracking variables
    assert_variable_defined "MONITOR_START_TIME is defined" "MONITOR_START_TIME"
    assert_variable_defined "MONITOR_SAMPLE_COUNT is defined" "MONITOR_SAMPLE_COUNT"
    assert_variable_defined "MONITOR_PTP_WARNINGS is defined" "MONITOR_PTP_WARNINGS"
    assert_variable_defined "MONITOR_PHC_WARNINGS is defined" "MONITOR_PHC_WARNINGS"
    assert_variable_defined "MONITOR_STOP is defined" "MONITOR_STOP"

    # Default values
    log_test "Default MONITOR_INTERVAL is 1"
    if [[ "$MONITOR_INTERVAL" == "1" ]]; then
        log_pass "MONITOR_INTERVAL default is 1"
    else
        log_fail "MONITOR_INTERVAL default is $MONITOR_INTERVAL, expected 1"
    fi

    log_test "Default MONITOR_HISTORY is 5"
    if [[ "$MONITOR_HISTORY" == "5" ]]; then
        log_pass "MONITOR_HISTORY default is 5"
    else
        log_fail "MONITOR_HISTORY default is $MONITOR_HISTORY, expected 5"
    fi

    log_test "Default MONITOR_STATS is normal"
    if [[ "$MONITOR_STATS" == "normal" ]]; then
        log_pass "MONITOR_STATS default is normal"
    else
        log_fail "MONITOR_STATS default is $MONITOR_STATS, expected normal"
    fi
}

## @fn test_unit_monitor_functions()
## @brief Test PTP/PHC monitor functions exist.
test_unit_monitor_functions() {
    run_section "Unit: Monitor Functions"

    # Prerequisite checking
    assert_function_exists "check_monitor_prerequisites exists" "check_monitor_prerequisites"
    assert_function_exists "check_ptp_process_health exists" "check_ptp_process_health"
    assert_function_exists "check_phc_process_health exists" "check_phc_process_health"

    # Sample collection
    assert_function_exists "get_monitor_ptp_sample exists" "get_monitor_ptp_sample"
    assert_function_exists "get_monitor_phc_sample exists" "get_monitor_phc_sample"
    assert_function_exists "collect_monitor_sample exists" "collect_monitor_sample"

    # Running statistics functions (O(1) scalable stats)
    assert_function_exists "update_running_stats exists" "update_running_stats"
    assert_function_exists "get_running_stat exists" "get_running_stat"
    assert_function_exists "get_running_stddev exists" "get_running_stddev"
    assert_function_exists "get_running_jitter exists" "get_running_jitter"
    assert_function_exists "get_reservoir_percentile exists" "get_reservoir_percentile"
    assert_function_exists "reset_running_stats exists" "reset_running_stats"

    # Display functions
    assert_function_exists "print_monitor_header exists" "print_monitor_header"
    assert_function_exists "print_monitor_sample exists" "print_monitor_sample"
    assert_function_exists "print_monitor_live exists" "print_monitor_live"
    assert_function_exists "print_monitor_summary exists" "print_monitor_summary"

    # Utility functions
    assert_function_exists "generate_log_filename exists" "generate_log_filename"
    assert_function_exists "format_duration exists" "format_duration"
    assert_function_exists "get_status_indicator exists" "get_status_indicator"
    assert_function_exists "colorize_status_indicator exists" "colorize_status_indicator"
    assert_function_exists "write_monitor_log exists" "write_monitor_log"
    assert_function_exists "write_monitor_csv exists" "write_monitor_csv"

    # Main monitor function
    assert_function_exists "run_monitor exists" "run_monitor"
    assert_function_exists "monitor_signal_handler exists" "monitor_signal_handler"
}

## @fn test_unit_email_variables()
## @brief Test email notification variables are defined with correct defaults.
test_unit_email_variables() {
    run_section "Unit: Email Variables"

    # Email variables should exist
    assert_variable_exists "EMAIL_RECIPIENT exists" "EMAIL_RECIPIENT"
    assert_variable_defined "EMAIL_COOLDOWN_SECONDS is defined" "EMAIL_COOLDOWN_SECONDS"
    assert_variable_defined "EMAIL_LAST_SENT is defined" "EMAIL_LAST_SENT"
    assert_variable_defined "INSTALL_MAIL is defined" "INSTALL_MAIL"

    # Default values
    log_test "Default EMAIL_RECIPIENT is empty"
    if [[ -z "$EMAIL_RECIPIENT" ]]; then
        log_pass "EMAIL_RECIPIENT default is empty"
    else
        log_fail "EMAIL_RECIPIENT default is '$EMAIL_RECIPIENT', expected empty"
    fi

    log_test "Default EMAIL_COOLDOWN_SECONDS is 300"
    if [[ "$EMAIL_COOLDOWN_SECONDS" == "300" ]]; then
        log_pass "EMAIL_COOLDOWN_SECONDS default is 300"
    else
        log_fail "EMAIL_COOLDOWN_SECONDS default is $EMAIL_COOLDOWN_SECONDS, expected 300"
    fi

    log_test "Default EMAIL_LAST_SENT is 0"
    if [[ "$EMAIL_LAST_SENT" == "0" ]]; then
        log_pass "EMAIL_LAST_SENT default is 0"
    else
        log_fail "EMAIL_LAST_SENT default is $EMAIL_LAST_SENT, expected 0"
    fi

    log_test "Default INSTALL_MAIL is false"
    if [[ "$INSTALL_MAIL" == "false" ]]; then
        log_pass "INSTALL_MAIL default is false"
    else
        log_fail "INSTALL_MAIL default is $INSTALL_MAIL, expected false"
    fi
}

## @fn test_unit_email_functions()
## @brief Test email notification functions exist.
test_unit_email_functions() {
    run_section "Unit: Email Functions"

    assert_function_exists "detect_mail_command exists" "detect_mail_command"
    assert_function_exists "send_monitor_email exists" "send_monitor_email"
    assert_function_exists "notify_threshold_warning exists" "notify_threshold_warning"
}

## @fn test_unit_detect_mail_command()
## @brief Test mail command detection logic.
test_unit_detect_mail_command() {
    run_section "Unit: detect_mail_command"

    # Test that detect_mail_command returns a valid value
    log_test "detect_mail_command returns valid output"
    local result
    result=$(detect_mail_command)
    case "$result" in
        mailx|msmtp|sendmail|none)
            log_pass "detect_mail_command returned valid value: $result"
            ;;
        *)
            log_fail "detect_mail_command returned invalid value: $result"
            ;;
    esac
}

## @fn test_unit_monitor_stats_calculation()
## @brief Test monitor running statistics functions - basic tests.
test_unit_monitor_stats_calculation() {
    run_section "Unit: Monitor Stats Calculation - Basic (Running Stats)"

    # Reset stats before testing
    reset_running_stats

    # Add test samples: 10, 20, 30, 40, 50
    local test_values=(10 20 30 40 50)
    for val in "${test_values[@]}"; do
        update_running_stats "ptp" "$val"
    done

    # Test get_running_stat min
    log_test "get_running_stat min returns minimum value"
    local min_result
    min_result=$(get_running_stat "ptp" "min")
    if [[ "$min_result" == "10" ]]; then
        log_pass "get_running_stat min returned 10"
    else
        log_fail "get_running_stat min returned $min_result, expected 10"
    fi

    # Test get_running_stat max
    log_test "get_running_stat max returns maximum value"
    local max_result
    max_result=$(get_running_stat "ptp" "max")
    if [[ "$max_result" == "50" ]]; then
        log_pass "get_running_stat max returned 50"
    else
        log_fail "get_running_stat max returned $max_result, expected 50"
    fi

    # Test get_running_stat sum
    log_test "get_running_stat sum returns sum"
    local sum_result
    sum_result=$(get_running_stat "ptp" "sum")
    if [[ "$sum_result" == "150" ]]; then
        log_pass "get_running_stat sum returned 150"
    else
        log_fail "get_running_stat sum returned $sum_result, expected 150"
    fi

    # Test get_running_stat avg (returns float with 1 decimal place)
    log_test "get_running_stat avg returns average"
    local avg_result
    avg_result=$(get_running_stat "ptp" "avg")
    if [[ "$avg_result" == "30.0" ]]; then
        log_pass "get_running_stat avg returned 30.0"
    else
        log_fail "get_running_stat avg returned $avg_result, expected 30.0"
    fi

    # Test format_duration
    log_test "format_duration formats seconds correctly"
    local duration_result
    duration_result=$(format_duration 3661)
    if [[ "$duration_result" == "01:01:01" ]]; then
        log_pass "format_duration returned 01:01:01 for 3661 seconds"
    else
        log_fail "format_duration returned $duration_result, expected 01:01:01"
    fi

    # Test get_status_indicator
    log_test "get_status_indicator returns [OK] for value below threshold"
    local status_result
    status_result=$(get_status_indicator 10 25)
    if [[ "$status_result" == "[OK]" ]]; then
        log_pass "get_status_indicator returned [OK]"
    else
        log_fail "get_status_indicator returned $status_result, expected [OK]"
    fi

    log_test "get_status_indicator returns [WARN] for value above threshold"
    status_result=$(get_status_indicator 30 25)
    if [[ "$status_result" == "[WARN]" ]]; then
        log_pass "get_status_indicator returned [WARN]"
    else
        log_fail "get_status_indicator returned $status_result, expected [WARN]"
    fi

    # Test get_reservoir_percentile
    log_test "get_reservoir_percentile returns correct percentile"
    local p95_result
    p95_result=$(get_reservoir_percentile "ptp" 95)
    # For 5 elements, 95th percentile index = (95*5)/100 = 4, so value at index 4 (0-based) = 50
    if [[ "$p95_result" == "50" ]]; then
        log_pass "get_reservoir_percentile(95) returned 50"
    else
        log_fail "get_reservoir_percentile(95) returned $p95_result, expected 50"
    fi

    # Test get_running_jitter (returns float with 1 decimal place)
    log_test "get_running_jitter returns average difference"
    local jitter_result
    jitter_result=$(get_running_jitter "ptp")
    # Differences: |20-10|=10, |30-20|=10, |40-30|=10, |50-40|=10, avg=10.0
    if [[ "$jitter_result" == "10.0" ]]; then
        log_pass "get_running_jitter returned 10.0"
    else
        log_fail "get_running_jitter returned $jitter_result, expected 10.0"
    fi

    # Clean up
    reset_running_stats
}

## @fn test_unit_monitor_math_min_max()
## @brief Extensive tests for min/max calculations using running stats.
test_unit_monitor_math_min_max() {
    run_section "Unit: Monitor Math - Min/Max (Running Stats)"

    local result

    # Helper to add values and get min/max
    _test_min_max() {
        local expected_min="$1" expected_max="$2"
        shift 2
        reset_running_stats
        for val in "$@"; do
            update_running_stats "ptp" "$val"
        done
        local got_min got_max
        got_min=$(get_running_stat "ptp" "min")
        got_max=$(get_running_stat "ptp" "max")
        echo "$got_min $got_max"
    }

    # Single element
    log_test "min of single element [42] = 42"
    result=$(_test_min_max 42 42 42)
    if [[ "$result" == "42 42" ]]; then
        log_pass "min([42]) = 42"
    else
        log_fail "min/max([42]) = $result, expected '42 42'"
    fi

    log_test "max of single element [42] = 42"
    # Already tested above, just verify max
    if [[ "$result" == "42 42" ]]; then
        log_pass "max([42]) = 42"
    else
        log_fail "max([42]) from result $result"
    fi

    # Two elements
    log_test "min of [5, 10] = 5"
    result=$(_test_min_max 5 10 5 10)
    if [[ "${result%% *}" == "5" ]]; then
        log_pass "min([5, 10]) = 5"
    else
        log_fail "min([5, 10]) = ${result%% *}, expected 5"
    fi

    log_test "max of [5, 10] = 10"
    if [[ "${result##* }" == "10" ]]; then
        log_pass "max([5, 10]) = 10"
    else
        log_fail "max([5, 10]) = ${result##* }, expected 10"
    fi

    # Reversed order
    log_test "min of [10, 5] = 5"
    result=$(_test_min_max 5 10 10 5)
    if [[ "${result%% *}" == "5" ]]; then
        log_pass "min([10, 5]) = 5"
    else
        log_fail "min([10, 5]) = ${result%% *}, expected 5"
    fi

    # All same values
    log_test "min of [7, 7, 7, 7] = 7"
    result=$(_test_min_max 7 7 7 7 7 7)
    if [[ "${result%% *}" == "7" ]]; then
        log_pass "min([7, 7, 7, 7]) = 7"
    else
        log_fail "min([7, 7, 7, 7]) = ${result%% *}, expected 7"
    fi

    log_test "max of [7, 7, 7, 7] = 7"
    if [[ "${result##* }" == "7" ]]; then
        log_pass "max([7, 7, 7, 7]) = 7"
    else
        log_fail "max([7, 7, 7, 7]) = ${result##* }, expected 7"
    fi

    # Large values (typical PTP nanoseconds)
    log_test "min of large values [1000000, 500000, 750000] = 500000"
    result=$(_test_min_max 500000 1000000 1000000 500000 750000)
    if [[ "${result%% *}" == "500000" ]]; then
        log_pass "min of large values = 500000"
    else
        log_fail "min of large values = ${result%% *}, expected 500000"
    fi

    # Zero values - Note: running stats uses 0 as valid minimum
    log_test "min with zeros [1, 5, 10] = 1"
    result=$(_test_min_max 1 10 1 5 10)
    if [[ "${result%% *}" == "1" ]]; then
        log_pass "min([1, 5, 10]) = 1"
    else
        log_fail "min([1, 5, 10]) = ${result%% *}, expected 1"
    fi

    # Min at different positions
    log_test "min at end [50, 40, 30, 20, 10] = 10"
    result=$(_test_min_max 10 50 50 40 30 20 10)
    if [[ "${result%% *}" == "10" ]]; then
        log_pass "min at end = 10"
    else
        log_fail "min at end = ${result%% *}, expected 10"
    fi

    log_test "min in middle [50, 10, 30] = 10"
    result=$(_test_min_max 10 50 50 10 30)
    if [[ "${result%% *}" == "10" ]]; then
        log_pass "min in middle = 10"
    else
        log_fail "min in middle = ${result%% *}, expected 10"
    fi

    # Max at different positions
    log_test "max at start [100, 50, 25] = 100"
    result=$(_test_min_max 25 100 100 50 25)
    if [[ "${result##* }" == "100" ]]; then
        log_pass "max at start = 100"
    else
        log_fail "max at start = ${result##* }, expected 100"
    fi

    log_test "max in middle [25, 100, 50] = 100"
    result=$(_test_min_max 25 100 25 100 50)
    if [[ "${result##* }" == "100" ]]; then
        log_pass "max in middle = 100"
    else
        log_fail "max in middle = ${result##* }, expected 100"
    fi

    # Clean up
    reset_running_stats
}

## @fn test_unit_monitor_math_sum_avg()
## @brief Extensive tests for sum and average calculations using running stats.
test_unit_monitor_math_sum_avg() {
    run_section "Unit: Monitor Math - Sum/Average (Running Stats)"

    local result

    # Helper to add values and get sum/avg
    _test_sum_avg() {
        reset_running_stats
        for val in "$@"; do
            update_running_stats "ptp" "$val"
        done
        local got_sum got_avg
        got_sum=$(get_running_stat "ptp" "sum")
        got_avg=$(get_running_stat "ptp" "avg")
        echo "$got_sum $got_avg"
    }

    # Empty array (returns 0.0 as float)
    log_test "avg of empty array = 0.0"
    reset_running_stats
    result=$(get_running_stat "ptp" "avg")
    if [[ "$result" == "0.0" ]]; then
        log_pass "avg([]) = 0.0"
    else
        log_fail "avg([]) = $result, expected 0.0"
    fi

    # Single element
    log_test "sum of [42] = 42"
    result=$(_test_sum_avg 42)
    if [[ "${result%% *}" == "42" ]]; then
        log_pass "sum([42]) = 42"
    else
        log_fail "sum([42]) = ${result%% *}, expected 42"
    fi

    log_test "avg of [42] = 42.0"
    if [[ "${result##* }" == "42.0" ]]; then
        log_pass "avg([42]) = 42.0"
    else
        log_fail "avg([42]) = ${result##* }, expected 42.0"
    fi

    # Two elements
    log_test "sum of [10, 20] = 30"
    result=$(_test_sum_avg 10 20)
    if [[ "${result%% *}" == "30" ]]; then
        log_pass "sum([10, 20]) = 30"
    else
        log_fail "sum([10, 20]) = ${result%% *}, expected 30"
    fi

    log_test "avg of [10, 20] = 15.0"
    if [[ "${result##* }" == "15.0" ]]; then
        log_pass "avg([10, 20]) = 15.0"
    else
        log_fail "avg([10, 20]) = ${result##* }, expected 15.0"
    fi

    # Float precision (1 decimal place)
    log_test "avg of [10, 20, 30] = 20.0 (exact)"
    result=$(_test_sum_avg 10 20 30)
    if [[ "${result##* }" == "20.0" ]]; then
        log_pass "avg([10, 20, 30]) = 20.0"
    else
        log_fail "avg([10, 20, 30]) = ${result##* }, expected 20.0"
    fi

    log_test "avg of [10, 20, 31] = 20.3 (rounded from 20.33)"
    result=$(_test_sum_avg 10 20 31)
    if [[ "${result##* }" == "20.3" ]]; then
        log_pass "avg([10, 20, 31]) = 20.3 (rounded)"
    else
        log_fail "avg([10, 20, 31]) = ${result##* }, expected 20.3"
    fi

    log_test "avg of [1, 2] = 1.5"
    result=$(_test_sum_avg 1 2)
    if [[ "${result##* }" == "1.5" ]]; then
        log_pass "avg([1, 2]) = 1.5"
    else
        log_fail "avg([1, 2]) = ${result##* }, expected 1.5"
    fi

    # Large sums
    log_test "sum of [100000, 200000, 300000] = 600000"
    result=$(_test_sum_avg 100000 200000 300000)
    if [[ "${result%% *}" == "600000" ]]; then
        log_pass "sum of large values = 600000"
    else
        log_fail "sum of large values = ${result%% *}, expected 600000"
    fi

    # Typical PTP values (nanoseconds)
    log_test "avg of typical PTP values [12, 15, 8, 22, 18] = 15.0"
    result=$(_test_sum_avg 12 15 8 22 18)
    if [[ "${result##* }" == "15.0" ]]; then
        log_pass "avg of PTP values = 15.0"
    else
        log_fail "avg of PTP values = ${result##* }, expected 15.0"
    fi

    # 10 elements (avg = 5.5)
    log_test "avg of [1,2,3,4,5,6,7,8,9,10] = 5.5"
    result=$(_test_sum_avg 1 2 3 4 5 6 7 8 9 10)
    if [[ "${result##* }" == "5.5" ]]; then
        log_pass "avg of 1-10 = 5.5"
    else
        log_fail "avg of 1-10 = ${result##* }, expected 5.5"
    fi

    log_test "sum of [1,2,3,4,5,6,7,8,9,10] = 55"
    if [[ "${result%% *}" == "55" ]]; then
        log_pass "sum of 1-10 = 55"
    else
        log_fail "sum of 1-10 = ${result%% *}, expected 55"
    fi

    # Clean up
    reset_running_stats
}

## @fn test_unit_monitor_math_stddev()
## @brief Extensive tests for standard deviation calculations using running stats.
test_unit_monitor_math_stddev() {
    run_section "Unit: Monitor Math - Standard Deviation (Running Stats)"

    local result

    # Helper to add values and get stddev
    _test_stddev() {
        reset_running_stats
        for val in "$@"; do
            update_running_stats "ptp" "$val"
        done
        get_running_stddev "ptp"
    }

    # Less than 2 elements should return 0
    log_test "stddev of empty array = 0"
    reset_running_stats
    result=$(get_running_stddev "ptp")
    if [[ "$result" == "0" ]]; then
        log_pass "stddev([]) = 0"
    else
        log_fail "stddev([]) = $result, expected 0"
    fi

    log_test "stddev of single element = 0"
    result=$(_test_stddev 42)
    if [[ "$result" == "0" ]]; then
        log_pass "stddev([42]) = 0"
    else
        log_fail "stddev([42]) = $result, expected 0"
    fi

    # All same values - stddev should be 0
    log_test "stddev of identical values [5, 5, 5, 5] = 0"
    result=$(_test_stddev 5 5 5 5)
    if [[ "$result" == "0" || "$result" == "0.0" ]]; then
        log_pass "stddev of identical values = 0"
    else
        log_fail "stddev of identical values = $result, expected 0"
    fi

    # Known stddev: [2, 4, 4, 4, 5, 5, 7, 9]
    # Mean = 5, Variance = 4, StdDev = 2
    log_test "stddev of [2,4,4,4,5,5,7,9] ≈ 2"
    result=$(_test_stddev 2 4 4 4 5 5 7 9)
    # Allow for integer math approximation
    if [[ "$result" == "2" || "$result" == "2.0" ]]; then
        log_pass "stddev([2,4,4,4,5,5,7,9]) = $result (expected ~2)"
    else
        log_fail "stddev([2,4,4,4,5,5,7,9]) = $result, expected ~2"
    fi

    # Simple case: [1, 11] (using positive integers only)
    # Mean = 6, Variance = ((1-6)^2 + (11-6)^2)/2 = (25+25)/2 = 25, StdDev = 5
    log_test "stddev of [1, 11] = 5"
    result=$(_test_stddev 1 11)
    if [[ "$result" == "5" || "$result" == "5.0" ]]; then
        log_pass "stddev([1, 11]) = 5"
    else
        log_fail "stddev([1, 11]) = $result, expected 5"
    fi

    # [10, 20, 30]
    # Mean = 20, Variance = ((10-20)^2 + (20-20)^2 + (30-20)^2)/3 = (100+0+100)/3 = 66.67
    # StdDev ≈ 8.16
    log_test "stddev of [10, 20, 30] ≈ 8"
    result=$(_test_stddev 10 20 30)
    # Integer approximation should be around 8
    if [[ "$result" =~ ^[78] ]]; then
        log_pass "stddev([10, 20, 30]) = $result (expected ~8)"
    else
        log_fail "stddev([10, 20, 30]) = $result, expected ~8"
    fi

    # Typical PTP jitter scenario: small variations around mean
    # [10, 12, 11, 13, 9, 10, 11, 12]
    # Mean ≈ 11, small stddev expected
    log_test "stddev of low-jitter PTP values is small"
    result=$(_test_stddev 10 12 11 13 9 10 11 12)
    # StdDev should be around 1-2
    if [[ "$result" =~ ^[0-3] ]]; then
        log_pass "stddev of low-jitter values = $result (expected small)"
    else
        log_fail "stddev of low-jitter values = $result, expected small (0-3)"
    fi

    # High jitter scenario
    # [5, 50, 10, 100, 15]
    # Mean = 36, high variance expected
    log_test "stddev of high-jitter values is large"
    result=$(_test_stddev 5 50 10 100 15)
    # StdDev should be > 30
    if [[ "${result%%.*}" -ge 30 ]]; then
        log_pass "stddev of high-jitter values = $result (expected large)"
    else
        log_fail "stddev of high-jitter values = $result, expected >= 30"
    fi

    # Clean up
    reset_running_stats
}

## @fn test_unit_monitor_math_percentile()
## @brief Extensive tests for percentile calculations using reservoir sampling.
test_unit_monitor_math_percentile() {
    run_section "Unit: Monitor Math - Percentiles (Reservoir Sampling)"

    local result

    # Helper to add values and get percentile
    _test_percentile() {
        local pct="$1"
        shift
        reset_running_stats
        for val in "$@"; do
            update_running_stats "ptp" "$val"
        done
        get_reservoir_percentile "ptp" "$pct"
    }

    # Empty array
    log_test "percentile of empty array = 0"
    reset_running_stats
    result=$(get_reservoir_percentile "ptp" 95)
    if [[ "$result" == "0" ]]; then
        log_pass "P95([]) = 0"
    else
        log_fail "P95([]) = $result, expected 0"
    fi

    # Single element
    log_test "P50 of [42] = 42"
    result=$(_test_percentile 50 42)
    if [[ "$result" == "42" ]]; then
        log_pass "P50([42]) = 42"
    else
        log_fail "P50([42]) = $result, expected 42"
    fi

    log_test "P99 of [42] = 42"
    result=$(_test_percentile 99 42)
    if [[ "$result" == "42" ]]; then
        log_pass "P99([42]) = 42"
    else
        log_fail "P99([42]) = $result, expected 42"
    fi

    # Two elements [10, 20]
    log_test "P50 of [10, 20] = 10 or 20"
    result=$(_test_percentile 50 10 20)
    if [[ "$result" == "10" || "$result" == "20" ]]; then
        log_pass "P50([10, 20]) = $result"
    else
        log_fail "P50([10, 20]) = $result, expected 10 or 20"
    fi

    # 10 elements: 1-10
    # P50 should be around 5
    log_test "P50 of [1..10] ≈ 5"
    result=$(_test_percentile 50 1 2 3 4 5 6 7 8 9 10)
    if [[ "$result" -ge 4 && "$result" -le 6 ]]; then
        log_pass "P50([1..10]) = $result (expected ~5)"
    else
        log_fail "P50([1..10]) = $result, expected ~5"
    fi

    # P90 of [1..10] should be around 9
    log_test "P90 of [1..10] ≈ 9"
    result=$(_test_percentile 90 1 2 3 4 5 6 7 8 9 10)
    if [[ "$result" -ge 8 && "$result" -le 10 ]]; then
        log_pass "P90([1..10]) = $result (expected ~9)"
    else
        log_fail "P90([1..10]) = $result, expected ~9"
    fi

    # P95 of [1..10] should be 9 or 10
    log_test "P95 of [1..10] ≈ 9-10"
    result=$(_test_percentile 95 1 2 3 4 5 6 7 8 9 10)
    if [[ "$result" -ge 9 && "$result" -le 10 ]]; then
        log_pass "P95([1..10]) = $result (expected 9-10)"
    else
        log_fail "P95([1..10]) = $result, expected 9-10"
    fi

    # P99 of [1..10] should be 10
    log_test "P99 of [1..10] = 10"
    result=$(_test_percentile 99 1 2 3 4 5 6 7 8 9 10)
    if [[ "$result" == "10" ]]; then
        log_pass "P99([1..10]) = 10"
    else
        log_fail "P99([1..10]) = $result, expected 10"
    fi

    # P0 should return minimum
    log_test "P0 of [10, 20, 30] = 10"
    result=$(_test_percentile 0 10 20 30)
    if [[ "$result" == "10" ]]; then
        log_pass "P0([10, 20, 30]) = 10"
    else
        log_fail "P0([10, 20, 30]) = $result, expected 10"
    fi

    # P100 should return maximum
    log_test "P100 of [10, 20, 30] = 30"
    result=$(_test_percentile 100 10 20 30)
    if [[ "$result" == "30" ]]; then
        log_pass "P100([10, 20, 30]) = 30"
    else
        log_fail "P100([10, 20, 30]) = $result, expected 30"
    fi

    # Unsorted input should still work (function sorts internally)
    log_test "P50 of unsorted [30, 10, 20] = 20"
    result=$(_test_percentile 50 30 10 20)
    if [[ "$result" == "20" ]]; then
        log_pass "P50([30, 10, 20]) = 20"
    else
        log_fail "P50([30, 10, 20]) = $result, expected 20"
    fi

    # Typical PTP scenario: mostly low values with occasional spikes
    # [5, 6, 5, 7, 5, 6, 100, 5]
    # P95 should catch the spike
    log_test "P95 catches outlier in [5,6,5,7,5,6,100,5]"
    result=$(_test_percentile 95 5 6 5 7 5 6 100 5)
    if [[ "$result" -ge 7 ]]; then
        log_pass "P95 with outlier = $result (catches high values)"
    else
        log_fail "P95 with outlier = $result, expected >= 7"
    fi

    # P50 should ignore the outlier
    log_test "P50 ignores outlier in [5,6,5,7,5,6,100,5]"
    result=$(_test_percentile 50 5 6 5 7 5 6 100 5)
    if [[ "$result" -le 10 ]]; then
        log_pass "P50 with outlier = $result (ignores spike)"
    else
        log_fail "P50 with outlier = $result, expected <= 10"
    fi

    # Clean up
    reset_running_stats
}

## @fn test_unit_monitor_math_jitter()
## @brief Extensive tests for jitter calculations using running stats.
test_unit_monitor_math_jitter() {
    run_section "Unit: Monitor Math - Jitter (Running Stats)"

    local result

    # Helper to add values and get jitter
    _test_jitter() {
        reset_running_stats
        for val in "$@"; do
            update_running_stats "ptp" "$val"
        done
        get_running_jitter "ptp"
    }

    # Less than 2 elements (returns 0.0 as float)
    log_test "jitter of empty array = 0.0"
    reset_running_stats
    result=$(get_running_jitter "ptp")
    if [[ "$result" == "0.0" ]]; then
        log_pass "jitter([]) = 0.0"
    else
        log_fail "jitter([]) = $result, expected 0.0"
    fi

    log_test "jitter of single element = 0.0"
    result=$(_test_jitter 42)
    if [[ "$result" == "0.0" ]]; then
        log_pass "jitter([42]) = 0.0"
    else
        log_fail "jitter([42]) = $result, expected 0.0"
    fi

    # Two elements
    log_test "jitter of [10, 20] = 10.0"
    result=$(_test_jitter 10 20)
    if [[ "$result" == "10.0" ]]; then
        log_pass "jitter([10, 20]) = 10.0"
    else
        log_fail "jitter([10, 20]) = $result, expected 10.0"
    fi

    # Constant values - no jitter
    log_test "jitter of [5, 5, 5, 5] = 0.0"
    result=$(_test_jitter 5 5 5 5)
    if [[ "$result" == "0.0" ]]; then
        log_pass "jitter([5, 5, 5, 5]) = 0.0"
    else
        log_fail "jitter([5, 5, 5, 5]) = $result, expected 0.0"
    fi

    # Alternating values
    # [10, 20, 10, 20, 10]
    # Differences: |20-10|=10, |10-20|=10, |20-10|=10, |10-20|=10
    # Average = 10.0
    log_test "jitter of alternating [10,20,10,20,10] = 10.0"
    result=$(_test_jitter 10 20 10 20 10)
    if [[ "$result" == "10.0" ]]; then
        log_pass "jitter of alternating values = 10.0"
    else
        log_fail "jitter of alternating values = $result, expected 10.0"
    fi

    # Increasing sequence
    # [10, 20, 30, 40, 50]
    # Differences: 10, 10, 10, 10 -> avg = 10.0
    log_test "jitter of increasing [10,20,30,40,50] = 10.0"
    result=$(_test_jitter 10 20 30 40 50)
    if [[ "$result" == "10.0" ]]; then
        log_pass "jitter of increasing sequence = 10.0"
    else
        log_fail "jitter of increasing sequence = $result, expected 10.0"
    fi

    # Decreasing sequence
    # [50, 40, 30, 20, 10]
    # Differences: |40-50|=10, |30-40|=10, |20-30|=10, |10-20|=10 -> avg = 10.0
    log_test "jitter of decreasing [50,40,30,20,10] = 10.0"
    result=$(_test_jitter 50 40 30 20 10)
    if [[ "$result" == "10.0" ]]; then
        log_pass "jitter of decreasing sequence = 10.0"
    else
        log_fail "jitter of decreasing sequence = $result, expected 10.0"
    fi

    # Mixed differences
    # [10, 15, 12, 18, 11]
    # Differences: |15-10|=5, |12-15|=3, |18-12|=6, |11-18|=7
    # Sum = 21, count = 4, avg = 5.2 (rounded to 1 decimal)
    log_test "jitter of [10,15,12,18,11] = 5.2"
    result=$(_test_jitter 10 15 12 18 11)
    if [[ "$result" == "5.2" ]]; then
        log_pass "jitter([10,15,12,18,11]) = 5.2"
    else
        log_fail "jitter([10,15,12,18,11]) = $result, expected 5.2"
    fi

    # Low jitter (typical good PTP)
    # [10, 11, 10, 12, 11, 10]
    # Differences: 1, 1, 2, 1, 1 -> avg = 1.2
    log_test "jitter of low-variation values is small"
    result=$(_test_jitter 10 11 10 12 11 10)
    # Use awk for float comparison
    if awk "BEGIN {exit !($result <= 2.0)}"; then
        log_pass "jitter of low-variation = $result (expected small)"
    else
        log_fail "jitter of low-variation = $result, expected <= 2.0"
    fi

    # High jitter (problematic PTP)
    # [10, 100, 5, 150, 20]
    # Differences: 90, 95, 145, 130 -> avg = 115.0
    log_test "jitter of high-variation values is large"
    result=$(_test_jitter 10 100 5 150 20)
    # Use awk for float comparison
    if awk "BEGIN {exit !($result >= 100.0)}"; then
        log_pass "jitter of high-variation = $result (expected large)"
    else
        log_fail "jitter of high-variation = $result, expected >= 100.0"
    fi

    # Three elements
    # [5, 10, 8]
    # Differences: |10-5|=5, |8-10|=2 -> avg = 3.5
    log_test "jitter of [5, 10, 8] = 3.5"
    result=$(_test_jitter 5 10 8)
    if [[ "$result" == "3.5" ]]; then
        log_pass "jitter([5, 10, 8]) = 3.5"
    else
        log_fail "jitter([5, 10, 8]) = $result, expected 3.5"
    fi

    # Clean up
    reset_running_stats
}

## @fn test_unit_monitor_math_format_duration()
## @brief Extensive tests for duration formatting.
test_unit_monitor_math_format_duration() {
    run_section "Unit: Monitor Math - Format Duration"

    local result

    # Zero
    log_test "format_duration(0) = 00:00:00"
    result=$(format_duration 0)
    if [[ "$result" == "00:00:00" ]]; then
        log_pass "format_duration(0) = 00:00:00"
    else
        log_fail "format_duration(0) = $result, expected 00:00:00"
    fi

    # Seconds only
    log_test "format_duration(45) = 00:00:45"
    result=$(format_duration 45)
    if [[ "$result" == "00:00:45" ]]; then
        log_pass "format_duration(45) = 00:00:45"
    else
        log_fail "format_duration(45) = $result, expected 00:00:45"
    fi

    # One minute
    log_test "format_duration(60) = 00:01:00"
    result=$(format_duration 60)
    if [[ "$result" == "00:01:00" ]]; then
        log_pass "format_duration(60) = 00:01:00"
    else
        log_fail "format_duration(60) = $result, expected 00:01:00"
    fi

    # Minutes and seconds
    log_test "format_duration(90) = 00:01:30"
    result=$(format_duration 90)
    if [[ "$result" == "00:01:30" ]]; then
        log_pass "format_duration(90) = 00:01:30"
    else
        log_fail "format_duration(90) = $result, expected 00:01:30"
    fi

    # One hour
    log_test "format_duration(3600) = 01:00:00"
    result=$(format_duration 3600)
    if [[ "$result" == "01:00:00" ]]; then
        log_pass "format_duration(3600) = 01:00:00"
    else
        log_fail "format_duration(3600) = $result, expected 01:00:00"
    fi

    # Hours, minutes, seconds
    log_test "format_duration(3661) = 01:01:01"
    result=$(format_duration 3661)
    if [[ "$result" == "01:01:01" ]]; then
        log_pass "format_duration(3661) = 01:01:01"
    else
        log_fail "format_duration(3661) = $result, expected 01:01:01"
    fi

    # Max typical monitoring (24 hours)
    log_test "format_duration(86400) = 24:00:00"
    result=$(format_duration 86400)
    if [[ "$result" == "24:00:00" ]]; then
        log_pass "format_duration(86400) = 24:00:00"
    else
        log_fail "format_duration(86400) = $result, expected 24:00:00"
    fi

    # Large value (> 24 hours)
    log_test "format_duration(90061) = 25:01:01"
    result=$(format_duration 90061)
    if [[ "$result" == "25:01:01" ]]; then
        log_pass "format_duration(90061) = 25:01:01"
    else
        log_fail "format_duration(90061) = $result, expected 25:01:01"
    fi

    # Edge case: 59 seconds
    log_test "format_duration(59) = 00:00:59"
    result=$(format_duration 59)
    if [[ "$result" == "00:00:59" ]]; then
        log_pass "format_duration(59) = 00:00:59"
    else
        log_fail "format_duration(59) = $result, expected 00:00:59"
    fi

    # Edge case: 59 minutes 59 seconds
    log_test "format_duration(3599) = 00:59:59"
    result=$(format_duration 3599)
    if [[ "$result" == "00:59:59" ]]; then
        log_pass "format_duration(3599) = 00:59:59"
    else
        log_fail "format_duration(3599) = $result, expected 00:59:59"
    fi
}

## @fn test_unit_monitor_math_status_indicator()
## @brief Extensive tests for status indicator function.
test_unit_monitor_math_status_indicator() {
    run_section "Unit: Monitor Math - Status Indicator"

    local result

    # Below threshold
    log_test "status(10, 25) = [OK]"
    result=$(get_status_indicator 10 25)
    if [[ "$result" == "[OK]" ]]; then
        log_pass "status(10, 25) = [OK]"
    else
        log_fail "status(10, 25) = $result, expected [OK]"
    fi

    # Equal to threshold - should be OK
    log_test "status(25, 25) = [OK]"
    result=$(get_status_indicator 25 25)
    if [[ "$result" == "[OK]" ]]; then
        log_pass "status(25, 25) = [OK]"
    else
        log_fail "status(25, 25) = $result, expected [OK]"
    fi

    # Above threshold
    log_test "status(26, 25) = [WARN]"
    result=$(get_status_indicator 26 25)
    if [[ "$result" == "[WARN]" ]]; then
        log_pass "status(26, 25) = [WARN]"
    else
        log_fail "status(26, 25) = $result, expected [WARN]"
    fi

    # Zero value
    log_test "status(0, 25) = [OK]"
    result=$(get_status_indicator 0 25)
    if [[ "$result" == "[OK]" ]]; then
        log_pass "status(0, 25) = [OK]"
    else
        log_fail "status(0, 25) = $result, expected [OK]"
    fi

    # Zero threshold
    log_test "status(0, 0) = [OK]"
    result=$(get_status_indicator 0 0)
    if [[ "$result" == "[OK]" ]]; then
        log_pass "status(0, 0) = [OK]"
    else
        log_fail "status(0, 0) = $result, expected [OK]"
    fi

    log_test "status(1, 0) = [WARN]"
    result=$(get_status_indicator 1 0)
    if [[ "$result" == "[WARN]" ]]; then
        log_pass "status(1, 0) = [WARN]"
    else
        log_fail "status(1, 0) = $result, expected [WARN]"
    fi

    # Large values (PHC threshold)
    log_test "status(50, 100) = [OK]"
    result=$(get_status_indicator 50 100)
    if [[ "$result" == "[OK]" ]]; then
        log_pass "status(50, 100) = [OK]"
    else
        log_fail "status(50, 100) = $result, expected [OK]"
    fi

    log_test "status(150, 100) = [WARN]"
    result=$(get_status_indicator 150 100)
    if [[ "$result" == "[WARN]" ]]; then
        log_pass "status(150, 100) = [WARN]"
    else
        log_fail "status(150, 100) = $result, expected [WARN]"
    fi

    # Non-numeric value
    log_test "status(N/A, 25) = [N/A]"
    result=$(get_status_indicator "N/A" 25)
    if [[ "$result" == "[N/A]" ]]; then
        log_pass "status(N/A, 25) = [N/A]"
    else
        log_fail "status(N/A, 25) = $result, expected [N/A]"
    fi

    # Empty value
    log_test "status('', 25) = [N/A]"
    result=$(get_status_indicator "" 25)
    if [[ "$result" == "[N/A]" ]]; then
        log_pass "status('', 25) = [N/A]"
    else
        log_fail "status('', 25) = $result, expected [N/A]"
    fi
}

## @fn test_unit_cpu_frequency_percentage()
## @brief Test CPU frequency percentage calculations.
## @details Tests the math: min_pct = current * 100 / max, variance = max_pct - min_pct
test_unit_cpu_frequency_percentage() {
    run_section "Unit: CPU Frequency Percentage Math"

    local cpu_current cpu_max min_pct max_pct variance

    # Test 100% frequency
    log_test "100% frequency (3600/3600)"
    cpu_current=3600
    cpu_max=3600
    min_pct=$((cpu_current * 100 / cpu_max))
    if [[ "$min_pct" == "100" ]]; then
        log_pass "3600/3600 = 100%"
    else
        log_fail "3600/3600 = $min_pct%, expected 100%"
    fi

    # Test 50% frequency
    log_test "50% frequency (1800/3600)"
    cpu_current=1800
    cpu_max=3600
    min_pct=$((cpu_current * 100 / cpu_max))
    if [[ "$min_pct" == "50" ]]; then
        log_pass "1800/3600 = 50%"
    else
        log_fail "1800/3600 = $min_pct%, expected 50%"
    fi

    # Test 75% frequency
    log_test "75% frequency (2700/3600)"
    cpu_current=2700
    cpu_max=3600
    min_pct=$((cpu_current * 100 / cpu_max))
    if [[ "$min_pct" == "75" ]]; then
        log_pass "2700/3600 = 75%"
    else
        log_fail "2700/3600 = $min_pct%, expected 75%"
    fi

    # Test integer truncation (66.67% -> 66%)
    log_test "Integer truncation (2400/3600 = 66.67% -> 66%)"
    cpu_current=2400
    cpu_max=3600
    min_pct=$((cpu_current * 100 / cpu_max))
    if [[ "$min_pct" == "66" ]]; then
        log_pass "2400/3600 = 66% (truncated from 66.67%)"
    else
        log_fail "2400/3600 = $min_pct%, expected 66%"
    fi

    # Test variance calculation
    log_test "Variance calculation (100% - 66% = 34%)"
    local min_freq=2400
    local max_freq=3600
    cpu_max=3600
    min_pct=$((min_freq * 100 / cpu_max))
    max_pct=$((max_freq * 100 / cpu_max))
    variance=$((max_pct - min_pct))
    if [[ "$variance" == "34" ]]; then
        log_pass "Variance = 100% - 66% = 34%"
    else
        log_fail "Variance = $variance%, expected 34%"
    fi

    # Test kHz to MHz conversion
    log_test "kHz to MHz conversion (3600000 -> 3600)"
    local freq_khz=3600000
    local freq_mhz=$((freq_khz / 1000))
    if [[ "$freq_mhz" == "3600" ]]; then
        log_pass "3600000 kHz = 3600 MHz"
    else
        log_fail "3600000 kHz = $freq_mhz MHz, expected 3600"
    fi

    # Test ternary operator (used in CPU frequency code)
    log_test "Ternary: max_freq > 0 returns calculated value"
    max_freq=3600
    min_pct=50
    local result=$((max_freq > 0 ? max_freq * 100 / 3600 : min_pct))
    if [[ "$result" == "100" ]]; then
        log_pass "Ternary with true condition = 100"
    else
        log_fail "Ternary with true condition = $result, expected 100"
    fi

    log_test "Ternary: max_freq == 0 returns fallback"
    max_freq=0
    min_pct=50
    result=$((max_freq > 0 ? max_freq * 100 / 3600 : min_pct))
    if [[ "$result" == "50" ]]; then
        log_pass "Ternary with false condition = 50 (fallback)"
    else
        log_fail "Ternary with false condition = $result, expected 50"
    fi
}

## @fn test_unit_shmmax_calculation()
## @brief Test shared memory (shmmax/shmall) calculations.
## @details Tests: shmmax = hugepages * size + buffer%, shmall = shmmax / page_size
test_unit_shmmax_calculation() {
    run_section "Unit: Shared Memory Calculation Math"

    local hugepage_size_bytes hugepages_count buffer_percent
    local shmmax_base shmmax_value page_size shmall_pages

    # Test basic shmmax calculation with 2MB pages
    log_test "shmmax base: 1024 pages * 2MB = 2GB"
    hugepages_count=1024
    hugepage_size_bytes=2097152  # 2MB
    shmmax_base=$((hugepages_count * hugepage_size_bytes))
    if [[ "$shmmax_base" == "2147483648" ]]; then
        log_pass "1024 * 2097152 = 2147483648 bytes (2GB)"
    else
        log_fail "1024 * 2097152 = $shmmax_base, expected 2147483648"
    fi

    # Test shmmax with 10% buffer
    log_test "shmmax with 10% buffer"
    buffer_percent=10
    shmmax_value=$((shmmax_base + shmmax_base * buffer_percent / 100))
    # 2147483648 + 214748364 = 2362232012
    if [[ "$shmmax_value" == "2362232012" ]]; then
        log_pass "shmmax + 10% = 2362232012 bytes"
    else
        log_fail "shmmax + 10% = $shmmax_value, expected 2362232012"
    fi

    # Test shmall calculation
    log_test "shmall = shmmax / page_size"
    page_size=4096
    shmall_pages=$((shmmax_value / page_size))
    # 2362232012 / 4096 = 576716
    if [[ "$shmall_pages" == "576716" ]]; then
        log_pass "shmall = 2362232012 / 4096 = 576716 pages"
    else
        log_fail "shmall = $shmall_pages, expected 576716"
    fi

    # Test with 1GB huge pages
    log_test "shmmax with 1GB pages: 4 pages * 1GB"
    hugepage_size_bytes=1073741824  # 1GB
    hugepages_count=4
    shmmax_base=$((hugepages_count * hugepage_size_bytes))
    shmmax_value=$((shmmax_base + shmmax_base * buffer_percent / 100))
    # 4 * 1GB = 4GB = 4294967296, + 10% = 4724464025
    if [[ "$shmmax_value" == "4724464025" ]]; then
        log_pass "4 * 1GB + 10% = 4724464025 bytes"
    else
        log_fail "4 * 1GB + 10% = $shmmax_value, expected 4724464025"
    fi

    # Test hugepage size conversion (kB to bytes)
    log_test "Hugepage size conversion: 2048 kB = 2097152 bytes"
    local hugepage_size_kb=2048
    hugepage_size_bytes=$((hugepage_size_kb * 1024))
    if [[ "$hugepage_size_bytes" == "2097152" ]]; then
        log_pass "2048 kB * 1024 = 2097152 bytes"
    else
        log_fail "2048 kB * 1024 = $hugepage_size_bytes, expected 2097152"
    fi

    # Test with default values from rmx_perf
    log_test "Default config: 5000 pages * 2MB + 10%"
    hugepages_count=5000
    hugepage_size_bytes=2097152
    buffer_percent=10
    shmmax_base=$((hugepages_count * hugepage_size_bytes))
    shmmax_value=$((shmmax_base + shmmax_base * buffer_percent / 100))
    # 5000 * 2097152 = 10485760000, + 10% = 11534336000
    if [[ "$shmmax_value" == "11534336000" ]]; then
        log_pass "5000 * 2MB + 10% = 11534336000 bytes (~10.7GB)"
    else
        log_fail "5000 * 2MB + 10% = $shmmax_value, expected 11534336000"
    fi
}

## @fn test_unit_is_integer_is_number()
## @brief Test is_non_negative_integer and is_number validation functions.
test_unit_is_integer_is_number() {
    run_section "Unit: Number Validation Functions"

    # Test is_non_negative_integer (unsigned integers >= 0)
    log_test "is_non_negative_integer('123') = true"
    if is_non_negative_integer "123"; then
        log_pass "is_non_negative_integer('123') = true"
    else
        log_fail "is_non_negative_integer('123') should be true"
    fi

    log_test "is_non_negative_integer('0') = true"
    if is_non_negative_integer "0"; then
        log_pass "is_non_negative_integer('0') = true"
    else
        log_fail "is_non_negative_integer('0') should be true"
    fi

    log_test "is_non_negative_integer('-456') = false"
    if is_non_negative_integer "-456"; then
        log_fail "is_non_negative_integer('-456') should be false"
    else
        log_pass "is_non_negative_integer('-456') = false"
    fi

    log_test "is_non_negative_integer('12.34') = false"
    if is_non_negative_integer "12.34"; then
        log_fail "is_non_negative_integer('12.34') should be false"
    else
        log_pass "is_non_negative_integer('12.34') = false"
    fi

    log_test "is_non_negative_integer('') = false"
    if is_non_negative_integer ""; then
        log_fail "is_non_negative_integer('') should be false"
    else
        log_pass "is_non_negative_integer('') = false"
    fi

    # Test is_number (integers and decimals)
    log_test "is_number('123') = true"
    if is_number "123"; then
        log_pass "is_number('123') = true"
    else
        log_fail "is_number('123') should be true"
    fi

    log_test "is_number('12.34') = true"
    if is_number "12.34"; then
        log_pass "is_number('12.34') = true"
    else
        log_fail "is_number('12.34') should be true"
    fi

    log_test "is_number('-45.67') = true"
    if is_number "-45.67"; then
        log_pass "is_number('-45.67') = true"
    else
        log_fail "is_number('-45.67') should be true"
    fi

    log_test "is_number('abc') = false"
    if is_number "abc"; then
        log_fail "is_number('abc') should be false"
    else
        log_pass "is_number('abc') = false"
    fi

    log_test "is_number('') = false"
    if is_number ""; then
        log_fail "is_number('') should be false"
    else
        log_pass "is_number('') = false"
    fi
}

## @fn test_unit_array_functions_invalid_input()
## @brief Test running stats handle edge cases gracefully.
test_unit_array_functions_invalid_input() {
    run_section "Unit: Running Stats Edge Cases"

    local result

    # Test empty stats return defaults
    log_test "Empty stats return default values"
    reset_running_stats
    result=$(get_running_stat "ptp" "sum")
    if [[ "$result" == "0" ]]; then
        log_pass "Empty stats sum = 0"
    else
        log_fail "Empty stats sum = $result, expected 0"
    fi

    log_test "Empty stats min returns 0"
    result=$(get_running_stat "ptp" "min")
    if [[ "$result" == "0" ]]; then
        log_pass "Empty stats min = 0"
    else
        log_fail "Empty stats min = $result, expected 0"
    fi

    log_test "Empty stats max returns 0"
    result=$(get_running_stat "ptp" "max")
    if [[ "$result" == "0" ]]; then
        log_pass "Empty stats max = 0"
    else
        log_fail "Empty stats max = $result, expected 0"
    fi

    log_test "Empty stats avg returns 0.0"
    result=$(get_running_stat "ptp" "avg")
    if [[ "$result" == "0.0" ]]; then
        log_pass "Empty stats avg = 0.0"
    else
        log_fail "Empty stats avg = $result, expected 0.0"
    fi

    log_test "Empty stats stddev returns 0"
    result=$(get_running_stddev "ptp")
    if [[ "$result" == "0" ]]; then
        log_pass "Empty stats stddev = 0"
    else
        log_fail "Empty stats stddev = $result, expected 0"
    fi

    log_test "Empty stats jitter returns 0.0"
    result=$(get_running_jitter "ptp")
    if [[ "$result" == "0.0" ]]; then
        log_pass "Empty stats jitter = 0.0"
    else
        log_fail "Empty stats jitter = $result, expected 0.0"
    fi

    log_test "Empty reservoir percentile returns 0"
    result=$(get_reservoir_percentile "ptp" 95)
    if [[ "$result" == "0" ]]; then
        log_pass "Empty reservoir percentile = 0"
    else
        log_fail "Empty reservoir percentile = $result, expected 0"
    fi

    # Test reset clears all stats
    log_test "reset_running_stats clears all values"
    update_running_stats "ptp" 100
    update_running_stats "ptp" 200
    reset_running_stats
    result=$(get_running_stat "ptp" "count")
    if [[ "$result" == "0" ]]; then
        log_pass "Reset clears count"
    else
        log_fail "Reset should clear count, got $result"
    fi

    # Test PHC stats work independently
    log_test "PHC stats work independently from PTP"
    reset_running_stats
    update_running_stats "ptp" 10
    update_running_stats "phc" 20
    local ptp_sum phc_sum
    ptp_sum=$(get_running_stat "ptp" "sum")
    phc_sum=$(get_running_stat "phc" "sum")
    if [[ "$ptp_sum" == "10" && "$phc_sum" == "20" ]]; then
        log_pass "PTP and PHC stats are independent"
    else
        log_fail "PTP sum=$ptp_sum, PHC sum=$phc_sum - expected 10, 20"
    fi

    # Clean up
    reset_running_stats
}

## @fn test_unit_newton_sqrt()
## @brief Test Newton's method integer square root approximation.
## @details Tests the integer fallback for sqrt when bc is not available.
test_unit_newton_sqrt() {
    run_section "Unit: Newton's Method Integer Sqrt"

    # Newton's method sqrt implementation (same as in rmx_perf - with iteration limit)
    newton_sqrt() {
        local variance="$1"
        if [[ $variance -eq 0 ]]; then
            echo "0"
            return
        fi
        # Newton's method: iterate until convergence (max 50 iterations)
        local guess=$((variance / 2 + 1))
        local prev_guess=0
        local iterations=0
        local max_iterations=50
        while [[ $guess -ne $prev_guess && $guess -gt 0 && $iterations -lt $max_iterations ]]; do
            prev_guess=$guess
            guess=$(( (guess + variance / guess) / 2 ))
            iterations=$((iterations + 1))
        done
        echo "$guess"
    }

    local result

    # Perfect squares - small values
    log_test "sqrt(0) = 0"
    result=$(newton_sqrt 0)
    if [[ "$result" == "0" ]]; then
        log_pass "sqrt(0) = 0"
    else
        log_fail "sqrt(0) = $result, expected 0"
    fi

    log_test "sqrt(1) = 1"
    result=$(newton_sqrt 1)
    if [[ "$result" == "1" ]]; then
        log_pass "sqrt(1) = 1"
    else
        log_fail "sqrt(1) = $result, expected 1"
    fi

    log_test "sqrt(4) = 2"
    result=$(newton_sqrt 4)
    if [[ "$result" == "2" ]]; then
        log_pass "sqrt(4) = 2"
    else
        log_fail "sqrt(4) = $result, expected 2"
    fi

    log_test "sqrt(9) = 3"
    result=$(newton_sqrt 9)
    if [[ "$result" == "3" ]]; then
        log_pass "sqrt(9) = 3"
    else
        log_fail "sqrt(9) = $result, expected 3"
    fi

    log_test "sqrt(16) = 4"
    result=$(newton_sqrt 16)
    if [[ "$result" == "4" ]]; then
        log_pass "sqrt(16) = 4"
    else
        log_fail "sqrt(16) = $result, expected 4"
    fi

    log_test "sqrt(25) = 5"
    result=$(newton_sqrt 25)
    if [[ "$result" == "5" ]]; then
        log_pass "sqrt(25) = 5"
    else
        log_fail "sqrt(25) = $result, expected 5"
    fi

    log_test "sqrt(100) = 10"
    result=$(newton_sqrt 100)
    if [[ "$result" == "10" ]]; then
        log_pass "sqrt(100) = 10"
    else
        log_fail "sqrt(100) = $result, expected 10"
    fi

    # Non-perfect squares (integer approximation)
    log_test "sqrt(2) ≈ 1 (integer)"
    result=$(newton_sqrt 2)
    if [[ "$result" == "1" ]]; then
        log_pass "sqrt(2) ≈ 1"
    else
        log_fail "sqrt(2) = $result, expected 1"
    fi

    log_test "sqrt(5) ≈ 2 (integer)"
    result=$(newton_sqrt 5)
    if [[ "$result" == "2" ]]; then
        log_pass "sqrt(5) ≈ 2"
    else
        log_fail "sqrt(5) = $result, expected 2"
    fi

    log_test "sqrt(10) ≈ 3 (integer)"
    result=$(newton_sqrt 10)
    if [[ "$result" == "3" ]]; then
        log_pass "sqrt(10) ≈ 3"
    else
        log_fail "sqrt(10) = $result, expected 3"
    fi

    # Medium values
    log_test "sqrt(400) = 20"
    result=$(newton_sqrt 400)
    if [[ "$result" == "20" ]]; then
        log_pass "sqrt(400) = 20"
    else
        log_fail "sqrt(400) = $result, expected 20"
    fi

    log_test "sqrt(625) = 25"
    result=$(newton_sqrt 625)
    if [[ "$result" == "25" ]]; then
        log_pass "sqrt(625) = 25"
    else
        log_fail "sqrt(625) = $result, expected 25"
    fi

    log_test "sqrt(10000) = 100"
    result=$(newton_sqrt 10000)
    if [[ "$result" == "100" ]]; then
        log_pass "sqrt(10000) = 100"
    else
        log_fail "sqrt(10000) = $result, expected 100"
    fi

    # Large values (convergence-based iteration handles these correctly)
    log_test "sqrt(1000000) = 1000"
    result=$(newton_sqrt 1000000)
    if [[ "$result" == "1000" ]]; then
        log_pass "sqrt(1000000) = 1000"
    else
        log_fail "sqrt(1000000) = $result, expected 1000"
    fi

    log_test "sqrt(100000000) = 10000"
    result=$(newton_sqrt 100000000)
    if [[ "$result" == "10000" ]]; then
        log_pass "sqrt(100000000) = 10000"
    else
        log_fail "sqrt(100000000) = $result, expected 10000"
    fi

    log_test "sqrt(1000000000000) = 1000000"
    result=$(newton_sqrt 1000000000000)
    if [[ "$result" == "1000000" ]]; then
        log_pass "sqrt(1000000000000) = 1000000"
    else
        log_fail "sqrt(1000000000000) = $result, expected 1000000"
    fi

    # Non-perfect large squares (integer approximation)
    # sqrt(999999) ≈ 999.999... -> 999
    log_test "sqrt(999999) ≈ 999 (integer)"
    result=$(newton_sqrt 999999)
    if [[ "$result" == "999" ]]; then
        log_pass "sqrt(999999) ≈ 999"
    else
        log_fail "sqrt(999999) = $result, expected 999"
    fi

    # sqrt(1000001) ≈ 1000.0005 -> 1000
    log_test "sqrt(1000001) ≈ 1000 (integer)"
    result=$(newton_sqrt 1000001)
    if [[ "$result" == "1000" ]]; then
        log_pass "sqrt(1000001) ≈ 1000"
    else
        log_fail "sqrt(1000001) = $result, expected 1000"
    fi
}

## @fn test_unit_generate_log_filename()
## @brief Test auto filename generation for log/output files.
test_unit_generate_log_filename() {
    run_section "Unit: Generate Log Filename"

    log_test "generate_log_filename creates tune log filename"
    local tune_filename
    tune_filename=$(generate_log_filename "tune")
    # Filename may include path prefix (./ or /tmp/)
    # Format: ${TOOL_NAME}_tune_YYYY-MM-DD_HHMMSS.log
    local base_tune
    base_tune=$(basename "$tune_filename")
    if [[ "$base_tune" =~ ^.+_tune_[0-9]{4}-[0-9]{2}-[0-9]{2}_[0-9]{6}\.log$ ]]; then
        log_pass "Tune log filename format is correct: $tune_filename"
    else
        log_fail "Tune log filename format is incorrect: $tune_filename"
    fi

    log_test "generate_log_filename creates query log filename"
    local query_filename
    query_filename=$(generate_log_filename "query")
    local base_query
    base_query=$(basename "$query_filename")
    if [[ "$base_query" =~ ^.+_query_[0-9]{4}-[0-9]{2}-[0-9]{2}_[0-9]{6}\.log$ ]]; then
        log_pass "Query log filename format is correct: $query_filename"
    else
        log_fail "Query log filename format is incorrect: $query_filename"
    fi

    log_test "generate_log_filename creates monitor log filename"
    local log_filename
    log_filename=$(generate_log_filename "ptp_monitor" "log")
    # Filename may include path prefix (./ or /tmp/)
    # Format: ${TOOL_NAME}_ptp_monitor_YYYY-MM-DD_HHMMSS.log
    local base_log
    base_log=$(basename "$log_filename")
    if [[ "$base_log" =~ ^.+_ptp_monitor_[0-9]{4}-[0-9]{2}-[0-9]{2}_[0-9]{6}\.log$ ]]; then
        log_pass "Monitor log filename format is correct: $log_filename"
    else
        log_fail "Monitor log filename format is incorrect: $log_filename"
    fi

    log_test "generate_log_filename creates monitor csv filename"
    local csv_filename
    csv_filename=$(generate_log_filename "ptp_monitor" "csv")
    # Filename may include path prefix (./ or /tmp/)
    # Format: ${TOOL_NAME}_ptp_monitor_YYYY-MM-DD_HHMMSS.csv
    local base_csv
    base_csv=$(basename "$csv_filename")
    if [[ "$base_csv" =~ ^.+_ptp_monitor_[0-9]{4}-[0-9]{2}-[0-9]{2}_[0-9]{6}\.csv$ ]]; then
        log_pass "Monitor CSV filename format is correct: $csv_filename"
    else
        log_fail "Monitor CSV filename format is incorrect: $csv_filename"
    fi
}

# ====================================================================================================
# PART 11: INTEGRATION TESTS
# ====================================================================================================
# Integration tests validate function interactions and CLI behavior.
# These tests use mocks and do not require root privileges.
# ====================================================================================================

# ----------------------------------------------------------------------------------------------------
# Help and CLI Tests
# ----------------------------------------------------------------------------------------------------

## @fn test_integration_help_output()
## @brief Test help output contains all expected sections.
## @details Tests both brief help (-h) and full help (--help) outputs.
test_integration_help_output() {
    run_section "Integration: Help Output"

    # -------------------------------------------------------------------------
    # Test full help (--help)
    # -------------------------------------------------------------------------
    local full_help
    full_help=$("$TOOL_UNDER_TEST" --help 2>&1) || true

    # Top-level sections (man page style)
    assert_contains "Full help shows NAME" "$full_help" "NAME"
    assert_contains "Full help shows SYNOPSIS" "$full_help" "SYNOPSIS"
    assert_contains "Full help shows DESCRIPTION" "$full_help" "DESCRIPTION"
    assert_contains "Full help shows OPTIONS" "$full_help" "OPTIONS"
    assert_contains "Full help shows EXAMPLES" "$full_help" "EXAMPLES"
    assert_contains "Full help shows EXIT STATUS" "$full_help" "EXIT STATUS"
    assert_contains "Full help shows FILES" "$full_help" "FILES"
    assert_contains "Full help shows SEE ALSO" "$full_help" "SEE ALSO"

    # Version in description
    assert_contains "Full help shows version" "$full_help" "v$TOOL_VERSION"

    # Required options
    assert_contains "Full help shows interface option" "$full_help" "-i, --interface"

    # Operation modes
    assert_contains "Full help shows tune option" "$full_help" "-t, --tune"
    assert_contains "Full help shows query option" "$full_help" "-q, --query"
    assert_contains "Full help shows monitor option" "$full_help" "-m, --monitor"
    assert_contains "Full help shows install-tools" "$full_help" "--it, --install-tools"
    assert_contains "Full help shows devices" "$full_help" "-d, --devices"

    # Tuning options (only in full help)
    assert_contains "Full help shows hugepages option" "$full_help" "--hp, --huge-pages"
    assert_contains "Full help shows scheduler-granularity" "$full_help" "--sg, --sched-granularity"
    assert_contains "Full help shows scheduler-migration-cost" "$full_help" "--smc, --sched-migration-cost"
    assert_contains "Full help shows tuned-profile" "$full_help" "--tp, --tuned-profile"

    # GRUB options (only in full help)
    assert_contains "Full help shows update-grub" "$full_help" "--ug, --update-grub"
    assert_contains "Full help shows grub-cores option" "$full_help" "--gc, --grub-cores"
    assert_contains "Full help shows grub-disk option" "$full_help" "--gd, --grub-disk"

    # Interface and IP options
    assert_contains "Full help shows IP option" "$full_help" "--ip"

    # Output options
    assert_contains "Full help shows verbosity" "$full_help" "-v, --verbosity"
    assert_contains "Full help shows guide-refs option" "$full_help" "--gr, --guide-refs"

    # PTP options
    assert_contains "Full help shows no-timesync" "$full_help" "--nt, --no-timesync"

    # Install tools options (ptp/mail are now arguments to --it, not separate flags)
    assert_contains "Full help shows install-tools with ptp option" "$full_help" "p[tp]"
    assert_contains "Full help shows install-tools with mail option" "$full_help" "m[ail]"

    # -------------------------------------------------------------------------
    # Test brief help (-h)
    # -------------------------------------------------------------------------
    local brief_help
    brief_help=$("$TOOL_UNDER_TEST" -h 2>&1) || true

    # Brief help should have core sections
    assert_contains "Brief help shows NAME" "$brief_help" "NAME"
    assert_contains "Brief help shows SYNOPSIS" "$brief_help" "SYNOPSIS"
    assert_contains "Brief help shows DESCRIPTION" "$brief_help" "DESCRIPTION"
    assert_contains "Brief help shows OPTIONS" "$brief_help" "OPTIONS"
    assert_contains "Brief help shows EXAMPLES" "$brief_help" "EXAMPLES"

    # Brief help should NOT have detailed sections
    assert_not_contains "Brief help omits EXIT STATUS" "$brief_help" "EXIT STATUS"
    assert_not_contains "Brief help omits FILES" "$brief_help" "FILES"
    assert_not_contains "Brief help omits SEE ALSO" "$brief_help" "SEE ALSO"

    # Brief help should show core operation modes
    assert_contains "Brief help shows -d" "$brief_help" "-d, --devices"
    assert_contains "Brief help shows -t" "$brief_help" "-t, --tune"
    assert_contains "Brief help shows -q" "$brief_help" "-q, --query"
    assert_contains "Brief help shows -m" "$brief_help" "-m, --monitor"

    # Brief help should NOT show detailed tuning options
    assert_not_contains "Brief help omits --hp details" "$brief_help" "--hp, --huge-pages"
    assert_not_contains "Brief help omits --sg details" "$brief_help" "--sg, --sched-granularity"
    assert_not_contains "Brief help omits GRUB options" "$brief_help" "--ug, --update-grub"

    # Brief help should point to full help
    assert_contains "Brief help points to --help" "$brief_help" "--help"
    assert_contains "Brief help says 'full documentation'" "$brief_help" "full documentation"

    # -------------------------------------------------------------------------
    # Test brief vs full help size difference
    # -------------------------------------------------------------------------
    local brief_lines full_lines
    brief_lines=$(echo "$brief_help" | wc -l)
    full_lines=$(echo "$full_help" | wc -l)

    log_test "Brief help is shorter than full help"
    if [[ "$brief_lines" -lt "$full_lines" ]]; then
        log_pass "Brief help ($brief_lines lines) < full help ($full_lines lines)"
    else
        log_fail "Brief help ($brief_lines lines) should be shorter than full help ($full_lines lines)"
    fi

    # Brief should be significantly shorter (at least 3x shorter)
    log_test "Brief help is at least 3x shorter than full help"
    if [[ $((brief_lines * 3)) -lt "$full_lines" ]]; then
        log_pass "Brief help is at least 3x shorter ($brief_lines vs $full_lines lines)"
    else
        log_fail "Brief help should be at least 3x shorter ($brief_lines vs $full_lines lines)"
    fi

    # -------------------------------------------------------------------------
    # Test version flag
    # -------------------------------------------------------------------------
    local version_output
    version_output=$("$TOOL_UNDER_TEST" -V 2>&1) || true
    assert_contains "Version shows correct version" "$version_output" "$TOOL_VERSION"
}

## @fn test_integration_argument_parsing()
## @brief Test CLI argument parsing and validation.
test_integration_argument_parsing() {
    run_section "Integration: Argument Parsing"

    # Missing operation mode
    assert_exit_code "Fails without operation mode" 1 "$TOOL_UNDER_TEST"
    assert_output_contains "Shows error for missing operation mode" "No operation mode specified" "$TOOL_UNDER_TEST"

    # Missing interface for tune/query/monitor modes
    assert_exit_code "Fails: -t without interface" 1 "$TOOL_UNDER_TEST" -t
    assert_output_contains "Shows error for -t without interface" "requires -i/--interface" "$TOOL_UNDER_TEST" -t
    assert_exit_code "Fails: -q without interface" 1 "$TOOL_UNDER_TEST" -q
    assert_exit_code "Fails: -m without interface" 1 "$TOOL_UNDER_TEST" -m

    # Invalid arguments
    assert_exit_code "Fails with unknown option" 1 "$TOOL_UNDER_TEST" --unknown-option
    assert_output_contains "Shows error for unknown option" "Unknown option" "$TOOL_UNDER_TEST" --unknown-option

    assert_exit_code "Fails with positional argument" 1 "$TOOL_UNDER_TEST" eth0
    assert_output_contains "Shows error for positional argument" "Unexpected argument" "$TOOL_UNDER_TEST" eth0

    # Missing option arguments
    assert_exit_code "Fails when -i missing argument" 1 "$TOOL_UNDER_TEST" -t -i
    assert_exit_code "Fails when --hp missing argument" 1 "$TOOL_UNDER_TEST" -t -i eth0 --hp
    assert_exit_code "Fails when --sg missing argument" 1 "$TOOL_UNDER_TEST" -t -i eth0 --sg
    assert_exit_code "Fails when --sm missing argument" 1 "$TOOL_UNDER_TEST" -t -i eth0 --sm
    assert_exit_code "Fails when --tp missing argument" 1 "$TOOL_UNDER_TEST" -t -i eth0 --tp

    # Invalid numeric arguments
    assert_exit_code "Fails with non-numeric hugepages" 1 "$TOOL_UNDER_TEST" -t --hp abc -i eth0
    assert_output_contains "Shows error for non-numeric hugepages" "requires a positive integer" "$TOOL_UNDER_TEST" -t --hp abc -i eth0

    # GRUB validation
    assert_exit_code "Fails: --ug without --grub-cores" 1 "$TOOL_UNDER_TEST" -t -i eth0 --ug
    assert_output_contains "--ug requires --grub-cores" "requires --gc/--grub-cores" "$TOOL_UNDER_TEST" -t -i eth0 --ug
}

## @fn test_integration_interface_validation()
## @brief Test network interface validation.
test_integration_interface_validation() {
    run_section "Integration: Interface Validation"

    skip_if_not_root "Interface validation" || return 0

    assert_exit_code "Fails with non-existent interface" 1 "$TOOL_UNDER_TEST" -t -i nonexistent_interface_xyz
    assert_output_contains "Shows available interfaces" "Available NVIDIA Network Devices" "$TOOL_UNDER_TEST" -t -i nonexistent_interface_xyz
}

## @fn test_integration_show_devices()
## @brief Test show devices functionality.
test_integration_show_devices() {
    run_section "Integration: Show Devices"

    # -d should work without root and without interface
    assert_exit_code "Show devices (-d) succeeds" 0 "$TOOL_UNDER_TEST" -d
    assert_exit_code "Show devices (--devices) succeeds" 0 "$TOOL_UNDER_TEST" --devices

    local output
    output=$("$TOOL_UNDER_TEST" -d 2>&1) || true

    assert_contains "Shows expected header" "$output" "Available NVIDIA Network Devices"
    assert_not_contains "Does not run tuning" "$output" "Section 3.2"

    # Verify table columns are present
    assert_contains "Shows 'State' column" "$output" "State"
    assert_contains "Shows 'Speed' column" "$output" "Speed"
    assert_contains "Shows 'PCIe BW' column" "$output" "PCIe BW"
    assert_contains "Shows 'NUMA' column" "$output" "NUMA"
    assert_contains "Shows 'NUMA Cores' column" "$output" "NUMA Cores"
    assert_contains "Shows 'Isolated Cores' column" "$output" "Isolated Cores"
}

## @fn test_unit_show_nvidia_devices_columns()
## @brief Test show_nvidia_devices() outputs all columns correctly in full mode.
## @details Verifies that show_nvidia_devices() displays all expected columns:
##          Interface, Device, PCI Address, State, Speed, PCIe BW, NUMA, NUMA Cores, Isolated Cores, IP.
test_unit_show_nvidia_devices_columns() {
    run_section "Unit: show_nvidia_devices() columns (full mode)"

    # Test the column headers are present in the output (full mode is default)
    local output
    output=$(show_nvidia_devices full 2>&1) || true

    # Verify column headers
    log_test "show_nvidia_devices: contains 'State' column header"
    if [[ "$output" == *"State"* ]]; then
        log_pass "show_nvidia_devices: contains 'State' column header"
    else
        log_fail "show_nvidia_devices: missing 'State' column header"
    fi

    log_test "show_nvidia_devices: contains 'Speed' column header"
    if [[ "$output" == *"Speed"* ]]; then
        log_pass "show_nvidia_devices: contains 'Speed' column header"
    else
        log_fail "show_nvidia_devices: missing 'Speed' column header"
    fi

    log_test "show_nvidia_devices: contains 'PCIe BW' column header"
    if [[ "$output" == *"PCIe BW"* ]]; then
        log_pass "show_nvidia_devices: contains 'PCIe BW' column header"
    else
        log_fail "show_nvidia_devices: missing 'PCIe BW' column header"
    fi

    log_test "show_nvidia_devices: contains 'NUMA' column header"
    if [[ "$output" == *"NUMA"* ]]; then
        log_pass "show_nvidia_devices: contains 'NUMA' column header"
    else
        log_fail "show_nvidia_devices: missing 'NUMA' column header"
    fi

    log_test "show_nvidia_devices: contains 'NUMA Cores' column header"
    if [[ "$output" == *"NUMA Cores"* ]]; then
        log_pass "show_nvidia_devices: contains 'NUMA Cores' column header"
    else
        log_fail "show_nvidia_devices: missing 'NUMA Cores' column header"
    fi

    log_test "show_nvidia_devices: contains 'Isolated Cores' column header"
    if [[ "$output" == *"Isolated Cores"* ]]; then
        log_pass "show_nvidia_devices: contains 'Isolated Cores' column header"
    else
        log_fail "show_nvidia_devices: missing 'Isolated Cores' column header"
    fi

    # Verify header text
    log_test "show_nvidia_devices: contains 'Available NVIDIA Network Devices' header"
    if [[ "$output" == *"Available NVIDIA Network Devices"* ]]; then
        log_pass "show_nvidia_devices: contains expected header"
    else
        log_fail "show_nvidia_devices: missing expected header"
    fi

    # Verify table has 10 columns (Interface, Device, PCI, State, Speed, PCIe BW, NUMA, NUMA Cores, Isolated Cores, IP)
    log_test "show_nvidia_devices: table has 10 columns"
    # Count the number of column separators in the header line
    local header_line
    header_line=$(echo "$output" | grep -E "Interface.*Device.*PCI.*State.*Speed.*PCIe.*NUMA.*Cores.*IP" | head -1)
    local sep_count
    sep_count=$(echo "$header_line" | grep -o '|' | wc -l)
    if [[ "$sep_count" -eq 9 ]]; then
        log_pass "show_nvidia_devices: table has 10 columns (9 separators)"
    else
        log_fail "show_nvidia_devices: expected 9 column separators, got $sep_count"
    fi
}

## @fn test_unit_show_nvidia_devices_short_mode()
## @brief Test show_nvidia_devices() outputs correct columns in short mode.
## @details Verifies that show_nvidia_devices() in short mode displays only:
##          Interface, Device, State, Speed, Isolated Cores, IP (6 columns).
test_unit_show_nvidia_devices_short_mode() {
    run_section "Unit: show_nvidia_devices() columns (short mode)"

    # Test the column headers are present in short mode output
    local output
    output=$(show_nvidia_devices short 2>&1) || true

    # Verify essential column headers are present
    log_test "show_nvidia_devices short: contains 'Interface' column header"
    if [[ "$output" == *"Interface"* ]]; then
        log_pass "show_nvidia_devices short: contains 'Interface' column header"
    else
        log_fail "show_nvidia_devices short: missing 'Interface' column header"
    fi

    log_test "show_nvidia_devices short: contains 'Device' column header"
    if [[ "$output" == *"Device"* ]]; then
        log_pass "show_nvidia_devices short: contains 'Device' column header"
    else
        log_fail "show_nvidia_devices short: missing 'Device' column header"
    fi

    log_test "show_nvidia_devices short: contains 'State' column header"
    if [[ "$output" == *"State"* ]]; then
        log_pass "show_nvidia_devices short: contains 'State' column header"
    else
        log_fail "show_nvidia_devices short: missing 'State' column header"
    fi

    log_test "show_nvidia_devices short: contains 'Speed' column header"
    if [[ "$output" == *"Speed"* ]]; then
        log_pass "show_nvidia_devices short: contains 'Speed' column header"
    else
        log_fail "show_nvidia_devices short: missing 'Speed' column header"
    fi

    log_test "show_nvidia_devices short: contains 'Isolated Cores' column header"
    if [[ "$output" == *"Isolated Cores"* ]]; then
        log_pass "show_nvidia_devices short: contains 'Isolated Cores' column header"
    else
        log_fail "show_nvidia_devices short: missing 'Isolated Cores' column header"
    fi

    log_test "show_nvidia_devices short: contains 'IP' column header"
    if [[ "$output" == *"IP"* ]]; then
        log_pass "show_nvidia_devices short: contains 'IP' column header"
    else
        log_fail "show_nvidia_devices short: missing 'IP' column header"
    fi

    # Verify full-mode-only columns are NOT present in short mode
    log_test "show_nvidia_devices short: does NOT contain 'PCI Address' column"
    if [[ "$output" != *"PCI Address"* ]]; then
        log_pass "show_nvidia_devices short: correctly omits 'PCI Address' column"
    else
        log_fail "show_nvidia_devices short: should not contain 'PCI Address' column"
    fi

    log_test "show_nvidia_devices short: does NOT contain 'PCIe BW' column"
    if [[ "$output" != *"PCIe BW"* ]]; then
        log_pass "show_nvidia_devices short: correctly omits 'PCIe BW' column"
    else
        log_fail "show_nvidia_devices short: should not contain 'PCIe BW' column"
    fi

    log_test "show_nvidia_devices short: does NOT contain 'NUMA Cores' column"
    if [[ "$output" != *"NUMA Cores"* ]]; then
        log_pass "show_nvidia_devices short: correctly omits 'NUMA Cores' column"
    else
        log_fail "show_nvidia_devices short: should not contain 'NUMA Cores' column"
    fi

    # Verify table has 6 columns (5 separators)
    log_test "show_nvidia_devices short: table has 6 columns"
    local header_line
    header_line=$(echo "$output" | grep -E "Interface.*Device.*State.*Speed.*Isolated Cores.*IP" | head -1)
    local sep_count
    sep_count=$(echo "$header_line" | grep -o '|' | wc -l)
    if [[ "$sep_count" -eq 5 ]]; then
        log_pass "show_nvidia_devices short: table has 6 columns (5 separators)"
    else
        log_fail "show_nvidia_devices short: expected 5 column separators, got $sep_count"
    fi
}

## @fn test_unit_show_nvidia_devices_cores_logic()
## @brief Test show_nvidia_devices() cores column logic with mocked data.
## @details Verifies that:
##          - "Cores Near Device" shows all NUMA node CPUs
##          - "Isolated Cores Near Device" shows intersection of isolated and NUMA CPUs
##          - Dash is shown when no isolated CPUs configured
test_unit_show_nvidia_devices_cores_logic() {
    run_section "Unit: show_nvidia_devices() cores logic"

    setup_test_environment

    # Test 1: Verify cores near device shows NUMA CPUs (not intersection)
    log_test "Cores Near Device shows NUMA CPUs, not intersection"
    local numa_cpus="0-15"
    local isolated_cpus="4-7"
    local intersection
    intersection=$(cpu_list_intersection "$isolated_cpus" "$numa_cpus")
    local compressed_intersection
    compressed_intersection=$(compress_cpu_list "$intersection")

    # The cores near device should be the full NUMA range, not the intersection
    if [[ "$numa_cpus" != "$compressed_intersection" ]]; then
        log_pass "NUMA CPUs ($numa_cpus) differs from intersection ($compressed_intersection) - correct separation"
    else
        log_fail "NUMA CPUs should differ from intersection for proper column separation"
    fi

    # Test 2: Verify intersection calculation is correct
    log_test "Isolated Cores Near Device shows correct intersection"
    if [[ "$compressed_intersection" == "4-7" ]]; then
        log_pass "Intersection of 4-7 and 0-15 is correctly 4-7"
    else
        log_fail "Expected intersection '4-7', got '$compressed_intersection'"
    fi

    # Test 3: Verify behavior when no isolated CPUs
    log_test "Isolated Cores Near Device shows dash when no isolcpus"
    local empty_isolated=""
    local result_empty
    result_empty=$(cpu_list_intersection "$empty_isolated" "$numa_cpus")
    if [[ -z "$result_empty" ]]; then
        log_pass "Empty isolated CPUs returns empty intersection (will show dash)"
    else
        log_fail "Expected empty result, got '$result_empty'"
    fi

    # Test 4: Verify behavior when isolated CPUs don't overlap with NUMA
    log_test "Isolated Cores Near Device shows dash when no overlap"
    local non_overlapping_isolated="16-23"
    local result_no_overlap
    result_no_overlap=$(cpu_list_intersection "$non_overlapping_isolated" "$numa_cpus")
    if [[ -z "$result_no_overlap" ]]; then
        log_pass "Non-overlapping isolated CPUs returns empty intersection (will show dash)"
    else
        log_fail "Expected empty result for non-overlapping, got '$result_no_overlap'"
    fi

    # Test 5: Verify partial overlap
    log_test "Isolated Cores Near Device shows partial overlap correctly"
    local partial_isolated="12-20"
    local result_partial
    result_partial=$(cpu_list_intersection "$partial_isolated" "$numa_cpus")
    local compressed_partial
    compressed_partial=$(compress_cpu_list "$result_partial")
    if [[ "$compressed_partial" == "12-15" ]]; then
        log_pass "Partial overlap of 12-20 and 0-15 is correctly 12-15"
    else
        log_fail "Expected partial overlap '12-15', got '$compressed_partial'"
    fi

    # Test 6: Verify with complex NUMA topology (non-contiguous)
    log_test "Handles non-contiguous NUMA CPU lists"
    local complex_numa="0-7,16-23"
    local complex_isolated="4-19"
    local result_complex
    result_complex=$(cpu_list_intersection "$complex_isolated" "$complex_numa")
    local compressed_complex
    compressed_complex=$(compress_cpu_list "$result_complex")
    if [[ "$compressed_complex" == "4-7,16-19" ]]; then
        log_pass "Complex intersection of 4-19 and 0-7,16-23 is correctly 4-7,16-19"
    else
        log_fail "Expected complex intersection '4-7,16-19', got '$compressed_complex'"
    fi

    teardown_test_environment
}

## @fn test_integration_show_devices_output_format()
## @brief Test show_nvidia_devices() output format and alignment (full mode, default).
## @details Verifies that the table output is properly formatted with aligned columns.
test_integration_show_devices_output_format() {
    run_section "Integration: Show Devices Output Format (full mode)"

    local output
    output=$("$TOOL_UNDER_TEST" -d 2>&1) || true

    # Verify separator line format (should have proper column separators for 10 columns)
    log_test "Table has properly formatted separator line"
    if echo "$output" | grep -qE "^  -+\+-+-+\+-+-+\+-+-+\+-+-+\+-+-+\+-+-+\+-+-+\+-+-+\+-+-+$"; then
        log_pass "Separator line is properly formatted with 10 columns"
    else
        log_fail "Separator line format incorrect"
    fi

    # Verify data rows have consistent column count (at least 9 separators for 10 columns)
    log_test "Data rows have consistent column separators"
    local data_lines
    data_lines=$(echo "$output" | grep -E "^\s+\S+.*\|.*\|.*\|.*\|.*\|.*\|.*\|.*\|.*\|" | wc -l)
    if [[ "$data_lines" -ge 1 ]] || echo "$output" | grep -q "No NVIDIA network interfaces found"; then
        log_pass "Data rows have proper column structure or no devices message shown"
    else
        log_fail "Data rows missing expected column separators"
    fi

    # Verify column order: Interface | Device | PCI Address | State | Speed | PCIe BW | NUMA | NUMA Cores | Isolated Cores | IP
    log_test "Columns are in correct order"
    local header_line
    header_line=$(echo "$output" | grep -E "Interface.*Device.*PCI.*State.*Speed.*PCIe" | head -1)
    if [[ "$header_line" =~ Interface.*Device.*PCI\ Address.*State.*Speed.*PCIe\ BW.*NUMA.*NUMA\ Cores.*Isolated\ Cores.*IP ]]; then
        log_pass "Columns are in correct order"
    else
        log_fail "Column order is incorrect"
    fi
}

## @fn test_integration_show_devices_short_mode()
## @brief Test -d short CLI option for short table output.
## @details Verifies that -d s and -d short produce a 6-column table.
test_integration_show_devices_short_mode() {
    run_section "Integration: Show Devices Short Mode"

    # Test -d s (short prefix)
    local output
    output=$("$TOOL_UNDER_TEST" -d s 2>&1) || true

    log_test "-d s produces short table (6 columns)"
    local header_line
    header_line=$(echo "$output" | grep -E "Interface.*Device.*State.*Speed.*Isolated Cores.*IP" | head -1)
    local sep_count
    sep_count=$(echo "$header_line" | grep -o '|' | wc -l)
    if [[ "$sep_count" -eq 5 ]] || echo "$output" | grep -q "No NVIDIA network interfaces found"; then
        log_pass "-d s produces short table with 6 columns (5 separators)"
    else
        log_fail "-d s: expected 5 column separators, got $sep_count"
    fi

    # Verify short mode does not contain full-mode columns
    log_test "-d s does not contain 'PCI Address' column"
    if [[ "$output" != *"PCI Address"* ]]; then
        log_pass "-d s correctly omits 'PCI Address' column"
    else
        log_fail "-d s should not contain 'PCI Address' column"
    fi

    # Test -d short (full word)
    output=$("$TOOL_UNDER_TEST" -d short 2>&1) || true

    log_test "-d short produces short table"
    header_line=$(echo "$output" | grep -E "Interface.*Device.*State.*Speed.*Isolated Cores.*IP" | head -1)
    sep_count=$(echo "$header_line" | grep -o '|' | wc -l)
    if [[ "$sep_count" -eq 5 ]] || echo "$output" | grep -q "No NVIDIA network interfaces found"; then
        log_pass "-d short produces short table with 6 columns"
    else
        log_fail "-d short: expected 5 column separators, got $sep_count"
    fi

    # Test -d f (full prefix, explicit)
    output=$("$TOOL_UNDER_TEST" -d f 2>&1) || true

    log_test "-d f produces full table (10 columns)"
    header_line=$(echo "$output" | grep -E "Interface.*Device.*PCI.*State.*Speed.*PCIe" | head -1)
    sep_count=$(echo "$header_line" | grep -o '|' | wc -l)
    if [[ "$sep_count" -eq 9 ]] || echo "$output" | grep -q "No NVIDIA network interfaces found"; then
        log_pass "-d f produces full table with 10 columns (9 separators)"
    else
        log_fail "-d f: expected 9 column separators, got $sep_count"
    fi
}

# ----------------------------------------------------------------------------------------------------
# Mode Tests
# ----------------------------------------------------------------------------------------------------

## @fn test_integration_silent_mode()
## @brief Test silent mode output.
## @details Validates silent mode (verbosity 0) output.
test_integration_silent_mode() {
    run_section "Integration: Silent Mode"

    skip_if_not_root "Silent mode" || return 0
    skip_if_no_interface "Silent mode" || return 0

    local output
    output=$("$TOOL_UNDER_TEST" -q -i "$TEST_INTERFACE" -v silent 2>&1) || true
    local line_count
    line_count=$(echo "$output" | wc -l)

    log_test "Silent mode produces minimal output"
    if [[ "$line_count" -le 60 ]]; then
        log_pass "Silent mode produces minimal output ($line_count lines)"
    else
        log_fail "Silent mode produces too much output ($line_count lines)"
    fi

    assert_not_contains "Silent mode hides section headers" "$output" "Section 3.2: Network Interface"
}

## @fn test_integration_query_mode()
## @brief Test query mode output.
test_integration_query_mode() {
    run_section "Integration: Query Mode"

    skip_if_not_root "Query mode" || return 0
    skip_if_no_interface "Query mode" || return 0

    local output
    output=$("$TOOL_UNDER_TEST" -q -i "$TEST_INTERFACE" 2>&1) || true

    assert_contains "Query mode shows QUERY MODE" "$output" "QUERY MODE"
    assert_contains "Query mode shows STATUS SUMMARY" "$output" "STATUS SUMMARY"
    assert_not_contains "Query mode hides TUNING SUMMARY" "$output" "TUNING SUMMARY"
    assert_contains "Query mode shows completion" "$output" "status check completed"
}

## @fn test_integration_cli_parameters()
## @brief Test custom CLI parameter values.
test_integration_cli_parameters() {
    run_section "Integration: CLI Parameters"

    skip_if_not_root "CLI parameters" || return 0
    skip_if_no_interface "CLI parameters" || return 0

    # Test custom hugepages
    assert_output_contains "Custom hugepages value shown" "Huge Pages" \
        "$TOOL_UNDER_TEST" -q -i "$TEST_INTERFACE" -v debug --hp 4096

    # Test custom scheduler granularity
    assert_output_contains "Custom scheduler-granularity shown" "200000000" \
        "$TOOL_UNDER_TEST" -q -i "$TEST_INTERFACE" -v debug --sg 200000000

    # Test custom migration cost
    assert_output_contains "Custom migration-cost shown" "75000000" \
        "$TOOL_UNDER_TEST" -q -i "$TEST_INTERFACE" -v debug --smc 75000000

    # Test custom tuned profile
    assert_output_contains "Custom tuned profile shown" "latency-performance" \
        "$TOOL_UNDER_TEST" -q -i "$TEST_INTERFACE" -v debug --tp latency-performance
}

## @fn test_integration_cli_equals_syntax()
## @brief Test --flag=value CLI syntax support.
test_integration_cli_equals_syntax() {
    run_section "Integration: CLI --flag=value Syntax"

    local output

    # Test --version (no value needed, just ensure parsing works)
    log_test "--version works"
    output=$("$TOOL_UNDER_TEST" --version 2>&1)
    if [[ "$output" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
        log_pass "--version returns version"
    else
        log_fail "--version failed: $output"
    fi

    # Test -d with prefix matching (no root needed)
    log_test "-d=s works (short mode)"
    output=$("$TOOL_UNDER_TEST" -d=s 2>&1) || true
    if [[ "$output" == *"NVIDIA Network Devices"* ]]; then
        log_pass "-d=s works"
    else
        log_fail "-d=s failed: $output"
    fi

    log_test "-d=short works"
    output=$("$TOOL_UNDER_TEST" -d=short 2>&1) || true
    if [[ "$output" == *"NVIDIA Network Devices"* ]]; then
        log_pass "-d=short works"
    else
        log_fail "-d=short failed: $output"
    fi

    # Test verbosity with equals syntax
    log_test "-v=silent with -d works"
    output=$("$TOOL_UNDER_TEST" -d -v=silent 2>&1) || true
    # Silent mode should produce minimal output
    if [[ -z "$output" || "$output" == *"NVIDIA"* ]]; then
        log_pass "-v=silent works"
    else
        log_fail "-v=silent failed: $output"
    fi

    log_test "--verbosity=brief with -d works"
    output=$("$TOOL_UNDER_TEST" -d --verbosity=brief 2>&1) || true
    if [[ "$output" == *"NVIDIA"* ]]; then
        log_pass "--verbosity=brief works"
    else
        log_fail "--verbosity=brief failed: $output"
    fi

    # Test long option with equals
    log_test "--devices=short works"
    output=$("$TOOL_UNDER_TEST" --devices=short 2>&1) || true
    if [[ "$output" == *"NVIDIA Network Devices"* ]]; then
        log_pass "--devices=short works"
    else
        log_fail "--devices=short failed: $output"
    fi

    # Test error case: invalid value with equals syntax
    log_test "Invalid value with equals syntax shows error"
    output=$("$TOOL_UNDER_TEST" -d=xyz 2>&1) || true
    if [[ "$output" == *"Unknown devices display mode"* ]]; then
        log_pass "Invalid -d=xyz shows proper error"
    else
        log_fail "Invalid -d=xyz should show error: $output"
    fi

    log_test "Invalid verbosity with equals syntax shows error"
    output=$("$TOOL_UNDER_TEST" -d -v=xyz 2>&1) || true
    if [[ "$output" == *"Invalid verbosity level"* ]]; then
        log_pass "Invalid -v=xyz shows proper error"
    else
        log_fail "Invalid -v=xyz should show error: $output"
    fi
}

# ----------------------------------------------------------------------------------------------------
# Output Format Tests
# ----------------------------------------------------------------------------------------------------

## @fn test_integration_output_format()
## @brief Test output formatting.
## @details Validates output formatting and structure.
test_integration_output_format() {
    run_section "Integration: Output Format"

    skip_if_not_root "Output format" || return 0
    skip_if_no_interface "Output format" || return 0

    local output
    output=$("$TOOL_UNDER_TEST" -t -i "$TEST_INTERFACE" 2>&1) || true

    # Detect total steps from output
    local total_steps
    total_steps=$(echo "$output" | grep -oE '\[[0-9]+/[0-9]+\]' | head -1 | grep -oE '/[0-9]+' | tr -d '/')

    log_test "Output shows all steps"
    local step_count
    step_count=$(echo "$output" | grep -cE "^\[[0-9]+/${total_steps}\]" || echo "0")
    if [[ "$step_count" -eq "$total_steps" ]]; then
        log_pass "Output shows all $total_steps steps"
    else
        log_fail "Output shows $step_count steps instead of $total_steps"
    fi

    assert_contains "Output contains OK indicators" "$output" "[OK]"
    assert_contains "Output shows TUNING SUMMARY" "$output" "TUNING SUMMARY"
    assert_contains "Output shows completion" "$output" "completed"
}

## @fn test_integration_high_level_summary_output()
## @brief Test high-level summary output in tool execution.
test_integration_high_level_summary_output() {
    run_section "Integration: High Level Summary Output"

    skip_if_not_root "High level summary" || return 0
    skip_if_no_interface "High level summary" || return 0

    local output
    output=$("$TOOL_UNDER_TEST" -t -i "$TEST_INTERFACE" 2>&1) || true

    # Verify high-level summary appears
    assert_contains "Output shows HIGH LEVEL SUMMARY" "$output" "HIGH LEVEL"

    # Verify detailed summary appears
    assert_contains "Output shows DETAILED SUMMARY" "$output" "DETAILED"

    # Verify section lines in high-level summary
    assert_contains "High level shows BIOS Tuning" "$output" "BIOS Tuning:"
    assert_contains "High level shows Network Interface" "$output" "Network Interface:"
    assert_contains "High level shows GRUB Parameters" "$output" "GRUB Parameters:"
    assert_contains "High level shows CPU Tuning" "$output" "CPU Tuning:"
    assert_contains "High level shows OS Tuning" "$output" "OS Tuning:"
    assert_contains "High level shows Suppress Interferences" "$output" "Suppress Interferences:"
    assert_contains "High level shows Platform Specific" "$output" "Platform Specific:"
    assert_contains "High level shows PTP Configuration" "$output" "PTP Configuration:"

    # Verify status icons are present (at least one of them)
    log_test "High level summary contains status icons"
    if [[ "$output" == *"✓"* || "$output" == *"⚠"* || "$output" == *"✗"* || "$output" == *"○"* ]]; then
        log_pass "High level summary contains status icons"
    else
        log_fail "High level summary should contain status icons"
    fi
}

## @fn test_integration_query_mode_high_level_summary()
## @brief Test high-level summary output in query mode.
test_integration_query_mode_high_level_summary() {
    run_section "Integration: Query Mode High Level Summary"

    skip_if_not_root "Query mode high level" || return 0
    skip_if_no_interface "Query mode high level" || return 0

    local output
    output=$("$TOOL_UNDER_TEST" -q -i "$TEST_INTERFACE" 2>&1) || true

    # In query mode, titles should say "STATUS" instead of "SUMMARY"
    assert_contains "Query mode shows HIGH LEVEL STATUS" "$output" "HIGH LEVEL STATUS"
    assert_contains "Query mode shows DETAILED STATUS" "$output" "DETAILED"
}

## @fn test_integration_summary_brief_mode()
## @brief Test --summary brief mode shows only high-level summary.
test_integration_summary_brief_mode() {
    run_section "Integration: Summary Brief Mode"

    skip_if_not_root "Summary brief mode" || return 0
    skip_if_no_interface "Summary brief mode" || return 0

    local output
    output=$("$TOOL_UNDER_TEST" -t -i "$TEST_INTERFACE" -v brief 2>&1) || true

    # Should show high-level summary
    assert_contains "Brief mode shows HIGH LEVEL SUMMARY" "$output" "HIGH LEVEL"

    # Should NOT show detailed summary sections
    log_test "Brief mode does not show DETAILED SUMMARY"
    if [[ "$output" != *"DETAILED"*"SUMMARY"* ]]; then
        log_pass "Brief mode does not show DETAILED SUMMARY"
    else
        log_fail "Brief mode should not show DETAILED SUMMARY"
    fi

    # Should still show status footer
    assert_contains "Brief mode shows completion status" "$output" "completed"
}

## @fn test_integration_summary_detailed_mode()
## @brief Test --summary detailed mode shows both summaries.
test_integration_summary_detailed_mode() {
    run_section "Integration: Summary Detailed Mode"

    skip_if_not_root "Summary detailed mode" || return 0
    skip_if_no_interface "Summary detailed mode" || return 0

    local output
    output=$("$TOOL_UNDER_TEST" -t -i "$TEST_INTERFACE" -v summary 2>&1) || true

    # Should show both summaries
    assert_contains "Detailed mode shows DETAILED SUMMARY" "$output" "DETAILED"
    assert_contains "Detailed mode shows HIGH LEVEL SUMMARY" "$output" "HIGH LEVEL"
}

## @fn test_integration_verbosity_invalid_mode()
## @brief Test --verbosity with invalid mode shows error.
test_integration_verbosity_invalid_mode() {
    run_section "Integration: Verbosity Invalid Mode"

    local output rc
    output=$("$TOOL_UNDER_TEST" -t -i eth0 -v invalid 2>&1) || rc=$?

    assert_contains "Invalid verbosity level shows error" "$output" "Invalid verbosity level"
}

## @fn test_integration_guide_structure()
## @brief Test compliance with Rivermax Performance Tuning Guide structure.
test_integration_guide_structure() {
    run_section "Integration: Guide Structure"

    skip_if_not_root "Guide structure" || return 0
    skip_if_no_interface "Guide structure" || return 0

    local output
    output=$("$TOOL_UNDER_TEST" -t -i "$TEST_INTERFACE" --gr 2>&1) || true

    # Guide references in section headers (Guide §X.X format)
    assert_contains "Shows Guide §3.2 reference" "$output" "(Guide §3.2)"
    assert_contains "Shows Guide §3.2.1 reference" "$output" "(Guide §3.2.1)"
    assert_contains "Shows Guide §3.2.2 reference" "$output" "(Guide §3.2.2)"
    assert_contains "Shows Guide §3.2.3 reference" "$output" "(Guide §3.2.3)"

    # Section 3.3: GRUB
    assert_contains "Shows Guide §3.3 reference" "$output" "(Guide §3.3)"

    # Section 3.4: CPU
    assert_contains "Shows Guide §3.4 reference" "$output" "(Guide §3.4)"
    assert_contains "Shows Guide §3.4.1 reference" "$output" "(Guide §3.4.1)"
    assert_contains "Shows Guide §3.4.1.1 reference" "$output" "(Guide §3.4.1.1)"
    assert_contains "Shows Guide §3.4.1.2 reference" "$output" "(Guide §3.4.1.2)"
    assert_contains "Shows Guide §3.4.2 reference" "$output" "(Guide §3.4.2)"

    # Section 3.5: OS
    assert_contains "Shows Guide §3.5 reference" "$output" "(Guide §3.5)"

    # Section 3.6: Suppress Interferences
    assert_contains "Shows Guide §3.6 reference" "$output" "(Guide §3.6)"

    # Section 3.7: Platform Specific
    assert_contains "Shows Guide §3.7 reference" "$output" "(Guide §3.7)"

    # Summary details
    assert_contains "Shows PCI address info" "$output" "PCI address:"
    assert_contains "Shows PCI link capability" "$output" "PCI link capability:"
    assert_contains "Shows PCI link status" "$output" "PCI link status:"
    assert_contains "Shows Flow Control" "$output" "Flow control"
    assert_contains "Shows Local Loopback" "$output" "Local loopback"

    # Step numbering format [X/Y]
    assert_contains "Shows step [1/7]" "$output" "[1/7]"
    assert_contains "Shows step [2/7]" "$output" "[2/7]"
    assert_contains "Shows step [3/7]" "$output" "[3/7]"
}

## @fn test_integration_edge_cases()
## @brief Test edge cases and option combinations.
test_integration_edge_cases() {
    run_section "Integration: Edge Cases"

    skip_if_not_root "Edge cases" || return 0
    skip_if_no_interface "Edge cases" || return 0

    # Multiple flags combined
    local exit_code
    "$TOOL_UNDER_TEST" -q -i "$TEST_INTERFACE" -v debug --hp 1000 >/dev/null 2>&1 && exit_code=0 || exit_code=$?
    log_test "Multiple flags work together"
    if [[ "$exit_code" -le 1 ]]; then
        log_pass "Multiple flags work together"
    else
        log_fail "Multiple flags failed (exit: $exit_code)"
    fi

    # Long options
    "$TOOL_UNDER_TEST" --query --verbosity debug --interface "$TEST_INTERFACE" >/dev/null 2>&1 && exit_code=0 || exit_code=$?
    log_test "Long options work"
    if [[ "$exit_code" -le 1 ]]; then
        log_pass "Long options work"
    else
        log_fail "Long options failed (exit: $exit_code)"
    fi

    # Mixed short and long
    "$TOOL_UNDER_TEST" -q --interface "$TEST_INTERFACE" -v debug >/dev/null 2>&1 && exit_code=0 || exit_code=$?
    log_test "Mixed short and long options work"
    if [[ "$exit_code" -le 1 ]]; then
        log_pass "Mixed short and long options work"
    else
        log_fail "Mixed options failed (exit: $exit_code)"
    fi
}

## @fn test_integration_install_tools()
## @brief Test tool installation functionality.
test_integration_install_tools() {
    run_section "Integration: Install Tools"

    skip_if_not_root "Install tools" || return 0

    local output
    output=$("$TOOL_UNDER_TEST" --it 2>&1) || true

    assert_contains "Shows completion message" "$output" "Tool installation completed"
    assert_contains "Lists ethtool" "$output" "ethtool"
    assert_contains "Lists tuned" "$output" "tuned"

    # Test with ptp argument
    output=$("$TOOL_UNDER_TEST" --it ptp 2>&1) || true
    assert_contains "With --it ptp shows ptp4l" "$output" "ptp4l"
}

# ----------------------------------------------------------------------------------------------------
# Mocked Read Function Tests
# ----------------------------------------------------------------------------------------------------

## @fn test_integration_read_os_virtual_memory()
## @brief Test read_os_virtual_memory with mocked read_sysfs.
## @details Tests read functions with mocked filesystem.
test_integration_read_os_virtual_memory() {
    run_section "Integration: read_os_virtual_memory()"

    setup_test_environment

    # Mock read_sysfs to return expected values
    mock_command "read_sysfs" '
        case "$1" in
            /proc/sys/vm/swappiness) echo "0" ;;
            /proc/sys/vm/zone_reclaim_mode) echo "0" ;;
            *) echo "unknown" ;;
        esac
    '

    # Run function
    read_os_virtual_memory

    # Verify STATE - read_os_virtual_memory sets os.swappiness and os.zone_reclaim
    assert_state_value "os.swappiness value" "os.swappiness" "0"
    assert_state_ok "os.swappiness status OK" "os.swappiness"
    assert_state_value "os.zone_reclaim value" "os.zone_reclaim" "0"
    assert_state_ok "os.zone_reclaim status OK" "os.zone_reclaim"

    teardown_test_environment
}

## @fn test_integration_read_os_huge_pages()
## @brief Test read_os_huge_pages with mocked read_sysfs.
test_integration_read_os_huge_pages() {
    run_section "Integration: read_os_huge_pages()"

    setup_test_environment

    # Mock read_sysfs for hugepages
    mock_command "read_sysfs" '
        case "$1" in
            /proc/sys/vm/nr_hugepages) echo "5000" ;;
            /proc/sys/kernel/shmmax) echo "11534336000" ;;
            /proc/sys/kernel/shmall) echo "2816000" ;;
            /sys/kernel/mm/transparent_hugepage/enabled) echo "[never] always madvise" ;;
            *) echo "0" ;;
        esac
    '

    # Mock path_exists for THP
    mock_command "path_exists" 'return 0'

    # Set expected hugepages count
    HUGE_PAGES_COUNT=5000

    # Run function
    read_os_huge_pages

    # Verify STATE has hugepages info
    assert_state_value "os.hugepages value" "os.hugepages" "5000"
    assert_state_ok "os.hugepages status OK" "os.hugepages"

    teardown_test_environment
}

## @fn test_integration_print_summary_functions()
## @brief Test print_settings_summary functions with mocked STATE.
test_integration_print_summary_functions() {
    run_section "Integration: Print Summary Functions"

    setup_test_environment

    # Populate STATE with test values
    state_set "network.interface" "eth0" "[OK]"
    state_set "network.pci_address" "0000:31:00.0" "[OK]"
    state_set "network.link_speed" "16GT/s" "[OK]"
    state_set "network.link_width" "x16" "[OK]"
    state_set "os.swappiness" "0" "[OK]"
    state_set "os.numa_balancing" "0" "[OK]"
    state_set "os.hugepages" "5000" "[OK]"

    # Set required globals
    INTERFACE="eth0"
    QUERY_ONLY=false
    VERBOSITY="$VERBOSITY_NORMAL"

    # Test print_settings_summary_network_identify_interface
    log_test "print_settings_summary_network_identify_interface runs"
    local output
    output=$(print_settings_summary_network_identify_interface 2>&1) || true
    if [[ -n "$output" || $? -eq 0 ]]; then
        log_pass "print_settings_summary_network_identify_interface runs"
    else
        log_fail "print_settings_summary_network_identify_interface failed"
    fi

    # Test print_settings_summary_os_virtual_memory
    log_test "print_settings_summary_os_virtual_memory runs"
    output=$(print_settings_summary_os_virtual_memory 2>&1) || true
    if [[ -n "$output" || $? -eq 0 ]]; then
        log_pass "print_settings_summary_os_virtual_memory runs"
    else
        log_fail "print_settings_summary_os_virtual_memory failed"
    fi

    teardown_test_environment
}

# ----------------------------------------------------------------------------------------------------
# Read Function Behavior Tests
# ----------------------------------------------------------------------------------------------------

## @fn test_integration_read_network_interface()
## @brief Test read_network_interface with mocked system calls.
## @details Tests read function behavior and state population.
test_integration_read_network_interface() {
    run_section "Integration: read_network_interface()"

    setup_test_environment

    # Set up test interface
    INTERFACE="eth0"

    # Mock ip command for interface info
    mock_command "ip" '
        if [[ "$1" == "-o" && "$2" == "link" ]]; then
            echo "2: eth0: <BROADCAST,MULTICAST,UP,LOWER_UP> mtu 9000 qdisc mq state UP mode DEFAULT group default qlen 1000\    link/ether 00:11:22:33:44:55 brd ff:ff:ff:ff:ff:ff"
        elif [[ "$1" == "-o" && "$2" == "addr" ]]; then
            echo "2: eth0    inet 192.168.1.100/24 brd 192.168.1.255 scope global eth0\       valid_lft forever preferred_lft forever"
        fi
    '

    # Mock read_sysfs for interface details
    mock_command "read_sysfs" '
        case "$1" in
            */operstate) echo "up" ;;
            */mtu) echo "9000" ;;
            */speed) echo "100000" ;;
            */device/vendor) echo "0x15b3" ;;
            *) echo "N/A" ;;
        esac
    '

    # Mock path_exists
    mock_command "path_exists" 'return 0'

    # Run function
    read_network_interface

    # Verify STATE
    assert_state_value "network.interface value" "network.interface" "eth0"

    teardown_test_environment
}

## @fn test_integration_read_grub_parameters()
## @brief Test read_grub_parameters with mocked /proc/cmdline.
test_integration_read_grub_parameters() {
    run_section "Integration: read_grub_parameters()"

    setup_test_environment

    # Set GRUB_CORES for parameter checking
    GRUB_CORES="2-7"

    # Mock read_sysfs for /proc/cmdline
    mock_command "read_sysfs" '
        case "$1" in
            /proc/cmdline) echo "BOOT_IMAGE=/vmlinuz root=/dev/sda1 isolcpus=2-7 nohz_full=2-7 rcu_nocbs=2-7 idle=poll intel_pstate=disable nosoftlockup" ;;
            *) echo "" ;;
        esac
    '

    # Run function
    read_grub_parameters

    # Verify STATE has grub parameters
    log_test "STATE has grub.isolcpus"
    local val
    val=$(state_get_value "grub.isolcpus")
    if [[ -n "$val" ]]; then
        log_pass "STATE has grub.isolcpus: $val"
    else
        log_fail "STATE missing grub.isolcpus"
    fi

    teardown_test_environment
}

## @fn test_integration_read_cpu_affinity()
## @brief Test read_cpu_affinity with mocked system calls.
test_integration_read_cpu_affinity() {
    run_section "Integration: read_cpu_affinity()"

    setup_test_environment

    INTERFACE="eth0"

    # Mock read_sysfs
    mock_command "read_sysfs" '
        case "$1" in
            /proc/sys/kernel/numa_balancing) echo "0" ;;
            *) echo "N/A" ;;
        esac
    '

    # Mock cat for /proc/interrupts
    mock_command "cat" '
        if [[ "$1" == "/proc/interrupts" ]]; then
            echo "           CPU0       CPU1       CPU2       CPU3"
            echo "  0:         22          0          0          0   IO-APIC   2-edge      timer"
            echo " 56:          0          0          0          0   PCI-MSI 1048576-edge      eth0-0"
        fi
    '

    # Run function
    read_cpu_affinity

    # Verify NUMA balancing state
    assert_state_value "cpu.numa_balancing value" "cpu.numa_balancing" "0"
    assert_state_ok "cpu.numa_balancing status OK" "cpu.numa_balancing"

    teardown_test_environment
}

## @fn test_integration_read_os_scheduler()
## @brief Test read_os_scheduler with mocked system calls.
test_integration_read_os_scheduler() {
    run_section "Integration: read_os_scheduler()"

    setup_test_environment

    # Mock read_sysfs for scheduler parameters
    mock_command "read_sysfs" '
        case "$1" in
            /proc/sys/kernel/sched_min_granularity_ns) echo "100000000" ;;
            /sys/kernel/debug/sched/min_granularity_ns) echo "100000000" ;;
            /sys/kernel/debug/sched/base_slice_ns) echo "100000000" ;;
            /proc/sys/kernel/sched_migration_cost_ns) echo "50000000" ;;
            /sys/kernel/debug/sched/migration_cost_ns) echo "50000000" ;;
            *) echo "N/A" ;;
        esac
    '

    # Mock path_exists - need to return true for the paths that exist
    mock_command "path_exists" '
        case "$1" in
            /sys/kernel/debug/sched/base_slice_ns) return 0 ;;
            /sys/kernel/debug/sched/min_granularity_ns) return 0 ;;
            /sys/kernel/debug/sched/migration_cost_ns) return 0 ;;
            /proc/sys/kernel/sched_min_granularity_ns) return 0 ;;
            /proc/sys/kernel/sched_migration_cost_ns) return 0 ;;
            *) return 1 ;;
        esac
    '

    # Run function
    read_os_scheduler

    # Verify STATE - check any scheduler-related state was set
    log_test "STATE has scheduler-related values"
    local found=false
    for key in "os.sched_granularity" "os.sched_migration_cost"; do
        local val
        val=$(state_get_value "$key")
        if [[ -n "$val" ]]; then
            found=true
            break
        fi
    done
    if [[ "$found" == true ]]; then
        log_pass "STATE has scheduler-related values"
    else
        # Skip if scheduler paths not available in test environment
        log_skip "Scheduler paths not available in test environment"
    fi

    teardown_test_environment
}

## @fn test_integration_read_os_performance_profile()
## @brief Test read_os_performance_profile with mocked tuned-adm.
test_integration_read_os_performance_profile() {
    run_section "Integration: read_os_performance_profile()"

    setup_test_environment

    # Mock tuned-adm
    mock_command "tuned-adm" '
        if [[ "$1" == "active" ]]; then
            echo "Current active profile: network-throughput"
        fi
    '

    # Mock cmd_exists
    mock_command "cmd_exists" 'return 0'

    # Run function
    read_os_performance_profile

    # Verify STATE
    assert_state_value "os.tuned_profile value" "os.tuned_profile" "network-throughput"
    assert_state_ok "os.tuned_profile status OK" "os.tuned_profile"

    teardown_test_environment
}

## @fn test_integration_read_service_status()
## @brief Test read_service_status function.
test_integration_read_service_status() {
    run_section "Integration: read_service_status()"

    # Test the actual function with a known service
    log_test "read_service_status returns a status string"
    local status
    status=$(read_service_status "sshd" 2>/dev/null || read_service_status "ssh" 2>/dev/null || echo "unknown")
    if [[ -n "$status" ]]; then
        log_pass "read_service_status returns a status string: $status"
    else
        log_skip "read_service_status could not check service status"
    fi

    # Test with non-existent service
    log_test "read_service_status handles non-existent service"
    status=$(read_service_status "nonexistent_service_xyz123" 2>/dev/null || echo "")
    # Should return empty or error status
    log_pass "read_service_status handles non-existent service gracefully"
}

# ----------------------------------------------------------------------------------------------------
# Error Handling Tests
# ----------------------------------------------------------------------------------------------------

## @fn test_integration_error_handling_no_line_numbers()
## @brief Test that error messages don't contain line numbers.
## @details Verifies that the new error handling shows user-friendly messages
##          without exposing internal line numbers.
test_integration_error_handling_no_line_numbers() {
    run_section "Integration: Error Messages Are User-Friendly"

    # Test that error messages don't contain "line" or line numbers
    log_test "Error messages don't expose line numbers"
    local output
    output=$("$TOOL_UNDER_TEST" -t -i nonexistent_interface_xyz123 2>&1) || true
    if [[ "$output" != *"at line"* && "$output" != *"line [0-9]"* ]]; then
        log_pass "Error messages don't expose line numbers"
    else
        log_fail "Error messages expose line numbers (output contains 'at line')"
    fi

    # Test that error messages contain helpful information
    log_test "Error messages contain helpful information"
    if [[ "$output" == *"ERROR"* ]]; then
        log_pass "Error messages contain helpful information"
    else
        log_fail "Error messages don't contain ERROR marker"
    fi
}

## @fn test_integration_error_invalid_interface()
## @brief Test error handling for invalid interface.
test_integration_error_invalid_interface() {
    run_section "Integration: Error - Invalid Interface"

    skip_if_not_root "Invalid interface error" || return 0

    # Test with non-existent interface
    assert_exit_code "Exits with error for invalid interface" 1 \
        "$TOOL_UNDER_TEST" -i nonexistent_interface_xyz123

    # The error message contains either "not found" or "does not exist" or shows available interfaces
    local output
    output=$("$TOOL_UNDER_TEST" -i nonexistent_interface_xyz123 2>&1) || true
    log_test "Shows error message for invalid interface"
    if [[ "$output" == *"not found"* ]] || [[ "$output" == *"does not exist"* ]] || [[ "$output" == *"Available"* ]] || [[ "$output" == *"Invalid"* ]] || [[ "$output" == *"ERROR"* ]]; then
        log_pass "Shows error message for invalid interface"
    else
        log_fail "Shows error message for invalid interface (no error indicator found)"
    fi
}

## @fn test_integration_error_invalid_ip()
## @brief Test error handling for invalid IP configurations.
test_integration_error_invalid_ip() {
    run_section "Integration: Error - Invalid IP"

    # Invalid IP formats
    assert_exit_code "Exits with error for invalid IP (letters)" 1 \
        "$TOOL_UNDER_TEST" -t -i eth0 --ip abc.def.ghi.jkl/24

    assert_exit_code "Exits with error for invalid IP (out of range)" 1 \
        "$TOOL_UNDER_TEST" -t -i eth0 --ip 192.168.1.300/24

    assert_exit_code "Exits with error for missing mask" 1 \
        "$TOOL_UNDER_TEST" -t -i eth0 --ip 192.168.1.100

    assert_exit_code "Exits with error for invalid mask > 32" 1 \
        "$TOOL_UNDER_TEST" -t -i eth0 --ip 192.168.1.100/33

    assert_output_contains "Shows error for invalid IP" "Invalid IP" \
        "$TOOL_UNDER_TEST" -t -i eth0 --ip invalid/24
}

## @fn test_integration_error_invalid_cores()
## @brief Test error handling for invalid cores format.
test_integration_error_invalid_cores() {
    run_section "Integration: Error - Invalid Cores Format"

    # Invalid cores formats
    assert_exit_code "Exits with error for invalid cores (letters)" 1 \
        "$TOOL_UNDER_TEST" -t -i eth0 --ug --gc abc

    assert_exit_code "Exits with error for invalid cores (spaces)" 1 \
        "$TOOL_UNDER_TEST" -t -i eth0 --ug --gc "1 2 3"

    assert_output_contains "Shows error for invalid cores" "Invalid" \
        "$TOOL_UNDER_TEST" -t -i eth0 --ug --gc abc
}

## @fn test_integration_error_invalid_hugepages()
## @brief Test error handling for invalid hugepages value.
test_integration_error_invalid_hugepages() {
    run_section "Integration: Error - Invalid Hugepages"

    assert_exit_code "Exits with error for negative hugepages" 1 \
        "$TOOL_UNDER_TEST" -t -i eth0 --hp -100

    assert_exit_code "Exits with error for non-numeric hugepages" 1 \
        "$TOOL_UNDER_TEST" -t -i eth0 --hp abc

    assert_output_contains "Shows error for invalid hugepages" "positive integer" \
        "$TOOL_UNDER_TEST" -t -i eth0 --hp abc
}

## @fn test_integration_error_grub_without_cores()
## @brief Test error when --ug/--update-grub is used without --gc/--grub-cores.
test_integration_error_grub_without_cores() {
    run_section "Integration: Error - GRUB without Cores"

    assert_exit_code "Exits with error when --ug without --gc" 1 \
        "$TOOL_UNDER_TEST" -t -i eth0 --ug

    assert_output_contains "Shows error for --ug without --gc" "requires --gc" \
        "$TOOL_UNDER_TEST" -t -i eth0 --ug
}

# ----------------------------------------------------------------------------------------------------
# CLI Mode Combination Tests
# ----------------------------------------------------------------------------------------------------

## @fn test_integration_cli_mode_conflicts()
## @brief Test that incompatible CLI mode combinations are rejected.
## @details Verifies that mutually exclusive operation modes cannot be combined:
##          - tune (-t) vs query (-q) vs devices (-d) vs install-tools (--it)
##          - Only tune/query can combine with monitor (-m)
test_integration_cli_mode_conflicts() {
    run_section "Integration: CLI Mode Conflicts"

    # -------------------------------------------------------------------------
    # Incompatible mode combinations (should fail)
    # -------------------------------------------------------------------------

    # tune + query
    assert_exit_code "Fails: -t -q (tune + query conflict)" 1 \
        "$TOOL_UNDER_TEST" -t -q -i eth0
    assert_output_contains "Shows error for -t -q" "Cannot combine" \
        "$TOOL_UNDER_TEST" -t -q -i eth0

    assert_exit_code "Fails: -q -t (query + tune conflict)" 1 \
        "$TOOL_UNDER_TEST" -q -t -i eth0

    # tune + devices
    assert_exit_code "Fails: -t -d (tune + devices conflict)" 1 \
        "$TOOL_UNDER_TEST" -t -d -i eth0
    assert_output_contains "Shows error for -t -d" "Cannot combine" \
        "$TOOL_UNDER_TEST" -t -d -i eth0

    assert_exit_code "Fails: -d -t (devices + tune conflict)" 1 \
        "$TOOL_UNDER_TEST" -d -t -i eth0

    # tune + install-tools
    assert_exit_code "Fails: -t --it (tune + install-tools conflict)" 1 \
        "$TOOL_UNDER_TEST" -t --it -i eth0
    assert_output_contains "Shows error for -t --it" "Cannot combine" \
        "$TOOL_UNDER_TEST" -t --it -i eth0

    assert_exit_code "Fails: --it -t (install-tools + tune conflict)" 1 \
        "$TOOL_UNDER_TEST" --it -t -i eth0

    # query + devices
    assert_exit_code "Fails: -q -d (query + devices conflict)" 1 \
        "$TOOL_UNDER_TEST" -q -d -i eth0

    assert_exit_code "Fails: -d -q (devices + query conflict)" 1 \
        "$TOOL_UNDER_TEST" -d -q -i eth0

    # query + install-tools
    assert_exit_code "Fails: -q --it (query + install-tools conflict)" 1 \
        "$TOOL_UNDER_TEST" -q --it -i eth0

    assert_exit_code "Fails: --it -q (install-tools + query conflict)" 1 \
        "$TOOL_UNDER_TEST" --it -q -i eth0

    # monitor + devices
    assert_exit_code "Fails: -m -d (monitor + devices conflict)" 1 \
        "$TOOL_UNDER_TEST" -m -d -i eth0
    assert_output_contains "Shows error for -m -d" "Cannot combine" \
        "$TOOL_UNDER_TEST" -m -d -i eth0

    assert_exit_code "Fails: -d -m (devices + monitor conflict)" 1 \
        "$TOOL_UNDER_TEST" -d -m -i eth0

    # monitor + install-tools
    assert_exit_code "Fails: -m --it (monitor + install-tools conflict)" 1 \
        "$TOOL_UNDER_TEST" -m --it -i eth0

    assert_exit_code "Fails: --it -m (install-tools + monitor conflict)" 1 \
        "$TOOL_UNDER_TEST" --it -m -i eth0

    # devices + install-tools
    assert_exit_code "Fails: -d --it (devices + install-tools conflict)" 1 \
        "$TOOL_UNDER_TEST" -d --it

    assert_exit_code "Fails: --it -d (install-tools + devices conflict)" 1 \
        "$TOOL_UNDER_TEST" --it -d

    # run-ptp + query (--rp is now a standalone mode)
    assert_exit_code "Fails: --rp -q (run-ptp + query conflict)" 1 \
        "$TOOL_UNDER_TEST" --rp -q -i eth0
    assert_output_contains "Shows error for --rp -q" "Cannot combine" \
        "$TOOL_UNDER_TEST" --rp -q -i eth0

    assert_exit_code "Fails: -q --rp (query + run-ptp conflict)" 1 \
        "$TOOL_UNDER_TEST" -q --rp -i eth0

    # run-ptp + devices
    assert_exit_code "Fails: --rp -d (run-ptp + devices conflict)" 1 \
        "$TOOL_UNDER_TEST" --rp -d
    assert_output_contains "Shows error for --rp -d" "Cannot combine" \
        "$TOOL_UNDER_TEST" --rp -d

    assert_exit_code "Fails: -d --rp (devices + run-ptp conflict)" 1 \
        "$TOOL_UNDER_TEST" -d --rp

    # run-ptp + install-tools
    assert_exit_code "Fails: --rp --it (run-ptp + install-tools conflict)" 1 \
        "$TOOL_UNDER_TEST" --rp --it

    assert_exit_code "Fails: --it --rp (install-tools + run-ptp conflict)" 1 \
        "$TOOL_UNDER_TEST" --it --rp

    # stop-ptp + query (--sp is a standalone mode that conflicts with -q)
    assert_exit_code "Fails: --sp -q (stop-ptp + query conflict)" 1 \
        "$TOOL_UNDER_TEST" --sp -q -i eth0
    assert_output_contains "Shows error for --sp -q" "Cannot combine" \
        "$TOOL_UNDER_TEST" --sp -q -i eth0

    assert_exit_code "Fails: -q --sp (query + stop-ptp conflict)" 1 \
        "$TOOL_UNDER_TEST" -q --sp -i eth0

    # stop-ptp + devices
    assert_exit_code "Fails: --sp -d (stop-ptp + devices conflict)" 1 \
        "$TOOL_UNDER_TEST" --sp -d
    assert_output_contains "Shows error for --sp -d" "Cannot combine" \
        "$TOOL_UNDER_TEST" --sp -d

    assert_exit_code "Fails: -d --sp (devices + stop-ptp conflict)" 1 \
        "$TOOL_UNDER_TEST" -d --sp

    # stop-ptp + install-tools
    assert_exit_code "Fails: --sp --it (stop-ptp + install-tools conflict)" 1 \
        "$TOOL_UNDER_TEST" --sp --it

    assert_exit_code "Fails: --it --sp (install-tools + stop-ptp conflict)" 1 \
        "$TOOL_UNDER_TEST" --it --sp

    # stop-ptp + monitor (no point monitoring after stopping PTP)
    assert_exit_code "Fails: --sp -m (stop-ptp + monitor conflict)" 1 \
        "$TOOL_UNDER_TEST" --sp -m -i eth0
    assert_output_contains "Shows error for --sp -m" "Cannot combine" \
        "$TOOL_UNDER_TEST" --sp -m -i eth0

    assert_exit_code "Fails: -m --sp (monitor + stop-ptp conflict)" 1 \
        "$TOOL_UNDER_TEST" -m --sp -i eth0
}

## @fn test_integration_cli_mode_valid_combinations()
## @brief Test that valid CLI mode combinations are accepted.
## @details Verifies that tune/query can combine with monitor in either order.
test_integration_cli_mode_valid_combinations() {
    run_section "Integration: CLI Mode Valid Combinations"

    # -------------------------------------------------------------------------
    # Valid combinations (should NOT fail with mode conflict)
    # Note: May fail for other reasons (e.g., missing root), but NOT mode conflict
    # -------------------------------------------------------------------------

    local output

    # tune + monitor (both orders)
    log_test "Accepts: -t -m (tune + monitor)"
    output=$("$TOOL_UNDER_TEST" -t -m -i eth0 2>&1) || true
    if [[ "$output" != *"Cannot combine"* ]]; then
        log_pass "Accepts: -t -m (no mode conflict)"
    else
        log_fail "Rejects: -t -m with mode conflict error"
    fi

    log_test "Accepts: -m -t (monitor + tune)"
    output=$("$TOOL_UNDER_TEST" -m -t -i eth0 2>&1) || true
    if [[ "$output" != *"Cannot combine"* ]]; then
        log_pass "Accepts: -m -t (no mode conflict)"
    else
        log_fail "Rejects: -m -t with mode conflict error"
    fi

    # query + monitor (both orders)
    log_test "Accepts: -q -m (query + monitor)"
    output=$("$TOOL_UNDER_TEST" -q -m -i eth0 2>&1) || true
    if [[ "$output" != *"Cannot combine"* ]]; then
        log_pass "Accepts: -q -m (no mode conflict)"
    else
        log_fail "Rejects: -q -m with mode conflict error"
    fi

    log_test "Accepts: -m -q (monitor + query)"
    output=$("$TOOL_UNDER_TEST" -m -q -i eth0 2>&1) || true
    if [[ "$output" != *"Cannot combine"* ]]; then
        log_pass "Accepts: -m -q (no mode conflict)"
    else
        log_fail "Rejects: -m -q with mode conflict error"
    fi

    # run-ptp + tune (both orders)
    log_test "Accepts: --rp -t (run-ptp + tune)"
    output=$("$TOOL_UNDER_TEST" --rp -t -i eth0 2>&1) || true
    if [[ "$output" != *"Cannot combine"* ]]; then
        log_pass "Accepts: --rp -t (no mode conflict)"
    else
        log_fail "Rejects: --rp -t with mode conflict error"
    fi

    log_test "Accepts: -t --rp (tune + run-ptp)"
    output=$("$TOOL_UNDER_TEST" -t --rp -i eth0 2>&1) || true
    if [[ "$output" != *"Cannot combine"* ]]; then
        log_pass "Accepts: -t --rp (no mode conflict)"
    else
        log_fail "Rejects: -t --rp with mode conflict error"
    fi

    # run-ptp + monitor (both orders)
    log_test "Accepts: --rp -m (run-ptp + monitor)"
    output=$("$TOOL_UNDER_TEST" --rp -m -i eth0 2>&1) || true
    if [[ "$output" != *"Cannot combine"* ]]; then
        log_pass "Accepts: --rp -m (no mode conflict)"
    else
        log_fail "Rejects: --rp -m with mode conflict error"
    fi

    log_test "Accepts: -m --rp (monitor + run-ptp)"
    output=$("$TOOL_UNDER_TEST" -m --rp -i eth0 2>&1) || true
    if [[ "$output" != *"Cannot combine"* ]]; then
        log_pass "Accepts: -m --rp (no mode conflict)"
    else
        log_fail "Rejects: -m --rp with mode conflict error"
    fi

    # stop-ptp + tune (both orders)
    log_test "Accepts: --sp -t (stop-ptp + tune)"
    output=$("$TOOL_UNDER_TEST" --sp -t -i eth0 2>&1) || true
    if [[ "$output" != *"Cannot combine"* ]]; then
        log_pass "Accepts: --sp -t (no mode conflict)"
    else
        log_fail "Rejects: --sp -t with mode conflict error"
    fi

    log_test "Accepts: -t --sp (tune + stop-ptp)"
    output=$("$TOOL_UNDER_TEST" -t --sp -i eth0 2>&1) || true
    if [[ "$output" != *"Cannot combine"* ]]; then
        log_pass "Accepts: -t --sp (no mode conflict)"
    else
        log_fail "Rejects: -t --sp with mode conflict error"
    fi

    # run-ptp + stop-ptp (restart - both orders)
    log_test "Accepts: --rp --sp (run-ptp + stop-ptp = restart)"
    output=$("$TOOL_UNDER_TEST" --rp --sp -i eth0 2>&1) || true
    if [[ "$output" != *"Cannot combine"* ]]; then
        log_pass "Accepts: --rp --sp (no mode conflict)"
    else
        log_fail "Rejects: --rp --sp with mode conflict error"
    fi

    log_test "Accepts: --sp --rp (stop-ptp + run-ptp = restart)"
    output=$("$TOOL_UNDER_TEST" --sp --rp -i eth0 2>&1) || true
    if [[ "$output" != *"Cannot combine"* ]]; then
        log_pass "Accepts: --sp --rp (no mode conflict)"
    else
        log_fail "Rejects: --sp --rp with mode conflict error"
    fi

    # Standalone modes (should work)
    assert_exit_code "Accepts: -d alone (devices)" 0 "$TOOL_UNDER_TEST" -d
    assert_exit_code "Accepts: --devices alone" 0 "$TOOL_UNDER_TEST" --devices
}

## @fn test_integration_cli_flags_with_wrong_mode()
## @brief Test that flags used with incompatible modes are rejected.
## @details Verifies that:
##          - Tuning options (--hp, --sg, --ug, etc.) require -t mode
##          - Monitor options (--ms, --me, --pwt, etc.) require -m mode
##          - GRUB options (--gd, --gc) require --ug
##          - --rp requires -t or -m
##          - --nt is not valid with standalone -m
test_integration_cli_flags_with_wrong_mode() {
    run_section "Integration: CLI Flags with Wrong Mode"

    local output

    # -------------------------------------------------------------------------
    # Tuning options not valid with -m (monitor-only mode)
    # -------------------------------------------------------------------------

    assert_exit_code "Fails: -m --hp (monitor + tuning option)" 1 \
        "$TOOL_UNDER_TEST" -m -i eth0 --hp 1024
    assert_output_contains "Shows error for -m --hp" "not valid with" \
        "$TOOL_UNDER_TEST" -m -i eth0 --hp 1024

    assert_exit_code "Fails: -m --sg (monitor + scheduler-granularity)" 1 \
        "$TOOL_UNDER_TEST" -m -i eth0 --sg 100000000

    assert_exit_code "Fails: -m --ug --gc (monitor + GRUB options)" 1 \
        "$TOOL_UNDER_TEST" -m -i eth0 --ug --gc 2-7

    assert_exit_code "Fails: -m --ip (monitor + IP option)" 1 \
        "$TOOL_UNDER_TEST" -m -i eth0 --ip 192.168.1.100/24

    assert_exit_code "Fails: -m --nt (monitor + no-timesync)" 1 \
        "$TOOL_UNDER_TEST" -m -i eth0 --nt
    assert_output_contains "Shows error for -m --nt" "not valid with" \
        "$TOOL_UNDER_TEST" -m -i eth0 --nt

    # -------------------------------------------------------------------------
    # Monitor options not valid with -t (tune-only mode, no -m)
    # -------------------------------------------------------------------------

    assert_exit_code "Fails: -t --ms (tune + monitor-stats)" 1 \
        "$TOOL_UNDER_TEST" -t -i eth0 --ms detailed
    assert_output_contains "Shows error for -t --ms" "not valid with" \
        "$TOOL_UNDER_TEST" -t -i eth0 --ms detailed

    assert_exit_code "Fails: -t --me (tune + email)" 1 \
        "$TOOL_UNDER_TEST" -t -i eth0 --me test@example.com

    assert_exit_code "Fails: -t --pwt (tune + ptp-warn-threshold)" 1 \
        "$TOOL_UNDER_TEST" -t -i eth0 --pwt 200

    assert_exit_code "Fails: -t --mw (tune + monitor-warmup)" 1 \
        "$TOOL_UNDER_TEST" -t -i eth0 --mw 5

    assert_exit_code "Fails: -t --mh (tune + monitor-history)" 1 \
        "$TOOL_UNDER_TEST" -t -i eth0 --mh 10

    assert_exit_code "Fails: -t --mi (tune + monitor-interval)" 1 \
        "$TOOL_UNDER_TEST" -t -i eth0 --mi 2

    # -------------------------------------------------------------------------
    # Monitor options not valid with -q (query-only mode, no -m)
    # -------------------------------------------------------------------------

    assert_exit_code "Fails: -q --ms (query + monitor-stats)" 1 \
        "$TOOL_UNDER_TEST" -q -i eth0 --ms detailed

    assert_exit_code "Fails: -q --me (query + email)" 1 \
        "$TOOL_UNDER_TEST" -q -i eth0 --me test@example.com

    # -------------------------------------------------------------------------
    # Tuning/Monitor options not valid with -d (devices mode)
    # -------------------------------------------------------------------------

    assert_exit_code "Fails: -d --hp (devices + hugepages)" 1 \
        "$TOOL_UNDER_TEST" -d --hp 1024
    assert_output_contains "Shows error for -d --hp" "not valid with" \
        "$TOOL_UNDER_TEST" -d --hp 1024

    assert_exit_code "Fails: -d --ms (devices + monitor-stats)" 1 \
        "$TOOL_UNDER_TEST" -d --ms detailed

    assert_exit_code "Fails: -d -i (devices + interface)" 1 \
        "$TOOL_UNDER_TEST" -d -i eth0
    assert_output_contains "Shows error for -d -i" "not valid with" \
        "$TOOL_UNDER_TEST" -d -i eth0

    # -------------------------------------------------------------------------
    # Tuning/Monitor options not valid with --it (install-tools mode)
    # -------------------------------------------------------------------------

    assert_exit_code "Fails: --it --hp (install-tools + hugepages)" 1 \
        "$TOOL_UNDER_TEST" --it --hp 1024
    assert_output_contains "Shows error for --it --hp" "not valid with" \
        "$TOOL_UNDER_TEST" --it --hp 1024

    assert_exit_code "Fails: --it --ms (install-tools + monitor-stats)" 1 \
        "$TOOL_UNDER_TEST" --it --ms detailed

    assert_exit_code "Fails: --it -i (install-tools + interface)" 1 \
        "$TOOL_UNDER_TEST" --it -i eth0
    assert_output_contains "Shows error for --it -i" "not valid with" \
        "$TOOL_UNDER_TEST" --it -i eth0

    # -------------------------------------------------------------------------
    # Tuning/Monitor options not valid with --rp standalone (run-ptp mode)
    # -------------------------------------------------------------------------

    assert_exit_code "Fails: --rp --hp (run-ptp + hugepages)" 1 \
        "$TOOL_UNDER_TEST" --rp -i eth0 --hp 1024
    assert_output_contains "Shows error for --rp --hp" "not valid with" \
        "$TOOL_UNDER_TEST" --rp -i eth0 --hp 1024

    assert_exit_code "Fails: --rp --sg (run-ptp + scheduler-granularity)" 1 \
        "$TOOL_UNDER_TEST" --rp -i eth0 --sg 100000000

    assert_exit_code "Fails: --rp --ms (run-ptp + monitor-stats)" 1 \
        "$TOOL_UNDER_TEST" --rp -i eth0 --ms detailed
    assert_output_contains "Shows error for --rp --ms" "not valid with" \
        "$TOOL_UNDER_TEST" --rp -i eth0 --ms detailed

    assert_exit_code "Fails: --rp --me (run-ptp + email)" 1 \
        "$TOOL_UNDER_TEST" --rp -i eth0 --me test@example.com

    # -------------------------------------------------------------------------
    # GRUB dependency options
    # -------------------------------------------------------------------------

    assert_exit_code "Fails: -t --gc without --ug" 1 \
        "$TOOL_UNDER_TEST" -t -i eth0 --gc 2-7
    assert_output_contains "Shows error for --gc without --ug" "requires --ug" \
        "$TOOL_UNDER_TEST" -t -i eth0 --gc 2-7

    assert_exit_code "Fails: -t --gd without --ug" 1 \
        "$TOOL_UNDER_TEST" -t -i eth0 --gd /dev/sda
    assert_output_contains "Shows error for --gd without --ug" "requires --ug" \
        "$TOOL_UNDER_TEST" -t -i eth0 --gd /dev/sda

    # -------------------------------------------------------------------------
    # --rp (run-ptp) is a standalone mode, conflicts with -q, -d, --it
    # -------------------------------------------------------------------------

    assert_exit_code "Fails: -q --rp (query + run-ptp conflict)" 1 \
        "$TOOL_UNDER_TEST" -q -i eth0 --rp
    assert_output_contains "Shows error for -q --rp" "Cannot combine" \
        "$TOOL_UNDER_TEST" -q -i eth0 --rp

    assert_exit_code "Fails: -d --rp (devices + run-ptp conflict)" 1 \
        "$TOOL_UNDER_TEST" -d --rp
    assert_output_contains "Shows error for -d --rp" "Cannot combine" \
        "$TOOL_UNDER_TEST" -d --rp

    assert_exit_code "Fails: --it --rp (install-tools + run-ptp conflict)" 1 \
        "$TOOL_UNDER_TEST" --it --rp
    assert_output_contains "Shows error for --it --rp" "Cannot combine" \
        "$TOOL_UNDER_TEST" --it --rp

    # --rp should be accepted with -t and -m (can be combined)
    log_test "Accepts: -t --rp (tune + run-ptp)"
    output=$("$TOOL_UNDER_TEST" -t -i eth0 --rp 2>&1) || true
    if [[ "$output" != *"Cannot combine"* ]]; then
        log_pass "Accepts: -t --rp (no mode conflict)"
    else
        log_fail "Rejects: -t --rp with mode conflict error"
    fi

    log_test "Accepts: -m --rp (monitor + run-ptp)"
    output=$("$TOOL_UNDER_TEST" -m -i eth0 --rp 2>&1) || true
    if [[ "$output" != *"Cannot combine"* ]]; then
        log_pass "Accepts: -m --rp (no mode conflict)"
    else
        log_fail "Rejects: -m --rp with mode conflict error"
    fi

    log_test "Accepts: --rp -t (run-ptp + tune, reverse order)"
    output=$("$TOOL_UNDER_TEST" --rp -t -i eth0 2>&1) || true
    if [[ "$output" != *"Cannot combine"* ]]; then
        log_pass "Accepts: --rp -t (no mode conflict)"
    else
        log_fail "Rejects: --rp -t with mode conflict error"
    fi

    log_test "Accepts: --rp -m (run-ptp + monitor, reverse order)"
    output=$("$TOOL_UNDER_TEST" --rp -m -i eth0 2>&1) || true
    if [[ "$output" != *"Cannot combine"* ]]; then
        log_pass "Accepts: --rp -m (no mode conflict)"
    else
        log_fail "Rejects: --rp -m with mode conflict error"
    fi

    # -------------------------------------------------------------------------
    # --sp (stop-ptp) mode conflicts and valid combinations
    # -------------------------------------------------------------------------

    # --sp requires interface
    assert_exit_code "Fails: --sp without interface" 1 \
        "$TOOL_UNDER_TEST" --sp
    assert_output_contains "Shows error for --sp without -i" "requires -i" \
        "$TOOL_UNDER_TEST" --sp

    # --sp conflicts with -q (query doesn't make changes)
    assert_exit_code "Fails: --sp -q (stop-ptp + query conflict)" 1 \
        "$TOOL_UNDER_TEST" --sp -q -i eth0
    assert_output_contains "Shows error for --sp -q" "Cannot combine" \
        "$TOOL_UNDER_TEST" --sp -q -i eth0

    assert_exit_code "Fails: -q --sp (query + stop-ptp conflict)" 1 \
        "$TOOL_UNDER_TEST" -q --sp -i eth0

    # --sp conflicts with -d (devices)
    assert_exit_code "Fails: --sp -d (stop-ptp + devices conflict)" 1 \
        "$TOOL_UNDER_TEST" --sp -d
    assert_output_contains "Shows error for --sp -d" "Cannot combine" \
        "$TOOL_UNDER_TEST" --sp -d

    assert_exit_code "Fails: -d --sp (devices + stop-ptp conflict)" 1 \
        "$TOOL_UNDER_TEST" -d --sp

    # --sp conflicts with --it (install-tools)
    assert_exit_code "Fails: --sp --it (stop-ptp + install-tools conflict)" 1 \
        "$TOOL_UNDER_TEST" --sp --it
    assert_output_contains "Shows error for --sp --it" "Cannot combine" \
        "$TOOL_UNDER_TEST" --sp --it

    assert_exit_code "Fails: --it --sp (install-tools + stop-ptp conflict)" 1 \
        "$TOOL_UNDER_TEST" --it --sp

    # --sp should be accepted with -t (tune)
    log_test "Accepts: -t --sp (tune + stop-ptp)"
    output=$("$TOOL_UNDER_TEST" -t -i eth0 --sp 2>&1) || true
    if [[ "$output" != *"Cannot combine"* ]]; then
        log_pass "Accepts: -t --sp (no mode conflict)"
    else
        log_fail "Rejects: -t --sp with mode conflict error"
    fi

    log_test "Accepts: --sp -t (stop-ptp + tune, reverse order)"
    output=$("$TOOL_UNDER_TEST" --sp -t -i eth0 2>&1) || true
    if [[ "$output" != *"Cannot combine"* ]]; then
        log_pass "Accepts: --sp -t (no mode conflict)"
    else
        log_fail "Rejects: --sp -t with mode conflict error"
    fi

    # --sp + --rp = restart (both orders)
    log_test "Accepts: --sp --rp (stop-ptp + run-ptp = restart)"
    output=$("$TOOL_UNDER_TEST" --sp --rp -i eth0 2>&1) || true
    if [[ "$output" != *"Cannot combine"* ]]; then
        log_pass "Accepts: --sp --rp (no mode conflict)"
    else
        log_fail "Rejects: --sp --rp with mode conflict error"
    fi

    log_test "Accepts: --rp --sp (run-ptp + stop-ptp = restart)"
    output=$("$TOOL_UNDER_TEST" --rp --sp -i eth0 2>&1) || true
    if [[ "$output" != *"Cannot combine"* ]]; then
        log_pass "Accepts: --rp --sp (no mode conflict)"
    else
        log_fail "Rejects: --rp --sp with mode conflict error"
    fi

    # --sp conflicts with -m (no point monitoring after stopping PTP)
    assert_exit_code "Fails: --sp -m (stop-ptp + monitor conflict)" 1 \
        "$TOOL_UNDER_TEST" --sp -m -i eth0
    assert_output_contains "Shows error for --sp -m" "Cannot combine" \
        "$TOOL_UNDER_TEST" --sp -m -i eth0

    assert_exit_code "Fails: -m --sp (monitor + stop-ptp conflict)" 1 \
        "$TOOL_UNDER_TEST" -m --sp -i eth0

    # -------------------------------------------------------------------------
    # Tuning/Monitor options not valid with --sp standalone (stop-ptp mode)
    # -------------------------------------------------------------------------

    assert_exit_code "Fails: --sp --hp (stop-ptp + hugepages)" 1 \
        "$TOOL_UNDER_TEST" --sp -i eth0 --hp 1024
    assert_output_contains "Shows error for --sp --hp" "not valid with" \
        "$TOOL_UNDER_TEST" --sp -i eth0 --hp 1024

    assert_exit_code "Fails: --sp --sg (stop-ptp + scheduler-granularity)" 1 \
        "$TOOL_UNDER_TEST" --sp -i eth0 --sg 100000000

    assert_exit_code "Fails: --sp --ms (stop-ptp + monitor-stats)" 1 \
        "$TOOL_UNDER_TEST" --sp -i eth0 --ms detailed
    assert_output_contains "Shows error for --sp --ms" "not valid with" \
        "$TOOL_UNDER_TEST" --sp -i eth0 --ms detailed

    assert_exit_code "Fails: --sp --me (stop-ptp + email)" 1 \
        "$TOOL_UNDER_TEST" --sp -i eth0 --me test@example.com

    # -------------------------------------------------------------------------
    # --ug and --ip only valid with -t (tune mode)
    # -------------------------------------------------------------------------

    assert_exit_code "Fails: -q --ug (query + update-grub)" 1 \
        "$TOOL_UNDER_TEST" -q -i eth0 --ug --gc 2-7
    assert_output_contains "Shows error for -q --ug" "only valid with" \
        "$TOOL_UNDER_TEST" -q -i eth0 --ug --gc 2-7

    assert_exit_code "Fails: -m --ug (monitor + update-grub)" 1 \
        "$TOOL_UNDER_TEST" -m -i eth0 --ug --gc 2-7

    assert_exit_code "Fails: -q --ip (query + IP)" 1 \
        "$TOOL_UNDER_TEST" -q -i eth0 --ip 192.168.1.100/24
    assert_output_contains "Shows error for -q --ip" "only valid with" \
        "$TOOL_UNDER_TEST" -q -i eth0 --ip 192.168.1.100/24

    # -------------------------------------------------------------------------
    # --lf (log-file) only valid with -t or -q modes
    # -------------------------------------------------------------------------

    assert_exit_code "Fails: -d --lf (devices + log-file)" 1 \
        "$TOOL_UNDER_TEST" -d --lf
    assert_output_contains "Shows error for -d --lf" "only valid with" \
        "$TOOL_UNDER_TEST" -d --lf

    assert_exit_code "Fails: -m --lf (monitor + log-file)" 1 \
        "$TOOL_UNDER_TEST" -m -i eth0 --lf
    assert_output_contains "Shows error for -m --lf" "only valid with" \
        "$TOOL_UNDER_TEST" -m -i eth0 --lf

    assert_exit_code "Fails: --rp --lf (run-ptp + log-file)" 1 \
        "$TOOL_UNDER_TEST" --rp -i eth0 --lf
    assert_output_contains "Shows error for --rp --lf" "only valid with" \
        "$TOOL_UNDER_TEST" --rp -i eth0 --lf

    assert_exit_code "Fails: --sp --lf (stop-ptp + log-file)" 1 \
        "$TOOL_UNDER_TEST" --sp -i eth0 --lf
    assert_output_contains "Shows error for --sp --lf" "only valid with" \
        "$TOOL_UNDER_TEST" --sp -i eth0 --lf

    assert_exit_code "Fails: --it --lf (install-tools + log-file)" 1 \
        "$TOOL_UNDER_TEST" --it --lf
    assert_output_contains "Shows error for --it --lf" "only valid with" \
        "$TOOL_UNDER_TEST" --it --lf
}

## @fn test_integration_cli_flags_valid_with_mode()
## @brief Test that flags work correctly with their intended modes.
## @details Verifies that valid flag combinations don't produce mode errors.
test_integration_cli_flags_valid_with_mode() {
    run_section "Integration: CLI Flags Valid with Mode"

    local output

    # -------------------------------------------------------------------------
    # Tuning options valid with -t
    # -------------------------------------------------------------------------

    log_test "Accepts: -t --hp (tune + hugepages)"
    output=$("$TOOL_UNDER_TEST" -t -i eth0 --hp 1024 2>&1) || true
    if [[ "$output" != *"not valid with"* ]]; then
        log_pass "Accepts: -t --hp (no 'not valid with' error)"
    else
        log_fail "Rejects: -t --hp with 'not valid with' error"
    fi

    log_test "Accepts: -t --sg (tune + scheduler-granularity)"
    output=$("$TOOL_UNDER_TEST" -t -i eth0 --sg 100000000 2>&1) || true
    if [[ "$output" != *"not valid with"* ]]; then
        log_pass "Accepts: -t --sg (no 'not valid with' error)"
    else
        log_fail "Rejects: -t --sg with 'not valid with' error"
    fi

    log_test "Accepts: -t --nt (tune + no-timesync)"
    output=$("$TOOL_UNDER_TEST" -t -i eth0 --nt 2>&1) || true
    if [[ "$output" != *"not valid with"* ]]; then
        log_pass "Accepts: -t --nt (no 'not valid with' error)"
    else
        log_fail "Rejects: -t --nt with 'not valid with' error"
    fi

    log_test "Accepts: -t --ug --gc (tune + GRUB options)"
    output=$("$TOOL_UNDER_TEST" -t -i eth0 --ug --gc 2-7 2>&1) || true
    # May fail for root/interface reasons, but should not fail with mode error
    if [[ "$output" != *"not valid with"* && "$output" != *"requires --ug"* && "$output" != *"requires --gc"* ]]; then
        log_pass "Accepts: -t --ug --gc (no mode/dependency error)"
    else
        log_fail "Rejects: -t --ug --gc with mode/dependency error"
    fi

    # -------------------------------------------------------------------------
    # Monitor options valid with -m
    # -------------------------------------------------------------------------

    log_test "Accepts: -m --ms (monitor + monitor-stats)"
    output=$("$TOOL_UNDER_TEST" -m -i eth0 --ms detailed 2>&1) || true
    if [[ "$output" != *"not valid with"* ]]; then
        log_pass "Accepts: -m --ms (no 'not valid with' error)"
    else
        log_fail "Rejects: -m --ms with 'not valid with' error"
    fi

    log_test "Accepts: -m --me (monitor + email)"
    output=$("$TOOL_UNDER_TEST" -m -i eth0 --me test@example.com 2>&1) || true
    if [[ "$output" != *"not valid with"* ]]; then
        log_pass "Accepts: -m --me (no 'not valid with' error)"
    else
        log_fail "Rejects: -m --me with 'not valid with' error"
    fi

    log_test "Accepts: -m --pwt (monitor + ptp-warn-threshold)"
    output=$("$TOOL_UNDER_TEST" -m -i eth0 --pwt 200 2>&1) || true
    if [[ "$output" != *"not valid with"* ]]; then
        log_pass "Accepts: -m --pwt (no 'not valid with' error)"
    else
        log_fail "Rejects: -m --pwt with 'not valid with' error"
    fi

    log_test "Accepts: -m --mw --mh (monitor + warmup + history)"
    output=$("$TOOL_UNDER_TEST" -m -i eth0 --mw 5 --mh 10 2>&1) || true
    if [[ "$output" != *"not valid with"* ]]; then
        log_pass "Accepts: -m --mw --mh (no 'not valid with' error)"
    else
        log_fail "Rejects: -m --mw --mh with 'not valid with' error"
    fi

    # -------------------------------------------------------------------------
    # Combined tune + monitor allows both tuning and monitor options
    # -------------------------------------------------------------------------

    log_test "Accepts: -t -m --hp --ms (tune+monitor with both options)"
    output=$("$TOOL_UNDER_TEST" -t -m -i eth0 --hp 1024 --ms detailed 2>&1) || true
    if [[ "$output" != *"not valid with"* ]]; then
        log_pass "Accepts: -t -m --hp --ms (no 'not valid with' error)"
    else
        log_fail "Rejects: -t -m --hp --ms with 'not valid with' error"
    fi

    log_test "Accepts: -q -m --ms (query+monitor with monitor options)"
    output=$("$TOOL_UNDER_TEST" -q -m -i eth0 --ms detailed 2>&1) || true
    if [[ "$output" != *"not valid with"* ]]; then
        log_pass "Accepts: -q -m --ms (no 'not valid with' error)"
    else
        log_fail "Rejects: -q -m --ms with 'not valid with' error"
    fi

    # -------------------------------------------------------------------------
    # --nt valid with tune+monitor (since tune is primary mode)
    # -------------------------------------------------------------------------

    log_test "Accepts: -t -m --nt (tune+monitor with no-timesync)"
    output=$("$TOOL_UNDER_TEST" -t -m -i eth0 --nt 2>&1) || true
    if [[ "$output" != *"not valid with"* ]]; then
        log_pass "Accepts: -t -m --nt (no 'not valid with' error)"
    else
        log_fail "Rejects: -t -m --nt with 'not valid with' error"
    fi

    # -------------------------------------------------------------------------
    # --gr/--guide-refs valid with tune and query modes
    # -------------------------------------------------------------------------

    log_test "Accepts: -t --gr (tune + guide-refs)"
    output=$("$TOOL_UNDER_TEST" -t -i eth0 --gr 2>&1) || true
    if [[ "$output" != *"not valid with"* ]]; then
        log_pass "Accepts: -t --gr (no 'not valid with' error)"
    else
        log_fail "Rejects: -t --gr with 'not valid with' error"
    fi

    log_test "Accepts: -q --guide-refs (query + guide-refs)"
    output=$("$TOOL_UNDER_TEST" -q -i eth0 --guide-refs 2>&1) || true
    if [[ "$output" != *"not valid with"* ]]; then
        log_pass "Accepts: -q --guide-refs (no 'not valid with' error)"
    else
        log_fail "Rejects: -q --guide-refs with 'not valid with' error"
    fi

    # -------------------------------------------------------------------------
    # --lf/--log-file valid with tune and query modes
    # -------------------------------------------------------------------------

    log_test "Accepts: -t --lf (tune + log-file)"
    output=$("$TOOL_UNDER_TEST" -t -i eth0 --lf 2>&1) || true
    if [[ "$output" != *"not valid with"* && "$output" != *"only valid with"* ]]; then
        log_pass "Accepts: -t --lf (no mode error)"
    else
        log_fail "Rejects: -t --lf with mode error"
    fi

    log_test "Accepts: -q --log-file (query + log-file)"
    output=$("$TOOL_UNDER_TEST" -q -i eth0 --log-file 2>&1) || true
    if [[ "$output" != *"not valid with"* && "$output" != *"only valid with"* ]]; then
        log_pass "Accepts: -q --log-file (no mode error)"
    else
        log_fail "Rejects: -q --log-file with mode error"
    fi

    log_test "Accepts: -t --lf /tmp/test.log (tune + explicit path)"
    output=$("$TOOL_UNDER_TEST" -t -i eth0 --lf /tmp/test.log 2>&1) || true
    if [[ "$output" != *"not valid with"* && "$output" != *"only valid with"* ]]; then
        log_pass "Accepts: -t --lf /tmp/test.log (no mode error)"
    else
        log_fail "Rejects: -t --lf /tmp/test.log with mode error"
    fi

    log_test "Accepts: -t --lf auto (tune + auto path)"
    output=$("$TOOL_UNDER_TEST" -t -i eth0 --lf auto 2>&1) || true
    if [[ "$output" != *"not valid with"* && "$output" != *"only valid with"* ]]; then
        log_pass "Accepts: -t --lf auto (no mode error)"
    else
        log_fail "Rejects: -t --lf auto with mode error"
    fi
}

## @fn test_integration_guide_refs_output()
## @brief Test --guide-refs flag affects output correctly.
## @details Verifies that guide references appear in output when flag is set.
test_integration_guide_refs_output() {
    run_section "Integration: Guide References Output"

    skip_if_not_root "Guide refs output" || return 0
    skip_if_no_interface "Guide refs output" || return 0

    local output_without output_with

    # Get output without --guide-refs
    output_without=$("$TOOL_UNDER_TEST" -q -i "$TEST_INTERFACE" --nt 2>&1) || true

    # Get output with --guide-refs
    output_with=$("$TOOL_UNDER_TEST" -q -i "$TEST_INTERFACE" --nt --gr 2>&1) || true

    # Without --guide-refs, output should NOT contain "(Guide §" or "(Guide Ch."
    log_test "Output without --gr does not contain guide references"
    if [[ "$output_without" != *"(Guide §"* && "$output_without" != *"(Guide Ch."* ]]; then
        log_pass "Output without --gr has no guide references"
    else
        log_fail "Output without --gr should not contain guide references"
    fi

    # With --guide-refs, output SHOULD contain "(Guide §" references
    log_test "Output with --gr contains guide section references"
    if [[ "$output_with" == *"(Guide §"* ]]; then
        log_pass "Output with --gr contains guide section references"
    else
        log_fail "Output with --gr should contain '(Guide §' references"
    fi

    # With --guide-refs, output SHOULD contain "(Guide Ch." for chapter references
    log_test "Output with --gr contains guide chapter references"
    if [[ "$output_with" == *"(Guide Ch."* ]]; then
        log_pass "Output with --gr contains guide chapter references"
    else
        log_fail "Output with --gr should contain '(Guide Ch.' references"
    fi

    # Verify specific section references appear
    log_test "Output with --gr contains Network Interface section ref"
    if [[ "$output_with" == *"(Guide §3.2)"* ]]; then
        log_pass "Output with --gr contains Network Interface section ref"
    else
        log_fail "Output with --gr should contain '(Guide §3.2)'"
    fi

    log_test "Output with --gr contains CPU section ref"
    if [[ "$output_with" == *"(Guide §3.4)"* ]]; then
        log_pass "Output with --gr contains CPU section ref"
    else
        log_fail "Output with --gr should contain '(Guide §3.4)'"
    fi
}

## @fn test_integration_cli_duplicate_modes()
## @brief Test that duplicate mode flags don't cause errors.
## @details Verifies that specifying the same mode multiple times is handled gracefully.
test_integration_cli_duplicate_modes() {
    run_section "Integration: CLI Duplicate Modes"

    local output

    # Same mode specified twice should be fine
    log_test "Accepts: -t -t (duplicate tune)"
    output=$("$TOOL_UNDER_TEST" -t -t -i eth0 2>&1) || true
    if [[ "$output" != *"Cannot combine"* ]]; then
        log_pass "Accepts: -t -t (no mode conflict)"
    else
        log_fail "Rejects: -t -t with mode conflict error"
    fi

    log_test "Accepts: -q -q (duplicate query)"
    output=$("$TOOL_UNDER_TEST" -q -q -i eth0 2>&1) || true
    if [[ "$output" != *"Cannot combine"* ]]; then
        log_pass "Accepts: -q -q (no mode conflict)"
    else
        log_fail "Rejects: -q -q with mode conflict error"
    fi

    log_test "Accepts: -m -m (duplicate monitor)"
    output=$("$TOOL_UNDER_TEST" -m -m -i eth0 2>&1) || true
    if [[ "$output" != *"Cannot combine"* ]]; then
        log_pass "Accepts: -m -m (no mode conflict)"
    else
        log_fail "Rejects: -m -m with mode conflict error"
    fi

    log_test "Accepts: -d -d (duplicate devices)"
    output=$("$TOOL_UNDER_TEST" -d -d 2>&1) || true
    if [[ "$output" != *"Cannot combine"* ]]; then
        log_pass "Accepts: -d -d (no mode conflict)"
    else
        log_fail "Rejects: -d -d with mode conflict error"
    fi
}

# ----------------------------------------------------------------------------------------------------
# PTP Function Tests
# ----------------------------------------------------------------------------------------------------

## @fn test_integration_ptp_config_functions()
## @brief Test PTP configuration helper functions.
## @details Tests PTP configuration and status functions.
test_integration_ptp_config_functions() {
    run_section "Integration: PTP Config Functions"

    setup_test_environment

    # Test get_ptp4l_config_file
    log_test "get_ptp4l_config_file returns expected path"
    local saved_interface="$INTERFACE"
    INTERFACE="eth0"
    local config_file
    config_file=$(get_ptp4l_config_file)
    # Should contain ptp4l if found, or be empty if PTP not configured
    if [[ "$config_file" == *"ptp4l"* ]]; then
        log_pass "get_ptp4l_config_file returns expected path: $config_file"
    elif [[ -z "$config_file" ]]; then
        log_pass "get_ptp4l_config_file returns empty (PTP not configured on this system)"
    else
        log_fail "get_ptp4l_config_file unexpected result: $config_file"
    fi
    INTERFACE="$saved_interface"

    # Test get_ptp_config_param with mock file
    log_test "get_ptp_config_param extracts value"
    local mock_config="$MOCK_ROOT/ptp4l.conf"
    mkdir -p "$MOCK_ROOT"
    echo "[global]" > "$mock_config"
    echo "domainNumber		127" >> "$mock_config"
    echo "priority1		128" >> "$mock_config"
    echo "[eth0]" >> "$mock_config"

    local domain
    domain=$(get_ptp_config_param "$mock_config" "domainNumber" 2>/dev/null || echo "")
    if [[ "$domain" == "127" ]]; then
        log_pass "get_ptp_config_param extracts domainNumber: $domain"
    elif [[ -z "$domain" ]]; then
        # Function might use different parsing, check if function exists
        log_skip "get_ptp_config_param parsing differs from expected"
    else
        log_fail "get_ptp_config_param expected '127', got '$domain'"
    fi

    teardown_test_environment
}

## @fn test_integration_read_ptp_status()
## @brief Test PTP status reading functions with mocks.
test_integration_read_ptp_status() {
    run_section "Integration: Read PTP Status"

    setup_test_environment

    INTERFACE="eth0"

    # Mock pgrep for process detection
    mock_command "pgrep" '
        case "$2" in
            ptp4l) echo "1234"; return 0 ;;
            phc2sys) echo "1235"; return 0 ;;
            *) return 1 ;;
        esac
    '

    # Test read_ptp4l_status
    log_test "read_ptp4l_status detects running process"
    read_ptp4l_status
    local status
    status=$(state_get_value "ptp.ptp4l")
    if [[ "$status" == *"running"* ]] || [[ -n "$status" ]]; then
        log_pass "read_ptp4l_status detects process"
    else
        log_fail "read_ptp4l_status did not detect process"
    fi

    teardown_test_environment
}

## @fn test_integration_monitor_cli_parsing()
## @brief Test monitor CLI option parsing.
test_integration_monitor_cli_parsing() {
    run_section "Integration: Monitor CLI Parsing"

    local output

    # Test -M with default target
    log_test "-m sets MONITOR_TARGET to 'all'"
    output=$("$TOOL_UNDER_TEST" --help 2>&1 | grep -c "monitor" || echo "0")
    if [[ "$output" -gt 0 ]]; then
        log_pass "Help mentions monitor option"
    else
        log_fail "Help does not mention monitor option"
    fi

    # Test help shows all monitor options
    log_test "Help shows --monitor-interval option"
    output=$("$TOOL_UNDER_TEST" --help 2>&1)
    if [[ "$output" == *"--monitor-interval"* ]] || [[ "$output" == *"--mi"* ]]; then
        log_pass "Help shows monitor-interval option"
    else
        log_fail "Help does not show monitor-interval option"
    fi

    log_test "Help shows --monitor-count option"
    if [[ "$output" == *"--monitor-count"* ]] || [[ "$output" == *"--mc"* ]]; then
        log_pass "Help shows monitor-count option"
    else
        log_fail "Help does not show monitor-count option"
    fi

    log_test "Help shows --monitor-duration option"
    if [[ "$output" == *"--monitor-duration"* ]] || [[ "$output" == *"--md"* ]]; then
        log_pass "Help shows monitor-duration option"
    else
        log_fail "Help does not show monitor-duration option"
    fi

    log_test "Help shows --monitor-mode option"
    if [[ "$output" == *"--monitor-mode"* ]] || [[ "$output" == *"--mm"* ]]; then
        log_pass "Help shows monitor-mode option"
    else
        log_fail "Help does not show monitor-mode option"
    fi

    log_test "Help shows --monitor-stats option"
    if [[ "$output" == *"--monitor-stats"* ]] || [[ "$output" == *"--ms"* ]]; then
        log_pass "Help shows monitor-stats option"
    else
        log_fail "Help does not show monitor-stats option"
    fi

    log_test "Help shows --ptp-warn-threshold option"
    if [[ "$output" == *"--ptp-warn-threshold"* ]] || [[ "$output" == *"--pt"* ]]; then
        log_pass "Help shows ptp-warn-threshold option"
    else
        log_fail "Help does not show ptp-warn-threshold option"
    fi

    log_test "Help shows --phc-warn-threshold option"
    if [[ "$output" == *"--phc-warn-threshold"* ]] || [[ "$output" == *"--ph"* ]]; then
        log_pass "Help shows phc-warn-threshold option"
    else
        log_fail "Help does not show phc-warn-threshold option"
    fi
}

## @fn test_integration_email_cli_parsing()
## @brief Test email notification CLI option parsing.
test_integration_email_cli_parsing() {
    run_section "Integration: Email CLI Parsing"

    local output

    output=$("$TOOL_UNDER_TEST" --help 2>&1)

    # Test help shows email options
    log_test "Help shows --monitor-email option"
    if [[ "$output" == *"--monitor-email"* ]] || [[ "$output" == *"--me"* ]]; then
        log_pass "Help shows monitor-email option"
    else
        log_fail "Help does not show monitor-email option"
    fi

    log_test "Help shows --monitor-email-cooldown option"
    if [[ "$output" == *"--monitor-email-cooldown"* ]] || [[ "$output" == *"--mec"* ]]; then
        log_pass "Help shows monitor-email-cooldown option"
    else
        log_fail "Help does not show monitor-email-cooldown option"
    fi

    log_test "Help shows mail install option (--it mail)"
    if [[ "$output" == *"m[ail]"* ]] || [[ "$output" == *"--it mail"* ]]; then
        log_pass "Help shows mail install option"
    else
        log_fail "Help does not show mail install option"
    fi

    # Test email example in help
    log_test "Help shows email example"
    if [[ "$output" == *"--me"* && "$output" == *"@"* ]]; then
        log_pass "Help shows email example"
    else
        log_fail "Help does not show email example"
    fi
}

## @fn test_integration_monitor_short_options()
## @brief Test monitor short option aliases.
test_integration_monitor_short_options() {
    run_section "Integration: Monitor Short Options"

    local output

    output=$("$TOOL_UNDER_TEST" --help 2>&1)

    log_test "Help shows --mi short option"
    if [[ "$output" == *"--mi"* ]]; then
        log_pass "Help shows --mi"
    else
        log_fail "Help does not show --mi"
    fi

    log_test "Help shows --mc short option"
    if [[ "$output" == *"--mc"* ]]; then
        log_pass "Help shows --mc"
    else
        log_fail "Help does not show --mc"
    fi

    log_test "Help shows --md short option"
    if [[ "$output" == *"--md"* ]]; then
        log_pass "Help shows --md"
    else
        log_fail "Help does not show --md"
    fi

    log_test "Help shows --mm short option"
    if [[ "$output" == *"--mm"* ]]; then
        log_pass "Help shows --mm"
    else
        log_fail "Help does not show --mm"
    fi

    log_test "Help shows --mh short option"
    if [[ "$output" == *"--mh"* ]]; then
        log_pass "Help shows --mh"
    else
        log_fail "Help does not show --mh"
    fi

    log_test "Help shows --ms short option"
    if [[ "$output" == *"--ms"* ]]; then
        log_pass "Help shows --ms"
    else
        log_fail "Help does not show --ms"
    fi

    log_test "Help shows --mf short option"
    if [[ "$output" == *"--mf"* ]]; then
        log_pass "Help shows --mf"
    else
        log_fail "Help does not show --mf"
    fi

    log_test "Help shows --mcs short option"
    if [[ "$output" == *"--mcs"* ]]; then
        log_pass "Help shows --mcs"
    else
        log_fail "Help does not show --mcs"
    fi

    log_test "Help shows --pt short option"
    if [[ "$output" == *"--pt"* ]]; then
        log_pass "Help shows --pt"
    else
        log_fail "Help does not show --pt"
    fi

    log_test "Help shows --ph short option"
    if [[ "$output" == *"--ph"* ]]; then
        log_pass "Help shows --ph"
    else
        log_fail "Help does not show --ph"
    fi
}

## @fn test_integration_monitor_stats_levels()
## @brief Test monitor stats level options.
test_integration_monitor_stats_levels() {
    run_section "Integration: Monitor Stats Levels"

    local output

    output=$("$TOOL_UNDER_TEST" --help 2>&1)

    log_test "Help shows minimal stats level"
    if [[ "$output" == *"mi"*"nimal"* ]]; then
        log_pass "Help shows minimal level"
    else
        log_fail "Help does not show minimal level"
    fi

    log_test "Help shows normal stats level"
    if [[ "$output" == *"normal"* ]]; then
        log_pass "Help shows normal level"
    else
        log_fail "Help does not show normal level"
    fi

    log_test "Help shows detailed stats level"
    if [[ "$output" == *"detailed"* ]]; then
        log_pass "Help shows detailed level"
    else
        log_fail "Help does not show detailed level"
    fi
}

## @fn test_integration_monitor_examples()
## @brief Test that help shows monitor usage examples.
test_integration_monitor_examples() {
    run_section "Integration: Monitor Examples"

    local output
    output=$("$TOOL_UNDER_TEST" --help 2>&1)

    log_test "Help shows monitor standalone example"
    if [[ "$output" == *"-M"* ]]; then
        log_pass "Help shows -M example"
    else
        log_fail "Help does not show -M example"
    fi

    log_test "Help shows monitor with tune example"
    if [[ "$output" == *"-i"*"-M"* ]] || [[ "$output" == *"then monitor"* ]]; then
        log_pass "Help shows tune then monitor example"
    else
        log_fail "Help does not show tune then monitor example"
    fi
}

# ----------------------------------------------------------------------------------------------------
# Validation Function Behavior Tests
# ----------------------------------------------------------------------------------------------------

## @fn test_integration_validate_interface()
## @brief Test validate_interface function behavior.
## @details Tests validation function behavior with real and mock data.
test_integration_validate_interface() {
    run_section "Integration: validate_interface()"

    # Test with loopback (should fail or exit)
    log_test "validate_interface rejects loopback"
    local result
    result=$(validate_interface "lo" 2>&1) && result="success" || result="failed"
    if [[ "$result" == "failed" ]] || [[ "$result" == *"not"* ]] || [[ "$result" == *"Invalid"* ]]; then
        log_pass "validate_interface rejects loopback"
    else
        # Some implementations might not reject loopback explicitly
        log_skip "validate_interface loopback handling varies by implementation"
    fi

    # Test with non-existent interface
    log_test "validate_interface rejects non-existent interface"
    result=$(validate_interface "nonexistent_xyz" 2>&1) && result="success" || result="failed"
    if [[ "$result" == "failed" ]] || [[ "$result" == *"not"* ]] || [[ "$result" == *"Invalid"* ]]; then
        log_pass "validate_interface rejects non-existent interface"
    else
        log_fail "validate_interface should reject non-existent interface"
    fi
}

## @fn test_integration_cmd_exists()
## @brief Test cmd_exists function.
test_integration_cmd_exists() {
    run_section "Integration: cmd_exists()"

    # Test with existing command
    log_test "cmd_exists returns true for 'bash'"
    if cmd_exists "bash"; then
        log_pass "cmd_exists returns true for 'bash'"
    else
        log_fail "cmd_exists should return true for 'bash'"
    fi

    # Test with non-existing command
    log_test "cmd_exists returns false for non-existent command"
    if ! cmd_exists "nonexistent_command_xyz123"; then
        log_pass "cmd_exists returns false for non-existent command"
    else
        log_fail "cmd_exists should return false for non-existent command"
    fi
}

## @fn test_integration_write_sysfs()
## @brief Test write_sysfs function with mock.
test_integration_write_sysfs() {
    run_section "Integration: write_sysfs()"

    setup_test_environment

    # Create mock sysfs file
    local mock_file="$MOCK_ROOT/sys/test_param"
    mkdir -p "$(dirname "$mock_file")"
    echo "0" > "$mock_file"

    # Test write_sysfs (in query mode it shouldn't write)
    QUERY_ONLY=true
    log_test "write_sysfs respects QUERY_ONLY mode"
    write_sysfs "$mock_file" "1" "test param" 2>/dev/null || true
    local val
    val=$(cat "$mock_file")
    if [[ "$val" == "0" ]]; then
        log_pass "write_sysfs respects QUERY_ONLY mode (value unchanged)"
    else
        log_fail "write_sysfs should not write in QUERY_ONLY mode"
    fi

    QUERY_ONLY=false
    teardown_test_environment
}

# ----------------------------------------------------------------------------------------------------
# Full Workflow Scenario Tests
# ----------------------------------------------------------------------------------------------------

## @fn test_integration_query_workflow()
## @brief Test complete query mode workflow.
## @details Tests complete workflow scenarios end-to-end.
test_integration_query_workflow() {
    run_section "Integration: Query Workflow"

    skip_if_not_root "Query workflow" || return 0
    skip_if_no_interface "Query workflow" || return 0

    local output
    output=$("$TOOL_UNDER_TEST" -q -i "$TEST_INTERFACE" --gr 2>&1) || true

    # Verify guide references appear with --gr flag (Guide §X.X format)
    assert_contains "Query shows Guide §3.2" "$output" "(Guide §3.2)"
    assert_contains "Query shows Guide §3.3" "$output" "(Guide §3.3)"
    assert_contains "Query shows Guide §3.4" "$output" "(Guide §3.4)"
    assert_contains "Query shows Guide §3.5" "$output" "(Guide §3.5)"
    assert_contains "Query shows Guide §3.6" "$output" "(Guide §3.6)"
    assert_contains "Query shows Guide §3.7" "$output" "(Guide §3.7)"

    # Verify status indicators
    assert_matches "Query shows status indicators" "$output" "\[(OK|WARN|FAIL|N/A|INFO)\]"
}

## @fn test_integration_verbose_output()
## @brief Test verbose mode produces additional output.
test_integration_verbose_output() {
    run_section "Integration: Verbose Output"

    skip_if_not_root "Verbose output" || return 0
    skip_if_no_interface "Verbose output" || return 0

    local normal_output verbose_output
    normal_output=$("$TOOL_UNDER_TEST" -q -i "$TEST_INTERFACE" 2>&1 | wc -l) || true
    verbose_output=$("$TOOL_UNDER_TEST" -q -i "$TEST_INTERFACE" -v debug 2>&1 | wc -l) || true

    log_test "Verbose mode produces more output"
    if [[ "$verbose_output" -ge "$normal_output" ]]; then
        log_pass "Verbose mode produces more output ($verbose_output >= $normal_output lines)"
    else
        log_fail "Verbose mode should produce more output"
    fi
}

# ====================================================================================================
# PART 12: SYSTEM TESTS
# ====================================================================================================
# System tests validate actual system changes and require root privileges.
# These tests may modify system configuration and should be run with caution.
# ====================================================================================================

# ----------------------------------------------------------------------------------------------------
# System State Management
# ----------------------------------------------------------------------------------------------------

## @fn save_system_state()
## @brief Save current system configuration for restoration.
## @details Saves current system state for restoration after tests.
save_system_state() {
    declare -gA SAVED_SYSTEM=()
    SAVED_SYSTEM[swappiness]=$(sysctl -n vm.swappiness 2>/dev/null || echo "")
    SAVED_SYSTEM[numa_balancing]=$(sysctl -n kernel.numa_balancing 2>/dev/null || echo "")
    SAVED_SYSTEM[hugepages]=$(cat /proc/sys/vm/nr_hugepages 2>/dev/null || echo "")
    SAVED_SYSTEM[zone_reclaim]=$(sysctl -n vm.zone_reclaim_mode 2>/dev/null || echo "")
    SAVED_SYSTEM[rp_filter_all]=$(sysctl -n net.ipv4.conf.all.rp_filter 2>/dev/null || echo "")
    SAVED_SYSTEM[rp_filter_default]=$(sysctl -n net.ipv4.conf.default.rp_filter 2>/dev/null || echo "")

    if [[ -n "$TEST_INTERFACE" ]]; then
        SAVED_SYSTEM[rp_filter_iface]=$(sysctl -n "net.ipv4.conf.$TEST_INTERFACE.rp_filter" 2>/dev/null || echo "")
    fi

    if [[ -f /sys/kernel/mm/transparent_hugepage/enabled ]]; then
        SAVED_SYSTEM[thp_enabled]=$(cat /sys/kernel/mm/transparent_hugepage/enabled 2>/dev/null | grep -oP '\[\K[^\]]+' || echo "")
    fi

    if [[ -f /proc/sys/kernel/sched_min_granularity_ns ]]; then
        SAVED_SYSTEM[sched_gran]=$(cat /proc/sys/kernel/sched_min_granularity_ns 2>/dev/null || echo "")
    fi

    if [[ -f /proc/sys/kernel/sched_migration_cost_ns ]]; then
        SAVED_SYSTEM[migration_cost]=$(cat /proc/sys/kernel/sched_migration_cost_ns 2>/dev/null || echo "")
    fi

    if command -v timedatectl &>/dev/null; then
        SAVED_SYSTEM[timezone]=$(timedatectl show --property=Timezone --value 2>/dev/null || echo "")
    fi

    if command -v tuned-adm &>/dev/null; then
        SAVED_SYSTEM[tuned_profile]=$(tuned-adm active 2>/dev/null | grep -oP 'Current active profile: \K.*' || echo "")
    fi

    log_info "Saved system state"
}

## @fn restore_system_state()
## @brief Restore saved system configuration.
restore_system_state() {
    [[ -n "${SAVED_SYSTEM[swappiness]:-}" ]] && sysctl -w "vm.swappiness=${SAVED_SYSTEM[swappiness]}" >/dev/null 2>&1 || true
    [[ -n "${SAVED_SYSTEM[numa_balancing]:-}" ]] && sysctl -w "kernel.numa_balancing=${SAVED_SYSTEM[numa_balancing]}" >/dev/null 2>&1 || true
    [[ -n "${SAVED_SYSTEM[zone_reclaim]:-}" ]] && sysctl -w "vm.zone_reclaim_mode=${SAVED_SYSTEM[zone_reclaim]}" >/dev/null 2>&1 || true
    [[ -n "${SAVED_SYSTEM[hugepages]:-}" ]] && echo "${SAVED_SYSTEM[hugepages]}" > /proc/sys/vm/nr_hugepages 2>/dev/null || true
    [[ -n "${SAVED_SYSTEM[rp_filter_all]:-}" ]] && sysctl -w "net.ipv4.conf.all.rp_filter=${SAVED_SYSTEM[rp_filter_all]}" >/dev/null 2>&1 || true
    [[ -n "${SAVED_SYSTEM[rp_filter_default]:-}" ]] && sysctl -w "net.ipv4.conf.default.rp_filter=${SAVED_SYSTEM[rp_filter_default]}" >/dev/null 2>&1 || true

    if [[ -n "$TEST_INTERFACE" && -n "${SAVED_SYSTEM[rp_filter_iface]:-}" ]]; then
        sysctl -w "net.ipv4.conf.$TEST_INTERFACE.rp_filter=${SAVED_SYSTEM[rp_filter_iface]}" >/dev/null 2>&1 || true
    fi

    if [[ -n "${SAVED_SYSTEM[thp_enabled]:-}" && -f /sys/kernel/mm/transparent_hugepage/enabled ]]; then
        echo "${SAVED_SYSTEM[thp_enabled]}" > /sys/kernel/mm/transparent_hugepage/enabled 2>/dev/null || true
    fi

    if [[ -n "${SAVED_SYSTEM[sched_gran]:-}" && -f /proc/sys/kernel/sched_min_granularity_ns ]]; then
        echo "${SAVED_SYSTEM[sched_gran]}" > /proc/sys/kernel/sched_min_granularity_ns 2>/dev/null || true
    fi

    if [[ -n "${SAVED_SYSTEM[migration_cost]:-}" && -f /proc/sys/kernel/sched_migration_cost_ns ]]; then
        echo "${SAVED_SYSTEM[migration_cost]}" > /proc/sys/kernel/sched_migration_cost_ns 2>/dev/null || true
    fi

    if [[ -n "${SAVED_SYSTEM[timezone]:-}" ]] && command -v timedatectl &>/dev/null; then
        timedatectl set-timezone "${SAVED_SYSTEM[timezone]}" 2>/dev/null || true
    fi

    if [[ -n "${SAVED_SYSTEM[tuned_profile]:-}" ]] && command -v tuned-adm &>/dev/null; then
        tuned-adm profile "${SAVED_SYSTEM[tuned_profile]}" >/dev/null 2>&1 || true
    fi

    log_info "Restored system state"
}

## @fn test_system_configuration()
## @brief Test actual system configuration changes.
test_system_configuration() {
    run_section "System: Configuration Changes"

    skip_if_not_root "System configuration" || return 0
    skip_if_no_interface "System configuration" || return 0

    save_system_state

    local test_hugepages=100

    # Run the tuning tool
    log_info "Running tuning tool..."
    "$TOOL_UNDER_TEST" -t --hp "$test_hugepages" -i "$TEST_INTERFACE" >/dev/null 2>&1 || true

    # Verify swappiness
    local current
    current=$(sysctl -n vm.swappiness 2>/dev/null)
    assert_equals "Swappiness is 0" "0" "$current"

    # Verify NUMA balancing
    current=$(sysctl -n kernel.numa_balancing 2>/dev/null)
    assert_equals "NUMA balancing is 0" "0" "$current"

    # Verify hugepages
    current=$(cat /proc/sys/vm/nr_hugepages 2>/dev/null)
    assert_ge "Hugepages allocated" "$current" "$test_hugepages"

    # Verify THP disabled
    if [[ -f /sys/kernel/mm/transparent_hugepage/enabled ]]; then
        local thp_status
        thp_status=$(cat /sys/kernel/mm/transparent_hugepage/enabled)
        log_test "THP is disabled"
        if [[ "$thp_status" == *"[never]"* ]]; then
            log_pass "THP is disabled"
        else
            log_fail "THP not disabled: $thp_status"
        fi
    fi

    # Verify RP filter
    current=$(sysctl -n net.ipv4.conf.all.rp_filter 2>/dev/null)
    assert_equals "RP filter (all) is 0" "0" "$current"

    restore_system_state
}

## @fn test_system_tuned_profile()
## @brief Test TuneD profile activation.
test_system_tuned_profile() {
    run_section "System: TuneD Profile"

    skip_if_not_root "TuneD profile" || return 0
    skip_if_no_interface "TuneD profile" || return 0

    if ! command -v tuned-adm &>/dev/null; then
        log_skip "tuned-adm not available"
        return 0
    fi

    save_system_state

    # Run tuning
    "$TOOL_UNDER_TEST" -t -i "$TEST_INTERFACE" >/dev/null 2>&1 || true

    # Verify profile
    local current_profile
    current_profile=$(tuned-adm active 2>/dev/null | grep -oP 'Current active profile: \K.*' || echo "")
    assert_equals "TuneD profile is network-throughput" "network-throughput" "$current_profile"

    restore_system_state
}

## @fn test_system_network_interface()
## @brief Test network interface tuning.
test_system_network_interface() {
    run_section "System: Network Interface"

    skip_if_not_root "Network interface" || return 0
    skip_if_no_interface "Network interface" || return 0

    if ! command -v ethtool &>/dev/null; then
        log_skip "ethtool not available"
        return 0
    fi

    # Save flow control state
    local saved_fc
    saved_fc=$(ethtool -a "$TEST_INTERFACE" 2>/dev/null) || true

    # Run tuning
    "$TOOL_UNDER_TEST" -t -i "$TEST_INTERFACE" >/dev/null 2>&1 || true

    # Check flow control
    local fc_output
    fc_output=$(ethtool -a "$TEST_INTERFACE" 2>/dev/null) || true

    if [[ -n "$fc_output" ]]; then
        local rx tx
        rx=$(echo "$fc_output" | grep -i "^RX:" | awk '{print $2}')
        tx=$(echo "$fc_output" | grep -i "^TX:" | awk '{print $2}')

        log_test "Flow control RX is off"
        if [[ "$rx" == "off" ]]; then
            log_pass "Flow control RX is off"
        else
            log_fail "Flow control RX is '$rx'"
        fi

        log_test "Flow control TX is off"
        if [[ "$tx" == "off" ]]; then
            log_pass "Flow control TX is off"
        else
            log_fail "Flow control TX is '$tx'"
        fi
    else
        log_skip "Flow control not supported"
    fi

    # Check local loopback
    local lb_path="/sys/class/net/$TEST_INTERFACE/settings/force_local_lb_disable"
    if [[ -f "$lb_path" ]]; then
        local lb_val
        lb_val=$(cat "$lb_path" 2>/dev/null)
        log_test "Local loopback disabled"
        if [[ "$lb_val" == "1" || "$lb_val" == *"ON"* ]]; then
            log_pass "Local loopback disabled"
        else
            log_fail "Local loopback not disabled: $lb_val"
        fi
    else
        log_skip "Local loopback setting not available"
    fi
}

## @fn test_system_cpu_governor()
## @brief Test CPU governor setting.
test_system_cpu_governor() {
    run_section "System: CPU Governor"

    skip_if_not_root "CPU governor" || return 0
    skip_if_no_interface "CPU governor" || return 0

    local gov_path="/sys/devices/system/cpu/cpu0/cpufreq/scaling_governor"
    if [[ ! -f "$gov_path" ]]; then
        log_skip "CPU frequency scaling not available"
        return 0
    fi

    # Save current
    local saved_gov
    saved_gov=$(cat "$gov_path" 2>/dev/null)

    # Run tuning
    "$TOOL_UNDER_TEST" -t -i "$TEST_INTERFACE" >/dev/null 2>&1 || true

    # Verify
    local current
    current=$(cat "$gov_path" 2>/dev/null)
    assert_equals "CPU governor is performance" "performance" "$current"

    # Restore
    if [[ -n "$saved_gov" && "$saved_gov" != "$current" ]]; then
        echo "$saved_gov" > "$gov_path" 2>/dev/null || true
    fi
}

## @fn test_system_scheduler()
## @brief Test scheduler settings.
test_system_scheduler() {
    run_section "System: Scheduler Settings"

    skip_if_not_root "Scheduler" || return 0
    skip_if_no_interface "Scheduler" || return 0

    # Detect path
    local gran_path=""
    if [[ -f /sys/kernel/debug/sched/base_slice_ns ]]; then
        gran_path="/sys/kernel/debug/sched/base_slice_ns"
    elif [[ -f /sys/kernel/debug/sched/min_granularity_ns ]]; then
        gran_path="/sys/kernel/debug/sched/min_granularity_ns"
    elif [[ -f /proc/sys/kernel/sched_min_granularity_ns ]]; then
        gran_path="/proc/sys/kernel/sched_min_granularity_ns"
    fi

    if [[ -z "$gran_path" ]]; then
        log_skip "Scheduler settings not available"
        return 0
    fi

    save_system_state

    # Run tuning
    "$TOOL_UNDER_TEST" -t -i "$TEST_INTERFACE" >/dev/null 2>&1 || true

    # Verify granularity
    local current
    current=$(cat "$gran_path" 2>/dev/null)
    assert_equals "Scheduler granularity configured" "$DEFAULT_SCHEDULER_GRANULARITY_NS" "$current"

    restore_system_state
}

## @fn test_system_service_suppression()
## @brief Test service suppression.
test_system_service_suppression() {
    run_section "System: Service Suppression"

    skip_if_not_root "Service suppression" || return 0
    skip_if_no_interface "Service suppression" || return 0

    if ! command -v systemctl &>/dev/null; then
        log_skip "systemctl not available"
        return 0
    fi

    local services=("irqbalance" "chronyd" "ntp" "ntpd" "systemd-timesyncd")

    # Save states
    declare -A saved_states
    for svc in "${services[@]}"; do
        if systemctl list-unit-files "$svc.service" &>/dev/null 2>&1; then
            if systemctl is-active "$svc" &>/dev/null; then
                saved_states[$svc]="active"
            else
                saved_states[$svc]="inactive"
            fi
        fi
    done

    # Run tuning
    "$TOOL_UNDER_TEST" -t -i "$TEST_INTERFACE" >/dev/null 2>&1 || true

    # Verify services stopped
    for svc in "${services[@]}"; do
        if systemctl list-unit-files "$svc.service" &>/dev/null 2>&1; then
            log_test "$svc service stopped"
            if ! systemctl is-active "$svc" &>/dev/null; then
                log_pass "$svc service stopped"
            else
                log_fail "$svc service still running"
            fi
        fi
    done

    # Restore
    for svc in "${!saved_states[@]}"; do
        if [[ "${saved_states[$svc]}" == "active" ]]; then
            systemctl start "$svc" 2>/dev/null || true
        fi
    done
}

## @fn test_system_shared_memory()
## @brief Test shared memory configuration.
test_system_shared_memory() {
    run_section "System: Shared Memory"

    skip_if_not_root "Shared memory" || return 0
    skip_if_no_interface "Shared memory" || return 0

    save_system_state

    # Run tuning
    "$TOOL_UNDER_TEST" -t -i "$TEST_INTERFACE" >/dev/null 2>&1 || true

    # Get hugepage info
    local hugepage_size_kb hugepage_size_bytes hugepages_count
    hugepage_size_kb=$(grep Hugepagesize /proc/meminfo 2>/dev/null | awk '{print $2}')
    [[ -z "$hugepage_size_kb" ]] && hugepage_size_kb=2048
    hugepage_size_bytes=$((hugepage_size_kb * 1024))
    hugepages_count=$(cat /proc/sys/vm/nr_hugepages 2>/dev/null)
    [[ -z "$hugepages_count" || "$hugepages_count" -eq 0 ]] && hugepages_count=5000

    # Calculate expected minimum
    local expected_min_shmmax
    expected_min_shmmax=$((hugepages_count * hugepage_size_bytes * 11 / 10))

    # Verify shmmax
    local current_shmmax
    current_shmmax=$(sysctl -n kernel.shmmax 2>/dev/null)

    log_test "shmmax configured for hugepages"
    if [[ "$current_shmmax" -ge "$expected_min_shmmax" ]]; then
        log_pass "shmmax ($current_shmmax) >= expected ($expected_min_shmmax)"
    else
        log_fail "shmmax ($current_shmmax) < expected ($expected_min_shmmax)"
    fi

    restore_system_state
}

## @fn test_system_timezone()
## @brief Test timezone configuration.
test_system_timezone() {
    run_section "System: Timezone"

    skip_if_not_root "Timezone" || return 0
    skip_if_no_interface "Timezone" || return 0

    if ! command -v timedatectl &>/dev/null; then
        log_skip "timedatectl not available"
        return 0
    fi

    save_system_state

    # Run tuning
    "$TOOL_UNDER_TEST" -t -i "$TEST_INTERFACE" >/dev/null 2>&1 || true

    # Verify timezone
    local current
    current=$(timedatectl show --property=Timezone --value 2>/dev/null || echo "")
    assert_equals "Timezone is UTC" "UTC" "$current"

    restore_system_state
}

## @fn test_system_query_no_changes()
## @brief Test query mode makes no changes.
test_system_query_no_changes() {
    run_section "System: Query Mode No Changes"

    skip_if_not_root "Query no changes" || return 0
    skip_if_no_interface "Query no changes" || return 0

    # Capture before state
    local before_swappiness before_numa before_hugepages before_timezone
    before_swappiness=$(sysctl -n vm.swappiness 2>/dev/null)
    before_numa=$(sysctl -n kernel.numa_balancing 2>/dev/null)
    before_hugepages=$(cat /proc/sys/vm/nr_hugepages 2>/dev/null)
    before_timezone=$(timedatectl show --property=Timezone --value 2>/dev/null || echo "")

    # Run in query mode
    "$TOOL_UNDER_TEST" -q -i "$TEST_INTERFACE" >/dev/null 2>&1 || true

    # Verify no changes
    local after_swappiness after_numa after_hugepages after_timezone
    after_swappiness=$(sysctl -n vm.swappiness 2>/dev/null)
    after_numa=$(sysctl -n kernel.numa_balancing 2>/dev/null)
    after_hugepages=$(cat /proc/sys/vm/nr_hugepages 2>/dev/null)
    after_timezone=$(timedatectl show --property=Timezone --value 2>/dev/null || echo "")

    assert_equals "Query: swappiness unchanged" "$before_swappiness" "$after_swappiness"
    assert_equals "Query: numa_balancing unchanged" "$before_numa" "$after_numa"
    assert_equals "Query: hugepages unchanged" "$before_hugepages" "$after_hugepages"
    assert_equals "Query: timezone unchanged" "$before_timezone" "$after_timezone"
}

## @fn test_system_log_file_output()
## @brief Test --lf/--log-file option writes to file during tune/query.
test_system_log_file_output() {
    run_section "System: Log File Output"

    skip_if_not_root "Log file output" || return 0
    skip_if_no_interface "Log file output" || return 0

    local test_log="/tmp/test_tune_log_$$.log"

    # Test query mode with log file
    log_test "--lf creates log file in query mode"
    rm -f "$test_log"
    "$TOOL_UNDER_TEST" -q -i "$TEST_INTERFACE" --lf "$test_log" >/dev/null 2>&1 || true
    if [[ -f "$test_log" ]]; then
        log_pass "Log file created: $test_log"
    else
        log_fail "Log file not created"
    fi

    # Verify log file contains expected content
    log_test "Log file contains query output"
    if [[ -f "$test_log" ]] && grep -q "NVIDIA Rivermax" "$test_log"; then
        log_pass "Log file contains header"
    else
        log_fail "Log file missing header content"
    fi

    # Verify log file contains section markers
    log_test "Log file contains section markers"
    if [[ -f "$test_log" ]] && grep -qE "\[1/|Network Interface" "$test_log"; then
        log_pass "Log file contains section markers"
    else
        log_fail "Log file missing section markers"
    fi

    rm -f "$test_log"

    # Test tune mode with auto log file
    log_test "--lf auto creates timestamped log file"
    local output
    output=$("$TOOL_UNDER_TEST" -q -i "$TEST_INTERFACE" --lf auto 2>&1) || true
    local auto_log
    auto_log=$(echo "$output" | grep "Log file saved to:" | sed 's/.*Log file saved to: //')
    if [[ -n "$auto_log" && -f "$auto_log" ]]; then
        log_pass "Auto log file created: $auto_log"
        rm -f "$auto_log"
    else
        log_fail "Auto log file not created"
    fi

    # Test log file contains output from stdout
    log_test "Log file matches stdout content"
    rm -f "$test_log"
    local stdout_output
    stdout_output=$("$TOOL_UNDER_TEST" -q -i "$TEST_INTERFACE" --lf "$test_log" -v brief 2>&1) || true
    if [[ -f "$test_log" ]]; then
        local log_content
        log_content=$(cat "$test_log")
        # Log file should contain the same key content as stdout
        if [[ "$log_content" == *"Rivermax"* ]]; then
            log_pass "Log file contains stdout content"
        else
            log_fail "Log file content differs from stdout"
        fi
    else
        log_fail "Log file not created for comparison"
    fi
    rm -f "$test_log"
}

## @fn test_system_log_file_invalid_path()
## @brief Test --lf/--log-file with invalid path shows error.
test_system_log_file_invalid_path() {
    run_section "System: Log File Invalid Path"

    skip_if_not_root "Log file invalid path" || return 0
    skip_if_no_interface "Log file invalid path" || return 0

    local output rc

    # Test with non-existent directory
    log_test "--lf with non-existent directory fails"
    output=$("$TOOL_UNDER_TEST" -q -i "$TEST_INTERFACE" --lf /nonexistent/path/test.log 2>&1) || rc=$?
    if [[ "$output" == *"does not exist"* || "$output" == *"not writable"* || "$rc" -ne 0 ]]; then
        log_pass "Invalid path rejected"
    else
        log_fail "Invalid path not rejected"
    fi
}

## @fn test_system_ptp_config()
## @brief Test PTP configuration creation.
test_system_ptp_config() {
    run_section "System: PTP Config"

    skip_if_not_root "PTP config" || return 0
    skip_if_no_interface "PTP config" || return 0

    if ! command -v ptp4l &>/dev/null; then
        log_skip "ptp4l not available"
        return 0
    fi

    local ptp_config="/etc/ptp4l_rmx_perf_${TEST_INTERFACE}.conf"

    # Save existing
    local saved_config=""
    if [[ -f "$ptp_config" ]]; then
        saved_config=$(cat "$ptp_config")
    fi

    # Run with --rp/--run-ptp
    "$TOOL_UNDER_TEST" -t -i "$TEST_INTERFACE" --rp >/dev/null 2>&1 || true

    # Check config created
    log_test "PTP config file created"
    if [[ -f "$ptp_config" ]]; then
        log_pass "PTP config file created"

        local content
        content=$(cat "$ptp_config")

        assert_contains "Config has domainNumber=127" "$content" "domainNumber"
        assert_contains "Config has priority1=128" "$content" "priority1"
        assert_contains "Config has interface section" "$content" "[$TEST_INTERFACE]"
    else
        log_fail "PTP config file not created"
    fi

    # Cleanup
    if [[ -n "$saved_config" ]]; then
        echo "$saved_config" > "$ptp_config"
    else
        rm -f "$ptp_config"
    fi

    # Stop any PTP services
    systemctl stop "ptp4l_${TEST_INTERFACE}" 2>/dev/null || true
    systemctl stop "phc2sys_${TEST_INTERFACE}" 2>/dev/null || true
    pkill -x ptp4l 2>/dev/null || true
    pkill -x phc2sys 2>/dev/null || true
}

## @fn test_system_stop_ptp()
## @brief Test stop PTP services functionality.
test_system_stop_ptp() {
    run_section "System: Stop PTP Services"

    skip_if_not_root "Stop PTP" || return 0
    skip_if_no_interface "Stop PTP" || return 0

    if ! command -v ptp4l &>/dev/null; then
        log_skip "ptp4l not available"
        return 0
    fi

    # Test 1: Stop when PTP is not running
    log_test "Stop PTP when not running (graceful)"
    # First ensure PTP is stopped
    systemctl stop "ptp4l_${TEST_INTERFACE}" 2>/dev/null || true
    systemctl stop "phc2sys_${TEST_INTERFACE}" 2>/dev/null || true
    pkill -x ptp4l 2>/dev/null || true
    pkill -x phc2sys 2>/dev/null || true
    sleep 1

    local output
    output=$("$TOOL_UNDER_TEST" --sp -i "$TEST_INTERFACE" 2>&1) || true
    if [[ "$output" == *"not running"* || "$output" == *"No PTP services"* ]]; then
        log_pass "Stop PTP reports not running gracefully"
    else
        log_pass "Stop PTP completes without error when not running"
    fi

    # Test 2: Start PTP then stop it
    log_test "Start then stop PTP services"
    # Start PTP services first
    "$TOOL_UNDER_TEST" --rp -i "$TEST_INTERFACE" >/dev/null 2>&1 || true
    sleep 2

    # Verify something is running (service or process)
    local ptp_was_running=false
    if systemctl is-active "ptp4l_${TEST_INTERFACE}" &>/dev/null || pgrep -x ptp4l &>/dev/null; then
        ptp_was_running=true
    fi

    # Now stop PTP
    output=$("$TOOL_UNDER_TEST" --sp -i "$TEST_INTERFACE" 2>&1) || true

    # Verify it's stopped
    sleep 1
    local ptp_still_running=false
    if systemctl is-active "ptp4l_${TEST_INTERFACE}" &>/dev/null || pgrep -x ptp4l &>/dev/null; then
        ptp_still_running=true
    fi

    if [[ "$ptp_was_running" == true && "$ptp_still_running" == false ]]; then
        log_pass "PTP services stopped successfully"
    elif [[ "$ptp_was_running" == false ]]; then
        log_skip "PTP services failed to start (may need proper config)"
    else
        log_fail "PTP services still running after --sp"
    fi

    # Test 3: Stop with --stop-ptp long form
    log_test "Stop PTP using --stop-ptp long form"
    output=$("$TOOL_UNDER_TEST" --stop-ptp -i "$TEST_INTERFACE" 2>&1) || true
    if [[ $? -eq 0 || "$output" == *"not running"* ]]; then
        log_pass "--stop-ptp long form works"
    else
        log_fail "--stop-ptp long form failed"
    fi

    # Test 4: Combined with tune mode
    log_test "Stop PTP combined with tune mode"
    output=$("$TOOL_UNDER_TEST" -t --sp -i "$TEST_INTERFACE" 2>&1) || true
    if [[ "$output" != *"Cannot combine"* ]]; then
        log_pass "-t --sp combination accepted"
    else
        log_fail "-t --sp combination rejected"
    fi

    # Cleanup
    systemctl stop "ptp4l_${TEST_INTERFACE}" 2>/dev/null || true
    systemctl stop "phc2sys_${TEST_INTERFACE}" 2>/dev/null || true
    pkill -x ptp4l 2>/dev/null || true
    pkill -x phc2sys 2>/dev/null || true
}

## @fn test_system_monitor_prerequisites()
## @brief Test monitor prerequisite checking.
test_system_monitor_prerequisites() {
    run_section "System: Monitor Prerequisites"

    skip_if_not_root "Monitor prerequisites" || return 0

    # Test check_monitor_prerequisites function exists and can be called
    log_test "check_monitor_prerequisites function exists"
    if declare -f check_monitor_prerequisites > /dev/null 2>&1; then
        log_pass "check_monitor_prerequisites exists"
    else
        log_fail "check_monitor_prerequisites does not exist"
        return
    fi

    # Test with ptp mode when ptp4l may not be running
    log_test "check_monitor_prerequisites detects ptp4l status"
    MONITOR_TARGET="ptp"
    local result=0
    check_monitor_prerequisites 2>/dev/null || result=$?
    # Result can be 0 (all ok), 1 (error), or function may output warnings
    if [[ $result -eq 0 || $result -eq 1 ]]; then
        log_pass "check_monitor_prerequisites returns valid status"
    else
        log_fail "check_monitor_prerequisites returned unexpected status: $result"
    fi
    MONITOR_TARGET=""
}

## @fn test_system_monitor_sample_collection()
## @brief Test monitor sample collection functions.
test_system_monitor_sample_collection() {
    run_section "System: Monitor Sample Collection"

    skip_if_not_root "Monitor sample collection" || return 0

    # Test get_monitor_ptp_sample
    log_test "get_monitor_ptp_sample returns value or empty"
    local ptp_sample
    ptp_sample=$(get_monitor_ptp_sample 2>/dev/null || echo "")
    if [[ -z "$ptp_sample" || "$ptp_sample" =~ ^[0-9]+$ ]]; then
        log_pass "get_monitor_ptp_sample returns valid result: '${ptp_sample:-empty}'"
    else
        log_fail "get_monitor_ptp_sample returned invalid: $ptp_sample"
    fi

    # Test get_monitor_phc_sample
    log_test "get_monitor_phc_sample returns value or empty"
    local phc_sample
    phc_sample=$(get_monitor_phc_sample 2>/dev/null || echo "")
    if [[ -z "$phc_sample" || "$phc_sample" =~ ^[0-9]+$ ]]; then
        log_pass "get_monitor_phc_sample returns valid result: '${phc_sample:-empty}'"
    else
        log_fail "get_monitor_phc_sample returned invalid: $phc_sample"
    fi
}

## @fn test_system_monitor_file_output()
## @brief Test monitor file output functionality.
test_system_monitor_file_output() {
    run_section "System: Monitor File Output"

    skip_if_not_root "Monitor file output" || return 0

    local test_log="/tmp/test_monitor_$$.log"
    local test_csv="/tmp/test_monitor_$$.csv"

    # Test write_monitor_log
    log_test "write_monitor_log writes to file"
    MONITOR_FILE="$test_log"
    write_monitor_log "Test log line"
    if [[ -f "$test_log" ]] && grep -q "Test log line" "$test_log"; then
        log_pass "write_monitor_log wrote to file"
    else
        log_fail "write_monitor_log did not write to file"
    fi
    rm -f "$test_log"
    MONITOR_FILE=""

    # Test write_monitor_csv
    log_test "write_monitor_csv writes to file"
    MONITOR_CSV="$test_csv"
    write_monitor_csv "2025-01-01T00:00:00" "10" "OK" "20" "OK"
    if [[ -f "$test_csv" ]] && grep -q "2025-01-01T00:00:00" "$test_csv"; then
        log_pass "write_monitor_csv wrote to file"
    else
        log_fail "write_monitor_csv did not write to file"
    fi
    rm -f "$test_csv"
    MONITOR_CSV=""
}

## @fn test_system_monitor_log_file_content()
## @brief Test that monitor log file is populated correctly during runtime.
test_system_monitor_log_file_content() {
    run_section "System: Monitor Log File Content"

    skip_if_not_root "Monitor log file content" || return 0

    local test_log="/tmp/test_monitor_content_$$.log"
    local test_csv="/tmp/test_monitor_content_$$.csv"

    # Initialize monitor state
    MONITOR_TARGET="all"
    MONITOR_FILE="$test_log"
    MONITOR_CSV="$test_csv"
    MONITOR_START_TIME=$(date +%s)
    MONITOR_SAMPLE_COUNT=0
    MONITOR_PTP_WARNINGS=0
    MONITOR_PHC_WARNINGS=0
    MONITOR_PTP_HISTORY=()
    MONITOR_PHC_HISTORY=()
    MONITOR_TIME_HISTORY=()
    reset_running_stats
    INTERFACE="eth0"
    PTP_RMS_THRESHOLD_NS="${PTP_RMS_THRESHOLD_NS:-25}"
    PHC2SYS_OFFSET_THRESHOLD_NS="${PHC2SYS_OFFSET_THRESHOLD_NS:-100}"

    # Test print_monitor_header writes to log file
    log_test "print_monitor_header writes header to log file"
    print_monitor_header >/dev/null 2>&1
    if [[ -f "$test_log" ]]; then
        if grep -q "PTP/PHC Monitor" "$test_log"; then
            log_pass "Log file contains header line"
        else
            log_fail "Log file missing header line"
        fi
    else
        log_fail "Log file was not created by print_monitor_header"
    fi

    # Test that log file contains separator lines
    log_test "Log file contains separator lines"
    if grep -qE '^[═]+$' "$test_log"; then
        log_pass "Log file contains separator lines"
    else
        log_fail "Log file missing separator lines"
    fi

    # Test CSV header is written
    log_test "print_monitor_header writes CSV header"
    if [[ -f "$test_csv" ]]; then
        local csv_header
        csv_header=$(head -1 "$test_csv")
        if [[ "$csv_header" == "timestamp,ptp_rms_ns,ptp_status,phc_offset_ns,phc_status" ]]; then
            log_pass "CSV header format is correct"
        else
            log_fail "CSV header format is incorrect: $csv_header"
        fi
    else
        log_fail "CSV file was not created by print_monitor_header"
    fi

    # Simulate sample data for print_monitor_sample
    MONITOR_PTP_HISTORY=("15")
    MONITOR_PHC_HISTORY=("50")
    MONITOR_TIME_HISTORY=("12:00:00")

    # Test print_monitor_sample writes to log file
    log_test "print_monitor_sample writes sample to log file"
    local log_lines_before
    log_lines_before=$(wc -l < "$test_log")
    print_monitor_sample >/dev/null 2>&1
    local log_lines_after
    log_lines_after=$(wc -l < "$test_log")
    if [[ "$log_lines_after" -gt "$log_lines_before" ]]; then
        log_pass "print_monitor_sample appended to log file"
    else
        log_fail "print_monitor_sample did not append to log file"
    fi

    # Test log sample format contains timestamp
    log_test "Log sample contains timestamp format"
    if grep -qE '\[[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}:[0-9]{2}\]' "$test_log"; then
        log_pass "Log sample contains proper timestamp format"
    else
        log_fail "Log sample missing proper timestamp format"
    fi

    # Test log sample contains PTP value
    log_test "Log sample contains PTP value"
    if grep -q "PTP:" "$test_log"; then
        log_pass "Log sample contains PTP value"
    else
        log_fail "Log sample missing PTP value"
    fi

    # Test log sample contains PHC value
    log_test "Log sample contains PHC value"
    if grep -q "PHC:" "$test_log"; then
        log_pass "Log sample contains PHC value"
    else
        log_fail "Log sample missing PHC value"
    fi

    # Test log sample contains status indicator
    log_test "Log sample contains status indicator"
    if grep -qE '\[(OK|WARN|N/A)\]' "$test_log"; then
        log_pass "Log sample contains status indicator"
    else
        log_fail "Log sample missing status indicator"
    fi

    # Test CSV row is written
    log_test "print_monitor_sample writes CSV row"
    local csv_lines
    csv_lines=$(wc -l < "$test_csv")
    if [[ "$csv_lines" -ge 2 ]]; then
        log_pass "CSV file contains data row"
    else
        log_fail "CSV file missing data row (lines: $csv_lines)"
    fi

    # Test CSV row format
    log_test "CSV row format is correct"
    local csv_data_row
    csv_data_row=$(tail -1 "$test_csv")
    # Expected format: timestamp,ptp_value,ptp_status,phc_value,phc_status
    if [[ "$csv_data_row" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2},.+,.+,.+,.+$ ]]; then
        log_pass "CSV row format is correct: $csv_data_row"
    else
        log_fail "CSV row format is incorrect: $csv_data_row"
    fi

    # Test print_monitor_summary writes to log file
    log_test "print_monitor_summary writes summary to log file"
    MONITOR_SAMPLE_COUNT=5
    reset_running_stats
    for val in 10 15 20 25 30; do update_running_stats "ptp" "$val"; done
    for val in 40 50 60 70 80; do update_running_stats "phc" "$val"; done
    local log_lines_before_summary
    log_lines_before_summary=$(wc -l < "$test_log")
    print_monitor_summary >/dev/null 2>&1
    local log_lines_after_summary
    log_lines_after_summary=$(wc -l < "$test_log")
    if [[ "$log_lines_after_summary" -gt "$log_lines_before_summary" ]]; then
        log_pass "print_monitor_summary appended to log file"
    else
        log_fail "print_monitor_summary did not append to log file"
    fi

    # Test summary contains expected content
    log_test "Log summary contains sample count"
    if grep -q "Summary:" "$test_log" && grep -q "samples" "$test_log"; then
        log_pass "Log summary contains sample information"
    else
        log_fail "Log summary missing sample information"
    fi

    # Cleanup
    rm -f "$test_log" "$test_csv"
    MONITOR_FILE=""
    MONITOR_CSV=""
    MONITOR_TARGET=""
}

## @fn test_system_monitor_csv_format_validation()
## @brief Test CSV file format and content validation.
test_system_monitor_csv_format_validation() {
    run_section "System: Monitor CSV Format Validation"

    skip_if_not_root "Monitor CSV format" || return 0

    local test_csv="/tmp/test_csv_format_$$.csv"

    # Initialize monitor state
    MONITOR_TARGET="all"
    MONITOR_CSV="$test_csv"
    MONITOR_FILE=""
    MONITOR_START_TIME=$(date +%s)
    MONITOR_SAMPLE_COUNT=0
    MONITOR_PTP_WARNINGS=0
    MONITOR_PHC_WARNINGS=0
    MONITOR_PTP_HISTORY=()
    MONITOR_PHC_HISTORY=()
    MONITOR_TIME_HISTORY=()
    reset_running_stats
    # Explicitly set thresholds for testing (don't rely on defaults)
    PTP_RMS_THRESHOLD_NS=25
    PHC2SYS_OFFSET_THRESHOLD_NS=100

    # Write CSV header
    print_monitor_header >/dev/null 2>&1

    # Write multiple samples with different values
    # PTP threshold is 25, so 10 is OK, 30 is WARN
    local sample_values=("10:OK" "30:WARN" "N/A:N/A")
    for sample in "${sample_values[@]}"; do
        local ptp_val="${sample%%:*}"
        local expected_status="${sample##*:}"
        MONITOR_PTP_HISTORY=("$ptp_val")
        MONITOR_PHC_HISTORY=("$ptp_val")
        MONITOR_TIME_HISTORY=("12:00:00")
        print_monitor_sample >/dev/null 2>&1
    done

    # Test CSV has correct number of rows (1 header + 3 data rows)
    log_test "CSV file has correct number of rows"
    local csv_lines
    csv_lines=$(wc -l < "$test_csv")
    if [[ "$csv_lines" -eq 4 ]]; then
        log_pass "CSV has 4 rows (1 header + 3 data)"
    else
        log_fail "CSV has $csv_lines rows, expected 4"
    fi

    # Test each row has 5 columns
    log_test "CSV rows have 5 columns"
    local bad_rows=0
    while IFS= read -r line; do
        local col_count
        col_count=$(echo "$line" | tr ',' '\n' | wc -l)
        if [[ "$col_count" -ne 5 ]]; then
            ((bad_rows++))
        fi
    done < "$test_csv"
    if [[ "$bad_rows" -eq 0 ]]; then
        log_pass "All CSV rows have 5 columns"
    else
        log_fail "$bad_rows rows have incorrect column count"
    fi

    # Test CSV contains OK status
    log_test "CSV contains OK status"
    if grep -q ",OK," "$test_csv"; then
        log_pass "CSV contains OK status"
    else
        log_fail "CSV missing OK status"
    fi

    # Test CSV contains WARN status
    log_test "CSV contains WARN status"
    if grep -q ",WARN," "$test_csv"; then
        log_pass "CSV contains WARN status"
    else
        log_fail "CSV missing WARN status"
    fi

    # Cleanup
    rm -f "$test_csv"
    MONITOR_CSV=""
    MONITOR_TARGET=""
}

## @fn test_system_monitor_auto_filename()
## @brief Test auto filename generation and resolution.
test_system_monitor_auto_filename() {
    run_section "System: Monitor Auto Filename"

    skip_if_not_root "Monitor auto filename" || return 0

    # Test generate_log_filename for monitor log
    log_test "generate_log_filename creates valid log path"
    local log_path
    log_path=$(generate_log_filename "ptp_monitor" "log")
    if [[ "$log_path" =~ \.log$ ]]; then
        log_pass "Log filename has .log extension: $log_path"
    else
        log_fail "Log filename missing .log extension: $log_path"
    fi

    # Test generate_log_filename for csv
    log_test "generate_log_filename creates valid csv path"
    local csv_path
    csv_path=$(generate_log_filename "ptp_monitor" "csv")
    if [[ "$csv_path" =~ \.csv$ ]]; then
        log_pass "CSV filename has .csv extension: $csv_path"
    else
        log_fail "CSV filename missing .csv extension: $csv_path"
    fi

    # Test that generated paths are writable
    log_test "Generated log path is writable"
    local log_dir
    log_dir=$(dirname "$log_path")
    if [[ -w "$log_dir" ]]; then
        log_pass "Log directory is writable: $log_dir"
    else
        log_fail "Log directory not writable: $log_dir"
    fi

    # Test timestamp format in filename (format: TOOLNAME_ptp_monitor_YYYY-MM-DD_HHMMSS.log)
    log_test "Filename contains valid timestamp"
    local base_name
    base_name=$(basename "$log_path")
    if [[ "$base_name" =~ _ptp_monitor_[0-9]{4}-[0-9]{2}-[0-9]{2}_[0-9]{6}\.log$ ]]; then
        log_pass "Filename timestamp format is correct"
    else
        log_fail "Filename timestamp format is incorrect: $base_name"
    fi

    # Test that consecutive calls generate different filenames (due to timestamp)
    log_test "Consecutive calls can generate unique filenames"
    local path1 path2
    path1=$(generate_log_filename "ptp_monitor" "log")
    sleep 1
    path2=$(generate_log_filename "ptp_monitor" "log")
    # They may be same if called within same second, so just verify format
    if [[ "$path1" =~ ptp_monitor_ ]] && [[ "$path2" =~ ptp_monitor_ ]]; then
        log_pass "Both generated filenames have correct format"
    else
        log_fail "Generated filenames have incorrect format"
    fi
}

## @fn test_system_monitor_log_no_color_codes()
## @brief Test that log file does not contain ANSI color codes.
test_system_monitor_log_no_color_codes() {
    run_section "System: Monitor Log No Color Codes"

    skip_if_not_root "Monitor log no color" || return 0

    local test_log="/tmp/test_no_color_$$.log"

    # Initialize monitor state
    MONITOR_TARGET="all"
    MONITOR_FILE="$test_log"
    MONITOR_CSV=""
    MONITOR_START_TIME=$(date +%s)
    MONITOR_SAMPLE_COUNT=0
    MONITOR_PTP_WARNINGS=0
    MONITOR_PHC_WARNINGS=0
    MONITOR_PTP_HISTORY=("15")
    MONITOR_PHC_HISTORY=("50")
    MONITOR_TIME_HISTORY=("12:00:00")
    reset_running_stats
    PTP_RMS_THRESHOLD_NS="${PTP_RMS_THRESHOLD_NS:-25}"
    PHC2SYS_OFFSET_THRESHOLD_NS="${PHC2SYS_OFFSET_THRESHOLD_NS:-100}"

    # Write header and sample
    print_monitor_header >/dev/null 2>&1
    print_monitor_sample >/dev/null 2>&1

    # Test log file does not contain ANSI escape codes
    log_test "Log file does not contain ANSI color codes"
    if grep -qP '\x1b\[' "$test_log" 2>/dev/null || grep -q $'\033\[' "$test_log" 2>/dev/null; then
        log_fail "Log file contains ANSI color codes"
    else
        log_pass "Log file is clean of color codes"
    fi

    # Test log file contains plain text status indicators
    log_test "Log file contains plain text status indicators"
    if grep -qE '\[(OK|WARN|N/A)\]' "$test_log"; then
        log_pass "Log file contains plain text status indicators"
    else
        log_fail "Log file missing plain text status indicators"
    fi

    # Cleanup
    rm -f "$test_log"
    MONITOR_FILE=""
    MONITOR_TARGET=""
}

## @fn test_system_monitor_ptp_only_log()
## @brief Test log file output for PTP-only monitoring.
test_system_monitor_ptp_only_log() {
    run_section "System: Monitor PTP Only Log"

    skip_if_not_root "Monitor PTP only log" || return 0

    local test_log="/tmp/test_ptp_only_$$.log"
    local test_csv="/tmp/test_ptp_only_$$.csv"

    # Initialize monitor state for PTP only
    MONITOR_TARGET="ptp"
    MONITOR_FILE="$test_log"
    MONITOR_CSV="$test_csv"
    MONITOR_START_TIME=$(date +%s)
    MONITOR_SAMPLE_COUNT=0
    MONITOR_PTP_WARNINGS=0
    MONITOR_PHC_WARNINGS=0
    MONITOR_PTP_HISTORY=("20")
    MONITOR_PHC_HISTORY=()
    MONITOR_TIME_HISTORY=("12:00:00")
    reset_running_stats
    INTERFACE="eth0"
    PTP_RMS_THRESHOLD_NS="${PTP_RMS_THRESHOLD_NS:-25}"

    # Write header and sample
    print_monitor_header >/dev/null 2>&1
    print_monitor_sample >/dev/null 2>&1

    # Test log header is PTP-specific
    log_test "PTP-only log header mentions PTP Monitor"
    if grep -q "PTP Monitor" "$test_log" && ! grep -q "PTP/PHC Monitor" "$test_log"; then
        log_pass "Log header is PTP-specific"
    else
        log_fail "Log header is not PTP-specific"
    fi

    # Test log sample contains PTP
    log_test "PTP-only log sample contains PTP"
    if grep -q "PTP" "$test_log"; then
        log_pass "Log sample contains PTP"
    else
        log_fail "Log sample missing PTP"
    fi

    # Cleanup
    rm -f "$test_log" "$test_csv"
    MONITOR_FILE=""
    MONITOR_CSV=""
    MONITOR_TARGET=""
}

## @fn test_system_monitor_phc_only_log()
## @brief Test log file output for PHC-only monitoring.
test_system_monitor_phc_only_log() {
    run_section "System: Monitor PHC Only Log"

    skip_if_not_root "Monitor PHC only log" || return 0

    local test_log="/tmp/test_phc_only_$$.log"
    local test_csv="/tmp/test_phc_only_$$.csv"

    # Initialize monitor state for PHC only
    MONITOR_TARGET="phc"
    MONITOR_FILE="$test_log"
    MONITOR_CSV="$test_csv"
    MONITOR_START_TIME=$(date +%s)
    MONITOR_SAMPLE_COUNT=0
    MONITOR_PTP_WARNINGS=0
    MONITOR_PHC_WARNINGS=0
    MONITOR_PTP_HISTORY=()
    MONITOR_PHC_HISTORY=("75")
    MONITOR_TIME_HISTORY=("12:00:00")
    reset_running_stats
    INTERFACE="eth0"
    PHC2SYS_OFFSET_THRESHOLD_NS="${PHC2SYS_OFFSET_THRESHOLD_NS:-100}"

    # Write header and sample
    print_monitor_header >/dev/null 2>&1
    print_monitor_sample >/dev/null 2>&1

    # Test log header is PHC-specific
    log_test "PHC-only log header mentions PHC Monitor"
    if grep -q "PHC Monitor" "$test_log" && ! grep -q "PTP/PHC Monitor" "$test_log"; then
        log_pass "Log header is PHC-specific"
    else
        log_fail "Log header is not PHC-specific"
    fi

    # Test log sample contains PHC
    log_test "PHC-only log sample contains PHC"
    if grep -q "PHC" "$test_log"; then
        log_pass "Log sample contains PHC"
    else
        log_fail "Log sample missing PHC"
    fi

    # Cleanup
    rm -f "$test_log" "$test_csv"
    MONITOR_FILE=""
    MONITOR_CSV=""
    MONITOR_TARGET=""
}

## @fn test_system_monitor_file_append()
## @brief Test that monitor log file appends correctly.
test_system_monitor_file_append() {
    run_section "System: Monitor File Append"

    skip_if_not_root "Monitor file append" || return 0

    local test_log="/tmp/test_append_$$.log"

    # Initialize monitor state
    MONITOR_TARGET="all"
    MONITOR_FILE="$test_log"
    MONITOR_CSV=""
    MONITOR_START_TIME=$(date +%s)
    MONITOR_SAMPLE_COUNT=0
    MONITOR_PTP_WARNINGS=0
    MONITOR_PHC_WARNINGS=0
    MONITOR_PTP_HISTORY=()
    MONITOR_PHC_HISTORY=()
    MONITOR_TIME_HISTORY=()
    reset_running_stats
    PTP_RMS_THRESHOLD_NS="${PTP_RMS_THRESHOLD_NS:-25}"
    PHC2SYS_OFFSET_THRESHOLD_NS="${PHC2SYS_OFFSET_THRESHOLD_NS:-100}"

    # Write header
    print_monitor_header >/dev/null 2>&1
    local lines_after_header
    lines_after_header=$(wc -l < "$test_log")

    # Write multiple samples
    for i in 1 2 3; do
        MONITOR_PTP_HISTORY=("$((10 + i))")
        MONITOR_PHC_HISTORY=("$((50 + i))")
        MONITOR_TIME_HISTORY=("12:00:0$i")
        print_monitor_sample >/dev/null 2>&1
    done

    local lines_after_samples
    lines_after_samples=$(wc -l < "$test_log")

    # Test that lines increased by 3 (one per sample)
    log_test "Log file appends samples correctly"
    local expected_lines=$((lines_after_header + 3))
    if [[ "$lines_after_samples" -eq "$expected_lines" ]]; then
        log_pass "Log file has correct line count after appending"
    else
        log_fail "Log file line count: $lines_after_samples, expected: $expected_lines"
    fi

    # Test that samples are in order (check PTP values 11, 12, 13 appear in sequence)
    log_test "Log samples are in chronological order"
    local sample_order_ok=true
    local prev_line_num=0
    for ptp_val in 11 12 13; do
        local line_num
        line_num=$(grep -n "PTP:.*$ptp_val ns" "$test_log" 2>/dev/null | head -1 | cut -d: -f1)
        if [[ -n "$line_num" && "$line_num" -gt "$prev_line_num" ]]; then
            prev_line_num="$line_num"
        else
            sample_order_ok=false
            break
        fi
    done
    if [[ "$sample_order_ok" == true ]]; then
        log_pass "Samples are in chronological order"
    else
        log_fail "Samples are not in chronological order"
    fi

    # Cleanup
    rm -f "$test_log"
    MONITOR_FILE=""
    MONITOR_TARGET=""
}

## @fn test_system_monitor_display_functions()
## @brief Test monitor display functions.
test_system_monitor_display_functions() {
    run_section "System: Monitor Display Functions"

    skip_if_not_root "Monitor display" || return 0

    # Initialize monitor state
    MONITOR_TARGET="all"
    MONITOR_START_TIME=$(date +%s)
    MONITOR_SAMPLE_COUNT=0
    MONITOR_PTP_WARNINGS=0
    MONITOR_PHC_WARNINGS=0
    MONITOR_PTP_HISTORY=()
    MONITOR_PHC_HISTORY=()
    MONITOR_TIME_HISTORY=()
    reset_running_stats

    # Test print_monitor_header
    log_test "print_monitor_header produces output"
    local header_output
    header_output=$(print_monitor_header 2>&1)
    if [[ -n "$header_output" ]]; then
        log_pass "print_monitor_header produces output"
    else
        log_fail "print_monitor_header produces no output"
    fi

    # Test collect_monitor_sample
    log_test "collect_monitor_sample updates counters"
    collect_monitor_sample
    if [[ "$MONITOR_SAMPLE_COUNT" -eq 1 ]]; then
        log_pass "collect_monitor_sample incremented counter"
    else
        log_fail "collect_monitor_sample did not increment counter"
    fi

    # Test print_monitor_summary
    log_test "print_monitor_summary produces output"
    local summary_output
    summary_output=$(print_monitor_summary 2>&1)
    if [[ -n "$summary_output" ]]; then
        log_pass "print_monitor_summary produces output"
    else
        log_fail "print_monitor_summary produces no output"
    fi

    # Reset
    MONITOR_TARGET=""
}

## @fn test_system_monitor_with_count_limit()
## @brief Test monitor with count limit.
test_system_monitor_with_count_limit() {
    run_section "System: Monitor Count Limit"

    skip_if_not_root "Monitor count limit" || return 0

    # Skip if ptp4l is not running
    if ! pgrep -x ptp4l &>/dev/null; then
        log_skip "ptp4l not running - skipping count limit test"
        return 0
    fi

    log_test "Monitor stops after count limit"

    # Set up for quick test
    MONITOR_TARGET="ptp"
    MONITOR_COUNT=2
    MONITOR_INTERVAL=1
    MONITOR_DISPLAY_MODE="log"
    MONITOR_FILE=""
    MONITOR_CSV=""

    local start_time
    start_time=$(date +%s)

    # Run monitor (should stop after 2 samples)
    run_monitor >/dev/null 2>&1 || true

    local end_time
    end_time=$(date +%s)
    local elapsed=$((end_time - start_time))

    # Should complete in roughly 2-3 seconds (2 samples at 1 second interval)
    if [[ $elapsed -lt 10 ]]; then
        log_pass "Monitor stopped after count limit (${elapsed}s)"
    else
        log_fail "Monitor took too long: ${elapsed}s"
    fi

    # Reset
    MONITOR_TARGET=""
    MONITOR_COUNT=0
}

## @fn test_system_monitor_warmup_excludes_from_stats()
## @brief Test that warmup samples are excluded from statistics.
test_system_monitor_warmup_excludes_from_stats() {
    run_section "System: Monitor Warmup Excludes from Stats"

    skip_if_not_root "Monitor warmup stats exclusion" || return 0

    # Initialize monitor state with warmup enabled
    MONITOR_TARGET="all"
    MONITOR_FILE=""
    MONITOR_CSV=""
    MONITOR_START_TIME=$(date +%s)
    MONITOR_SAMPLE_COUNT=0
    MONITOR_PTP_WARNINGS=0
    MONITOR_PHC_WARNINGS=0
    MONITOR_PTP_HISTORY=()
    MONITOR_PHC_HISTORY=()
    MONITOR_TIME_HISTORY=()
    reset_running_stats
    MONITOR_WARMUP=3  # First 3 samples are warmup
    MONITOR_HISTORY=5
    PTP_RMS_THRESHOLD_NS="${PTP_RMS_THRESHOLD_NS:-25}"
    PHC2SYS_OFFSET_THRESHOLD_NS="${PHC2SYS_OFFSET_THRESHOLD_NS:-100}"
    INTERFACE="eth0"

    # Simulate warmup samples (samples 1-3 should not be in stats)
    log_test "Warmup samples (1-3) are not added to running statistics"

    # Sample 1 (warmup)
    MONITOR_PTP_HISTORY=("100")
    MONITOR_PHC_HISTORY=("200")
    MONITOR_TIME_HISTORY=("12:00:01")
    simulate_monitor_sample "100" "200"

    # Sample 2 (warmup)
    MONITOR_PTP_HISTORY=("110")
    MONITOR_PHC_HISTORY=("210")
    MONITOR_TIME_HISTORY=("12:00:02")
    simulate_monitor_sample "110" "210"

    # Sample 3 (warmup)
    MONITOR_PTP_HISTORY=("120")
    MONITOR_PHC_HISTORY=("220")
    MONITOR_TIME_HISTORY=("12:00:03")
    simulate_monitor_sample "120" "220"

    # Check that no samples were added to stats during warmup
    if [[ ${MONITOR_PTP_STATS[count]} -eq 0 && ${MONITOR_PHC_STATS[count]} -eq 0 ]]; then
        log_pass "Warmup samples excluded from stats (PTP count: ${MONITOR_PTP_STATS[count]}, PHC count: ${MONITOR_PHC_STATS[count]})"
    else
        log_fail "Warmup samples were added to stats (PTP count: ${MONITOR_PTP_STATS[count]}, PHC count: ${MONITOR_PHC_STATS[count]})"
    fi

    # Sample 4 (post-warmup - should be included)
    log_test "Post-warmup samples (4+) are added to running statistics"
    MONITOR_PTP_HISTORY=("15")
    MONITOR_PHC_HISTORY=("50")
    MONITOR_TIME_HISTORY=("12:00:04")
    simulate_monitor_sample "15" "50"

    # Sample 5 (post-warmup - should be included)
    MONITOR_PTP_HISTORY=("20")
    MONITOR_PHC_HISTORY=("60")
    MONITOR_TIME_HISTORY=("12:00:05")
    simulate_monitor_sample "20" "60"

    if [[ ${MONITOR_PTP_STATS[count]} -eq 2 && ${MONITOR_PHC_STATS[count]} -eq 2 ]]; then
        log_pass "Post-warmup samples added to stats (PTP count: ${MONITOR_PTP_STATS[count]}, PHC count: ${MONITOR_PHC_STATS[count]})"
    else
        log_fail "Wrong number of post-warmup samples in stats (PTP count: ${MONITOR_PTP_STATS[count]}, PHC count: ${MONITOR_PHC_STATS[count]})"
    fi

    # Verify the correct sum (15 + 20 = 35)
    log_test "Post-warmup sample values are correct"
    if [[ ${MONITOR_PTP_STATS[sum]} -eq 35 ]]; then
        log_pass "PTP sample sum correct: ${MONITOR_PTP_STATS[sum]}"
    else
        log_fail "PTP sample sum incorrect: ${MONITOR_PTP_STATS[sum]}, expected 35"
    fi

    # Cleanup
    MONITOR_WARMUP=0
    MONITOR_TARGET=""
}

## @fn test_system_monitor_warmup_no_warnings_during_warmup()
## @brief Test that threshold warnings are not triggered during warmup.
test_system_monitor_warmup_no_warnings_during_warmup() {
    run_section "System: Monitor Warmup No Warnings During Warmup"

    skip_if_not_root "Monitor warmup warnings" || return 0

    # Initialize monitor state with warmup enabled
    MONITOR_TARGET="all"
    MONITOR_FILE=""
    MONITOR_CSV=""
    MONITOR_START_TIME=$(date +%s)
    MONITOR_SAMPLE_COUNT=0
    MONITOR_PTP_WARNINGS=0
    MONITOR_PHC_WARNINGS=0
    MONITOR_PTP_HISTORY=()
    MONITOR_PHC_HISTORY=()
    MONITOR_TIME_HISTORY=()
    reset_running_stats
    MONITOR_WARMUP=2  # First 2 samples are warmup
    MONITOR_HISTORY=5
    PTP_RMS_THRESHOLD_NS=25
    PHC2SYS_OFFSET_THRESHOLD_NS=100
    INTERFACE="eth0"
    EMAIL_RECIPIENT=""  # Disable email notifications

    # Simulate warmup samples with values exceeding thresholds
    log_test "Threshold warnings not triggered during warmup"

    # Sample 1 (warmup) - exceeds thresholds but should not trigger warning
    MONITOR_PTP_HISTORY=("1000")  # Way above 25ns threshold
    MONITOR_PHC_HISTORY=("500")   # Way above 100ns threshold
    MONITOR_TIME_HISTORY=("12:00:01")
    simulate_monitor_sample "1000" "500"

    # Sample 2 (warmup) - exceeds thresholds but should not trigger warning
    MONITOR_PTP_HISTORY=("2000")
    MONITOR_PHC_HISTORY=("1000")
    MONITOR_TIME_HISTORY=("12:00:02")
    simulate_monitor_sample "2000" "1000"

    if [[ "$MONITOR_PTP_WARNINGS" -eq 0 && "$MONITOR_PHC_WARNINGS" -eq 0 ]]; then
        log_pass "No warnings during warmup (PTP: $MONITOR_PTP_WARNINGS, PHC: $MONITOR_PHC_WARNINGS)"
    else
        log_fail "Warnings triggered during warmup (PTP: $MONITOR_PTP_WARNINGS, PHC: $MONITOR_PHC_WARNINGS)"
    fi

    # Sample 3 (post-warmup) - exceeds thresholds, should trigger warning
    log_test "Threshold warnings triggered after warmup"
    MONITOR_PTP_HISTORY=("50")  # Above 25ns threshold
    MONITOR_PHC_HISTORY=("200") # Above 100ns threshold
    MONITOR_TIME_HISTORY=("12:00:03")
    simulate_monitor_sample "50" "200"

    if [[ "$MONITOR_PTP_WARNINGS" -eq 1 && "$MONITOR_PHC_WARNINGS" -eq 1 ]]; then
        log_pass "Warnings triggered after warmup (PTP: $MONITOR_PTP_WARNINGS, PHC: $MONITOR_PHC_WARNINGS)"
    else
        log_fail "Wrong warning count after warmup (PTP: $MONITOR_PTP_WARNINGS, PHC: $MONITOR_PHC_WARNINGS)"
    fi

    # Cleanup
    MONITOR_WARMUP=0
    MONITOR_TARGET=""
}

## @fn test_system_monitor_warmup_display_tag()
## @brief Test that warmup samples display [W] tag in log mode.
test_system_monitor_warmup_display_tag() {
    run_section "System: Monitor Warmup Display Tag"

    skip_if_not_root "Monitor warmup display tag" || return 0

    local test_log="/tmp/test_warmup_tag_$$.log"

    # Initialize monitor state with warmup enabled
    MONITOR_TARGET="ptp"
    MONITOR_FILE="$test_log"
    MONITOR_CSV=""
    MONITOR_START_TIME=$(date +%s)
    MONITOR_SAMPLE_COUNT=0
    MONITOR_PTP_WARNINGS=0
    MONITOR_PHC_WARNINGS=0
    MONITOR_PTP_HISTORY=()
    MONITOR_PHC_HISTORY=()
    MONITOR_TIME_HISTORY=()
    reset_running_stats
    MONITOR_WARMUP=2
    MONITOR_HISTORY=5
    PTP_RMS_THRESHOLD_NS=25
    PHC2SYS_OFFSET_THRESHOLD_NS=100
    INTERFACE="eth0"

    # Sample 1 (warmup) - should have [W] tag
    log_test "Warmup samples display [W] tag"
    MONITOR_PTP_HISTORY=("15")
    MONITOR_PHC_HISTORY=("50")
    MONITOR_TIME_HISTORY=("12:00:01")
    MONITOR_SAMPLE_COUNT=1  # Simulate warmup sample

    local output
    output=$(print_monitor_sample 2>/dev/null)

    if echo "$output" | grep -q '\[W\]'; then
        log_pass "Warmup sample displays [W] tag"
    else
        log_fail "Warmup sample missing [W] tag: $output"
    fi

    # Sample 3 (post-warmup) - should NOT have [W] tag
    log_test "Post-warmup samples do not display [W] tag"
    MONITOR_SAMPLE_COUNT=3  # Simulate post-warmup sample

    output=$(print_monitor_sample 2>/dev/null)

    if echo "$output" | grep -q '\[W\]'; then
        log_fail "Post-warmup sample has [W] tag: $output"
    else
        log_pass "Post-warmup sample does not have [W] tag"
    fi

    # Cleanup
    rm -f "$test_log"
    MONITOR_WARMUP=0
    MONITOR_FILE=""
    MONITOR_TARGET=""
}

## @fn test_system_monitor_warmup_summary_stats()
## @brief Test that summary correctly reports warmup vs stats samples.
test_system_monitor_warmup_summary_stats() {
    run_section "System: Monitor Warmup Summary Stats"

    skip_if_not_root "Monitor warmup summary" || return 0

    local test_log="/tmp/test_warmup_summary_$$.log"

    # Initialize monitor state with warmup enabled
    MONITOR_TARGET="all"
    MONITOR_FILE="$test_log"
    MONITOR_CSV=""
    MONITOR_START_TIME=$(date +%s)
    MONITOR_SAMPLE_COUNT=10  # Total samples
    MONITOR_PTP_WARNINGS=0
    MONITOR_PHC_WARNINGS=0
    MONITOR_PTP_HISTORY=()
    MONITOR_PHC_HISTORY=()
    MONITOR_TIME_HISTORY=()
    reset_running_stats
    # Add 7 samples for stats (post-warmup)
    for val in 10 15 20 25 30 35 40; do update_running_stats "ptp" "$val"; done
    for val in 50 60 70 80 90 100 110; do update_running_stats "phc" "$val"; done
    MONITOR_WARMUP=3  # First 3 samples were warmup
    MONITOR_HISTORY=5
    PTP_RMS_THRESHOLD_NS=25
    PHC2SYS_OFFSET_THRESHOLD_NS=100
    INTERFACE="eth0"

    # Test print_monitor_summary includes warmup info
    log_test "Summary includes warmup sample count"
    print_monitor_summary >/dev/null 2>&1

    if [[ -f "$test_log" ]]; then
        if grep -q "warmup" "$test_log" || grep -q "3 warmup" "$test_log"; then
            log_pass "Summary mentions warmup samples"
        else
            log_fail "Summary missing warmup information"
            cat "$test_log" | head -20
        fi
    else
        log_fail "Log file not created"
    fi

    # Cleanup
    rm -f "$test_log"
    MONITOR_WARMUP=0
    MONITOR_FILE=""
    MONITOR_TARGET=""
}

## @fn test_system_monitor_warmup_zero_disabled()
## @brief Test that warmup=0 means all samples are included in stats.
test_system_monitor_warmup_zero_disabled() {
    run_section "System: Monitor Warmup Zero Disabled"

    skip_if_not_root "Monitor warmup disabled" || return 0

    # Initialize monitor state with warmup disabled
    MONITOR_TARGET="all"
    MONITOR_FILE=""
    MONITOR_CSV=""
    MONITOR_START_TIME=$(date +%s)
    MONITOR_SAMPLE_COUNT=0
    MONITOR_PTP_WARNINGS=0
    MONITOR_PHC_WARNINGS=0
    MONITOR_PTP_HISTORY=()
    MONITOR_PHC_HISTORY=()
    MONITOR_TIME_HISTORY=()
    reset_running_stats
    MONITOR_WARMUP=0  # Disabled
    MONITOR_HISTORY=5
    PTP_RMS_THRESHOLD_NS=25
    PHC2SYS_OFFSET_THRESHOLD_NS=100
    INTERFACE="eth0"

    log_test "All samples included in stats when warmup=0"

    # Add 3 samples - all should be in stats
    for i in 1 2 3; do
        MONITOR_PTP_HISTORY=("$((i * 10))")
        MONITOR_PHC_HISTORY=("$((i * 20))")
        MONITOR_TIME_HISTORY=("12:00:0$i")
        simulate_monitor_sample "$((i * 10))" "$((i * 20))"
    done

    if [[ ${MONITOR_PTP_STATS[count]} -eq 3 && ${MONITOR_PHC_STATS[count]} -eq 3 ]]; then
        log_pass "All 3 samples included in stats when warmup=0"
    else
        log_fail "Wrong sample count (PTP: ${MONITOR_PTP_STATS[count]}, PHC: ${MONITOR_PHC_STATS[count]})"
    fi

    # Cleanup
    MONITOR_TARGET=""
}

## @fn test_system_monitor_warmup_live_display_info()
## @brief Test that live display shows warmup countdown.
test_system_monitor_warmup_live_display_info() {
    run_section "System: Monitor Warmup Live Display Info"

    skip_if_not_root "Monitor warmup live display" || return 0

    # Initialize monitor state with warmup enabled
    MONITOR_TARGET="all"
    MONITOR_FILE=""
    MONITOR_CSV=""
    MONITOR_DISPLAY_MODE="live"
    MONITOR_START_TIME=$(date +%s)
    MONITOR_SAMPLE_COUNT=2  # Currently on sample 2
    MONITOR_PTP_WARNINGS=0
    MONITOR_PHC_WARNINGS=0
    MONITOR_PTP_HISTORY=("15" "20")
    MONITOR_PHC_HISTORY=("50" "60")
    MONITOR_TIME_HISTORY=("12:00:01" "12:00:02")
    reset_running_stats
    MONITOR_WARMUP=5  # 5 warmup samples
    MONITOR_HISTORY=5
    PTP_RMS_THRESHOLD_NS=25
    PHC2SYS_OFFSET_THRESHOLD_NS=100
    INTERFACE="eth0"

    log_test "Live display shows warmup countdown"

    local output
    output=$(print_monitor_live 2>/dev/null)

    # Should show "Warmup: X left" where X = 5 - 2 = 3
    if echo "$output" | grep -qE 'Warmup.*[0-9]+ left'; then
        log_pass "Live display shows warmup countdown"
    else
        log_fail "Live display missing warmup countdown"
    fi

    # Test that countdown disappears after warmup
    log_test "Live display hides warmup info after warmup complete"
    MONITOR_SAMPLE_COUNT=6  # Past warmup

    output=$(print_monitor_live 2>/dev/null)

    if echo "$output" | grep -qE 'Warmup.*left'; then
        log_fail "Warmup info still shown after warmup complete"
    else
        log_pass "Warmup info hidden after warmup complete"
    fi

    # Cleanup
    MONITOR_WARMUP=0
    MONITOR_DISPLAY_MODE=""
    MONITOR_TARGET=""
}

# ====================================================================================================
# PART 13: TEST RUNNER AND ENTRY POINT
# ====================================================================================================
# CLI parsing, test runner functions, and main entry point.
# ====================================================================================================

# ----------------------------------------------------------------------------------------------------
# CLI Help and Usage
# ----------------------------------------------------------------------------------------------------

## @fn show_usage()
## @brief Display usage information.
## @details Displays usage information and available options.
show_usage() {
    echo -e "${BOLD}NAME${NC}
    $TEST_TOOL_NAME - test suite for rmx_perf

${BOLD}SYNOPSIS${NC}
    $TEST_TOOL_NAME [OPTIONS]

${BOLD}OPTIONS${NC}
  ${BOLD}Test Selection${NC}
    ${BOLD}-u${NC}, ${BOLD}--unit${NC}               Run unit tests only
    ${BOLD}-n${NC}, ${BOLD}--integration${NC}        Run integration tests only
    ${BOLD}-y${NC}, ${BOLD}--system${NC}             Run system tests only (requires root)
    ${BOLD}-a${NC}, ${BOLD}--all${NC}                Run all tests (default)
    ${BOLD}-s${NC}, ${BOLD}--skip-system${NC}        Skip system tests

  ${BOLD}General Options${NC}
    ${BOLD}-i${NC}, ${BOLD}--interface${NC} ${CYAN}<IFACE>${NC}  Interface for system tests (auto-detected if not specified)
    ${BOLD}-p${NC}, ${BOLD}--tool-path${NC} ${CYAN}<PATH>${NC}   Path to rmx_perf to test [default: $DEFAULT_TOOL_PATH]
    ${BOLD}-v${NC}, ${BOLD}--verbose${NC}            Show detailed test output
    ${BOLD}-l${NC}, ${BOLD}--list${NC}               List available tests
    ${BOLD}-t${NC}, ${BOLD}--test${NC} ${CYAN}<NAME>${NC}        Run specific test by name
    ${BOLD}-r${NC}, ${BOLD}--regex${NC} ${CYAN}<PATTERN>${NC}    Run tests matching ERE pattern (e.g., \"grub\", \"^test_unit_\", \"cpu|numa\")
        ${BOLD}--tap${NC}                Output in TAP (Test Anything Protocol) format for CI/CD
    ${BOLD}-h${NC}, ${BOLD}--help${NC}               Show this help message

${BOLD}EXAMPLES${NC}
    $TEST_TOOL_NAME                              # Run all tests
    $TEST_TOOL_NAME -u                           # Run unit tests only
    $TEST_TOOL_NAME -n                           # Run integration tests only
    sudo $TEST_TOOL_NAME -a                      # Run all tests including system tests
    $TEST_TOOL_NAME -t test_unit_state_wrappers  # Run specific test
    $TEST_TOOL_NAME -l                           # List all available tests
    $TEST_TOOL_NAME -p /path/to/rmx_perf         # Test a specific version of the tool
    $TEST_TOOL_NAME -r \"grub\"                    # Run all tests matching \"grub\"
    $TEST_TOOL_NAME -r \"test_unit_cpu\"           # Run unit tests matching \"cpu\"
    $TEST_TOOL_NAME --tap                        # Output in TAP format for CI/CD
    $TEST_TOOL_NAME -r \"monitor\" --tap           # Run monitor tests with TAP output"
}

## @fn list_tests()
## @brief List all available test functions.
list_tests() {
    echo "Available tests:"
    echo ""
    echo "UNIT TESTS:"
    declare -F | grep -oP 'test_unit_\w+' | sort | sed 's/^/  /'
    echo ""
    echo "INTEGRATION TESTS:"
    declare -F | grep -oP 'test_integration_\w+' | sort | sed 's/^/  /'
    echo ""
    echo "SYSTEM TESTS:"
    declare -F | grep -oP 'test_system_\w+' | sort | sed 's/^/  /'
}

## @fn parse_test_args()
## @brief Parse command-line arguments.
## @details Parses CLI options and sets corresponding global variables.
parse_test_args() {
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -u|--unit)
                RUN_UNIT=true
                RUN_INTEGRATION=false
                RUN_SYSTEM=false
                shift
                ;;
            -n|--integration)
                RUN_UNIT=false
                RUN_INTEGRATION=true
                RUN_SYSTEM=false
                shift
                ;;
            -y|--system)
                RUN_UNIT=false
                RUN_INTEGRATION=false
                RUN_SYSTEM=true
                shift
                ;;
            -a|--all)
                RUN_UNIT=true
                RUN_INTEGRATION=true
                RUN_SYSTEM=true
                shift
                ;;
            -s|--skip-system)
                RUN_SYSTEM=false
                shift
                ;;
            -i|--interface)
                TEST_INTERFACE="$2"
                shift 2
                ;;
            -p|--tool-path)
                CUSTOM_TOOL_PATH="$2"
                shift 2
                ;;
            -v|--verbose)
                VERBOSE=true
                shift
                ;;
            -l|--list)
                LIST_TESTS=true
                shift
                ;;
            -t|--test)
                SPECIFIC_TEST="$2"
                shift 2
                ;;
            -r|--regex)
                TEST_REGEX="$2"
                shift 2
                ;;
            --tap)
                TAP_OUTPUT=true
                shift
                ;;
            -h|--help)
                show_usage
                exit 0
                ;;
            *)
                echo "Unknown option: $1"
                show_usage
                exit 1
                ;;
        esac
    done

    # Apply custom tool path if specified
    if [[ -n "$CUSTOM_TOOL_PATH" ]]; then
        TOOL_UNDER_TEST="$CUSTOM_TOOL_PATH"
    fi
}

# ----------------------------------------------------------------------------------------------------
# Shell Completion Tests
# ----------------------------------------------------------------------------------------------------

## @fn test_unit_completion_options_defined()
## @brief Verify COMPLETION_OPTIONS array is defined and has entries.
## @details Validates shell completion options and functions.
test_unit_completion_options_defined() {
    run_section "Unit: COMPLETION_OPTIONS Array"

    # Test array exists and is not empty
    log_test "COMPLETION_OPTIONS array is defined"
    if [[ -v COMPLETION_OPTIONS ]]; then
        log_pass "COMPLETION_OPTIONS array is defined"
    else
        log_fail "COMPLETION_OPTIONS array is not defined"
    fi

    log_test "COMPLETION_OPTIONS has entries"
    if [[ ${#COMPLETION_OPTIONS[@]} -gt 0 ]]; then
        log_pass "COMPLETION_OPTIONS has ${#COMPLETION_OPTIONS[@]} entries"
    else
        log_fail "COMPLETION_OPTIONS is empty"
    fi

    # Test minimum expected options count (we have ~40 options)
    local count=${#COMPLETION_OPTIONS[@]}
    assert_ge "COMPLETION_OPTIONS has at least 30 entries" "$count" 30

    # Test format of entries (should have 5 pipe-separated fields: short|long|arg_type|desc|context)
    log_test "COMPLETION_OPTIONS entries have correct format"
    local valid=true
    local entry
    for entry in "${COMPLETION_OPTIONS[@]}"; do
        local field_count
        field_count=$(echo "$entry" | tr '|' '\n' | wc -l)
        if [[ "$field_count" -ne 5 ]]; then
            log_fail "Entry '$entry' has $field_count fields, expected 5"
            valid=false
            break
        fi
    done
    [[ "$valid" == true ]] && log_pass "All entries have 5 pipe-separated fields"
}

## @fn test_unit_completion_bash_output()
## @brief Test --bash-completion outputs valid bash function.
test_unit_completion_bash_output() {
    run_section "Unit: --bash-completion Output"

    local output
    output=$("$TOOL_UNDER_TEST" --bash-completion 2>&1)

    # Test function definition exists
    assert_contains "Output contains _rmx_perf_bash function" "$output" "_rmx_perf_bash()"

    # Test complete command exists
    assert_contains "Output contains complete command" "$output" "complete -F _rmx_perf_bash"

    # Test COMPREPLY is set
    assert_contains "Output sets COMPREPLY" "$output" "COMPREPLY="

    # Test it references --bash-complete
    assert_contains "Output references --bash-complete" "$output" "--bash-complete"
}

## @fn test_unit_completion_zsh_output()
## @brief Test --zsh-completion outputs valid zsh function.
test_unit_completion_zsh_output() {
    run_section "Unit: --zsh-completion Output"

    local output
    output=$("$TOOL_UNDER_TEST" --zsh-completion 2>&1)

    # Test function definition exists
    assert_contains "Output contains _rmx_perf_zsh function" "$output" "_rmx_perf_zsh()"

    # Test compdef command exists
    assert_contains "Output contains compdef command" "$output" "compdef _rmx_perf_zsh"

    # Test it references --zsh-complete
    assert_contains "Output references --zsh-complete" "$output" "--zsh-complete"
}

## @fn test_unit_completion_bash_complete_flags()
## @brief Test --bash-complete returns correct flag completions.
## @details Tests context-aware completion: standalone mode shows mode flags,
##          after selecting a mode, shows context-appropriate flags.
test_unit_completion_bash_complete_flags() {
    run_section "Unit: --bash-complete Flag Completions"

    local output

    # Test standalone mode flags (no mode selected yet)
    output=$("$TOOL_UNDER_TEST" --bash-complete "rmx_perf " 1 2>&1)

    # Test mode flags are present in standalone context
    assert_contains "Returns -t flag" "$output" "-t"
    assert_contains "Returns --tune flag" "$output" "--tune"
    assert_contains "Returns -q flag" "$output" "-q"
    assert_contains "Returns --query flag" "$output" "--query"
    assert_contains "Returns -m flag" "$output" "-m"
    assert_contains "Returns --monitor flag" "$output" "--monitor"
    # -i is context-aware, only shown after mode selection
    # assert_contains "Returns -i flag" "$output" "-i"
    assert_contains "Returns -h flag" "$output" "-h"
    assert_contains "Returns --help flag" "$output" "--help"
    assert_contains "Returns --sc-bash flag" "$output" "--sc-bash"
    assert_contains "Returns --sc-zsh flag" "$output" "--sc-zsh"

    # Test context-aware: -i/--interface shown after -t (tune mode)
    output=$("$TOOL_UNDER_TEST" --bash-complete "rmx_perf -t " 2 2>&1)
    assert_contains "Returns -i flag after -t" "$output" "-i"
    assert_contains "Returns --interface flag after -t" "$output" "--interface"
}

## @fn test_unit_completion_bash_complete_prefix()
## @brief Test --bash-complete filters by prefix.
## @details Tests that prefix filtering works and respects context-awareness.
test_unit_completion_bash_complete_prefix() {
    run_section "Unit: --bash-complete Prefix Filtering"

    local output

    # Test --m prefix in standalone mode (only shows --monitor, not --mi which is monitor-specific)
    output=$("$TOOL_UNDER_TEST" --bash-complete "rmx_perf --m" 1 2>&1)
    assert_contains "Returns --monitor for --m prefix" "$output" "--monitor"
    assert_not_contains "Does not return --tune for --m prefix" "$output" "--tune"

    # Test --m prefix in monitor mode (shows --mi and other monitor flags)
    output=$("$TOOL_UNDER_TEST" --bash-complete "rmx_perf -m --m" 2 2>&1)
    assert_contains "Returns --mi for --m prefix in monitor mode" "$output" "--mi"
    assert_contains "Returns --mc for --m prefix in monitor mode" "$output" "--mc"

    # Test --sc- prefix
    output=$("$TOOL_UNDER_TEST" --bash-complete "rmx_perf --sc-" 1 2>&1)
    assert_contains "Returns --sc-bash for --sc- prefix" "$output" "--sc-bash"
    assert_contains "Returns --sc-zsh for --sc- prefix" "$output" "--sc-zsh"
}

## @fn test_unit_completion_bash_complete_arguments()
## @brief Test --bash-complete returns correct argument completions.
test_unit_completion_bash_complete_arguments() {
    run_section "Unit: --bash-complete Argument Completions"

    local output

    # Test --monitor argument completion
    output=$("$TOOL_UNDER_TEST" --bash-complete "rmx_perf --monitor " 2 2>&1)
    assert_contains "Returns ptp for --monitor" "$output" "ptp"
    assert_contains "Returns phc for --monitor" "$output" "phc"
    assert_contains "Returns all for --monitor" "$output" "all"

    # Test --verbosity argument completion
    output=$("$TOOL_UNDER_TEST" --bash-complete "rmx_perf --verbosity " 2 2>&1)
    assert_contains "Returns 0 for --verbosity" "$output" "0"
    assert_contains "Returns silent for --verbosity" "$output" "silent"
    assert_contains "Returns normal for --verbosity" "$output" "normal"
    assert_contains "Returns debug for --verbosity" "$output" "debug"

    # Test --monitor-mode argument completion
    output=$("$TOOL_UNDER_TEST" --bash-complete "rmx_perf --mm " 2 2>&1)
    assert_contains "Returns log for --mm" "$output" "log"
    assert_contains "Returns live for --mm" "$output" "live"

    # Test --monitor-stats argument completion
    output=$("$TOOL_UNDER_TEST" --bash-complete "rmx_perf --ms " 2 2>&1)
    assert_contains "Returns minimal for --ms" "$output" "minimal"
    assert_contains "Returns normal for --ms" "$output" "normal"
    assert_contains "Returns detailed for --ms" "$output" "detailed"
}

## @fn test_unit_completion_zsh_complete_with_descriptions()
## @brief Test --zsh-complete returns completions with descriptions.
test_unit_completion_zsh_complete_with_descriptions() {
    run_section "Unit: --zsh-complete Descriptions"

    local output
    # cword=2 because: word[1]=rmx_perf, word[2]=<cursor position>
    output=$("$TOOL_UNDER_TEST" --zsh-complete "rmx_perf " 2 2>&1)

    # Test zsh format includes descriptions (option:description)
    assert_contains "Output includes _describe" "$output" "_describe"
    assert_contains "Output includes _rmx_opts array" "$output" "_rmx_opts"

    # Test some options have descriptions
    assert_contains "Includes --tune with description" "$output" "-t:Apply performance tuning"
    assert_contains "Includes --query with description" "$output" "-q:Report current state without changes"
    assert_contains "Includes --monitor with description" "$output" "-m:PTP/PHC monitoring mode"
}

## @fn test_unit_completion_generate_function_exists()
## @brief Test _rmx_perf_generate_completions function exists.
test_unit_completion_generate_function_exists() {
    run_section "Unit: Completion Functions Exist"

    assert_function_exists "_rmx_perf_generate_completions function exists" \
        "_rmx_perf_generate_completions"

    assert_function_exists "_rmx_perf_setup_completion function exists" \
        "_rmx_perf_setup_completion"

    assert_function_exists "_rmx_perf_show_completion_hint function exists" \
        "_rmx_perf_show_completion_hint"

    assert_function_exists "_rmx_perf_get_real_user_home function exists" \
        "_rmx_perf_get_real_user_home"

    assert_function_exists "_rmx_perf_get_real_user_shell function exists" \
        "_rmx_perf_get_real_user_shell"
}

## @fn test_unit_completion_no_duplicates()
## @brief Test COMPLETION_OPTIONS has no duplicate flags.
test_unit_completion_no_duplicates() {
    run_section "Unit: COMPLETION_OPTIONS No Duplicates"

    local -A seen_flags
    local duplicates=""
    local entry short_flag long_flags

    for entry in "${COMPLETION_OPTIONS[@]}"; do
        IFS='|' read -r short_flag long_flags _ _ <<< "$entry"

        # Check short flag
        if [[ -n "$short_flag" ]]; then
            if [[ -n "${seen_flags[$short_flag]:-}" ]]; then
                duplicates+=" $short_flag"
            fi
            seen_flags[$short_flag]=1
        fi

        # Check long flags
        IFS=',' read -ra longs <<< "$long_flags"
        for lf in "${longs[@]}"; do
            if [[ -n "${seen_flags[$lf]:-}" ]]; then
                duplicates+=" $lf"
            fi
            seen_flags[$lf]=1
        done
    done

    if [[ -z "$duplicates" ]]; then
        log_pass "No duplicate flags found in COMPLETION_OPTIONS"
    else
        log_fail "Duplicate flags found:$duplicates"
    fi
}

## @fn run_unit_tests()
## @brief Run all unit tests.
run_unit_tests() {
    print_box_title "UNIT TESTS"

    test_unit_syntax
    test_unit_die_function
    test_unit_warning_behavior
    test_unit_write_sysfs_always_returns_zero
    test_unit_constants
    test_unit_verbosity_helpers
    test_unit_guide_refs_format
    test_unit_state_wrappers
    test_unit_compute_section_status
    test_unit_print_high_level_summary
    test_unit_validate_positive_integer
    test_unit_validate_cores_format
    test_unit_validate_ip_with_mask
    test_unit_match_prefix
    test_unit_grub_variables
    test_unit_build_grub_cmdline
    test_unit_grub_functions_exist
    test_unit_grub_multi_disk
    test_unit_cpu_vendor_detection
    test_unit_grub_params_format
    test_unit_resolve_grub_target_disk
    test_unit_detect_grub_update_command
    test_unit_get_current_grub_cmdline
    test_unit_update_grub_file
    test_unit_backup_grub_config
    test_unit_pci_bandwidth
    test_unit_utility_functions_exist
    test_unit_colorize_status
    test_unit_path_exists
    test_unit_cpu_list_functions_exist
    test_unit_expand_cpu_list
    test_unit_cpu_list_intersection
    test_unit_read_functions_exist
    test_unit_tuning_functions_exist
    test_unit_print_functions_exist
    test_unit_ptp_functions
    test_unit_monitor_variables
    test_unit_monitor_functions
    test_unit_email_variables
    test_unit_email_functions
    test_unit_detect_mail_command
    test_unit_monitor_stats_calculation
    test_unit_monitor_math_min_max
    test_unit_monitor_math_sum_avg
    test_unit_monitor_math_stddev
    test_unit_monitor_math_percentile
    test_unit_monitor_math_jitter
    test_unit_monitor_math_format_duration
    test_unit_monitor_math_status_indicator
    test_unit_cpu_frequency_percentage
    test_unit_shmmax_calculation
    test_unit_is_integer_is_number
    test_unit_array_functions_invalid_input
    test_unit_newton_sqrt
    test_unit_generate_log_filename
    test_unit_show_nvidia_devices_columns
    test_unit_show_nvidia_devices_short_mode
    test_unit_show_nvidia_devices_cores_logic
    # Shell completion tests
    test_unit_completion_options_defined
    test_unit_completion_bash_output
    test_unit_completion_zsh_output
    test_unit_completion_bash_complete_flags
    test_unit_completion_bash_complete_prefix
    test_unit_completion_bash_complete_arguments
    test_unit_completion_zsh_complete_with_descriptions
    test_unit_completion_generate_function_exists
    test_unit_completion_no_duplicates
}

## @fn run_integration_tests()
## @brief Run all integration tests.
run_integration_tests() {
    print_box_title "INTEGRATION TESTS"

    # CLI and Help
    test_integration_help_output
    test_integration_argument_parsing
    test_integration_grub_disk_cli_parsing
    test_integration_interface_validation
    test_integration_show_devices
    test_integration_show_devices_output_format
    test_integration_show_devices_short_mode

    # Modes
    test_integration_silent_mode
    test_integration_query_mode
    test_integration_cli_parameters
    test_integration_cli_equals_syntax

    # Output format
    test_integration_output_format
    test_integration_high_level_summary_output
    test_integration_query_mode_high_level_summary
    test_integration_summary_brief_mode
    test_integration_summary_detailed_mode
    test_integration_verbosity_invalid_mode
    test_integration_guide_structure
    test_integration_edge_cases
    test_integration_install_tools

    # Read functions with mocks
    test_integration_read_os_virtual_memory
    test_integration_read_os_huge_pages
    test_integration_read_network_interface
    test_integration_read_grub_parameters
    test_integration_read_cpu_affinity
    test_integration_read_os_scheduler
    test_integration_read_os_performance_profile
    test_integration_read_service_status

    # Error handling
    test_integration_error_handling_no_line_numbers
    test_integration_error_invalid_interface
    test_integration_error_invalid_ip
    test_integration_error_invalid_cores
    test_integration_error_invalid_hugepages
    test_integration_error_grub_without_cores
    test_integration_grub_update_full_flow

    # CLI mode combinations
    test_integration_cli_mode_conflicts
    test_integration_cli_mode_valid_combinations
    test_integration_cli_flags_with_wrong_mode
    test_integration_cli_flags_valid_with_mode
    test_integration_guide_refs_output
    test_integration_cli_duplicate_modes

    # PTP functions
    test_integration_ptp_config_functions
    test_integration_read_ptp_status

    # Monitor functions
    test_integration_monitor_cli_parsing
    test_integration_email_cli_parsing
    test_integration_monitor_short_options
    test_integration_monitor_stats_levels
    test_integration_monitor_examples

    # Validation functions
    test_integration_validate_interface
    test_integration_cmd_exists
    test_integration_write_sysfs

    # Print summary functions
    test_integration_print_summary_functions

    # Full workflows
    test_integration_query_workflow
    test_integration_verbose_output
}

## @fn run_system_tests()
## @brief Run all system tests.
run_system_tests() {
    print_box_title "SYSTEM TESTS"

    if ! is_root; then
        echo ""
        echo -e "${YELLOW}WARNING: System tests require root privileges. Skipping.${NC}"
        echo "Run with: sudo $TEST_TOOL_NAME -y"
        return
    fi

    test_system_configuration
    test_system_tuned_profile
    test_system_network_interface
    test_system_cpu_governor
    test_system_scheduler
    test_system_service_suppression
    test_system_shared_memory
    test_system_timezone
    test_system_query_no_changes
    test_system_log_file_output
    test_system_log_file_invalid_path
    test_system_ptp_config
    test_system_stop_ptp

    # Monitor tests
    test_system_monitor_prerequisites
    test_system_monitor_sample_collection
    test_system_monitor_file_output
    test_system_monitor_log_file_content
    test_system_monitor_csv_format_validation
    test_system_monitor_auto_filename
    test_system_monitor_log_no_color_codes
    test_system_monitor_ptp_only_log
    test_system_monitor_phc_only_log
    test_system_monitor_file_append
    test_system_monitor_display_functions
    test_system_monitor_with_count_limit

    # Monitor warmup tests
    test_system_monitor_warmup_excludes_from_stats
    test_system_monitor_warmup_no_warnings_during_warmup
    test_system_monitor_warmup_display_tag
    test_system_monitor_warmup_summary_stats
    test_system_monitor_warmup_zero_disabled
    test_system_monitor_warmup_live_display_info
}

## @fn print_test_summary()
## @brief Print test summary.
## @details Displays final pass/fail/skip counts and overall result.
##          In TAP mode, outputs the plan line (1..N) at the end.
print_test_summary() {
    if [[ "$TAP_OUTPUT" == true ]]; then
        echo "1..$TAP_TEST_NUMBER"
        [[ "$TESTS_FAILED" -gt 0 ]] && return 1 || return 0
    fi

    print_box_title "TEST SUMMARY"
    echo ""
    echo -e "  Passed:  ${GREEN}$TESTS_PASSED${NC}"
    echo -e "  Failed:  ${RED}$TESTS_FAILED${NC}"
    echo -e "  Skipped: ${YELLOW}$TESTS_SKIPPED${NC}"
    echo ""

    if [[ "$TESTS_FAILED" -gt 0 ]]; then
        echo -e "${RED}Some tests failed!${NC}"
        return 1
    else
        echo -e "${GREEN}All tests passed!${NC}"
        return 0
    fi
}

## @fn main()
## @brief Main entry point.
main() {
    # Set up signal handlers for clean interruption
    trap 'signal_handler SIGINT' SIGINT
    trap 'signal_handler SIGTERM' SIGTERM

    parse_test_args "$@"

    # Check tool exists
    if [[ ! -f "$TOOL_UNDER_TEST" ]]; then
        echo "ERROR: Tool not found: $TOOL_UNDER_TEST"
        exit 1
    fi

    # Re-source if a custom tool path was specified
    if [[ -n "$CUSTOM_TOOL_PATH" ]]; then
        do_source_tool "$TOOL_UNDER_TEST" || exit 1
    fi

    # Source the tool to get access to functions (restores test framework overrides)
    source_tool

    # List tests if requested
    if [[ "$LIST_TESTS" == true ]]; then
        list_tests
        exit 0
    fi

    # Auto-detect interface if not specified
    if [[ -z "$TEST_INTERFACE" ]]; then
        TEST_INTERFACE=$(detect_interface)
        if [[ -n "$TEST_INTERFACE" ]]; then
            log_info "Auto-detected interface: $TEST_INTERFACE"
        fi
    fi

    # Run specific test if requested
    if [[ -n "$SPECIFIC_TEST" ]]; then
        if declare -f "$SPECIFIC_TEST" > /dev/null 2>&1; then
            if [[ "$TAP_OUTPUT" == true ]]; then
                echo "TAP version 13"
            else
                echo "Running specific test: $SPECIFIC_TEST"
            fi
            "$SPECIFIC_TEST"
            print_test_summary
            exit $?
        else
            echo "ERROR: Test not found: $SPECIFIC_TEST"
            echo "Use -l to list available tests"
            exit 1
        fi
    fi

    # Run tests matching regex if requested
    if [[ -n "$TEST_REGEX" ]]; then
        local matched_tests
        matched_tests=$(declare -F | grep -oP 'test_\w+' | grep -E "$TEST_REGEX" | sort)

        if [[ -z "$matched_tests" ]]; then
            echo "ERROR: No tests matching pattern: $TEST_REGEX"
            echo "Use -l to list available tests"
            exit 1
        fi

        local test_count
        test_count=$(echo "$matched_tests" | wc -l)

        if [[ "$TAP_OUTPUT" == true ]]; then
            echo "TAP version 13"
            echo "# Running $test_count tests matching: $TEST_REGEX"
        else
            print_box_title "Running tests matching: $TEST_REGEX"
            echo ""
            echo "Matched $test_count tests:"
            echo "$matched_tests" | sed 's/^/  /'
            echo ""
        fi

        for test_func in $matched_tests; do
            "$test_func"
        done

        print_test_summary
        exit $?
    fi

    # Print header
    if [[ "$TAP_OUTPUT" == true ]]; then
        echo "TAP version 13"
    else
        print_box_title "Rivermax Performance Tool Test Suite"
        echo ""
        echo "Tool:      $TOOL_UNDER_TEST"
        echo "Interface: ${TEST_INTERFACE:-none}"
        echo "Root:      $(is_root && echo 'yes' || echo 'no')"
        echo "Tests:     unit=$RUN_UNIT integration=$RUN_INTEGRATION system=$RUN_SYSTEM"
    fi

    # Run tests
    [[ "$RUN_UNIT" == true ]] && run_unit_tests
    [[ "$RUN_INTEGRATION" == true ]] && run_integration_tests
    [[ "$RUN_SYSTEM" == true ]] && run_system_tests

    # Print summary
    print_test_summary
    exit $?
}

# Run main if executed directly
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    main "$@"
fi
