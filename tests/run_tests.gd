extends SceneTree
## Headless rules tests: runs every test in tests/rules. From the project folder:
##   godot --headless --path . --script res://tests/run_tests.gd
## Only tests whose file or name contains a text:
##   godot --headless --path . --script res://tests/run_tests.gd -- turret
## (run `godot --headless --path . --import` once first if classes are new)

const ScriptErrorCounter := preload("res://tests/script_error_counter.gd")
const TESTS_DIR := "res://tests/rules"


func _init() -> void:
	var errors := ScriptErrorCounter.new()
	OS.add_logger(errors)
	var arguments := OS.get_cmdline_user_args()
	var wanted := arguments[0] if not arguments.is_empty() else ""
	var checks := 0
	var failures := 0
	var tests := 0
	for file in DirAccess.get_files_at(TESTS_DIR):
		if not file.ends_with("_tests.gd"):
			continue
		var script := load(TESTS_DIR.path_join(file)) as GDScript
		if script == null or not script.can_instantiate():
			print("FAIL  %s does not load" % file)
			failures += 1
			continue
		var suite: RefCounted = script.new()
		for method in suite.get_method_list():
			var test: String = method.name
			if not test.begins_with("test_") or (wanted != "" and not (file + test).contains(wanted)):
				continue
			tests += 1
			suite.current_test = test
			var errors_before := errors.count
			suite.call(test)
			if errors.count > errors_before:
				print("FAIL  %s: script error" % test)
				failures += 1
		checks += suite.checks
		failures += suite.failures
	if tests == 0:
		print("FAIL  no test contains '%s'" % wanted)
		failures += 1
	OS.remove_logger(errors)
	print("\n%d tests, %d checks, %d failed" % [tests, checks, failures])
	quit(1 if failures > 0 else 0)
