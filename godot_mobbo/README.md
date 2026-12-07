# MoBBo (Godot)

Godot port of the MoBBo balance-board therapy app. See `../CLAUDE.md` for what is ported and how it works.

## Running on Windows

1. Install Godot 4. No Python is needed to run the app.
2. Flash each board with `../s_mobbo/s_mobbo.ino` (left `Boardno "0"`, right `"1"`) and connect both via USB.
3. Close any Arduino serial monitor, open `project.godot` and run the project.
4. Press "Auto connect". Without boards, F9 turns on the keyboard board simulator.
