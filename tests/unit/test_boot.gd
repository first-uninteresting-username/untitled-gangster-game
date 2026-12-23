extends GutTest
## Starts the game as a player does. Other tests load the main scene after the autoloads are ready,
## which hides mistakes in the startup order.


func test_the_game_starts_without_errors_or_warnings() -> void:
	var output: Array = []
	var arguments: PackedStringArray = [
		"--headless",
		"--path",
		ProjectSettings.globalize_path("res://"),
		"--quit-after",
		"60",
	]
	assert_eq(OS.execute(OS.get_executable_path(), arguments, output, true), 0)
	var text: String = output[0]
	assert_string_contains(text, "Started ")
	var problems: PackedStringArray = []
	for line: String in text.split("\n"):
		# The looping sounds are still held by the audio thread when the engine quits.
		if ("ERROR" in line or "WARNING" in line) and "leaked at exit" not in line:
			problems.append(line)
	assert_eq(problems.size(), 0, "\n".join(problems.slice(0, 5)))
