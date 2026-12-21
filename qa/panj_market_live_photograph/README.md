# Бозори Панҷ: actual populated market, stock Solo

[Original unretouched PNG](market.png). Source `80ef1df2712631eec31e283a66966926c00de37d`, Godot 4.6.3 stock Android-profile data PCK SHA-256 `b3510d66b76ff29d8277c52b0b928b47498541958775575ab70952f50f24c4c4`; PNG SHA-256 `8424e4ba2d8f7576b1215ff746fdbb7d4845b9d9dc608aa8cdcc4f126eee8ef4`. Desktop software GLES llvmpipe, High render scale 1.0, 800×450. The aisle capture navigates stock menu → High → Solo, then repositions the observer to the authored market in the actual town and selects the existing 09:34 trading shift. The camera stands at a 1.66 m local eye and faces the original bread/produce stalls. Diagnostic camera and chosen observer/clock only: no spawned/staged people, no fabricated crowd, no replacement art and no compositing. Two people are clearly visible at this angle; four real actors fell inside the camera frustum, which does **not** mean that all four bodies are equally visible. No handset FPS or packaging claim.

```text
MARKET_PHOTO stock ready
MARKET_PHOTO selling=selling clock=574 workers=[&"seller", &"panj_pharmacy_assistant", &"panj_grocery_clerk"] active_residents=["p022_n01", "bog_rustam", "p040_n01"]
MARKET_PHOTO_CAPTURE aisle (800, 450) scale=1.0 native_actors_in_frustum=[["seller", "(1.100098, -0.004884, 2.5)"], ["p022_n01", "(-3.099854, -0.004864, 6.650879)"], ["bog_rustam", "(-3.099609, -0.004864, 0.860352)"], ["p040_n01", "(-4.099854, 0.02, 6.650391)"]]
```

Use a clean user-data folder, `OROM_MARKET_OUT` pointing to an existing absolute directory, a native graphical display and `godot --main-pack /path/to/stock.pck --script capture.gd -- --android-safe-profile`. No code or game asset changes are required in the shipping PCK.
