# Package Manager Assets

This folder contains package-manager-ready assets and templates for publishing `ai-team` as a global CLI.

## Included

- `scoop/ai-team.json` — Scoop manifest template for Windows.
- `homebrew/ai-team.rb` — Homebrew formula template for macOS/Linux.
- `chocolatey/` — Chocolatey package template for Windows.
- `winget/` — Winget manifest templates for Windows.

## Important

These files are repository-side assets only. Publishing to the actual package manager registries still requires:

1. Final release URLs
2. Checksums
3. Version bumps
4. Submission to the target registry/repository
