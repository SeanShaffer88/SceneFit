# Verification history

## 0.2.0 reliability and packaging pass — 2026-12-04

- Python and Godot shortlist regression checks refuse broken JSON, invalid schemas and incomplete records without changing original or backup bytes. Valid replacements retain a byte-for-byte backup.
- The actual main scene now tests stale background results, latest selection, one occupied slot, and a failed library refresh preserving the existing index.
- Local rendered checks ran through the main entry point with the OpenGL compatibility renderer on NVIDIA GeForce RTX 5050, driver 621.24. The real Kenney box's color map was visible. The unit, huge-scale and missing-texture fixtures rendered successfully; the deliberately absent image emitted its expected importer warning.
- App-local synthetic mouse and keyboard events exercised filter focus and typing, list selection, baseline pinning and preview fitting. Captures covered 1280×800, a 1000×720 window request, and 150% application scaling; the page scrolled to make shortlist controls reachable. Screenshots and logs stay local under `verification/visual/` and `verification/visual-run.json`.
- The user coordinated desktop availability before rendered window checks. No global display settings or unrelated apps were changed. OS-level mouse/keyboard injection and Windows-wide DPI changes were not exercised. The computer-use plugin requires `node_repl` for native input, which this session did not expose; app-local event tests were used instead.
- The portable package uses private, checksum-pinned Python 3.15.2 and Godot 4.7.2 runtimes, with their original notices. Source and portable ZIPs are independently checked after extraction. Portable verification checks that detected runtime paths point inside the extracted archive.
- CI covers main-branch pushes, pull requests and tags. Only tag runs publish. Existing published assets and tags are not moved or overwritten.

## Initial 0.1.x checks — 2026-12-04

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
