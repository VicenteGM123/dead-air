#!/usr/bin/env bash
# Runs the headless gameplay tests (tools/test_runner.gd) one by one and prints a summary.
#   GODOT=/path/to/godot4 tools/run_tests.sh [test ...]
# Run from dragon/game. Godot 4.7 or newer.
set -u
GODOT="${GODOT:-godot}"
SEED="${SEED:-1}"
TESTS=("$@")
if [ ${#TESTS[@]} -eq 0 ]; then
	TESTS=(settle idle gold key hold heavy park wall tray extract pinned carry escape quiet noise lose perf)
fi
fail=0
for t in "${TESTS[@]}"; do
	# (Quitting mid-scene leaves rendering resources alive: Godot lists them as leaks at exit. Not our concern here.)
	out=$(timeout 180 "$GODOT" --headless --path . --fixed-fps 60 -- "seed=$SEED" "test=$t" 2>&1 | grep -v "leaked at exit\|Pages in use exist at exit")
	line=$(printf '%s\n' "$out" | sed -n '/^TEST /,$p' | sed '/^WARNING\|^   at:\|ObjectDB\|^$/d')
	if [ -z "$line" ]; then
		echo "TEST $t CRASH"
		printf '%s\n' "$out" | grep -E "ERROR|SCRIPT" | head -5
		fail=1
	else
		echo "$line"
		printf '%s\n' "$line" | grep -q "^TEST [a-z_]* FAIL" && fail=1
	fi
	printf '%s\n' "$out" | grep -E "^(SCRIPT )?ERROR" | sort | uniq -c | head -5
done
exit $fail
