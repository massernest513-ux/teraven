# TERAVEN

Original 2D procedural exploration / resource gathering game prototype.

## Features
- Triangular polygon terrain with varied flat colors and mountain boundary zones
- Random world seed and one-key regeneration (F1)
- Clickable ore and oil deposits with depletion and credits
- 2–5 generated settlements, each with 2–5 houses and villagers drawn from a built-in name table
- Colorful glowing anomalies, rings and particle-like orbiting marks
- Original procedural extraction and discovery chimes generated at runtime
- No downloaded art, audio, code, or copied game assets

## Run
Install Godot 4.3 or newer, open this folder as a project, and press F6/F5.

## Windows .exe
The repository includes a GitHub Actions workflow that exports a Windows executable using Godot 4.x and its export templates. On each push, download the **TERAVEN-Windows** artifact from the Actions run.

## Controls
- Left click: extract a resource / scan anomaly
- F1: generate a new world

## Notes
This is the first playable foundation. It is intentionally asset-free and uses custom code-drawn graphics and generated audio.
