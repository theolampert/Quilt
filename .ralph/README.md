# Ralph Loop - Autonomous Development Infrastructure

This directory contains the autonomous development loop based on the Ralph playbook methodology.

## Quick Start

### Test with Dry Run (2 iterations)
```bash
cd /Users/theo/repos/quilt/Quilt
RALPH_MAX_ITERATIONS=2 ./.ralph/ralph-loop.sh
```

### Full Run (50 iterations by default)
```bash
cd /Users/theo/repos/quilt/Quilt
./.ralph/ralph-loop.sh
```

### Monitor Progress
In another terminal:
```bash
tail -f /Users/theo/repos/quilt/Quilt/.ralph/iteration.log
```

### Manual Validation
```bash
./.ralph/validate.sh
```

## How It Works

1. **Loop starts** - Reads IMPLEMENTATION_PLAN.md to check status
2. **Claude runs** - Piped with PROMPT_build.md content
3. **Agent works** - Claims tasks, implements, tests, commits
4. **Validation** - Runs build, test, lint after each iteration
5. **Progress check** - Detects git commits for progress
6. **Repeat** - Until completion or exit criteria met

## Exit Criteria

### Success (Exit 0)
- IMPLEMENTATION_PLAN.md marked as "Status: COMPLETE"
- All tasks done

### Limits (Exit 1)
- Max iterations reached (default 50)

### Failures
- Exit 2: Tests failed 3 consecutive times
- Exit 3: Build failed 2 consecutive times
- Exit 4: No progress for 10 iterations (stuck)
- Exit 130: User interrupt (Ctrl+C)

## Configuration

Environment variables:
```bash
export RALPH_MAX_ITERATIONS=50  # Default: 50
```

## Files

- **ralph-loop.sh** - Main orchestration script
- **validate.sh** - Validation helper (build, test, lint)
- **iteration.log** - Colored log output (auto-generated)

## Key Features

- Autonomous task execution with TaskList/TaskGet/TaskUpdate
- Quality gates: Tests must pass every iteration
- Progress tracking: Git commits + IMPLEMENTATION_PLAN.md
- Stuck detection: Exits if no commits for 10 iterations
- Graceful interrupts: Ctrl+C handled cleanly
- Colored logging: Easy to read progress

## Integration with Project

The loop integrates with:
- **IMPLEMENTATION_PLAN.md** - Task list and progress
- **.claude/PROMPT_build.md** - Agent instructions
- **.claude/settings.json** - Permissions for git/file ops
- **AGENTS.md** - Project documentation
- **specs/** - Implementation specifications

## Monitoring

Watch for:
- Green ✓ - Successful operations
- Yellow ⚠ - Warnings (non-blocking)
- Red ❌ - Errors (may trigger exit)
- Cyan ℹ️ - Info messages
- Magenta [ITERATION N] - Iteration markers

## Tips

1. Start with a dry run to verify setup
2. Monitor iteration.log for progress
3. Let it run - it's designed to be autonomous
4. Interrupt with Ctrl+C if needed (safe)
5. Check git log to see commits made

## Troubleshooting

**Loop exits immediately with "COMPLETE"**
- Check IMPLEMENTATION_PLAN.md - status might already be COMPLETE
- Change status back to "IN PROGRESS" to continue

**Tests fail repeatedly**
- Loop will exit after 3 consecutive failures
- Fix the issue manually and restart loop

**No progress detected**
- Loop exits after 10 iterations without commits
- Agent might be stuck - check iteration.log
- Add more specific tasks to IMPLEMENTATION_PLAN.md

**Build fails**
- Loop exits after 2 consecutive build failures
- Fix syntax errors manually and restart

## Example Session

```bash
$ RALPH_MAX_ITERATIONS=5 ./.ralph/ralph-loop.sh
[INFO] Ralph Loop starting...
[INFO] Max iterations: 5
[ITERATION 1] Starting iteration...
[INFO] Running Claude agent...
[INFO] Running validation...
[SUCCESS] Validation passed
[SUCCESS] Progress detected: new commit abc123
[ITERATION 1] Completed successfully

[ITERATION 2] Starting iteration...
[INFO] Running Claude agent...
[INFO] Running validation...
[SUCCESS] Validation passed
[SUCCESS] Progress detected: new commit def456
[ITERATION 2] Completed successfully

[INFO] All work completed successfully!
```

## Safety

The loop is designed with safety in mind:
- Cannot push to remote (permission denied)
- Cannot run destructive git commands (reset --hard, etc.)
- Cannot delete files with rm -rf
- Validates after every change
- Tracks consecutive failures
- Detects stuck progress
- Graceful interrupt handling
