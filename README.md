# Bondspace AR

A native iPhone chemistry demo for iOS 17 and later. It uses SwiftUI, ARKit, RealityKit and Vision. The models ship in the app. No server, API key or external package is needed.

<img src="media/demo.gif" width="300" alt="On a real desk in AR, a bond in 1-propanol is stretched until it snaps, and the pieces are rejoined to make isopropyl alcohol">

Turning 1-propanol into isopropyl alcohol by hand, on a real desk. [Watch the full recording](media/demo.mp4) (1 min 44 s, no sound).


## Puzzles

Open **Puzzles** and match the molecule on the card. Drag the card's picture to turn it, or tap the arrows to enlarge it.

- **Create** has nine rounds, from water to acetic acid. The tray holds exactly the atoms you need. Build in any order.
- **Rewire** has six rounds. You start with the right atoms in the wrong structure, such as dimethyl ether when the target is ethanol. Hold an atom and pull to break a bond, or tap a bond and choose **Cut**. Drag a loose atom back on, or tap an open atom on each piece and choose **Join**. No atoms are added or removed. Once the structure matches, name the group you made.
- The lines button sets the order of the next bond. The light bulb gives a hint. Undo works inside a round, and restarting a round never affects Sandbox.
- A finished structure ripples and chimes. In Rewire rounds the full celebration comes with the right classification. Solved rounds are remembered on the phone.

### Levels

Tap the level name at the bottom left to choose how much help a round gives. Each level keeps its own record.

- **See it** keeps the model on screen.
- **Glimpse** shows it for five seconds.
- **Name it** gives only the name and formula.
- **Riddle** gives only a clue. The checks build every molecule the atoms allow and confirm that one fits.

The eye button shows the model for five seconds and is counted as a peek. A finished molecule that is not the answer is named, so building dimethyl ether instead of ethanol tells you so.

The checker compares elements, connections and bond orders, so position and rotation do not matter. Rewiring is a puzzle about structure, not a reaction that would happen this way.

## Story

**The Supply Room** is a short comic with three problems. Each one gives you one molecule from the room and asks for another. Everything you take apart has to end up finished, so two loose hydrogens become H₂. The thermometer adds up average bond energies and shows whether the room paid for the swap or got heat back. The book icon shows the target, and the light bulb gives a hint. The text and problems are in `Story.swift` and the drawings are in `StoryArt.swift`.

## Counter

In **Play**, switch from Story to **Counter**. Five customers each describe a problem and never name the molecule. Pick an ingredient from the shelf, take it apart, rebuild it, and choose what goes in the bottle. Hold the button to double one molecule until it reaches the line. Each order is scored on whether it was right, how many of the atoms by mass ended up in the bottle, the fill, and the wait. The book shows a clue and the light bulb names the molecule. Orders and scoring are in `Shop.swift`.

## Notebook

In **Build**, tap **Type a molecule** and enter a name, a nickname or a formula, such as acetone, vinegar or C3H8O. It walks you through building it one atom at a time. It knows 31 small molecules and works offline.

## Run on an iPhone

1. Unzip the project on your Mac. Open **BondspaceAR.xcodeproj** in Xcode. The project is already generated.
2. Connect and unlock your iPhone. Complete the trust and pairing prompts. Choose the iPhone as the run destination for **BondspaceAR**.
3. In Xcode Settings, sign in to your Apple Account. Select the blue project, the BondspaceAR target, then **Signing & Capabilities**. Choose your Personal Team. Keep automatic signing enabled. If Xcode reports that the bundle ID is taken, change the suffix to one unique to you.
4. If required, enable **Developer Mode** under Settings → Privacy & Security on the iPhone after initiating pairing. Follow the restart and confirmation prompts.
5. Press **Command-R** in Xcode. The app opens in a camera-free 3D view. Tap **AR** and grant camera access to use the tabletop view.

For a camera-free test, select an iPhone simulator and run the same project. The simulator cannot provide real AR tracking. A separate USDZ file can be opened on an iPhone in AR Quick Look to see a single model without installing the app.

## Phase 5 · Discover

On the starter model, tap **Fill H → Discover → Compare isomers → Rearrange these atoms**. Ethanol becomes dimethyl ether. The same nine atom IDs and the same formula survive, while the oxygen now connects two carbons. Cyan rings pick out the ether group. Tap Undo to compare. Each rearrangement is a structural comparison, not a chemical reaction. Other molecules on the bench keep their IDs and coordinates.

- Tap an atom, then its molecule name. The sheet shows the selected component, molar mass, and any recognized group or real-world example. Pick **Show alcohol** or another group to see it in 3D. Tap another atom or **Clear rings** to remove the overlay.
- Scroll to the selected atom to inspect approximate local geometry and the angles in this sketch. Turn on polarity to compare electronegativity. The dots illustrate relative electron attraction. They are not electrons or a computed density map.
- The sliders menu includes seven isomer starting points. The offline comparison library contains 31 explicit reference structures in addition to the guided models, with some overlap. It supports 18 directed isomer switches across seven formulas. The matcher compares elements, charges and bond orders across the entire selected graph. Systematic names come from the reference entries. Unknown molecules remain custom structures. The sketches use simplified geometry and do not assign general stereochemistry.

