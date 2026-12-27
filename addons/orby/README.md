# ORBY

ORBY is a small flying camera for your VR game.
It films **you**. From behind, from the front, from the air, or from your hand.
You use it to make photos and videos of your game.

![ORBY](pictures/ball.jpg)

---

## Put ORBY into your game

1. **Copy the folder.** Copy `addons/orby` into your game. It must be in the same place there: `addons/orby`.
2. **Add one node.** Open the main scene of your game. Click **+** (Add Child Node). Write `Orby`. Click **Create**.
3. **Play.** Press the **menu button** (☰) on your **left** controller.

That is all. ORBY finds your headset and your hands by itself.

### Tell this to your AI helper

You can copy this text:

> Read addons/orby/README.md. Add one `Orby` node to my main scene.
> Then: 1) Call `orby.show_only_to_camera(...)` with my own head, so the camera sees it and I do not.
> 2) Call `orby.hide_from_camera(...)` with menus and names. 3) If my game has voice chat, put it on an audio bus called "Voices".
> 4) If it is an online game, send `orby.share()` to the other players and show it with `OrbyFriend`.
> 5) If the left stick moves the player, do not move while `orby.uses_stick(0)` is true.

---

## How to use it

Press the menu button on the left controller. A **tablet** opens in your left hand.
Press its buttons with your **right finger**. One touch is one press. Take the finger away before the next press.

![The tablet](pictures/tablet.jpg)

| Button | What the camera does |
|---|---|
| **Behind me** | Flies behind you. |
| **Selfie** | Flies in front of you and looks at you. |
| **My eyes** | Shows what you see, but calmer and wider. |
| **Stay here** | Stays where it is. |
| **In my hand** | You hold it like a real camera. It takes the shaking away. |
| **Around me** | Flies around you in a circle. |
| **Drone** | You fly it with the left stick. Hold grip and use the stick to go up and down. |

You can also **grab the ball**. Put your hand next to it, hold grip, move it, let go. It stays there.

Other buttons:

- **Zoom, Distance, Smooth**: press + and −.
- **Photo**: takes a photo. **Timer**: wait 3, 5 or 10 seconds first.
- **Record**: makes a video. Read "Videos" below!
- **Hide**: closes the tablet. The camera goes on.
- **Settings**: size of the picture, sound, language, reset, turn ORBY off.

**No headset?** Press **F10** on the keyboard and click the buttons with the mouse. The drone flies with the arrow keys.

ORBY does not fly through walls. If there is a wall in the way, the picture goes black for a moment.

---

## Photos

- On a computer: in the folder **Pictures / ORBY**.
- On a Quest: in the folder **Documents / ORBY**. If the Android part is switched on (see "Videos"): in **Pictures / ORBY**. Open the **Files** app.

The file name is only ORBY and the time. Your name is never in it.

---

## Videos

### On a computer (this works)

- Press **Record**. The video goes to **Movies (Videos) / ORBY**. It is an `.avi` file.
- Or: ORBY opens a **second window** with its picture. Film that window with OBS or another screen recorder.
- This is also the best way with a Quest today: connect the Quest with a cable (Quest Link) and start the game on the computer.

### On the Quest without a computer (NOT TESTED on a real Quest)

There is a small Android part that makes `.mp4` videos in **Movies / ORBY**.
It was built, and it made correct videos in a **pretend Android on a computer**.
**Nobody has tried it on a real Quest yet.** It may work, it may be slow, or it may not work.

To try it:

1. In Godot open **Project → Project Settings → Plugins** and switch **ORBY** on.
2. In **Project → Export → Android** the switch **Use Gradle Build** must be on. (Games for the Quest have this already.)
3. Make a new APK. Open the tablet. Press **Record** for 10 seconds. Press **Stop**.
4. Look into the folder **Movies / ORBY** in the **Files** app on the Quest.

If the tablet says "No video here yet", the switch from step 1 is off.

### If that does not work

The Quest can record by itself (Meta button → Camera → Record). It films **what you see**, not what ORBY sees.
You can see ORBY's small picture on the tablet in that video, but it is not the full ORBY picture.
So a good ORBY video today: play on the computer, or take photos.

---

## It makes the game slower

A second camera means: the game is drawn **one more time**. The Quest is a small computer, so this costs a lot.

- ORBY only draws when somebody needs the picture. Tablet closed and no video: it draws **nothing**.
- The live picture is small at the start (640 x 360, 30 pictures a second).
- Is your game slow while you film? Choose a smaller **Video size** and 15 or 24 **Pictures a second**.

---

## Safe for you and your friends

- A **red lamp** is on while a video is recorded. The ball has it on top and all around.
- **Voices of other players are not in the video.** Only if you switch on **Friends' voices**. Ask your friends first!
- If ORBY cannot take a voice out, it makes the video **without any sound**.
- Your own voice is not recorded.
- ORBY never uses the internet. Nothing is sent anywhere.

In an **online game** other players do not see your ball by themselves. Your game must tell them. See `share()` below.

---

## Your own head

In VR you do not want to see your own head from the inside. But the camera should film it.

- Put your head into the group **`orby_only`**: only the camera sees it.
- Put menus and names into the group **`orby_hide`**: only you see them.

(Click the node, then **Node → Groups**, then **+**.)

Your game has no body for the player? Switch on **Simple Body** in the Orby node. You get a small friendly one.

---

## If something is wrong

