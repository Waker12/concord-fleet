# Concord Fleet — Phone Playtest Checklist

**Purpose:** Collect repeatable real-device evidence for the production Web build. This is a manual checklist, not a claim that these devices have already passed.

**Production URL:** https://waker12.github.io/concord-fleet/  
**Diagnostics:** https://waker12.github.io/concord-fleet/?debug=1  
**Render benchmark:** https://waker12.github.io/concord-fleet/?renderbench=1

## Test devices

Complete one report for each device:

- **Apple iPhone 15:** Safari, landscape.
- **vivo V27:** Chrome for Android, landscape.

Record exact OS and browser versions. Use the normal browser, not an in-app social-media browser. Start on stable Wi-Fi; note any network changes. Begin with a reasonably charged, cool device and close unrelated heavy apps/tabs. Do not clear site data or campaign saves unless deliberately testing a fresh profile.

### Result labels

Mark each item **PASS**, **ISSUE**, or **NOT TESTED**. An issue needs a short description and, where possible, a screenshot, screen recording, console excerpt or benchmark JSON.

---

## A. Loading and browser stability

1. Set the phone to landscape and open the production URL in Safari (iPhone) or Chrome (vivo).
2. Start a stopwatch when navigation begins. Record the time until the main menu is interactive. Note any long black screen, Godot splash freeze, “Assembling fleet” stall, reload or tab closure.
3. Tap the game to start. Confirm the menu responds and audio can start after the user gesture.
4. Start a campaign/battle. Confirm the battlefield, ships, HUD and controls all appear.
5. Reload once and repeat. Record whether the second load is faster, slower or less reliable.
6. Play for at least 10 minutes, then leave the battle and enter another battle/sector if the campaign permits. Watch for rising load time, UI slowdown, tab reloads or browser crashes.
7. If “WebGL context lost, please reload page” appears, stop and record exactly when it happened. Do not immediately retry repeatedly. Capture the battle phase, approximate ship count, visible effects, time since load, device temperature and any console errors. Reload once and record whether the game recovers.

**Loading/stability result:** PASS / ISSUE / NOT TESTED  
**Navigation-to-menu time:** ______ s (first load) / ______ s (reload)  
**Context-loss message seen:** No / Yes — when: ______________________________  
**Unexpected reload, freeze or tab close:** ____________________________________

## B. Pixel-ratio cap and browser console (where possible)

