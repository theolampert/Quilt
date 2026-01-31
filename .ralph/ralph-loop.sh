#!/usr/bin/env bash
set -euo pipefail

# Configuration
REPO_DIR="/Users/theo/repos/quilt/Quilt"
MAX_ITERATIONS="${RALPH_MAX_ITERATIONS:-50}"
PROMPT_FILE="$REPO_DIR/.claude/PROMPT_build.md"
PLAN_FILE="$REPO_DIR/IMPLEMENTATION_PLAN.md"
LOG_FILE="$REPO_DIR/.ralph/iteration.log"

# State tracking
iteration=0
CONSECUTIVE_BUILD_FAILURES=0
CONSECUTIVE_TEST_FAILURES=0
NO_PROGRESS_COUNT=0
prev_commit=""

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
MAGENTA='\033[0;35m'
CYAN='\033[0;36m'
NC='\033[0m' # No Color

# Logging functions
log_info() {
    echo -e "${CYAN}[INFO]${NC} $1" | tee -a "$LOG_FILE"
}

log_success() {
    echo -e "${GREEN}[SUCCESS]${NC} $1" | tee -a "$LOG_FILE"
}

log_warn() {
    echo -e "${YELLOW}[WARN]${NC} $1" | tee -a "$LOG_FILE"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1" | tee -a "$LOG_FILE"
}

log_iteration() {
    echo -e "${MAGENTA}[ITERATION $1]${NC} $2" | tee -a "$LOG_FILE"
}

# Graceful interrupt handling
trap 'log_warn "Interrupted by user. Exiting..."; exit 130' INT TERM

# Initialize
cd "$REPO_DIR"
log_info "Ralph Loop starting..."
log_info "Max iterations: $MAX_ITERATIONS"
log_info "Working directory: $REPO_DIR"
echo "" | tee -a "$LOG_FILE"

# Check prerequisites
if [[ ! -f "$PROMPT_FILE" ]]; then
    log_error "Prompt file not found: $PROMPT_FILE"
    exit 1
fi

if [[ ! -f "$PLAN_FILE" ]]; then
    log_error "Implementation plan not found: $PLAN_FILE"
    exit 1
fi

# Check if status is already COMPLETE
check_completion() {
    if grep -q "## Status: COMPLETE" "$PLAN_FILE"; then
        log_success "Implementation plan marked as COMPLETE"
        return 0
    fi
    return 1
}

# Check exit criteria
check_exit_criteria() {
    # Check completion first
    if check_completion; then
        log_success "All work completed successfully!"
        return 0
    fi

    # Check iteration limit
    if [[ $iteration -ge $MAX_ITERATIONS ]]; then
        log_warn "Maximum iterations ($MAX_ITERATIONS) reached"
        return 1
    fi

    # Check consecutive build failures
    if [[ $CONSECUTIVE_BUILD_FAILURES -ge 2 ]]; then
        log_error "Build failed 2 consecutive times"
        return 3
    fi

    # Check consecutive test failures
    if [[ $CONSECUTIVE_TEST_FAILURES -ge 3 ]]; then
        log_error "Tests failed 3 consecutive times"
        return 2
    fi

    # Check for stuck progress
    if [[ $NO_PROGRESS_COUNT -ge 10 ]]; then
        log_error "No progress for 10 iterations (stuck)"
        return 4
    fi

    return 0
}

# Run validation
run_validation() {
    log_info "Running validation..."
    if "$REPO_DIR/.ralph/validate.sh" >> "$LOG_FILE" 2>&1; then
        CONSECUTIVE_BUILD_FAILURES=0
        CONSECUTIVE_TEST_FAILURES=0
        log_success "Validation passed"
        return 0
    else
        local exit_code=$?
        if [[ $exit_code -eq 3 ]]; then
            ((CONSECUTIVE_BUILD_FAILURES++))
            log_error "Build failed (consecutive failures: $CONSECUTIVE_BUILD_FAILURES)"
        elif [[ $exit_code -eq 2 ]]; then
            ((CONSECUTIVE_TEST_FAILURES++))
            log_error "Tests failed (consecutive failures: $CONSECUTIVE_TEST_FAILURES)"
        fi
        return $exit_code
    fi
}

# Check progress (has git commit changed?)
check_progress() {
    local curr_commit
    curr_commit=$(git rev-parse HEAD)

    if [[ -z "$prev_commit" ]]; then
        # First iteration, set baseline
        prev_commit="$curr_commit"
        NO_PROGRESS_COUNT=0
        return 0
    fi

    if [[ "$prev_commit" == "$curr_commit" ]]; then
        ((NO_PROGRESS_COUNT++))
        log_warn "No git commit this iteration (count: $NO_PROGRESS_COUNT/10)"
    else
        NO_PROGRESS_COUNT=0
        log_success "Progress detected: new commit $curr_commit"
        prev_commit="$curr_commit"
    fi

    if [[ $NO_PROGRESS_COUNT -ge 10 ]]; then
        return 4
    fi

    return 0
}

# Main loop
log_info "Starting autonomous development loop..."
echo "" | tee -a "$LOG_FILE"

while true; do
    ((iteration++))
    log_iteration "$iteration" "Starting iteration..."
    echo "" | tee -a "$LOG_FILE"

    # Check exit criteria before proceeding
    if ! check_exit_criteria; then
        exit_code=$?
        log_info "Exiting with code $exit_code"
        exit $exit_code
    fi

    # Run Claude with the prompt
    log_info "Running Claude agent..."
    if ! cat "$PROMPT_FILE" | CLAUDE_CONFIG_DIR=~/.claude-personal claude >> "$LOG_FILE" 2>&1; then
        log_error "Claude execution failed"
        exit 5
    fi
    echo "" | tee -a "$LOG_FILE"

    # Run validation
    if ! run_validation; then
        log_warn "Validation failed, continuing to next iteration..."
        echo "" | tee -a "$LOG_FILE"
        continue
    fi
    echo "" | tee -a "$LOG_FILE"

    # Check progress
    if ! check_progress; then
        log_error "No progress for too long, exiting"
        exit 4
    fi
    echo "" | tee -a "$LOG_FILE"

    log_iteration "$iteration" "Completed successfully"
    echo "" | tee -a "$LOG_FILE"

    # Brief pause between iterations
    sleep 2
done