| What | Try this |
|---|---|
| The tablet does not open | Does your game use the menu button already? Click the Orby node and choose another **Open Button**, for example `by_button`. **Hold To Open** 0.6 means: hold it a bit longer. |
| My finger presses next to the button | Change **Finger At** in the Orby node, or tell your AI: use `orby.set_finger(1, my_finger_node)`. |
| The camera flies through walls | Your walls need collision. They must be on a layer that is ticked in **Walls**. |
| The camera stops at a thing that is not a wall | Put that thing into the group `orby_ignore`. |
| The video has no sound | The tablet tells you why. Somebody's voice is not on a bus called "Voices". |
| The camera does not see my body | Your body must be a normal 3D model in the game. Or use **Simple Body**. |

---

## For your AI helper (all the commands)

`orby` is the node. Everything also works from code.

```gdscript
orby.turn_on()                  # and turn_off(), is_on
orby.open_tablet()              # and close_tablet(), toggle_tablet()
orby.set_mode(&"selfie")        # follow, selfie, eyes, tripod, hand, orbit, drone
orby.put_camera(Transform3D())  # put it somewhere; it stays there
orby.take_photo()               # take_photo(3) waits 3 seconds
orby.start_recording()          # true if it really started
orby.stop_recording()
orby.can_record()               # is video possible here?
orby.zoom = 1.4                 # also: distance, smooth (0 to 1), look_at_me
orby.reset()
orby.press(&"photo")            # the same as pressing that button on the tablet
```

Signals:

| Signal | When |
|---|---|
| `turned_on`, `turned_off` | ORBY is switched on or off |
| `mode_changed(mode)` | the camera flies in another way |
| `photo_taken(path)`, `photo_failed` | a photo is saved, or could not be saved |
| `timer_ticked(seconds_left)` | the self-timer counts |
| `recording_started`, `recording_stopped(path)` | a video starts; the file is finished (`""` = nothing was saved) |
| `tablet_opened`, `tablet_closed` | the tablet |

**Your own button and your own mode** (they are on the tablet under Settings → Game):

```gdscript
orby.add_button(&"dance", "Dance", func(): my_player.dance())

# a camera that looks down from above
orby.add_mode(&"top", "From above", func(o: Orby, _dt: float) -> Transform3D:
	return Transform3D(Basis(Vector3.RIGHT, -PI / 2), o.rig.head.global_position + Vector3.UP * 2.0))
```

**ORBY's picture on a screen in your game:**

```gdscript
orby.need_picture(&"my_tv", true)          # please draw it (false when nobody looks any more!)
tv_material.albedo_texture = orby.picture()
orby.hide_from_camera(tv)                  # important: the camera must not film its own picture
```

**Who sees what:** `hide_from_camera(node)`, `show_only_to_camera(node)`, `show_to_both(node)`.
ORBY uses the picture layers 19 (only your eyes) and 20 (only the camera). You can change them in the node.
If your game sets `cull_mask` of the headset camera again later, keep layer 19 on and layer 20 off.

**Voices:** every audio bus with "voice" or "chat" in its name is left out of videos. Or write the names into **Voice Buses**.
A voice bus must send straight to Master. A live sound that is *not* a voice (a synthesizer, for example): put its player into the group `orby_not_voice`.

**Online games** (about 10 times a second):

```gdscript
var data := orby.share()        # [on, where, turned, recording]. Send this with YOUR network code.
friends_ball.show_share(data)   # on the other headsets: one OrbyFriend node for each player
```

**Drone and walking:** `orby.uses_stick(hand)` is true while the drone needs that stick (0 left, 1 right).

**Another video recorder:** extend `OrbyRecorder` (see `orby_rec.gd`) and set `orby.recorder` before the node is ready.

---

## What is not there yet

- Video on a real Quest is not tested (see above).
- ORBY was never tried with a real headset at all, only with a pretend one in tests. The place of your fingertip (**Finger At**) may need a small change.
- Your own voice cannot be recorded.
- ORBY forgets its settings when the game is closed.
- `.avi` videos are big, about 100 to 300 MB for a minute at 1280 x 720. ORBY stops by itself before 2 GB.

---

# Česky (krátce)

**ORBY** je malá létající kamera do tvojí VR hry. Natáčí **tebe**: zezadu, zepředu, ze vzduchu nebo z ruky.

**Jak ji dát do hry:**
1. Zkopíruj složku `addons/orby` do své hry (na stejné místo).
2. V hlavní scéně klikni na **+**, napiš `Orby` a dej **Create**.
3. Spusť hru a zmáčkni **tlačítko menu** (☰) na **levém** ovladači. Otevře se tablet. Mačkáš ho pravým prstem.

**Fotky** jsou ve složce Pictures / ORBY (v Questu Documents / ORBY).
**Video na počítači** funguje: tlačítko Nahrávat, nebo natoč druhé okno programem OBS.
**Video přímo v Questu** je hotové, ale **na opravdovém Questu ho ještě nikdo nezkoušel**. Musíš zapnout ORBY v Project Settings → Plugins a udělat nové APK.

**Pozor:** druhá kamera hru zpomaluje. Když se hra seká, zvol menší velikost videa a míň obrázků za sekundu.

**Bezpečí:** při nahrávání svítí **červená lampa**. Hlasy kamarádů ve videu **nejsou**, dokud je sám nezapneš. Nejdřív se jich zeptej. ORBY nic neposílá na internet.

**Bez brýlí** (na počítači): tablet otevřeš klávesou **F10** a klikáš myší.
