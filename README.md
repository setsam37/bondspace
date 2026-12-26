# Bondspace AR

A native iPhone chemistry demo for iOS 17 and later. It uses SwiftUI, ARKit, RealityKit and Vision. The models ship in the app. No server, API key or external package is needed.

## Run on an iPhone

1. Unzip the project on your Mac. Open **BondspaceAR.xcodeproj** in Xcode. The project is already generated.
2. Connect and unlock your iPhone. Complete the trust and pairing prompts. Choose the iPhone as the run destination for **BondspaceAR**.
3. In Xcode Settings, sign in to your Apple Account. Select the blue project, the BondspaceAR target, then **Signing & Capabilities**. Choose your Personal Team. Keep automatic signing enabled. If Xcode reports that the bundle ID is taken, change the suffix to one unique to you.
4. If required, enable **Developer Mode** under Settings → Privacy & Security on the iPhone after initiating pairing. Follow the restart and confirmation prompts.
5. Press **Command-R** in Xcode. The app opens in a camera-free 3D view. Tap **AR** and grant camera access to use the tabletop view.

For a camera-free test, select an iPhone simulator and run the same project. The simulator cannot provide real AR tracking. A separate USDZ file can be opened on an iPhone in AR Quick Look to see a single model without installing the app.

## Phase 4 · hands

The sandbox needs no modes. One set of gestures does everything.

| Gesture | Result |
|---|---|
| Drag an atom from the tray | Bring it near a molecule. The molecule leans in, dashed circles show open directions, and a buzz and hum grow with the attraction. Release to bond, or return to the tray to cancel. |
| Drag a molecule | Move it. It flexes and settles. It stops when it meets another molecule. |
| Hold an atom, then pull | Stretch one bond. Let go early and it springs back. Keep pulling and it snaps while you are still holding it. |
| Drag a loose atom to a molecule | Bond it again. |
| Swipe empty space, or twist with two fingers | Turn. This never uses an undo step. |
| Pinch | Resize. |
| Tap an atom or a bond | Details, Fill H and other actions, or a new bond order. |
| Tap one open atom, then another on a separate piece | A Join button appears. |
| Tap twice | Center the molecule. |
| Hold empty space | Open the larger element table. |

Molecules always move slightly. **Thermal motion** under the sliders makes them move more. Undo and redo glide atoms to their earlier places. Changing C–C to C=C reports the difference between the two average energies, about 267 kJ/mol, not another 614. After a break, common fragments are named, such as hydroxyl or methyl. These are group names. The sketch does not decide between a radical and an ion.

**Haptics** and **Sound** have separate switches under the sliders. Sounds are generated on the phone and follow the silent switch. The earlier Build, Move and Pull tools are under **Tools** in the same sheet. With Reduce Motion on, molecules stay still between touches.

`Motion.swift` holds the body that runs whenever a molecule is on the bench. `Senses.swift` holds Core Haptics and audio. Stretching a bond still uses `PullDynamics` in `Chemistry.swift`, which passes its positions and speeds to the live body when it ends. The attraction before a bond forms is an animation aid with its own springs, not a chemical force.

## Phase 3 · pull lab

These steps use the separate Pull tool, under the sliders in **Tools**.

1. Open **Sandbox → Pull → Try O–H**. Pull a white hydrogen outward, away from the red oxygen. Watch how the other hydrogen moves. Release halfway to see overshoot, vibration and damping. An early release leaves the undo history unchanged.
2. Hold a stretch. The rod narrows, contracting rings illustrate energy supplied and the resistance meter tracks the slope of a Morse-shaped potential. The colored bonds show relative distortion. Cyan halos mark moving atoms. Toggle **Strain** to hide those cues.
3. At 100%, the bond snaps under your finger and the fragments recoil. Tap Undo to restore the original molecule. Try **C=O** to compare the longer pull distance.
4. For a neutral single bond, choose **Split pair** for one electron per side. Choose **Pair to anchor** or **Pair to finger** to show both electrons moving to that side. These are schematic alternatives. The markers fade and the sketch retains open valences. Multiple bonds and negatively charged models skip this overlay.
5. Use the sliders to load **Hydrogen bonds in water**. Return to Pull and stretch one O–H bond toward the other water molecule. The model includes weak coupling for initially aligned contacts and soft repulsion between molecular fragments. In AR, the lowest displayed sphere of each fragment tracks the tabletop.

### How the motion works

A fixed 180 Hz internal timestep integrates velocities and positions in slowed demonstration time. Each bond has a rest distance based on the sketch and a stiffness informed by its reference energy. Angle restraints couple adjacent bonds. Mass-weighted corrections limit overcompression. Damping and a soft restoring force return models to their resting geometry. Split fragments translate according to relative mass, with a small rotation for off-center pulls. An opened ring can remain one connected molecule.

The finger controls a normalized stretch. At full stretch the selected bond gives way, including the full order of a multiple bond. A finger distance scaled to the reference energy sets that point. Electron paths are illustrations only. This teaching model does not calculate rates, electronic structure, chemical products or calibrated forces. Reduce Motion suppresses the oscillating drive and animated release effects.

## Phase 2 · magnetic assembly and molecule notes

