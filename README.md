# FS22_MajorServiceDecay

Addon for [FS22_MajorService](https://www.farming-simulator.com/). Each major service becomes less effective and more expensive, so machines eventually need replacing. No hard service cap — economics force the choice.

Requires: `FS22_MajorService`

Tune curves in `config.lua`.

## Releasing

Distribution zips are built by GitHub Actions — **no Lua minification** (readable scripts, same as ModHub practice).

1. Merge your changes to `main`.
2. Publish a GitHub Release with the desired version tag (a leading `v` is OK).
3. The [Release](.github/workflows/release.yml) workflow writes that version into `modDesc.xml` **inside the zip only**, then attaches `FS22_MajorServiceDecay.zip` (flat layout: `modDesc.xml` at zip root).

Manual dry-run: Actions → **Release** → Run workflow (optional version input; uploads a zip artifact only).