The phone pixel-ratio safeguard was delivered in [PR #99](https://github.com/Waker12/concord-fleet/pull/99), which has now been merged to main as commit daf47b45dda943cb1d9f6c59fdb772859eff0283. Its production deployment workflow (run 47499535200) completed successfully. The production build should therefore expose the diagnostic property after a full reload. If it is undefined, record that as an issue and capture the page URL/build context. The PR's iPhone and vivo ratio examples were simulated UA checks, not physical-device measurements.

When the cap is deployed, inspect the production page and run these expressions in the page's JavaScript console:

~~~js
window.__cfPixelRatioCap
window.devicePixelRatio
window.innerWidth
window.innerHeight
~~~

Expected after PR #99 is deployed:
- The pixel-ratio property is an object containing real and used values.
- On phone/tablet browsers, used should be no greater than 2.
- real records the browser's original device pixel ratio. Do not assume a particular physical value; record what the device reports.
- Record the viewport dimensions alongside the ratio.

### iPhone 15 — Safari Web Inspector

A Mac is required for Apple's remote Safari inspection flow.

1. On the iPhone, open **Settings → Apps → Safari → Advanced** and enable **Web Inspector**.
2. Connect the iPhone to a Mac and trust the computer if prompted.
3. On the Mac, open Safari and enable its Develop menu in Safari Settings → Advanced if it is not already visible.
4. Open the production game in Safari on the iPhone.
5. On the Mac, choose **Develop → [iPhone] → [the game tab]** to open Web Inspector.
6. Select **Console** and run the four expressions above. Save/copy the output and note any red errors around a freeze or context loss.

Apple's instructions: [Inspecting iOS and iPadOS](https://developer.apple.com/documentation/safari-developer-tools/inspecting-ios).

### vivo V27 — Chrome remote debugging

A computer with Chrome and a USB data cable is required.

1. Enable Developer options and **USB debugging** on the vivo V27; approve the computer's trust prompt.
2. Open Chrome on the phone and load the production game.
3. On the computer, open Chrome and visit chrome://inspect/#devices.
4. Enable USB device discovery if prompted, find the phone's Chrome tab and select **Inspect**.
5. In DevTools **Console**, run the four expressions above. Save/copy the output and note any errors.
6. If the phone does not appear, record that console inspection was unavailable; continue the manual playtest.

Google's guide: [Remote debug Android devices](https://developer.chrome.com/docs/devtools/remote-debugging/).

**Console inspection:** PASS / ISSUE / NOT TESTED  
**window.__cfPixelRatioCap:** _________________________________________________  
**devicePixelRatio:** __________  **innerWidth × innerHeight:** _______________  
**Console errors/warnings:** __________________________________________________

---

## C. Touch controls and phone layout

Use the actual game controls listed in [the Godot README](../godot/README.md).

1. Confirm the game uses landscape layout and remains usable after rotating the phone to the opposite landscape orientation.
2. Drag an empty battlefield area to pan. Check that the camera moves smoothly and the page does not scroll instead.
3. Pinch to zoom in and out. Check that zoom does not jump, become stuck or expose an unintended blank area.
4. Test the **+ / −** zoom controls, if visible.
5. Tap **Push**, **Hold** and **Retreat**. Confirm each changes the selected fleet stance and that taps do not hit an adjacent control.
6. Open **Build**, **Research** and **Warp**. Scroll any long sheet, select an item, then close/cancel it. Confirm the battlefield does not receive taps intended for the sheet.
7. Select/tap a ship and inspect its information. Confirm the details panel is readable and can be dismissed without a mis-tap.
8. Test **Front** to return the camera to the fighting.
9. Test structure placement if available: move the placement ghost, confirm the intended location, then cancel one placement.
10. Check safe areas, cutouts, text clipping, button overlap, tiny hit targets, accidental page gestures and whether the UI blocks important battlefield information.

**Touch/layout result:** PASS / ISSUE / NOT TESTED  
**Pan:** ______  **Pinch zoom:** ______  **Stances:** ______  **Sheets:** ______  
**Ship selection/details:** ______  **Front:** ______  **Placement/cancel:** ______  
**Mis-taps, clipping or safe-area issues:** _____________________________________

## D. Tactical pause

1. Start an active battle with ships moving or firing.
2. Tap the **II** pause control.
3. Confirm simulation motion, weapons/projectiles and battle progression stop. The UI should remain responsive.
4. Tap a ship while paused and inspect its details.
5. Resume. Confirm movement and firing continue without ships teleporting, snapping into a new formation or losing their targets.
6. Repeat pause/resume during a busy fight and while a panel is open.

**Tactical pause result:** PASS / ISSUE / NOT TESTED  
**What continued moving while paused, if anything:** ____________________________  
**Resume anomalies:** ________________________________________________________

## E. Combat movement and tactical wings

Use at least two engagements if available: one with a compact/small fleet and one larger engagement. Include capital ships where the campaign naturally provides them. Do not use debug-only forced encounters for this production checklist.

1. Watch a deployed battle line approach an enemy. Confirm the line continues to advance while ships fire; it must not stop at the first firing-range boundary while rear ships remain out of range.
2. Confirm ships keep their assigned lanes and meaningful spacing while firing. Look for sideways drifting, circling/orbiting, sudden direction changes or weightless sliding.
3. Watch ships pass or cross near friendly ships. **Friendly hulls must not visibly pass through one another.** Record any clipping, overlap, abrupt bounce, unnatural braking or forced lane change.
4. Observe capital and large ships separately. They should manoeuvre more deliberately than light ships and should not look weightless or dart around like fighters.
5. Watch reinforcements join the line. They should take a sensible position without teleporting through other hulls or making the whole line reshuffle repeatedly.
6. When a line of eight or more ships engages separated hostile contacts, observe whether it splits into two coherent tactical wings when warranted. Each wing should keep its own spacing and continue engaging its relevant contact group.
7. Observe a line fighting one concentrated hostile group, even if an unrelated enemy is visible far away. It should not split merely because a distant contact exists.
8. Watch the wings after the first split. They should not repeatedly fragment, swap ownership, cross through each other or collapse into one overlapping mass.
9. Repeat at normal speed. If testing at 1.5×, note that separately.

**Combat movement result:** PASS / ISSUE / NOT TESTED  
**Ships advanced while firing:** ______  **Formation held:** ______  
**Friendly hull pass-through/overlap:** No / Yes — details: ____________________  
**Tactical wings split sensibly:** ______  **Unnecessary split:** No / Yes  
**Capital/large-ship weight:** __________________________________________________  
**Other movement anomalies (include ship types and battle context):**  
____________________________________________________________________________

## F. Audio quality

Test with moderate device volume in a quiet environment. Start audio with a direct user tap. Repeat with headphones only if convenient; record which output was used.

1. Confirm weapon fire, impacts, shields, explosions, warp and UI feedback are audible.
2. Observe a dense exchange with many ships firing. Listen for repeated shots piling into an unbroken wall of noise.
3. Listen for crackling, stuttering, chopped tails, sudden volume pumping, clipping/distortion or sound effects that continue after the battle changes.
4. Check that heavy weapons and major events remain audible over routine small-gun fire.
5. Confirm UI sounds remain understandable and do not become excessively loud during combat.
6. Mute and unmute with the **♪** control. Confirm mute is immediate and does not leave a sound stuck playing.

Do not infer audio quality from a passing headless test. This section requires human listening on the phone.

**Audio result:** PASS / ISSUE / NOT TESTED  
**Output:** Phone speaker / Headphones / Both  
**Choppy or overlapping SFX:** No / Yes — examples: __________________________  
**Clipping / volume pumping / missing sounds:** ________________________________  
**Mute/unmute:** ______

## G. Performance, memory and heat

1. On the normal production URL, play for 10–15 minutes including at least one busy engagement.
2. Watch for sudden FPS drops, long freezes, delayed touch response, texture corruption, black frames, browser tab reloads or context loss.
3. Note whether performance gets worse as the battle continues or after moving between battles/sectors.
4. Open the diagnostics URL (?debug=1) in a separate run. Record FPS, ship count, active effects and any memory/atlas estimates shown during a quiet scene and a busy fight. These renderer memory estimates are not the browser's total GPU-memory budget.
5. Open the render benchmark URL (?renderbench=1) in a separate run. Complete the benchmark as instructed and use **Download JSON Report** if it is offered. Record the saved filename or attach the JSON with your report.
6. Note device heat and battery change. Stop the test if the device becomes uncomfortably hot, the browser warns of memory pressure, or the page repeatedly crashes.

**Performance result:** PASS / ISSUE / NOT TESTED  
**Longest play session:** ______ min  **Busy-fight FPS (if visible):** __________  
**Hitches/freezes/reloads/context loss:** ______________________________________  
**Debug overlay notes:** ______________________________________________________  
**Render benchmark JSON attached:** Yes / No / Not run  
**Heat/battery observations:** __________________________________________________

---

## H. Report form — copy once per device

~~~text
CONCORD FLEET PHONE PLAYTEST

Device: iPhone 15 / vivo V27
OS version:
Browser + version:
Date/time + timezone:
Network: Wi-Fi / Cellular
Orientation:
Production URL and test date:
Pixel-ratio cap PR #99 status: Not merged / Merged and deployed / Unknown

A. Loading and stability: PASS / ISSUE / NOT TESTED
Load to menu (first / reload):
WebGL context lost:
Other crash/freeze/reload:

B. Console / pixel-ratio inspection: PASS / ISSUE / NOT TESTED
window.__cfPixelRatioCap:
window.devicePixelRatio:
window.innerWidth × innerHeight:
Console errors:

C. Touch and layout: PASS / ISSUE / NOT TESTED
Pan / zoom / stance buttons / sheets / ship details / Front / placement:
Mis-taps, clipping, safe-area issues:

D. Tactical pause: PASS / ISSUE / NOT TESTED
Did simulation stop? Did resume behave correctly?
Problems:

E. Combat movement: PASS / ISSUE / NOT TESTED
Advanced while firing:
Held formation and spacing:
Friendly hull clipping/pass-through:
Tactical wings:
Capital/large ship movement:
Reproduction details (battle, ship classes, approximate ship count):

F. Audio: PASS / ISSUE / NOT TESTED
Speaker/headphones:
Choppy or piling-up sounds:
Clipping, missing cues, volume issues:
Mute/unmute:

G. Performance: PASS / ISSUE / NOT TESTED
Session duration:
FPS / hitches:
Debug overlay notes:
Render benchmark JSON filename or attachment:
Heat / battery:

Attachments: screenshots / screen recording / console log / benchmark JSON

Overall: PASS / PASS WITH ISSUES / BLOCKED
Top 3 problems:
1.
2.
3.
Anything else:
~~~

## References

- [Production build](https://waker12.github.io/concord-fleet/)
- [Pixel-ratio cap PR #99](https://github.com/Waker12/concord-fleet/pull/99)
- [Apple: Inspecting iOS and iPadOS](https://developer.apple.com/documentation/safari-developer-tools/inspecting-ios)
- [Chrome: Remote debug Android devices](https://developer.chrome.com/docs/devtools/remote-debugging/)
- [Godot project controls and diagnostics](../godot/README.md)

**Verification note:** This document defines manual steps only. No iPhone 15 or vivo V27 playtest, audio listening, touch validation or physical-device performance measurement was performed while authoring it.
