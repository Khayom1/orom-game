# Code38 visual stability budget

- Opel Enamel near/far source PBR parameters match. High/Ultra now reuse the same shader instance and one existing reflection atlas on both geometry tiers; the damage shader keeps that finish too. Low retains the original standard material. Native asset test: 20/20.
- Existing visible private near detail is retained to 44 m plus existing padding rather than being dropped immediately outside the 26 m admission band. Admission radius, wheel/physics identity and offscreen memory reclamation remain unchanged. The test checks a real stage car at 20 m and 35 m then turning away (6/6).
- Six Dehbaland lots retain their source distant exterior; H06 uses its authored 776-triangle exterior proxy, three houses use authored far meshes, and H04/H09 retain their original separate shell and yard meshes. No distant interior/physics/actors. Near lot is shown before the exterior fallback is hidden, and fallback returns before lot retirement.
- Terrain tile membership revision skips redundant visual mask scans; tile selection, mask values, collision and materials are unchanged. Actual world test: 58/58.
- This prevents the specific hard disappearances/material pop proven in native tests. It is not a claim of pixel-identical art through all LODs, nor a physical Android FPS or thermal measurement. No resolution scaling or lower selected quality is added.
