# tools/weapons

The weapon view-model tooling (issue #35): the parametric generator (`build_viewmodels.py` with its part library
`viewmodel_lib.py` and one spec module per weapon in `specs/`), the measure gate (`measure_viewmodels.gd`, run by
`tests/assets/test_viewmodel_assets.gd` and standalone with `-s`), and the review render (`render_viewmodels.py`).
They run inside the pinned Blender (`gds tool path blender`) and Godot, never by hand from the shell alone; the
commands are at the top of each script and in docs/design/weapon-styles.md. The folder is left out of the export.

A rebuild is not byte-identical: Blender's bmesh output order varies between runs, so a fresh build can differ from
the committed file in triangle index order only. Geometry, JSON, sockets and every measure-gate figure are identical;
the gate, not the bytes, is the contract.
