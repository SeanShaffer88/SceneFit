# Changelog

## 0.2.0 — Reliability and portable Windows package

- Wait briefly for a newly created GitHub draft to appear before requiring a publication-job retry. These retries only read remote state and never create duplicate drafts.
- Refuse malformed shortlist data in both the UI and CLI, preserve the original file, and back up the previous valid bytes before each save.
- Keep candidates from different library roots distinct even when their relative catalog IDs match.
- Add an in-app library picker and refresh action. Fresh startup offers original fixtures without requiring a CLI setup step.
- Show all matching catalog entries and fixtures when the search box is empty.
- Import models and index catalogs in background workers. Rapid selection changes keep only the latest model request.
- Add routine checks for main-branch pushes and pull requests, including damaged shortlists and extracted package checks.
- Add a Windows x64 portable ZIP with private, checksum-pinned Python and Godot runtimes and their notices.
- Verify the rendered OpenGL UI, known catalog material, input event routing, resizing, and 150% application scaling. Add page scrolling for smaller logical windows.

## 0.1.1 — First published release

- Fixed release publication to discover unpublished drafts through authenticated, paginated release listings.
- Added a regression check for draft discovery. Kept the unsuccessful v0.1.0 tag and draft unchanged.

## 0.1.0 — First release

- Added a tag-triggered GitHub Actions workflow that packages committed source and runs headless checks against the extracted Windows ZIP.
- Added release version metadata, per-file hashes, a ZIP checksum, and packaged verification evidence.
- Added fixture-only UI verification so releases can be tested without the private asset library.
- Added release publishing that verifies uploaded bytes before publication and refuses mismatched existing tags or assets.

## Repository publication

- Expanded the README with portable setup, catalog schema, CLI examples, verification requirements, and known limits.
- Added an empty example catalog for trying the original fixtures without a third-party asset library.
- Preserved the repository's existing MIT license. Generated indexes, shortlists, and local test output stay outside version control.

## 2026-12-04 — First local Windows version

- Added a searchable GLB index backed by the existing GodotAssets catalog.
- Added a neutral Godot test scene with one replaceable model slot, fixed camera and lights, a meter grid, origin axes and a height reference.
- Added raw bounds, pivot offsets, material and texture warnings, and a pinned baseline comparison.
- Added preview scale and fit controls that leave source files unchanged.
- Added a local shortlist with notes and recorded source/license metadata. Missing provenance is shown as unknown.
- Added a standard-library Python JSON CLI and Windows launchers.
- Added original scale and missing-texture fixtures and headless checks through the launch entry point.
