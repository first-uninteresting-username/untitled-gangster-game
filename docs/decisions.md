# Decisions

Changes to design defaults in `SPEC.md`, and technical choices it leaves open. Newest first.

## 2026-12-23: development tooling

- **`just` is the only command surface.** People, agents and CI run the same recipes.
- **GUT 9.7.1 is the test runner,** vendored so a clone works offline. It fails tests on engine and script errors.
- **`gdscript-formatter` handles formatting and linting,** so there is one GDScript tool instead of two.
- **Headless runs use isolated Godot data** in `.cache/godot/`, so tests cannot touch real saves.
