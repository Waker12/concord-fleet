# Opening Campaign: First Light

## Architecture: isolated prologue mode

The opening is a separate game mode, not a tutorial flag layered over the normal campaign.

- The start-menu **New campaign** action launches a dedicated, deterministic prologue controller and scenario.
- The prologue owns its own state, map setup, mission objectives, dialogue queue, scripted spawns, pause state, and completion condition. It does not run the normal campaign's live-update loop, relief dispatch, random events, reinforcement timer, or turn economy.
- The regular campaign remains untouched while the prologue is active. The prologue uses the existing battle simulation and HUD where practical, but owns all scenario progression.
- The **Skip tutorial** action bypasses the prologue and starts a fresh standard generated campaign.
- Completing the prologue runs a clean handoff: discard the prologue scenario and its callbacks/timers, restore normal pause/time state, then create a fresh standard campaign. The player receives a short debrief/transition so the prologue's evacuation has a narrative payoff; the standard campaign then runs with its ordinary systems.
- Pause-menu skip is visible only while the prologue mode is active. Restart while in prologue restarts the prologue from its deterministic opening state; restart in standard campaign retains normal campaign behavior.

This separation is deliberate: no tutorial conditionals should be added to the ordinary campaign director, economy, turn progression, mission generator, or fleet AI. Prologue-specific behavior belongs in its controller.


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

The isolated `Prologue` controller invokes these keys at the corresponding scripted gates. Keep each dialogue event interruptible by urgent combat comms, but do not let random chatter overwrite a scripted line.

## Completion criteria

- A new campaign always begins at the same safe tutorial state.
- Each tutorial step advances only after the relevant player action; no timed auto-completion for movement, refit, interaction, or mission acceptance.
- The first patrol is winnable and the siege outcome is deterministic.
- Siege weapons never damage units, even through splash, and never target units.
- The player survives the prologue through an evacuation transition; this is not a game-over screen.
- Restarting the prologue reproduces the same sequence; subsequent campaign play is no longer scripted.


## Tutorial pause and skip contract

The tutorial must distinguish **instruction pauses** from **hands-on practice**:

- While a tutorial instruction card, dialogue choice, or refit/mission explanation is open, pause the scene tree so combat, projectiles, cooldowns, AI, production, timers, and campaign clocks cannot advance. Tutorial UI and dialogue must use an always-processing UI layer so the player can continue or skip while paused.
- During a hands-on movement or interaction step, unpause only the local simulation needed for that action. Keep campaign-level pressure systems disabled for the entire prologue: no random director events, ambushes, reinforcements, relief deployments, passive campaign economy ticks, automatic turn advancement, unrelated mission generation, or background fleet movement.
- The tutorial controller owns the transition between these states. It must explicitly pause before showing a step prompt and resume only when the player chooses Continue or the required action is detected. Never let an instructional pause be bypassed by an ordinary simulation timer.
- The pause menu must remain available during the tutorial. If the player pauses manually, preserve the current tutorial step and do not advance its action gate.
- Add a visible **Skip tutorial** action on the opening menu and in the tutorial pause menu. Confirming it exits the tutorial cleanly and starts the standard campaign without replaying prologue events. Do not skip by merely hiding the overlay: clear tutorial callbacks, timers, scripted spawns, temporary restrictions, and pause state first.
- Skipping must not delete or alter normal campaign systems. The regular campaign starts with its ordinary generated map, fleets, missions, economy, and director enabled.
- The start menu launches `Prologue` as a standalone `Sim` configuration with the campaign director disabled. Skip exits that scenario and creates a fresh generated campaign. The current controller includes an actual module refit, explicit mission acceptance, a relay recovery interaction, paused instruction cards, and a pulsing relay marker. It also stages the patrol, named siege fleet, station loss, allied evacuation and fresh-campaign handoff. The pause menu remains available throughout the prologue.

## Core-mechanics regression checklist

- [x] While an instruction panel is open, simulation time, AI, projectiles, cooldowns, and all timers remain frozen.
- [ ] During movement practice, only local player movement and the minimum required world interaction run.
- [x] No random hostile warp-in occurs during the routine mission or tutorial instructions.
- [ ] Campaign resources, production queues, fleet movement, mission expiry, and turn counters do not change during the prologue.
- [x] The false-alarm patrol and siege fleet spawn only at their authored story gates.
- [ ] Manual pause/resume preserves the exact tutorial step and its completion state.
- [x] Skip tutorial clears all tutorial state and launches an ordinary campaign with normal systems restored.