1. In Sandbox, grab either a ball or a bond to slide the entire molecule. Swipe an empty area to rotate it.
2. In the Build tool, drag the white H tile toward the red oxygen on the starting model. Watch the atom move toward the proposed bond position. The green ring and dashed line mark the target. Release for an O–H bond and burst, or return to the tray to cancel. Orange indicates an invalid site.
3. Drop in open space to create a loose atom. Drag it back onto a compatible molecule. Use Move for positioning without bonding. The grid button opens a second row of elements and the editing menu.
4. Tap the information icon in the top left. The notes evaluate only the selected connected component. Finish the starter with hydrogen to see ethanol. Under the sliders, add citric acid to see how several groups occur together.
5. Choose Start AR for the same gestures on a table. The app uses projected finger distance for magnetic attraction. This is an editing aid. It does not simulate chemical forces or predict reactions.

The offline notes cover 14 local patterns, selected combinations and a short dictionary of examples. They use explicit hydrogens. A possible completion and applications of related molecules are labeled separately from the current structure. Aromaticity, unusual charge states and complex rings are outside the scope of this sketcher.

## Sandbox controls

- Tap **Fill H** on the initial carbon–carbon–oxygen sketch. Check for Ethanol and C₂H₆O. The dotted gold ring marks the selection.
- Choose **Pull**, tap a carbon and drag its red oxygen away until the energy curve fills and the bond snaps. Undo and redo work for edits including moves and splits.
- The following steps use the separate tools. In the **Build** tool, tap a selected atom to deselect it. Tap a tile to add to the selection, or drag a tile into space for a separate atom. Drag one onto another to bond them. Choose single, double or triple before attaching. Tap two ends to change a bond order where valence allows. Open the grid and then the ellipsis for delete and clear.
- Use **Move** to select without making bonds. Drag a model, copy it or group all models. Swipe the background to rotate, and pinch to scale. Tap the sliders for comparisons, imports and display layers. Try the two waters and pull one away until the dotted contact disappears.
- The bench supports 64 atoms with 60 undo checkpoints in memory. Edits last for this session. The geometry uses local distance and angle constraints. Fragment names are heuristic and limited to a small collection. Hydrogen bonds use distance and angle cutoffs. Dots, polarity, vibration, pulling and resistance are teaching aids. This app does not calculate molecular dynamics, reaction pathways or stability.

## Guided activities

- Move the phone slowly over a bright, textured table. When the scope turns mint, tap the table or **Place on table**. Walk around, pinch to scale, drag to rotate and tap an atom to identify it. Tap the viewfinder to place again. Tap **3D** to stop the camera.
- Aim at a printed product name in portrait orientation, then tap the text scanner in the top bar. Confirm a match. The camera reads one frame on-device. You can also type vinegar, lemon, water, baking soda or coffee. Matches suggest a typical component. An image does not establish chemical composition.
- Choose **Build → Change target → Propanoic acid**. Tap the cyan preview atom or use the add button. Compare the two red oxygen bonds. Each placed molecule rests on its lowest atom. Look for the soft contact shadows as you rotate it. Try the first three bonds in propanoic acid to compare the amber C–C bursts and the larger blue C=O burst. With Reduce Motion enabled the burst becomes a static outlined ring. Undo removes the last model edit. Compare cis- and trans-but-2-ene by looking at the two methyl groups.
- Choose **React**. Which carbon enters the gas? Tap a gold carbon in bicarbonate to follow it into carbon dioxide. Adjust the counts to find the limiting reactant. The view shows one representative set of products, and the counters show the total yield.

## Scope

This is a teaching model. Positions and colors are illustrative. The library includes nine selectable structures plus acetate and carbon dioxide for the reaction. The guided bicarbonate and acetate models show one resonance form each. The sandbox can mark their delocalized bonds. Bond data are approximate gas-phase averages in kJ/mol. Sparks do not measure reaction heat. The reaction traces the bicarbonate carbon through a net ionic equation and omits spectator sodium. It does not model the reaction mechanism or kinetics.

## Checks

From the extracted BondspaceAR directory on a Mac with Xcode installed, run the following in Terminal to check the model data, editor operations, isomer recognition, tabletop contact, guided bonds, reactant ratios, the pull solver, recoil, near-break stability, live motion, energy differences and generated sounds.

```sh
xcrun --sdk macosx swiftc -O Bondspace/Chemistry.swift Bondspace/Motion.swift Checks/main.swift -o /tmp/BondspaceChecks
/tmp/BondspaceChecks
```

Apple's [on-device setup](https://developer.apple.com/documentation/xcode/enabling-developer-mode-on-a-device/) and [surface placement guide](https://developer.apple.com/documentation/arkit/placing-objects-and-handling-3d-interaction) cover hardware requirements. Chemistry references include the [ACS vinegar and baking soda lesson](https://www.acs.org/middleschoolchemistry/lessonplans/chapter6/lesson2.html) and [average bond energies](https://pressbooks.bccampus.ca/chemistry2eengineering/chapter/8-1-valence-bond-theory-chemistry-2e/).


### Further reading for the examples

- [Functional groups, Chemistry LibreTexts](https://chem.libretexts.org/Bookshelves/Organic_Chemistry/Map%3A_Organic_Chemistry_%28Smith%29/03%3A_Introduction_to_Organic_Molecules_and_Functional_Groups/3.02%3A_An_Overview_of_Functional_Groups)
- [Ethanol, PubChem](https://pubchem.ncbi.nlm.nih.gov/compound/Ethanol) and [dimethyl ether, American Chemical Society](https://www.acs.org/molecule-of-the-week/archive/d/dimethyl-ether.html)
- [Citric acid](https://www.acs.org/molecule-of-the-week/archive/c/citric-acid.html) and [ethyl acetate](https://www.acs.org/molecule-of-the-week/archive/e/ethyl-acetate.html), American Chemical Society
- [Calcium propionate, PubChem](https://pubchem.ncbi.nlm.nih.gov/compound/Calcium-propionate)
