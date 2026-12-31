# Trink release conventions

- `Trink/` is the addon source. `release/` and `screenshot/` are local builds and must not be committed.
- The first public GitHub version is `v0.2.45`.
- Add a fourth number for local test builds, for example `0.2.45.1`. Keep these local.
- Increase the three-part version for the next GitHub or CurseForge release, for example `v0.2.46`. Update `Trink/Trink.toc`, the UI fallback version, version checks, documentation, and the installable ZIP together.
- Run the four `tools/*.test.cjs` suites on the source and staged addon before publishing.
- For every public release, also install the verified `release/Trink` build into the local WoW Forever `_forever_/Interface/AddOns/Trink` folder. Verify the installed version and file hashes against the published ZIP and run all four suites on the installed copy. Leave saved settings and other addons untouched.
- The release ZIP contains only files loaded by WoW, the MIT license, and required bundled-library notices. First-party Lua comments are stripped by `tools/package-release.cjs`.
- Keep `Trink/Bindings.xml` at the addon root and out of `Trink/Trink.toc`. Listing it in the TOC caused `Unrecognized XML: Binding` warnings in earlier Buff Rag releases.
- CurseForge project `1862917` is published at `https://www.curseforge.com/wow/addons/trink`. The GitHub release workflow uploads the verified ZIP there using the `CURSEFORGE` GitHub Actions secret. Never put credentials in the repository or tool output.
- After pushing a three-part version to GitHub main and building `Trink-<version>-Forever.zip`, run `tools/publish-github-release.ps1 -Version <version>`. It uses Git Credential Manager without storing a token, checks the stage against the ZIP, creates a draft release, attaches the ZIP, and publishes it. Verify the `Publish to CurseForge` workflow accepted the file.

# Trink tooltips

- Keep tooltips short and conversational. Say what Trink will do, name the trinket when known, and finish with a brief click hint when useful.
