# Source16 player regression asset

This offline test fixture is excluded from Godot import and Android export. It preserves the original unpooled animation accessors. The shipped player still uses shared samples.

Rebuilt from the [pinned inputs](../../../assets/characters/sources.json) with the original [Source16 builder](https://github.com/Khayom1/orom-game/blob/1cefb799ad4b6519b02ead0aded31d546c5cdf31/tools/fetch_character.py), Ubuntu 24.04 Blender 4.0.2, NumPy 2.2.6 and Pillow 11.3.0. The SHA-256 must be `9164a3a41b60a4abbf3f8777f07b953f721d250a26ff1de95cba00f5b4b8cb76`. Run the builder in a separate working directory with the verified animation inputs cached. Never overwrite the current player.

Microsoft Rocketbox, copyright (c) 2020 Microsoft, [MIT license](../../../assets/characters/LICENSE-MICROSOFT.md). [Conversion credits and license](../../../assets/characters/LICENSE-CONVERSION.md).
