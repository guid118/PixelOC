## PixelOC

PixelOC is an object-oriented Lua graphics/UI library for OpenComputers, developed for and tested with the OpenComputers version shipped by GregTech: New Horizons (GTNH). It is pre-release software: APIs may change, and there is no published release or changelog yet.

The library has widgets, controls, panes (including `ScrollPane`), color/palette utilities, and a `Scene` runtime. These are not all fully verified in-game. The interactive demonstration is `src/UI/tests/normal_UITest.lua`.

## Development and automated host tests

The repository includes a host-side test harness. It runs the actual library Lua modules with lightweight mocks for OpenComputers APIs; it does **not** emulate Minecraft or prove that GPU drawing, input, timing, or other in-game behavior matches GTNH.

Requirements: Node.js and npm. From the repository root, run:

```powershell
npm ci
npm run test:host
```

The first command installs the pinned test-runner dependencies from `package-lock.json`; the second runs the tests under `tests/host/`. The harness sets the Lua module path to `src/`, stubs OpenComputers modules, records GPU operations, and avoids writing the library's in-game log file to the host. It currently checks class construction/inheritance, region coordinates, redraw propagation, colored-region drawing, pane buffer lifecycle, and palette allocation/reuse. Add a focused regression test when fixing a bug so the same failure is caught on later agent runs.

These tests support an autonomous edit/test/revise loop for behavior covered by the mocks. They are fast feedback, not a substitute for in-game integration verification. Mock APIs can differ from actual OpenComputers behavior, and untested behavior remains unverified.

## Install in OpenComputers for an in-game check

There are no release downloads yet. To try the current source, copy the repository's `src/UI` directory into the OpenComputers computer's `home` directory so it appears as `home/UI`. Then run `UI/tests/normal_UITest.lua` from OpenOS. On a local Windows single-player world, the drive files are typically under `%appdata%\.minecraft\saves\<world>\opencomputers\<drive-address>\home`.

The in-game demo is interactive and is not launched by `npm run test:host`. Testing it still requires an OpenComputers/GTNH world or a separate automation bridge connected to such a world.

## Development roadmap

See [FEATURE_GAPS.md](FEATURE_GAPS.md) for documented development gaps and suggested widget additions. Candidate features are ideas, not commitments; host tests do not replace verification in GTNH/OpenComputers.

## Reporting issues

Check the [open issues](https://github.com/guid118/PixelOC/issues?q=is%3Aissue%20state%3Aopen) first. If you report a bug, include reproducible steps, the expected result, the actual result, and whether it occurs in the host harness, in GTNH, or both.
