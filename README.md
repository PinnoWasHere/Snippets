Snippets is a plugin for [Daylight UI](https://www.curseforge.com/wow/addons/daylightui).
It lets you take the power bar from one profile and the target frame from another, then
try them together on your own HUD. You can keep your health bar and the rest of your
layout just as they are.

You work in a draft. Close the editor and your usual HUD comes back. Open it again
and you can pick up where you left off. Only **Save all** writes your changes to the
Daylight UI profile shown in Review.

### Requirements

- WoW Forever.
- Daylight UI with plugin API 1.28 or later in the 1.x series.
- A saved Daylight UI profile and the modules you want to edit. For the example below,
  turn on Unit Frames.

### How to use it

1. Put the `Snippets` folder in `_forever_\Interface\AddOns`. If you downloaded the
   source ZIP from GitHub, rename the extracted `Snippets-main` folder to `Snippets`.
   Check that `Snippets.toc` sits directly inside it. Restart WoW after a fresh install.
2. Out of combat, open `/dui`, choose **Snippets** under **Plugins** and click
   **Start designing**. You can also click Snippets in the Addon Compartment by the
   minimap or type `/snip`.
3. Click your power bar. Choose **Edit** or click it again to open Quick Edit.
   Click another part of your HUD to switch to its settings.
4. Press **Esc** to leave the draft for later. When you're ready, choose **Review**,
   check the profile name and click **Save all**.

### Try two profiles together

1. Find a profile on [Daylight UI Profiles](https://daylightui.com/profiles) and
   click **Copy profile**.
2. In WoW, type `/snip import`, paste the code, give it a name and click **Open gallery**.
3. Open **Player power bar**. The top frame shows your draft. The bottom one shows
   the new bar on the same frame. Click **+ Pick**.
4. Import a second profile and pick its **Target frame**. Choose **Try picked**.
   Switch between **My draft** and **Preview** to compare the two looks in place.
5. Choose **Use in draft** to keep the mix. One **Rewind** undoes both picks.
   **Redo** brings them back together.

### More ways to edit

- **Canvas** puts a charcoal background behind your HUD. Hold **Peek** to see it
  against the game world.
- **Samples** shows Daylight UI's test frames. Use **HUD** to find a part that's hidden.
- **Source look** and **My theme** let you compare inherited colors and fonts where
  Daylight UI offers both choices.
- **Lock** protects a part in the current draft. You can lock a whole frame or just
  one bar.
- **Eyedropper** copies a style to compatible parts. Type `/snip styles` to see the
  last 12 styles you copied.

### What stays after a reload

Use `/snip drafts` to name, duplicate or switch drafts for this character and profile.
Your drafts and locks survive a reload. **Keep in Collection** saves a look for all
your characters. They also share the style clipboard.

Open imports and unconfirmed picks clear on reload. Keep a favorite in Collection
before you log out if you want to browse it again.

### Limits

- Edit out of combat. Snippets closes the editor when combat starts.
- Gallery cards use sample data. Choose **Try on HUD** to see one piece on your
  character, or **Try full HUD** on the import screen to preview all compatible parts.
- The available settings depend on which Daylight UI modules you have enabled.

### Contributing

[Report an issue](https://github.com/PinnoWasHere/Snippets/issues) with your Snippets
and Daylight UI versions, the part you were editing and the steps to reproduce it.

To propose a fix, fork this repository and open a pull request against `main`.
Describe what changed and how you tested it in game. Leave out personal profile
codes and SavedVariables.

### License

Source-available, all rights reserved. See [LICENSE](LICENSE).
