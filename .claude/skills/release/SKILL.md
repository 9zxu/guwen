---
name: release
description: Release a new version of 古文筆記 (Guwen) and write its GitHub Release notes. Use when bumping the version, tagging, publishing a release, updating the Homebrew cask, or writing or editing release notes / 版本說明 / change log.
---

# Release

## Release notes

Change logs live only in GitHub Release notes. There is no CHANGELOG.md.

- Two `##` sections: `Features` and `Bug Fixes`. Omit an empty one.
- Before writing, ask the user which language the notes should be in (e.g. 繁體中文 or English). Don't assume.
- Each bullet starts with a verb: 新增、修正、改為、移除…… in Chinese, or Add, Fix, Change, Remove… in English.
- Behavior changes go under `Features` and start with 改為 (or Change).
- One short line per bullet, user-facing: describe what the app does, never file names, variables, types or other implementation detail.
- Merge related commits into one bullet; skip refactors, chores and docs that users don't notice.

Gather changes with `git log --oneline <previous tag>..HEAD`. To fix notes after release, use `gh release edit vX.Y.Z --notes-file <notes.md>`.

The user writes the README; don't edit it.

## Steps

1. Write the notes to a file in the scratchpad, following the rules above, and show them to the user before releasing.
2. Run `scripts/release.sh X.Y.Z <notes.md>` with the working tree clean. It bumps `project.yml` and regenerates the Xcode project, builds the Release DMG, commits `chore: release vX.Y.Z`, tags and pushes, publishes the GitHub release, and updates `Casks/guwen.rb` in `../homebrew-tap` (override with `TAP=`).
3. Tell the user to run `brew update && brew upgrade --cask guwen`.
