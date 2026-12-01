# Student asset sources

The student body topology, morphs, game-engine armature, and weights derive from the bundled CC0 assets in MPFB. The low-poly eyes and brown iris texture derive from the bundled CC0 assets in MakeHuman. The attached CC0 text is identical in the two upstream source checkouts.

- [MPFB bundled data at d9648f3](https://github.com/makehumancommunity/mpfb2/tree/d9648f3257a0b9712281d466245f30d656250154/src/mpfb/data)
- [MakeHuman eyes at a8bc2d5](https://github.com/makehumancommunity/makehuman/tree/a8bc2d54ff0ac92e78ff71431b1023eda42bf482/makehuman/data/eyes)

The garment shaping, backpack and straps, hair mesh, and in-place walk cycle were authored for this Godot project. MPFB and Blender run in the authoring step. The project ships the resulting GLB and its Godot import settings.

To regenerate with Blender 4.3 and the pinned source checkouts, run the generator from the repository root. `XDG_CONFIG_HOME` can point to a writable project or temporary directory on a managed runner.

```sh
blender -b --factory-startup --python-exit-code 1 --python scripts/build_student.py -- \
  /path/to/mpfb2 /path/to/makehuman assets/student/student.glb
```

Append `--blend /path/to/student.blend` to optionally save the packed editable Blender file.
