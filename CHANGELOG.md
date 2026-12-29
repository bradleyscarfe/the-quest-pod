# Changelog

## Unreleased

### New name

- The addon is now called The Quest Pod, like The Pod that it needs. Before, it was The Quest One.
- Its folder is now `TheQuestPod`, beside the old `TheQuestOne`. Delete the old one, or the game loads both.
- The game keeps settings by folder. To keep yours, close the game, copy `TheQuestOne.lua` in `WTF\Account\<your account>\SavedVariables\` to `TheQuestPod.lua`, and in the copy change `TheQuestOneDB` to `TheQuestPodDB`.
- `/quest` works as before, and so does `/qcg`.

### The Pod

- The Quest Pod now needs The Pod, the addon with what my addons share. Install it beside this one and restart the game. The windows look the same.
- Settings: they are in one options menu for all of the addons, under The Quest Pod, with the quest list. `/quest options`, `/quest quests` and the buttons open it as before, and your settings stay as they are.
- Dark or light: under General in that menu, now for all of the addons at once. Light stays on if you had it on. There is also a switch for the animations.
- Guide setup: it opens from the Guide page of the settings, instead of from a button beside the X.

### Playtest changes (Dec 29)

- The kinds of guide have new names and a new order: Speed levelling (was Levelling), Completionist, Dungeon levelling (was Dungeon quests), Dungeon quests (new) and Endgame, which is grey: it comes later. Guides you have open stay as they are, under their new name.
- New guide, Dungeon quests: all quests of one dungeon, with the chains that lead to them and go on after them, and nothing else. Choose it, press Next and click a dungeon or a raid in the list. It doesn't level you up: what you are too low for is listed under "At level 16" and so on, and when nothing is left to do it says which level you need. It waits with going in for a quest that opens within two levels. For what opens later you go in again. When all is done you can choose another dungeon. Each dungeon gets a tab of its own.
- Dungeon levelling, experience: when its dungeon's quests don't give enough, it now chooses quests the way Speed levelling does: the zone that gives the most experience for the time, from where you are at that level, with quests that are close together and the chains there. No more trips for a single quest while the others beside it are left. It goes to the dungeon's own quests once there are a few to do together.
- Dungeon levelling, chains: a chain that starts in a dungeon or goes through it goes on afterwards, to its last quest. What you are too low for is done on the way to the next dungeon, once you are up to it. What goes on in another dungeon belongs to the guide of that one. The dungeon list counts these quests too.
- Speed levelling: the zone you are in no longer has to make up for the way to a new zone when you start, so it begins where you are more often.

### Playtest changes (Dec 28, fourth patch)

- Clean up: the mop now does it at once, without a window. The first click abandons every grey quest that no open guide needs and that isn't ready to turn in, and destroys the first old quest item. Each click after that destroys the next. The mop's tooltip lists what goes. While items are left the mop is red and the line beside it says how many. With nothing to clean up it is off.
- Compass and guide: they now mirror each other. The middle of the compass is as far from the left side of the screen as the middle of the guide is from the right, and their tops are on one line, a third down the screen: the compass's dial, and the first thing that stays when the guide fades. A guide you had moved goes to this place once. You can move it again, and `/quest place` still puts it back.
- Compass: everything is on one middle line, each name with its portrait by itself, and the dial never moves to the side. Words under it that are wider than the dial take two lines.
- Compass: no more "Here" when you are there and "None near" when the radar finds nothing. The icon on the dial says enough, and who to talk to moves up.
- Compass and maps: at a dungeon's entrance they show the icon of the dungeon guides.
- Radar and compass: portraits are larger, with a new, smooth ring. A distance the game doesn't know exactly says "5 yd" instead of "within 5 yd".
- Maps: the same markers on the world map and the minimap, a solid dark circle with a gold icon and no line around it. Areas to search are see-through light blue without an outline, fainter for what is on the way.
- Maps: a grey icon shows where to go after the current step, with its area in faint blue. On the minimap it waits at the edge, on the side to go to, until you are near. When a flight or a boat comes next, it is where that leaves, and on the way there it is gone until you land. It belongs to the setting "Current step".
- Dungeon guide, header: it no longer names the dungeon: "64 quests to level 14".

### Playtest changes (Dec 28, third patch)

- Clean up: a button with a mop, first in the row under the guide's tabs, opens a window with the quests in your log that no open guide needs, and the old quest items in your bags. Grey quests and all of the items are ticked, the rest isn't. Nothing goes until you press the red button, which says what the next press does: the ticked quests are abandoned together, then each press destroys one item.
- Compass: the distance is centred under the dial, and portraits are left of the names again. The right side stays at one third across the screen.
- Compass, when you are there: at a step in one place the compass no longer hides, but shows the icon of what to do, with "Here" for the distance, until that is done. In an area you still get the radar.
- Compass: the name and portrait of who to talk to stay as long as that is the step, also when you stand beside them.
- Shopping list: it stays, first in the guide, while the step is to buy what is on it. Otherwise it is under the current step and fades with the later steps.
- Fix: the dungeon guide could go into a dungeon without a quest whose chain leads through another dungeon, such as Razorfen Downs before Maraudon. It now goes to the other one first, and takes the route's quests for that one before going in there too.
- Fix: the dungeon guide could stop without a step a level short of a dungeon, such as Blackrock Spire at level 57. Quests in another dungeon that you are up to are now steps of the way, and experience you can't get yet no longer counts as if you had it.

### Playtest changes (Dec 28, second patch)

- Dungeon guide, the route: it is now built around the quests of the next dungeon and the chains that lead to them, from the first step on. The guide shows the whole way there, also the quests you are still a level or two short of. The moment one of them opens, the guide goes for it instead of finishing the zone you are in.
- Dungeon guide, experience: the experience of those chains is added up ahead, level by level. Other quests only fill in what is missing, and only ones near where you are or where the chains take you. The guide reckons again when you level up, or when you have less than was planned.
- Dungeon guide, going in: no step takes you into a dungeon until every quest for it that is given outside is in your log. When one of its quests asks for a higher level than the dungeon, you go in at that level. The dungeon list in the guide setup shows that level.
- Dungeon guide, header: "30 quests to level 14 for Ragefire Chasm" now only counts the quests you need for that.
- Trips to another zone, in all guides: before you go, the guide first takes the quests near you that send you there. What you can hand in there goes along.
- "On the way" and "While you're here", in all guides: only what really is near the current step or the way to the next one. In the dungeon and levelling guides an item that starts a quest is left out when nothing else is near it, unless a dungeon's chain needs it. In the completionist guide it is a step of its own.
- Fix: the guide could say "Turn in" for a quest whose objective it never showed. The objective now always comes first. When the addon doesn't know where that is, the step has what the game says is left to do.
- Fix: handing in a quest before the guide got there made it drop the steps before it. Now only that quest's own steps go, and the rest stays in its order.
- Fix: objectives that aren't kills said "Kill". The words now go by what the game or the quest says, and whose side they are on: "Talk to", "Learn cooking from", "Free", "Tame", "Heal", "Use the salve on", with the icon to match. Talking to somebody no longer shows them as a mob to kill.
- Fix: mobs stayed on the radar, in its list and on the maps after nothing needed them any more. A mob that only counts as one of the "others" of a line isn't listed. In a fight the next mob of the same kind takes an empty place, and every mob has its distance, "within 100 yd" when the game says no more than that.
- Fades: five seconds after your mouse leaves the guide, only the current step, what is on the way or to do while you're here, and their headings stay on the screen. Move the mouse over it and the rest is back.
- Items to use: they are now at the top of the guide, above the steps, in every guide. They stay when the guide fades, don't move when you scroll, and in a fight they stay as they are until it is over.
- Compass: when the step is to talk to somebody, their name and portrait are under the distance.
- Places: the guide's left side is now two thirds across the screen and its steps begin a third of the way down. The compass and the radar are at one third across, a third down, with everything under them lined up on the right. If you moved the guide, it stays where you put it; `/quest place` puts it at the new place.
- The game's quest tracker is hidden while the guide is open, and new quests aren't added to it. Close the guide and both are as you had them.

### Playtest changes (Dec 28)

- Dungeon guide, levels: when you are too low for every dungeon you ticked, the guide no longer stops. It gives you quests until you reach the level of the next one, the level in the dungeon list of the guide setup, and then goes on there. A new character can start it at level 1.
- What it gives you until then: first the quests of the dungeon's chains that you can already do, then the zones where quests give the most experience for your time, picked as in the levelling guide. Quests only, no grinding. At the level you finish what you have in that zone, and take nothing new there.
- Guide header: between two dungeons it says what you are doing, such as "5 quests to level 24 for Shadowfang Keep". The tab keeps the name of the dungeon.
- Guide setup: when no dungeon fits your level yet, the last step says which one is next, at what level, and that the guide starts with quests to get there.
- Dungeon guide, chains: breadcrumbs come first here too, when they lead to a dungeon quest or to one you need for it.
- Dungeon guide, too early: a chain quest waits while it is more than three levels above you, or in another dungeon you are too low for. Before, the chain of one dungeon could send you into a much harder one, such as a level 49 quest in Maraudon at level 35.
- Dungeon guide, quests in the same area: a quest joins when all of it is done within 250 yards of where the dungeon and its chains take you anyway. Who gives it and who takes it may now be up to 1,000 yards away. The distance is measured from the dungeon's own quests only, so extra quests no longer pull in others further and further away.
- Fix: the dungeon guide could cost you a dungeon quest, because it took the next one while that one was still open. This happened with An Earnest Proposition, Just Compensation and Anthion's Parting Words.
- Fix: 22 dungeon quests weren't known as one, so they and their chains were left out, such as Shards of the Felvine in Dire Maul. Quests you can only pick up or hand in inside a dungeon now belong to that dungeon too.

### Playtest changes (Dec 27)

- Breadcrumbs first: when a quest leads on to another one that the game would also give you without it, the completionist guide has you do the first one first. It already did that for the breadcrumbs it knew, and now knows 239 more. The quest it leads to says why it waits.
- Breadcrumbs without a known giver: 17 of them now have one. When a breadcrumb is still open and the guide doesn't know who gives it, the next quest waits all the same, and the step says "Not known who gives it".
- Skip a breadcrumb and the guide goes on with the quest it leads to, instead of leaving that out too.
- Fix: a breadcrumb the game has closed, because you took or did the quest it leads to, is no longer offered.
- Fix: a breadcrumb that the game has in two versions, such as Just Compensation, is in the guide once.
- Items a quest needs first: when something has to be in your bags before an objective can be done, getting it is a step of its own before that objective, with who drops or sells it or where it lies. Several items have a line each. This is in all guides, for every quest where the data knows the item and what has it.
- There is no step for an item you have. Lose it before the objective is done and the step comes back, after two minutes if you may just have used it.
- Items you can buy at the auction house stay on the shopping list. The step is only there when you didn't buy them.

### Playtest changes (Dec 25)

- All windows: a new look in flat navy and gold, without gradients, shadows and thin gold lines. Corners are round again, and square where things touch. Text is in Roboto, window names and headings in Roboto Serif, and all icons are redrawn as thin outlines.
- Light and dark: both looks are in the addon, and it starts dark. Pick one under General in the settings. It asks first, because the interface has to reload.
- Title bars: taller, with the window's name bigger and the icon buttons in one size, the X included.
- Buttons: one filled gold button in a window, for the main thing to do. The others are only words.
- Lists: a small gap between the lines instead of stripes and rules. What is chosen is blue. Scroll bars are thinner, and only there when there is more to see.
- Tooltips: our own look instead of the game's, with what stands in the way of a quest in red. A quest's tooltip also has its money and experience, and which part of its chain it is. The game's own tooltip stays on items you can use.
- Guide: the window is 424 wide and up to 640 high. The open guide's tab has a gold name with a line under it, and only that tab has an X.
- Guide progress: "22 of 36 quests done" stands above a thin bar in two pieces. A levelling guide still has no bar.
- Guide steps: a person's name or a step's title stands above its card. "Accept", "Kill" and "Turn in" are quiet, and the name after them stands out. What to do now is a blue line. What you can't do yet has its reason in red and isn't blue.
- Guide objectives: when a step has several things to kill or gather, a finished one stays in the list with its count, such as 8/8, without a tick.
- Guide choices: "Choose one. Taking it closes the others." is the title above the quests to pick from. The one you picked is blue, with "Picked" and a check. "Skip group quest" is a text button under the line.
- Guide shopping and skipped quests: the titles are now "Buy before you start" and "2 quests skipped".
- Quest item buttons: in a card of their own at the end of the guide, closer together, with the count in a small box. When the guide is longer than its window they stay at the bottom while the rest scrolls.
- No guide open: only the message and the settings button show under the tabs.
- Guide setup: the window is 624 by 640, with the current step in gold. The kinds of guide are one list with bigger icons. Back is at the left as words, Next and Start guide at the right in gold.
- Guide setup, dungeons: a table you can sort by name, level or quests done, with the raids in a group of their own. "Choose all" now chooses the raids too, and "Clear all" clears everything.
- Guide setup, where to begin: "Any other zone" replaces "Or choose any zone".
- Settings: the window is 1080 by 640. Every setting has a switch at the right instead of a check box, and what it does stands under its name. A click anywhere on the line turns it. Your settings stay as they are.
- Quest list: a table you can sort by level or by name. "Available", "Completed" and the others fold with a click, and Completed starts folded. Quests you can do are in normal text and the rest is quiet, instead of a colour for each status. The count of quests done is at the bottom.
- Quest list, what to show: one menu of check boxes, "Quest types" and "Also show". "Can no longer be done" is off in a new installation; what you chose before stays.
- Compass: a flat face with a grey ring, small marks and one gold hand. The glow and the triangle at the top are gone. The distance is in a round label under it, and the line with the name of your own waypoint is gone.
- Radar: rings, a cross and the sweep in the same style. "None near" and "Turn on enemy nameplates" are in the same kind of label.
- Mobs under the compass and the radar: they keep their portraits, now with a grey ring, and rares keep the silver dragon. The name is in a round label, now with how far away the mob is, such as "within 30 yd".
- Maps: markers are a little bigger, with a thin line around them. Gold is the current step. Areas to search are see-through gold instead of blue, with an outline for the current step and fainter for what is on the way. A rare's patrol line is dark in the dark look and white in the light one.

### Playtest changes (Dec 24, second patch)

- All windows: the guide, the settings with the quest list, and the guide setup have square corners again. The thin gold lines on the window corners are square too.
- Inside the windows: cards, headings, list rows, menus, buttons, search and dropdown fields, check boxes and the settings menu are square. The gold lines at the ends of a gold button fit its square corners.
- Guide: the tabs, the title and bottom bands and the progress bar are square.
- Scroll bars: the handle is square.
- Still round: the compass, the radar, the circles on the maps, the portraits under the compass and the logo.

### Playtest changes (Dec 24)

- Settings: all settings are in one window, with the logo and a menu at the left: Quests, Guide, Quest types, Automation, Compass and Maps. `/quest options` opens it. Every switch is still there and stays the way you set it. "Kinds of quests" is now called "Quest types".
- Quest list: it is the first page of that window, called Quests, and no longer a window of its own. `/quest quests` opens it there. The list is wider. The zone picker, search, filters, hover details and click for a waypoint work as before.
- Guide setup: it stays its own window. Its list button opens the Quests page and its gear opens the settings. The settings window has a button beside the X that opens the setup.
- Logo: the new logo also shows in the game's addon list.
- Compass: it has one hand, which points to the next step. The darker opposite hand and the thin line inside the ring are gone, and the middle has a soft, slightly lighter glow.
- Radar: it has the same ring and glow as the compass, without the triangle at the top. The compass keeps its triangle.
- Rares: the silver dragon goes around the outside of the tan border, so the whole border shows. It is flat, with a slight gradient from light silver at the top to a little darker at the bottom. A rare's row is slightly taller.
