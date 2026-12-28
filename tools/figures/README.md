# Fit a ready-made character to our skeleton

Takes a character on the Mixamo skeleton (OpenGame, Mixamo) and makes one that `Fighter3D` plays with all our own moves. No Blender. Needs Python with numpy and Pillow, and Node.
**Do not commit the characters themselves**: see OpenGame in `docs/toolkit.md`.

    W=$(mktemp -d); T=tools/figures; OURS=assets/models/crew/captain.glb
    python3 $T/fit.py $T new.glb $OURS $W            # pose it like ours, move its weights to our bones
    python3 $T/touch.py $W 1.690                     # paint out dark patches on bare hands; the number is the height of a brow ridge to flatten (leave it out if there is none)
    python3 $T/face.py $W <name>                     # heal blemishes outlined in faces.json, fill round the eyeballs, smooth the light (look at $W/front.png)
    node $T/outer.js $W                              # drop the hidden skin inside, which pokes through as black marks
    node $T/slim.js $W 30000                         # fewer triangles; the face and hands keep most
    python3 $T/pack.py $T $OURS $W out.glb 1024      # write it, pictures 1024 across

`OURS` must be one of our own figures (it gives the bones). Tried 28 December on nadia-al-mansoor and idris-bamba: 186,000 to 30,000 triangles, 11 MB to 3.2 MB.
How many triangles a person needs differs: 36,000 is plenty for some, 60,000 for those with bare arms or many straps. Too few shows as missing forearms, spiky fingers and chips in the face: look at every one. 21 people done 28 December (3.2 to 5.9 MB each); yuna-fukuda and hector-aguilera did not work.
It cannot go far below 20,000: their pictures are cut into many small pieces and every seam is kept. Some have finger bones that move nothing: `fit.py` shares the hand out among them, so the fingers curl. It works on nadia-al-mansoor; hector-aguilera's gloves came out badly.
`Fighter3D` also needs softer light and a lighter colour wash for them (0.12, not 0.35): only done in the private copy so far.
Characters with extra limbs or no fingers have not been tried.
