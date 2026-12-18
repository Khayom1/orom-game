# OROM 0.5.4: Opel braking and LAN passengers

The touch HUD has no clutch control. Previously the Astra disengaged the clutch only once chassis speed fell below 2 m/s under hard braking; locked driven wheels could pull the engine to a stall earlier. The district's existing manual transmission now opens the clutch under full braking or when the driven shaft approaches idle during braking/coasting. It still uses the same gears and wheel physics.

Both players can enter passenger doors of the other's **stopped** Opel. The owner approves the nearby numbered passenger seat; the passenger never gets steering, brake, gear, ignition, keys, or authority to move the car. Both players continue to see the rider in the selected seat. Exit is available when the car is safely stopped. If the other player disconnects, the rider steps out onto the last validated nearby ground, with the original boarding point as fallback. Returning as a guest saves that safe ground, not a seat in the other player's vehicle. The guest's own previously supported Opel resume remains distinct.

LAN protocol 9: both Android devices need version 0.5.4. All voice and outdoor-spawn changes from 0.5.3 remain. Android hardware was not used in native QA.