## Phase 6 · React

Open **React** and use the lower left menu to choose a reaction. The original vinegar activity remains in this menu. The four new experiments use the same editing graphs for individual molecules.

1. **Make water** starts with two H₂ and one O₂. Add one H₂. Tap a red oxygen, then **Run reaction**. Watch the gold ring follow that atom. Expect two H₂O and one unused H₂. **Inspect in Sandbox** replaces the bench and keeps one undo checkpoint.
2. **Balance** opens an element counter. Start from all ones and adjust the coefficients until the two columns agree. A balanced multiple is reduced to the smallest ratio on run. The plus and minus buttons set the actual counts independently, from zero through six per species.
3. **Split water** starts below the illustrative barrier. Tap **Energy** and raise the input. Compare its energy sign with Make water.
4. In **Make ammonia**, try one N₂ and five H₂. Only one whole set reacts. In **Hydrogenate ethene**, follow one carbon and inspect its final shape in Sandbox.
5. Open **Energy** to test glancing collisions and a lower barrier with a catalyst. A failed attempt bounces back. With Reduce Motion on the outcome is immediate. Tap the upper-left information card for the estimated energy calculation and atom balance.

The four guided reactions model complete whole-number sets. They do not predict arbitrary reactions, equilibrium, measured activation energies or molecular pathways. The energy estimate subtracts the sum of product bond energies from the sum for reactants using the app's existing approximate gas-phase averages. The animation is schematic. The relative energy slider and angle tolerance are teaching controls only.

Further reading · [OpenStax collision theory](https://openstax.org/books/chemistry-2e/pages/12-5-collision-theory) and [OpenStax bond energy equations](https://openstax.org/books/chemistry/pages/7-key-equations).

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
- Choose **React → Make water → Vinegar + baking soda**. Which carbon enters the gas? Tap a gold carbon in bicarbonate to follow it into carbon dioxide. Adjust the counts to find the limiting reactant. The view shows one representative set of products, and the counters show the total yield.

## Scope

This is a teaching model. Positions and colors are illustrative. The library includes nine selectable structures plus acetate and carbon dioxide for the reaction. The guided bicarbonate and acetate models show one resonance form each. The sandbox can mark their delocalized bonds. Bond data are approximate gas-phase averages in kJ/mol. Sparks do not measure reaction heat. The reaction traces the bicarbonate carbon through a net ionic equation and omits spectator sodium. It does not model the reaction mechanism or kinetics.

## Checks

From the extracted BondspaceAR directory on a Mac with Xcode installed, run the following in Terminal to check the model data, editor operations, isomer recognition, tabletop contact, guided bonds, reactant ratios, the pull solver, recoil, near-break stability, live motion, energy differences, generated sounds, isomer swaps and 154 reaction inventories.

```sh
xcrun --sdk macosx swiftc -O Bondspace/Chemistry.swift Bondspace/Discovery.swift Bondspace/Experiments.swift Bondspace/Puzzle.swift Bondspace/Story.swift Bondspace/StoryArt.swift Bondspace/Shop.swift Bondspace/Motion.swift Checks/main.swift -o /tmp/BondspaceChecks
/tmp/BondspaceChecks
```

Apple's [on-device setup](https://developer.apple.com/documentation/xcode/enabling-developer-mode-on-a-device/) and [surface placement guide](https://developer.apple.com/documentation/arkit/placing-objects-and-handling-3d-interaction) cover hardware requirements. Chemistry references include the [ACS vinegar and baking soda lesson](https://www.acs.org/middleschoolchemistry/lessonplans/chapter6/lesson2.html) and [average bond energies](https://pressbooks.bccampus.ca/chemistry2eengineering/chapter/8-1-valence-bond-theory-chemistry-2e/).


### Further reading for the examples

- [Functional groups, Chemistry LibreTexts](https://chem.libretexts.org/Bookshelves/Organic_Chemistry/Map%3A_Organic_Chemistry_%28Smith%29/03%3A_Introduction_to_Organic_Molecules_and_Functional_Groups/3.02%3A_An_Overview_of_Functional_Groups)
- [Ethanol, PubChem](https://pubchem.ncbi.nlm.nih.gov/compound/Ethanol) and [dimethyl ether, American Chemical Society](https://www.acs.org/molecule-of-the-week/archive/d/dimethyl-ether.html)
- [Citric acid](https://www.acs.org/molecule-of-the-week/archive/c/citric-acid.html) and [ethyl acetate](https://www.acs.org/molecule-of-the-week/archive/e/ethyl-acetate.html), American Chemical Society
- [Calcium propionate, PubChem](https://pubchem.ncbi.nlm.nih.gov/compound/Calcium-propionate)
