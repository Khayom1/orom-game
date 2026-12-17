# Dehqon ordinary utility pickup refinement source

All art is original CC0 OROM work. No real-world brand marks or external
textures are used. Protected steering, wheels, and wiper mesh vertex
arrays are copied directly from the published pickup. The original crate dimensions and positions are maintained; only its nearly invisible plank-edge bevels are simplified. Body appearance is
revised without changing any collider, position, orientation, seat, wheel
pivot, driving value, audio, or gameplay script.

Use Blender 4.3.2 and Python 3 with Pillow and NumPy. From the repository root:

    base=$(mktemp --suffix=.glb)
    git show a73eab52adfa288c9baa6e441c30b9523b817191:assets/rural_vehicle/rural_pickup.glb > "$base"
    tools/dehqon_refinement/rebuild.sh "$base" /tmp/dehqon-preview

The original `tools/build_rural_pickup.py` and `tools/rural_meshlib.py` stay
byte-identical. The wrapper patches disposable copies and uses the derivative
geometry code and core-glTF repacker for the new asset. Generated variants
should pass native checks; check the SHA-256 before replacing the verified
binary. Once adopted, update the model manifest and the existing
`rural_vehicle_assets.py --write-manifest` provenance receipt explicitly.
