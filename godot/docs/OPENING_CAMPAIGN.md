# Opening Campaign: First Light

This is the authored onboarding sequence for a new campaign. It is a one-time prologue, not a random event chain. Once completed, the normal node-to-node campaign takes over.

## Sequence and gates

1. **Earth Station / safe tutorial**
   - Begin docked at the home station with a starter player ship and a small allied patrol.
   - Teach camera movement and ship movement first; then inspection and contextual interaction.
   - Open refit, change one module, confirm the refit, and launch.
   - No hostile reinforcements or random director events are allowed during this stage.
2. **Routine retrieval**
   - Station Command offers exactly one fixed mission: travel to a nearby derelict relay, interact with its beacon, retrieve the navigation core, and return to Earth.
   - The destination is fixed and reachable in one jump. The objective is interaction, not combat.
   - On return, play the routine mission-complete dialogue and deliver the reward.
3. **False alarm**
   - Sensors report a small hostile patrol near Earth. The player and a small allied squadron engage it.
   - This encounter is deliberately winnable. Do not allow generic reinforcements to interrupt it.
   - After the patrol is destroyed, play the stand-down line and let the player believe the incident is over.
4. **The real fleet**
   - Reveal that the first patrol masked a much larger warp signature.
   - A large enemy fleet arrives in staged waves. Introduce the nemesis as **Admiral Kessa Vorn** (the name can later be selected from the campaign's nemesis roster).
   - Vorn's fleet includes heavy siege ships. Their target priority is exclusively hostile structures and the home flagship; they do not retaliate against ships.
5. **Earth Station siege and evacuation**
   - Siege ships take firing positions, visibly charge their main weapons, announce the station as their target, and fire in slow, readable volleys.
   - The player's attacks can damage or destroy siege ships, but the staged reinforcements make saving the station impossible in this prologue.
   - The siege weapons must never damage ships. Their direct and area damage are structure-only.
   - When the home station is lost, allies call the evacuation. The player escapes with at least one named ally, and the campaign continues from a new rally point with Earth marked lost.

## Siege weapon contract

- Siege hulls use their dedicated building target selector; they never fall back to the normal ship-target selector.
- Valid targets are hostile station entities and the hostile flagship only.
- Charge-up is long enough to read and react: Bombard 2.8 s, Breacher 3.0 s, Anvil main gun 3.4 s and its paired lances 1.8 s.
- The plasma splash from a siege weapon may damage nearby hostile structures, but must not splash hostile ships.
- If the building target is destroyed during charge-up, the shot aborts. The siege ship reacquires another building.
- A visual warning should identify the targeted building before impact; audio and camera emphasis should make each volley feel heavy without hiding player control.

## Authored comms

godot/scripts/ui/comms.gd contains the opening dialogue keys:
- opening_station, opening_refit
- opening_mission, opening_objective, opening_return
- opening_contact, opening_patrol, opening_false_alarm
- opening_anomaly, opening_nemesis
- opening_siege, opening_charge, opening_station_fall
- opening_evac, opening_last_words

The sequence controller should call these keys at the corresponding gates. Keep each dialogue event interruptible by urgent combat comms, but do not let random chatter overwrite a scripted line.

## Completion criteria

- A new campaign always begins at the same safe tutorial state.
- Each tutorial step advances only after the relevant player action; no timed auto-completion for movement, refit, interaction, or mission acceptance.
- The first patrol is winnable and the siege outcome is deterministic.
- Siege weapons never damage units, even through splash, and never target units.
- The player survives the prologue through an evacuation transition; this is not a game-over screen.
- Restarting the prologue reproduces the same sequence; subsequent campaign play is no longer scripted.
