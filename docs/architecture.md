# Architecture

The live cloud of the Trislab platform, described by files and applied by the pipeline from a pull request.

## Layers

| Layer | Folder | Depends on |
| --- | --- | --- |
| `platform` | `platform/azure/` | Nothing |
| `landingzones` | `landing-zones/` | `platform` |
| `stamps` | `stamps/` | `landingzones` |
| `global` | `global/edge/`, `global/github/` | `stamps` for records, certificates and hostnames |

The registers in `catalog/` are read by every layer, and the rules in `policy/` judge every plan. The full map of the
folders is in the [repository map](../AGENTS.md#repository-map), and the order of applying in
[How a change is applied](../AGENTS.md#how-a-change-is-applied).

The modules, stamp templates and app workflows that are pinned here live in `tl-platform`.
