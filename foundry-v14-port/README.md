# Foundry VTT v14 port — technical handoff

This folder contains only the technical compatibility/path metadata and a staging utility, not the compendium pack data. The original source archive was based on ObsidimanWizard/5e-complete-V11 at `0e2be4983a4744915948a392bfeacf6fae81fd26`. The corrected local package has ID `5e-complete`, version `0.3.3-v14.5`, and was tested in the project using Foundry 14.371 / dnd5e 6.1.2 with legacy 2014 rules. This folder does not constitute a complete release, license grant, or full migration patch.

## Files

- `manifest-delta.json`: selected technical fields and original/current pack paths; the legacy pack files and migrated LevelDB packs are intentionally not included. Do not copy this over `module.json`: altered metadata alone does not migrate files.
- `stage-module.ps1`: PowerShell 7 utility to take a local, verified copy of an already-installed compatible LevelDB module. Requires a closed Foundry instance, existing pack LOCKs, and new destination/manifest paths outside the source. It holds read-only exclusive handles on all pack LOCKs, retains numeric WAL `.log` files, omits only `LOCK`, `LOG`, `LOG.old`, hashes before/after/copy and fails closed on differences. It does not import, migrate, edit or upload any content. A failed stage has no verified manifest; do not install it.

Example with locally authorized content only:

```powershell
pwsh -File ./stage-module.ps1 -Source ./my-local-module -Destination ./local-only/my-module -Manifest ./local-only/manifest.json
```

Keep `local-only/` out of public commits, and do not upload source pack data, full descriptions, copyrighted assets, local data snapshots, or world/user settings without explicit redistribution rights. A public source repository is not proof of such rights. Preserve original attribution. No GitHub publication or upstream history modification has been performed by this utility.

The full corrected local stage and manifest (held separately and not publication candidates) are exact snapshots. A reproducible migration from the old source is not asserted: the historical project corrections rely on local source records, dnd5e resources, and project-specific input files. These scripts require separate review and sanitization before publication, and any data application must use authorized local sources.
