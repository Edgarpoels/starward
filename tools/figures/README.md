# Fit a ready-made character to our skeleton

Takes a character on the Mixamo skeleton (OpenGame, Mixamo) and makes one that `Fighter3D` plays with all our own moves. No Blender. Needs Python with numpy and Pillow, and Node.
**Do not commit the characters themselves**: see OpenGame in `docs/toolkit.md`.

    W=$(mktemp -d); T=tools/figures; OURS=assets/models/crew/captain.glb
    python3 $T/fit.py $T new.glb $OURS $W            # pose it like ours, move its weights to our bones
    node $T/slim.js $W 25000                         # fewer triangles; the face and hands keep most
    python3 $T/pack.py $T $OURS $W out.glb 1024      # write it, pictures 1024 across

`OURS` must be one of our own figures (it gives the bones). Tried 28 December on nadia-al-mansoor and idris-bamba: 186,000 to 25,000 triangles, 11 MB to 2.7 MB.
It cannot go far below 20,000: their pictures are cut into many small pieces and every seam is kept. Characters with extra limbs or no fingers have not been tried.
