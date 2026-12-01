# Rigged student in Godot

The moving pedestrian is a skinned 3D student with a hoodie, sneakers, and a backpack. The campus scene still includes the distant procedural pedestrian.

## Implementation

- Blender 4.3 built the student from CC0 MPFB and MakeHuman assets. The head, hands, and eyes use anatomical meshes. The hoodie silhouette, straps, hair, and backpack were shaped for the simulator. [Provenance and rebuild instructions](../assets/student/SOURCES.md)
- The character exports as a 986 KiB GLB with 53 bones and a looping Walk clip. Godot imports the skin and animation and moves the player's collision-enabled pedestrian along an elliptical path. It turns the rig along the direction of travel.
- The renderer remains Godot Compatibility. YOLOv8 still receives only pixels from the camera at 320 × 320 after preprocessing.

## Real browser evidence

- [Front three-quarter view](screenshots/rigged-student/front.png)
- [Backpack and full-body detection on the analyzed frame](screenshots/rigged-student/analyzed.png)

All 19 regression tests and the Chromium integration suite passed. A Godot headless check advanced the Walk clip and confirmed that it changed the thigh bone pose. The close-view assertion observed the near student as a person at 77%. The two PNGs are separate captured frames, with the on-screen confidence shown in each. Some views still misclassified furniture, and one observed view labeled part of the window wall as a train.

In the final cloud run, eight warm inference samples ranged from 190 to 328 ms with a median of 300.5 ms. The browser recorded 9.9 animation callbacks per second in software WebGL. These are cloud measurements with the textured campus and 896 × 504 viewport. [Browser measurements](validation/rigged-student-browser.json) · [Close-view detection data](validation/rigged-student-close.json)
