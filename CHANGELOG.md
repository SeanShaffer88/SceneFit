# Changelog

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
