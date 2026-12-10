# SceneFit

Compare 3D models in the same Godot scene before choosing what belongs in your game.

**On this page:** [Start here](#start-here) · [Guide](#help-and-reference) · [Changelog](CHANGELOG.md)

## Start here

Choose the Windows x64 portable ZIP unless you want the source. Place two models in the same view to compare scale and appearance.

[Downloads](https://github.com/SeanShaffer88/SceneFit/releases)

## Requirements

- Windows with Python **3.10 or newer**.
- A Godot **4** executable. Tested with Godot **4.7.2** and Python **3.15**.
- An existing catalog in the format below, or the included empty catalog for a fixture-only trial.

These requirements apply to the source distribution. The Windows x64 portable ZIP includes private Python 3.15.2 and Godot 4.7.2 runtimes with their notices. Blender is optional and used only for an independent geometry check. No assets from the developer's local GodotAssets library are included in this repository. The three small GLBs in `fixtures/` are original generated cubes.

## Help and reference

<details>
<summary>Usage and troubleshooting</summary>

**Audition GLB assets in the same Godot scene before choosing what belongs in your game.**

SceneFit is a local Windows tool for comparing models from an asset catalog. Swap candidates through one slot with a fixed camera, neutral lighting, a meter grid, origin axes, and a 1.8 m height reference. Check dimensions, pivot offsets, materials, and texture warnings, then save a shortlist with notes.

The desktop interface runs in Godot. A Python standard-library CLI exposes the core workflows as deterministic JSON. No Python packages or add-ons are required.

## What it does

- Search catalog GLBs by model, pack, or category.
- Replace the current model at the same scene origin, keeping camera and lighting fixed. Background imports keep the interface available, and rapid switches keep the latest request.
- Inspect imported bounds, center, bottom offset, mesh surfaces, material properties, and loaded base-color textures.
- Pin a baseline and compare the next candidate's largest dimension and bottom offset.
- Preview manual scale adjustments or fit a model to 2 m without editing the source.
- Flag missing external images, textured geometry without UVs, unassigned materials, unusual scale, and offset pivots.
- Save a local shortlist with notes, original paths, and recorded license/source metadata.

SceneFit reads models from their existing locations. It does not reorganize the library, modify a game project, or export third-party assets. Recorded provenance is **not legal clearance**; missing metadata displays **unknown**.

## Quick start

Download the **Windows x64 portable ZIP** from [Releases](https://github.com/SeanShaffer88/SceneFit/releases/latest), extract it into a writable folder, and double-click **Launch SceneFit.cmd**. No runtime installation is needed. Use **Choose library...** to select a library root, or try the original fixtures immediately. **Refresh** rebuilds SceneFit's index without changing the library. A failed refresh preserves the previous index.

The source ZIP is also available and requires separately installed Python and Godot. Checksums, manifests, and verification reports accompany both distributions.

Clone this repository or download and extract its source ZIP. Open PowerShell in the SceneFit folder.

If necessary, point the launchers at your installed tools. These variables apply to the current shell; they do not change system settings:

```powershell
$env:SCENEFIT_PYTHON = 'C:\Path\To\python.exe'
$env:SCENEFIT_GODOT = 'C:\Path\To\Godot.exe'
```

The Windows launchers use `SCENEFIT_PYTHON` when set, then bundled Python, then `C:\Python315\python.exe` if present, then `python.exe` on PATH. Godot detection checks `SCENEFIT_GODOT`, bundled Godot, the tested installation under `%LOCALAPPDATA%\Programs\Godot`, then `godot.exe` or `godot4.exe` on PATH. Run `SceneFit CLI.cmd doctor` to inspect the detected tools. `SCENEFIT_DATA_DIR` can override the default local data directory.

**With an existing asset library:**

```powershell
& '.\SceneFit CLI.cmd' catalog --library 'D:\Assets\GodotAssets'
& '.\Launch SceneFit.cmd'
```

If `GodotAssets` is beside the SceneFit folder, the launcher can build its index automatically. Otherwise it opens with test fixtures and the library picker. Tool paths must be available to the launching process when using the source distribution.

**Try it without an asset library:**

```powershell
& '.\SceneFit CLI.cmd' catalog --library '.\examples\empty-library'
& '.\Launch SceneFit.cmd'
```

Choose **Test fixtures** to audition the unit cube, the 100× cube, and the deliberately missing-texture cube. This indexes an empty library and replaces any existing SceneFit catalog index; rerun `catalog --library` with your real library to switch back. It does not change your shortlist or source library.

## Audition workflow

1. Filter the catalog and select a GLB. It replaces the previous candidate at the original origin and scale.
2. Read its raw bounds, pivot offsets, materials, warnings, and recorded provenance.
3. Click **Pin baseline**, then select another model to compare dimensions and bottom offsets.
4. Use **Fit to 2 m** to center, ground, and scale the preview. The numeric Scale control multiplies the preview scale. **Reset** restores source coordinates. Raw measurements remain unchanged.
5. Enter a note and click **Save shortlist**. Use **Shortlist** to revisit saved models or **Remove** to remove the selected record.

The grid spacing is one assumed meter. Red, green, and blue axes mark the original origin; the cyan reference is 1.8 m tall. A very large or offset model can be outside the fixed view until fitted. SceneFit assumes one Godot unit is one meter; verify the asset's source units yourself.

## JSON CLI

From this folder, run `python scenefit.py ...` or use the Windows wrapper:

```powershell
& '.\SceneFit CLI.cmd' list --query box --limit 10
& '.\SceneFit CLI.cmd' inspect 'D:\Assets\MyModel.glb'
& '.\SceneFit CLI.cmd' compare fixtures/unit-cube.glb fixtures/huge-cube.glb
& '.\SceneFit CLI.cmd' shortlist add fixtures/unit-cube.glb --note 'Reference dimensions'
& '.\SceneFit CLI.cmd' shortlist list
& '.\SceneFit CLI.cmd' shortlist remove fixtures/unit-cube.glb
& '.\SceneFit CLI.cmd' fixtures
```

`inspect` and `compare` accept exact catalog IDs or local GLB paths. Relative file paths resolve from the current working directory. Existing local GLBs can be inspected before any catalog is initialized.

Successful commands emit JSON to stdout. Runtime failures emit `{ "ok": false, "error": "..." }` and exit with code 1; argument usage errors use argparse's standard stderr and exit code 2. For unchanged files and inputs, reports are repeatable and contain no timestamps. Godot import logs are captured during inspection.

## Catalog format

A library root contains `Catalog/files.csv` and `Catalog/packs.json`. Model paths are relative to the library root and must remain inside it. Only rows with format `glb` are indexed. Existing library files are read only; SceneFit writes its own index beside the application.

Example `Catalog/files.csv`:

```csv
path,category,pack,format,bytes,pack_license_hint
Models/Crate.glb,Props,local-props,glb,12345,unknown
```

Example `Catalog/packs.json`:

```json
[
  {
    "pack": "local-props",
    "license": "unknown",
    "source": "unknown",
    "evidence": []
  }
]
```

License, source, and evidence are optional pack metadata. Evidence paths refer to records within the source library. The [empty example](examples/empty-library/Catalog) contains a header-only CSV and an empty pack list. Supply your own assets and provenance; the application's MIT license does not grant rights to those assets.

## Local files

| Path | Purpose |
| --- | --- |
| `data/catalog.json` | Generated index with local absolute asset paths |
| `data/shortlist.json` | Saved candidates and notes |
| `fixtures/` | Original test GLBs; regenerate with the `fixtures` command |
| `verification/` | Developer check notes and locally generated test reports |

Generated catalog data, shortlists, verification output, and Godot caches are excluded from Git. Each valid replacement saves the previous bytes to `data/shortlist.json.bak`. Invalid JSON or malformed shortlist records block writes and preserve both the original and last valid backup. Repair the JSON or restore the backup before saving again. Keep a separate backup for long-term recovery. Run one shortlist writer at a time; simultaneous GUI and CLI edits are not merged.

## License

SceneFit is available under the [MIT License](LICENSE). Third-party models and their licenses remain external. See the [changelog](CHANGELOG.md) for changes.

</details>

<details>
<summary>Build, tests and automation</summary>

## Verification and limits

The original local checks passed against a 677-GLB catalog: the real Kenney factory-kit `box-small.glb`, a 1 m cube, a 100× cube, and a missing-texture fixture. The launcher also instantiated the actual UI and exercised filtering, selection, baseline pinning, slot replacement, fitting, and shortlist persistence. Blender 5.3 independently matched the three geometry checks. See [verification notes](verification/NOTES.md).

To rerun the full development checks with that catalog available and indexed:

```powershell
& '.\Launch SceneFit.cmd' --verify
python test_cli.py
```

For fixture-only startup verification through the Windows launcher, use `Launch SceneFit.cmd --smoke`. `Launch SceneFit.cmd --visual-check` briefly opens a real rendered window, drives app-local input events, saves local screenshots, and exits; run it only when the desktop is available. These checks do not inject OS-level input into other applications.

Those checks depend on the external `kenney-factory-kit` catalog entry named `box-small`; it is not bundled. `blender_check.py` additionally expects the original sibling `GodotAssets` layout. For an independent fixture trial, use the empty catalog quick start and the CLI `compare` command above.

One background worker imports GLBs while the UI remains available. Selecting another candidate queues the latest request and discards stale results. Large GPU uploads can still briefly pause rendering. Bounds describe transformed static mesh AABBs, not animation poses, shader displacement, or exact occupied volume. Scale warnings use a largest dimension below 0.01 m or above 10 m; pivot warnings use a 0.05 m offset. Material and texture checks are heuristics, not a complete glTF validator.

Rendered UI checks passed with the OpenGL compatibility renderer on an NVIDIA RTX 5050, including a real catalog texture, fixture rendering, scripted input events, resizing, and 150% application scaling. The page scrolls when controls need more space. Physical desktop input, Windows-wide DPI changes, and other GPU drivers remain unverified. Headless checks do not establish visual correctness or asset rights. Other formats, automatic conversion, and multi-file staging are outside this version.

## Building a release

`VERSION` is the application version. Commit the changes and matching `docs/releases/vVERSION.md` notes, then push a matching stable tag such as `v0.2.0`. The [workflow](.github/workflows/release.yml) checks main-branch pushes and pull requests without publishing. For tags, it builds source and Windows x64 portable ZIPs from the same committed source, verifies inventories and hashes, and tests the extracted CLI and Godot UI headlessly with original fixtures. It publishes a draft only after downloading and checking each uploaded asset.

Manual **Run workflow** builds and tests an Actions artifact without creating a GitHub release. Maintainers can reproduce the packaging steps locally on Windows:

```powershell
python scripts/fetch_runtime.py --output verification/portable-runtime --cache verification/portable-cache
python scripts/build_release.py --tag v0.2.0 --output dist/source
python scripts/build_release.py --tag v0.2.0 --output dist/portable --runtime verification/portable-runtime
python scripts/verify_release.py --directory dist/source --report dist/source/verification.json
python scripts/verify_release.py --directory dist/portable --report dist/portable/verification.json
python scripts/assemble_release.py
```

The scripts require a committed ref containing the release version and notes. Both distributions exclude local data and third-party models. The portable archive includes checksum-pinned runtimes and their upstream notices. Existing remote tags and assets must match exactly; publication does not overwrite mismatches.

</details>
