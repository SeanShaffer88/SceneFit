# Verification on 2026-12-04

All checks ran in isolated headless processes. No desktop, mouse or keyboard control was used. No global settings were changed.

- `Launch SceneFit.cmd --verify` passed from the parent directory through Windows PowerShell. This uses the same launcher as double-click, with the headless verification flag.
- `python test_cli.py` passed. It covers the launcher, JSON search, deterministic repeated comparison, a 100× ratio, unknown provenance, invalid file errors, shortlist persistence and unchanged catalog/model hashes. It restores the prior shortlist afterward.
- Godot 4.7.2 imported the real catalog model `3D/Architecture and props/kenney-factory-kit/Models/GLB format/box-small.glb`: dimensions 0.595 × 0.55 × 0.5, bottom Y 0, one mesh and one material surface, base color texture loaded, no detected warnings.
- The original unit cube measured 1 × 1 × 1. The original 100× cube measured 100 × 100 × 100 and raised a scale warning. The missing-texture fixture raised the expected image and missing-UV warnings.
- The actual Godot main scene instantiated without stderr. Its UI callbacks filtered, loaded a catalog GLB, pinned a baseline, replaced the slot with a fixture, fit the preview, and saved/read/removed a shortlist record. The layout stayed inside its logical 1280 × 800 viewport.
- Blender 5.3.0 ran with `--background --factory-startup --disable-autoexec --python blender_check.py` and independently confirmed the sorted dimensions of both cubes and the real catalog model. No asset or Blender settings were saved.
- The prepared index contains 677 GLBs. The catalog has no source field for 385 of them; these display unknown. Only one real catalog model was imported during this verification.
- SHA256 hashes of `Catalog/files.csv`, `Catalog/packs.json`, and the known-good model matched before and after the final integration tests. No `.godot` folder was created in GodotAssets.

Evidence: `results.json`, `cli.json`, and `blender.json` in this folder.

Not verified: interactive mouse/keyboard behavior, actual rendering and texture appearance, driver compatibility, window placement on this desktop, all catalog entries, animated geometry, or legal rights. The GUI was not opened on the shared desktop because other builds were running. Headless tests exercise the same scene and callbacks but cannot establish those visual properties.

Launch SceneFit normally for a manual visual check when the desktop is available. No approval or connection blocker remains for the delivered headless-tested version.
