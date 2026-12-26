# Squad Tactics: Improved AI for Hideous Destructor

![Squad Tactics](images/banner.png)

Version 5.0.3, for Hideous Destructor 5.0

Squad Tactics is a mod for [Hideous Destructor](https://doomwiki.org/wiki/Hideous_Destructor) with the goal of adding complex and fun behaviors to enemies.

## Enemy marines behave as tactically and demonically-possessed combatants!

<small>I highly recommend you try the new "Reality" difficulty. Marines track you with their fire as you move, settle their aim on you based on distance, react faster and turn faster, close to how a real player would.</small>

<small>Other difficulties use Hideous Destructor's base numbers for operators, which are comparatively sluggish.</small>

---

## Flanks, Ambushes and Teamwork

<a href="images/poster.png"><img src="images/poster.png" align="right" width="300" alt="Squad Tactics poster"></a>

- They coordinate flanking and pincer maneuvers with each other
- They react fast when they first see you & might rush you if they score a direct hit
- A marine that shoots at you tells nearby allies where you are
- They patch up downed teammates and stim them back on their feet
- When they run from you, they shut the door behind them, and may set traps
- When they hear you coming, they may hide still with their gun up instead of looking for you

### Real-time Pathfinding
- Marines know the map's layout and properly find their way around walls
- They use doors, lifts, teleporters, switches, ladders and jumps to reach you
- They take turns at lifts, teleporters and narrow doors
- They form search parties to find you, track fresh blood and take note of warm dead bodies
- Wounded or reloading marines run for cover around corners
- Two marines may come at you from different sides at the same time
- All other monsters share the same routing when searching for you. Be it 1 or 1000 enemies, they all path efficiently and some choose alternate paths
- Works on any map, custom wads included

### Cover-fire and Cross-fire
- They scoot & shoot to cover and peek for potshots
- Keep your fire on them and they stay pinned down in cover
- They try not to walk into your view while you're shooting
- Crossfire: they step out of each other's line of fire and won't use explosives near teammates
- While one reloads, heals or flees, a nearby teammate will provide cover fire
- They reload out of your sight when they can, and top off half-empty mags when things calm down

### Morale
- Enemy marines share one morale. Losing teammates shakes them, and hurting or downing you makes them bolder
- Bold marines get aggressive: more rushes, more flanks, more hosing you down
- Shaken marines turn careful: they fall back, regroup into small groups, cover each other's moves and fire in bursts from cover
- Morale changes how they fight, and low morale doesn't necessarily mean easier kills
- Marines take on a defensive formation against certain heavy weapons. They split up, spread out and play things slowly

### Unique Behaviors
- Marines can set up tripwires near doors and narrow corridors, and avoid or jump over tripwires when possible
- Marines can breach-frag-clear with doorbusters and frags or tear gas
- Some like to stand there and hose you down on full auto
- Wounded marines flee, find cover, use stims and heal from a safe distance
- They can hear certain actions from the player and act accordingly
- May flush you out with nades if you stay in one area too long
- If you camp where they can't reach, they find a spot with a line on you and shoot from there
- Hurt marines might try to KAMIKAZE with grenades or otherwise!
- Some go out with a stim or a berserk before rushing you down

### Scavenging and Self-Defense
- They carry a limited amount of ammo, and search for new weapons and ammo when dry
- If they knock you out, they might grab your own gun to finish you off with it
- If you go down and it's safe, they walk up and finish you off
- They may shove you away to get some distance... or just say fuck it
- They try to throw your nades back, or kick them back... often unsuccessfully
- If they hear a pin they either rush you or flee, based on distance, morale and luck
- They shoot right away if they see a grenade in your hand
- They kick DERPs and rush them when outta their view, and even like to play football
- They listen and avoid HERPs, and prefer to use explosives against them

### Advanced Movement
- They leap across platforms
- They climb walls to chase you, and chainsaw marines jump up ledges to reach you
- They may attempt to dodge your shots
- They may place and climb ladders up and down for several reasons, and prefer to take high ground
- They take fall damage and may drop their gun in a fall
- They won't walk off high ledges... except for one psychotic type

---

## Adaptive Tactics

- Enemies adapt to how you play over a playthrough, MGSV-style. Lean on shotguns and SMGs and you meet more rifle marines. Snipe from far away and you meet more snipers, and they dodge and flank more. Use lots of explosives and they throw your grenades back faster. Use the Thunder Buster and garrison-armoured marines switch to insulated armour. Wear battle armor and you meet more shotguns and rockets. Can be turned off

---

## New marine types!

- Thunderbuster marines prefer Detonator mode for when you're far away and swap to Scattershot when you're close
- Rocketeer marines wield a Rocket Launcher and favor Rocket mode, only using Grenade mode for specific conditions
- Vulcanette marines are like regular Chaingunners, but not as dumb
- Chainsaw marines are selfish maniacs that can quickly close the distance. Raised without their chainsaw they get up bare-handed, punching as hard as a berserk marine, and only go back for the saw if it lies within 5 m
- BFG marines laugh maniacally to themselves and hardly hesitate to sacrifice their own to take you down
- Sniper marines keep their distance, settle a red laser on you for a careful Boss rifle shot, and retreat to a new spot when you get close, throwing a unique smoke grenade that they can see through
- Engineer marines wear orange, spawn next to HERPs, map weapons, keys and key doors, repair HERPs and keep putting down new ones until you kill them. They guard the area they spawned in and may throw DERPs when in trouble. Their HERPs are orange and can't be hacked or used by you

---

## Smarter monsters!

- Monsters on foot find their way around walls and ledges to where they last saw or heard you, and some take a second way in
- Healer Imps go looking for corpses to raise, stay behind their friends and throw shield balls to protect them
- Fighter Imps hiss and leap at you, especially when you reload or look away, and may step out of sight after a throw
- Mage Imps keep their distance, and flush you out with homing fireballs if you hide for too long
- Cloaked Ninja Pirates sneak around behind you and wait for you to shoot, reload or get busy with something else
- Babuins track your blood, circle you while something else has your attention and eat corpses. One hanging on you forces your weapon down until you mash Use or roll it off
- Most other monsters on foot follow your fresh blood too
- Pain Lords and Knaves may charge when their shield breaks, blast the corner you hide behind and command nearby lesser demons to rally and chase after you
- Smaller demons may panic when a Pain Lord or Knave dies
- Some Revenants have jetpacks. They fly in short hops to strafe or get to you, and fire missiles from the air

---

## AI Presets

- Squad Tactics AI > Presets: Standard, Casual, Guns Only, Veteran, Overrun and All Marines
- Casual slows their reactions, cuts rushes, flanks, special marines and carried grenades, and turns Adaptive Tactics off
- Guns Only leaves rifles, SMGs, shotguns and Vulcanettes: no rocket, Thunder, sniper, BFG or chainsaw marines, no grenade launchers, and no carried frags, smoke or tear gas. Marine minimum increased slightly. Adaptive Tactics off
- Veteran makes them quicker to shoot, rush and flank, raises the marine minimum, brings more heavy and special marines with higher limits, and ramps Adaptive Tactics faster
- Overrun makes every natural spawn able to become a marine, piles on heavy and special marines with generous limits, raises the kamikaze chance and ramps Adaptive Tactics fastest
- All Marines is Standard with the marine minimum to 100%. Almost every enemy possible becomes a marine
- Save your own presets: type a name and pick "Save current settings as a preset". You can have up to 8 unique presets.
- Presets change marine behavior, kit, spawns and Adaptive Tactics only. Your weapons, goggles, items, robots, personal colors and logging are left alone

---

## New weapons and items!

- SMG with an underbarrel grenade launcher
- Super Shorty double-barrel that's much lighter and faster than the Slayer but more inaccurate and unwieldy
- Smoke grenades: they pop 2 seconds after the spoon and the cloud spreads both ways, a bit farther downwind, until a wall or shut door stops it. Monsters can't see you through it, thermal goggles can, and lasers glow in it. Marines may blindly fire at it
- Marines carry smoke too: to hide a retreat, cover a fleeing teammate, mask a rush or walk through it once it hides you from them. Snipers always carry smoke and throw it when you close in
- Tear gas grenades: the cloud makes anyone breathing it cough, shoot wide and see less far. Monsters avoid it, but big ones don't care. Robots, skeletons, Lost Souls and ghosts aren't affected. In it your view goes blurry and you cough (monsters hear it); heavy doses wobble your aim and take your stamina. The radsuit protects you, and a stim clears its effects sooner
- Marines carry tear gas too: they throw it at you when you camp, or toss a can through a door and shut it hoping to box you in
- Laser sights: use one with a gun in hand to mount it. It stays with the gun; hold Zoom and press Mag Manager to switch it on/off, or hold Use and press Mag Manager to take it off. Setting your own key for either one in Controls turns off its combo
- The laser beam and dot follow your gun's real line of fire, glow in smoke and are completely customizable
- HERPs have laser sights too: red on enemy ones, orange on engineers' and your own laser colour on yours
- A thermal mode for the light amp goggles: hold Zoom and Use to toggle. Fire, living enemies, barrels, batteries and anything with a battery in it glow. Invisible enemies show up, everything else goes dark, and the battery drains faster. Entirely customizable including a realistic mode.

---

## Other stuff (QoL)

- Unarmed grenades from grenade launchers now actually hurt, and can go through enemies or get stuck inside them and blow up shortly after
- Robots are much better at shooting down Revenant missiles, nearby explosions detonate them, and they blow up on their own if they hover the same spot for too long
- Ninja Pirates vary in how cowardly or aggressive they get once hurt, instead of always running away
- The Vulcanette has a harness like the BFG
- New insulant armor that resists fire and some electricity, it sometimes replaces the normal ones
- A key to toggle your scope on and off
- Bind any key to any weapon or item, add-on ones too
- Marines notice your laser dot or beam, it can wake them and tells them where you are
- A slider for how often your gun slips out of your hands when you roll
- An AI log option for bug reports

Everything is configurable in-game! Literally every possible value! Go nuts!!!

---

## Co-op notes

- Squad Tactics works in co-op! Everyone needs the same mods, the same versions and the same load order
- High-ping help: "High-ping help: my ping (ms)" at the top of Squad Tactics AI (0-500). Each player sets their own ping; marines use the setting of the player they are targeting for reaction and aim times. It works on top of any preset; the raised values show in gold on their pages
- Doom co-op runs the whole game on every player's PC at once, so it moves at the pace of the slowest connection. Have whoever has the best connection host
- Feels laggy? The host can turn on "Extra Tics" in Options > Network Options, which helps when the connection drops packets. "Stabilize Connections" in the same menu is worth trying too
- Marines hunt every player, and Adaptive Tactics learns from the whole team

---

## [Download the latest release here!](https://github.com/kaitoshion06/Squad-Tactics/releases/latest)
(targets the latest Hideous Destructor release)

You may also download the latest [Unstable](https://github.com/kaitoshion06/Squad-Tactics/releases/download/unstable/Squad_Tactics_main.pk3), which targets the latest master version of Hideous Destructor.

Load the Squad Tactics pk3 after Hideous Destructor.

---

## Art credits

- Pistol zombieman sprites by Leviathan
- Shotgun zombieman sprites by Retraux Squid
- Unarmed chaingunner sprites by DeVloek
- Allied Marines Pack by DBJ87
- Poster helmet based on "M1 Helmet" by Melvin Stubbe, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/), modified

<p align="center"><a href="images/poster_helmet.png"><img src="images/poster_helmet.png" width="400" alt="Squad Tactics poster, a helmet over a marching squad"></a></p>
