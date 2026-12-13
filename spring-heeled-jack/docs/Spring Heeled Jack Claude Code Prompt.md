# Spring Heeled Jack: Claude Code prompt

How to use: put this file in an empty folder, open Claude Code in that folder, and type: Read "Spring Heeled Jack Claude Code Prompt.md" in full, then follow it. The build instructions come first and the story bible follows them in the same file.

---

# BUILD INSTRUCTIONS

You are building a complete first-person horror game called "Spring Heeled Jack" in the style of the indie horror series Fears to Fathom: low-poly, low-res, fog, no HUD, grounded dread. It is set in London in February and March 1838. The full story bible is in this same file, below the build instructions. Read all of it before writing any code. It is long (about 150,000 characters), so read the file in chunks of about 300 lines until you reach the end, and only then start.

ENGINE AND SETUP
- Use Godot 4 with GDScript, unless this folder already holds a project in another engine; if it does, use that one.
- Keep the whole project in this folder and write a README that says how to run it.
- Build placeholder art from primitives and generated textures. Download nothing. Keep every asset swappable by name.

LOOK
- First person, 70 degree field of view, no HUD. Render at 480x270 into a SubViewport and upscale with nearest-neighbour filtering.
- Add dithering, film grain, a slight vertex wobble shader and heavy near-black fog that doubles as draw distance.
- Palette: soot brown, gaslight ochre, wet slate. Sickly blue is reserved for spirit flame and the unexplained.
- Title cards: white serif text on black, for example "NIGHT ONE: Bearbinder Lane".
- Places: build every location as a modular kit from "Locations: London, 1837 to 1838" in the story bible (site plan, light rule, one sound loop per place, kits reused across nights). Each night opens on a title card with the year 1838 and the place, then a 30 to 60 second walk or cab ride. There is no fast travel.

SYSTEMS (see "Gameplay systems" in the story bible)
- Player: walk, sprint with hidden stamina, crouch, lean, interact, hold breath.
- Oil lantern with fuel, a shrinking light radius and a snuff toggle.
- Spring-sound audio: scripted cues only, no proximity meter. The hoaxers' boots use a sharp clack-twang. One soft, wet twang is reserved for Night 1's landing, the Night 3 and Night 5 glimpses, the Night 8 hearth room and the final cut to black. It is never explained.
- Threat AI: there is no roaming monster. Only guards, hired men and footmen in the stealth set pieces (Nights 2, 4, 6 and 7) get simple patrol, search and chase states with a hearing and sight model. The Leaper has no AI and no model beyond the three glimpses: it is scripted.
- Hiding spots with a breath mechanic and a rising heartbeat.
- Notebook UI: clues sketch in automatically, and a short deduction page ends each night.
- Investigation data: build each night from its case file in the story bible. Every find has a location, a tier (key, careful or hidden), an optional carried-item flag and a list of links. The case board lets the player pin two finds together: a true pair writes a notebook line, a false pair writes "Nothing", with no penalty. A deduction question opens once its link is pinned, and a question left shut costs only its shortcut. Only finds from tonight, carried items and copied notebook pages can be pinned, and three false pins in a row lock the board until the player examines something new or hears a witness. Inspection verbs: pick up and turn, lantern held low, tilt to the light, pocket-rule measure, pencil rub, mirror, and a listen-for-the-silent-clock mini-game. The "link board" table lists every true pair and the line Vale writes for it, and "Case file dialogue: the extra topics" holds the topic-menu lines and notebook notes for each night. Link data: each link has a pair, a line, a night, an opens field (a deduction question, a topic, or notebook only) and a state, either true or denied until a later find restores it. The Night 3 cane link is denied until the Night 6 inquest file is in the notebook. Carried items can be shown to witnesses; a book Vale cannot take is copied into the notebook, and a notebook page can be shown like an object. Guidance: no markers or arrows. The night's notebook page shows dashed blank slots for Key and Careful finds not yet made (a count, never their content, and none for Hidden finds), and after eight minutes in a scene with a Key find unfound, Vale mutters one line at the room.
- Cross-night threads: keep the six threads (costume, coach, hired men, cover-up, the boy, the lamps) as flags, so a find in one night changes the text a later night shows. Examples: the Night 1 desk book unlocks "Show an item" for Hobb in Night 6, and the Night 3 sexton topic unlocks Pell's coffin answer in Night 7.
- Interview system: a topic menu per witness (what did you see, what did you hear, where were you standing, who else was there, show an item), a witness board that sorts statements into "a man in a costume", "something else" and "panic and rumour", and a Theories page (Hoax, Beast, Something worse). The game never marks the sorting right or wrong.
- Jump-scare director: the scripted human scares in the story bible's table, each with a tell, a one-second beat and a payoff, never two in a row.
- The last look: see "The last look" in the story bible. Hold to the three-glimpse rule.
- Flags: Truth (three evidence items, and a notebook copy of the Wager Book leaf counts), Mercy (Ruth carried out in Night 6), and the cane carried from Night 5. They choose the ending and its details.
- Autosave at doors and hiding spots. Being caught is a cut to black plus a sound, then a restart at the last checkpoint. No combat anywhere.
- Keep all story text, dialogue and clue text in one JSON data file so I can edit it without touching code.

HISTORY AND DIALOGUE
- The setting is London, late February to mid-March 1838, built on the real Spring Heeled Jack scare. Follow "Real history behind the legend" in the story bible: use the documented costume (helmet, white oilskin, claws, blue and white flame, red eyes), the "policeman, bring a light" trick, and the Metropolitan Police of 1838 (two Commissioners, blue coats, top hats, rattles, no detective branch). Add nothing a Londoner of March 1838 could not know.
- Use the lines in "Key dialogue" exactly as written, and write every other line in the same voice: period-plain, subtext first, short enough for one breath. Nobody ever says that something is scary.
- There is no voice acting anywhere, and nobody speaks aloud. All dialogue is on-screen text boxes that advance one line at a time, with the speaker's name, and every talk can be re-read from the notebook. Whatever is on the roofs never speaks: its only word is the soot letters "UP" in Night 5. Everything else is sound: a dry cough, soot trickling and three knocks.
- Put every line, note, letter and clipping in the JSON data file with a speaker or source, a night and a trigger, so text can be edited without touching code. Build the notebook from the "case board" table and the Rumours list in the story bible: each talk or document adds a clue or marks a rumour true, false or partly true.
- Jack is barely seen: three short glimpses only (the Night 3 attic, the Night 5 gibbet and the last look). Every other frightening thing is a person, an animal, a prop, a sound or a cold, and has a human explanation the player can find. Every ending closes on the last look, a hard cut to black, then the white-on-black epilogue card of real later sightings (Aldershot 1877, Everton 1904).

BUILD ORDER (stop and report after each step, with the game running and no errors)
1. Project skeleton, player controller, render pipeline, lantern and fog.
2. Night 1 (Bearbinder Lane) as a complete vertical slice: crime scene, clue pickups, the pocket rule, notebook, and the rain-barrel scare.
3. The interview system, the witness board, the Theories page, the link board and the scripted scare director.
4. Nights 2 and 3.
5. Nights 4 and 5 (the masquerade stealth night and the Barnes Common chase).
6. Nights 6, 7 and 8, the flags, and all three endings.
7. Polish: audio mix, checkpoints, pause menu, settings, and an export build.

RULES FOR YOURSELF
- When something needs to change, edit the existing scene or script in place. Never create a parallel copy of a file.
- After each step, run the project headless and fix errors before moving on.
- Ask me before adding anything that is not in the story bible.
- Dread first. Prefer silhouettes and sound to visible monsters. No gore.

STORY BIBLE
(The story bible starts below this line and runs to the end of this file. Treat it as the single source of truth.)

---

# STORY BIBLE

## Premise and the secret

London, February 1838, six weeks after the Lord Mayor read out a letter about a wager. Inspector Edmund Vale hunts the leaping, flame-breathing "Spring Heeled Jack" and learns who is behind it: a club of rich men in a costume. The case seems solved, until the last shot of the game, which is a figure on a rooftop.

This is a first-person horror game in the Fears to Fathom style, played over eight foggy nights. You are Vale, an ex-Bow Street Runner turned Metropolitan Police inspector. The city thinks Jack is a prankster, a devil or a ghost. Vale takes it personally: his sister Lydia was attacked on Barnes Common last October and has not spoken since. Most of the game is talking: to witnesses who disagree about what they saw, and to friends who each argue a different theory.

**The secret (spoilers)**

- The Gentlemen's Society of the Leap is six rich men led by Ambrose Hale, Marquess of Calder. They hunt servant girls and the poor across commons and rooftops for wagers. Dr. Josiah Pell built their spring-heeled boots and the blue-flame mouthpiece.
- In 1832 the Society chased a twelve-year-old climbing boy, Jack Tolley, over the Clerkenwell roofs and smoked him out of a flue. He died there. Vale's father, the magistrate Aldous Vale, signed it off as an accident for a fee. The boy was bricked up behind a hearth in Cutler's Court.
- Six years later the costume is out again and Society members begin to die. Every event has a human explanation the player can find: the Marquess is quietly silencing the men who might talk, and lets the rest blame a ghost.
- The author's truth, which the game never confirms: something else may be on the roofs, and it may be the boy. It appears only as a shape, a sound, a cold and one word in soot, and each can be explained away. The player closes the case as a hoax and a conspiracy, and Vale's own family name is on the verdict. The last shot, a figure on a rooftop, is the only thing that says otherwise.

Built on the real 1837-38 London scare: the Lord Mayor's wager letter, the Old Ford and Limehouse attacks, and a loudmouth who was arrested and let go. The Society, Calder and all characters are invented, and the next section separates record from invention.

## Real history behind the legend

The game keeps to what was reported in 1837-38 and bends only what the horror needs. Treat the table as fixed, and the lists after it as the line between record and invention. The eight nights run from late February to mid-March 1838: Night 1 is a few days after the Old Ford attack, Night 8 is about three weeks later, and the Lord Mayor's office wants a name before Lady Day (25 March).

| When | What was reported | How the game uses it |
| --- | --- | --- |
| Nov 1803 to Jan 1804 | The Hammersmith ghost: a tall figure in white that grabbed walkers on dark roads. On 3 January 1804 an excise officer on an armed patrol shot a bricklayer in white work clothes, Thomas Millwood, dead. The officer was sentenced to death, and the King commuted it to a year's hard labour. A shoemaker in a sheet later owned up to the ghost. | The precedent every character half remembers. Lowe and Linley bring it up. It is why a frightened city is dangerous, and why Vale never fires at a shape in the dark. |
| Autumn 1837 | Later retellings place the first attacks here, including Mary Stevens on Clapham Common in October, when a figure was said to leap from an alley and later clear a nine-foot wall. | Lydia is attacked on Barnes Common this autumn. Her attack is invented, but it sits on the same route. |
| 9 Jan 1838 | At the Mansion House, Lord Mayor Sir John Cowan reads an anonymous letter signed "a resident of Peckham". It says men of rank made a wager that a companion would not dare visit villages near London in three disguises (a ghost, a bear and a devil) or frighten a gentleman's household, and that he had left seven women senseless. | The engine of the plot. The Society's Wager Book is that wager made real, and the Night 4 masquerade guests dress as the three disguises. Cowan stays offstage. His office is the pressure on Vale. |
| 19-20 Feb 1838 (sources differ by a day) | Jane Alsop, 18, answers the door of her father's house in Bearbinder Lane, Old Ford. A man says he is a policeman and tells her to bring a light because they have caught Spring-heeled Jack in the lane. She does. He throws off his cloak: a large helmet, tight white oilskin-like clothing, metal claws that tear her gown and neck, blue and white flame from his mouth, and eyes like red balls of fire. Her sister drives him off. | Night 1. Maud Pepper is invented, a maid attacked a few nights later with the same "policeman, bring a light" trick. Every human Jack in the game wears this documented costume. |
| Late Feb to early Mar 1838 | Thomas Millbank boasts in the Morgan's Arms pub that he is Jack. He is arrested and tried at Lambeth Street, and is not convicted, because Alsop insisted her attacker breathed fire and Millbank could not. | The Commissioners' first scapegoat. Hobb waves him about in Night 1. His failure is why the Marquess says "we give them Harcourt" in Night 4. |
| 28 Feb 1838 | Lucy Scales, 18, walking home with her sister through Green Dragon Alley, Limehouse, is hit in the face with blue flame, blinded, and has fits for hours. Her sister describes a tall, thin, gentlemanly figure with a bull's-eye lantern who never said a word. | News at the hub before Night 4. The silent gentleman with the lantern is the Marquess, who watches the Society's hunts and never wears the boots himself. |
| 1830s and 1840s | Small boys were sent up chimneys. The 1834 Act barred masters from taking boys under fourteen and barred apprentices from climbing flues to put out fires. Another Act in 1840 tried again. Enforcement was weak and climbing boys worked for decades more. | Jack Tolley dies in 1832, two years before the 1834 Act made a twelve-year-old's apprenticeship illegal on paper. Nobody asked questions about a sweep's boy. |
| 1838 police | The Metropolitan Police, founded in 1829, answer to two Commissioners. Constables wear blue coats and top hats and carry a truncheon and a rattle. Inspectors and sergeants exist. There is no detective branch until 1842, and the Bow Street Runners are wound down around 1839-40. | Vale is an inspector who investigates without a detective title, which Hobb and the Commissioners resent. Always "the Commissioners", plural. His past as a Runner is invented. |
| c. 1840 and 1880 | A rumour fastened on the Marquess of Waterford, the "Mad Marquis", then in the papers for brawls and bets. E. Cobham Brewer named him in print in 1880. Nothing was ever proved. | Why a lord is the first suspect in every scene. Calder is invented and is not Waterford, who is never named in the game. |
| 1877 and 1904 | August 1877, North Camp, Aldershot: a sentry is slapped by a figure that ignores his challenge, a guard fires without effect, and it leaps away. Around 1888 to 1904, Everton, Liverpool: a figure on the roof of St Francis Xavier's church, then reports in William Henry Street. 1904 is the last sighting on record. | The text card that closes every ending. The legend outlives the boy. |

**Record and folklore**

- **Documented at the time:** the Mansion House letter, the Alsop and Scales cases as the papers reported them, and Millbank's arrest and release.
- **Retold later, and shaky:** the Mary Stevens story, the Waterford rumour, and the Aldershot and Everton details. Even the Alsop date varies by a day between sources.
- **The springs:** the name comes from the figure's leaps. Spring-loaded boots are the popular explanation, and in this game they are literally true.
- **One Jack or many:** nobody proved the 1838 attacks were one person. Hoaxers, copycats and panic were all real. The game uses that doubt: there are loud hoaxers like Millbank, one gentlemen's club in a costume, and one ghost.

**Invented for the game**

- Vale, Lydia and the whole circle, plus Hobb, Pruitt and Linley.
- The Gentlemen's Society of the Leap, the Marquess of Calder, Dr. Pell and Sir Rupert Harcourt.
- Jack Tolley, Nell, Wick and the Leaper (never confirmed).
- Maud Pepper, who stands in for Jane Alsop so that no real victim is given lines. Lydia's attack on Barnes Common is also invented.
- Bent for the plot: in 1832 an inquest was the coroner's work, so the game has the magistrate Aldous Vale sit in and countersign, which is the corruption. Pell writes a surgeon's note rather than a death certificate, because civil death certificates only began in 1837.

**Anachronism check:** a Londoner in March 1838 has never heard of a detective branch (1842), the Crystal Palace (1851) or Jack the Ripper (1888). Keep every character's knowledge inside that window.

**Sources**

- Wikipedia, [Spring-heeled Jack](https://en.wikipedia.org/wiki/Spring-heeled_Jack): the 1838 letter, the Alsop, Scales and Millbank cases, the Waterford rumour, Aldershot and Everton.
- Wikipedia, [Hammersmith ghost](https://en.wikipedia.org/wiki/Hammersmith_ghost): the 1803-04 panic and the Millwood shooting.
- Wikipedia, [Chimney Sweepers Act 1834](https://en.wikipedia.org/wiki/Chimney_Sweepers_Act_1834): the age rules for climbing boys.
- Wikipedia, [History of the Metropolitan Police](https://en.wikipedia.org/wiki/History_of_the_Metropolitan_Police): ranks, uniform, Commissioners and the Detective Branch.
- Mackley, [Spring-heeled Jack: The Terror of London](https://nectar.northampton.ac.uk/id/eprint/9059/7/Mackley20169059.pdf), University of Northampton (2016): press coverage of the scare.
- Londonist, [The Saturday Strangeness](https://londonist.com/2007/08/the_saturday_st_11): a popular retelling of the Alsop and Scales cases.

## Look and feel

The game should look like a lost early-3D horror tape: low-poly Victorian London seen through fog, with a lantern and a notebook and nothing else on screen.

- **Camera and render:** first person, about 70 degrees field of view, no HUD. Render near 480x270 and upscale with point filtering. Add light dithering, film grain and a slight vertex wobble on props.
- **Textures and models:** flat-shaded low-poly, 64-128 px hand-painted textures. Palette is soot brown, gaslight ochre and wet slate. Sickly blue is reserved for spirit flame and the unexplained, so blue always means something is wrong.
- **Fog as draw distance:** thick near-black fog hides the far end of every street. The player never sees the full map, and anything can step out of it.
- **Light:** gas lamps are flickering orange pools with hard edges. The player's oil lantern is the only moving light.
- **Audio:** no score until the finale. Ambient only: wind, church bells, hooves, dripping, rats, a baby crying somewhere far off. The spring sound is rare and always scripted (see Gameplay systems). A hard cut to silence means danger. Nobody ever speaks aloud: there is no voice acting.
- **Text:** white serif title cards on black, such as "NIGHT ONE: Bearbinder Lane". Letters, ledgers and the notebook are readable props. There is no voice acting. The player does all the reading: conversations appear as on-screen text, one line at a time, and Vale's thoughts appear as notebook text.
- **Tone:** dread from the mundane first, scares second. Jack is barely seen: three short glimpses in the whole game, the last one ending it, and otherwise only a shadow, a sound or a cold. The scares in between come from people. The human Jacks are small and pathetic. The horror is class cruelty and a city that looked away.

## Cast

Nine characters carry the story, and two of them, Hobb and Pell, are the hinges it turns on.

| Character | Role | Want or secret |
| --- | --- | --- |
| Inspector Edmund Vale (41) | Player. Ex-Bow Street Runner, now Metropolitan Police inspector | Wants his sister's attacker. Does not know his late father signed the 1832 verdict. |
| Lydia Vale (22) | Vale's sister, a seamstress, silent since the attack | Charcoals a soot-faced boy on her bedroom wall and hums a sweep's street cry she never learned. She is the only survivor who is not afraid of whatever is on the roofs. |
| Sergeant Obadiah Hobb (50) | Vale's partner of nine years | Takes the Society's money to bury reports so he can pay for his sick daughter Ruth's care. His tip sets up Night 5, and Vale learns why in Night 6. |
| Ambrose Hale, Marquess of Calder (56) | Society patron, master of Calder House | Wants the haunting stopped without ever saying what it is. |
| Dr. Josiah Pell (48) | Instrument maker and surgeon, Clerkenwell | Built the boots and flame mouthpiece. Wrote the 1832 surgeon's note on the boy's death. Sick with guilt and hiding. |
| Sir Rupert Harcourt (29) | Youngest Society member | The human Jack who attacked Lydia. Laudanum, giggling, terrified of the other one. |
| Nell Tolley (61) | Laundress on Saffron Hill | Jack's mother. Has lit a candle in her window every night for six years. Keeps his climbing cap. |
| Wick (12) | Crossing-sweeper, Jack Tolley's old friend | Knows every roof and alley. Vale must keep him alive. |
| The Leaper | Whatever may be on the roofs | Never confirmed. Possibly the ghost of Jack Tolley: soot, blue fire and a soft, wet twang. Seen three times in the whole game. |

## Vale and his circle

Vale is the only playable character. Between nights he returns to the Gilded Lantern, Josie Marsh's pub in Islington, where his four friends, a loyal constable, a police surgeon and a frightened maid wait with news. The pub is a safe hub: autosave, oil refills, the deduction page, and conversations that unlock leads. Hobb and Pell, from the table above, stay as written.

### Inspector Edmund Vale (main character, 41)

- **Look:** tall and thin, grey at the temples, a scar through the left eyebrow. Long dark coat, worn gloves, a notebook that never leaves his hand.
- **Manner:** dry, patient and exact. He speaks little and thinks in notebook lines. He flinches at open flame, a habit from a tenement fire in his boyhood.
- **Flaw and arc:** he believes in the law because his father was the law. Over eight nights he learns what that law cost a twelve-year-old, and has to decide what justice means.
- **Carries:** oil lantern, notebook, matches, a coin, a lantern snuffer, a pencil, a folding pocket rule and, from Night 5, his father's silver hound's-head cane.

### Barnaby Quill (friend, 36)

- **Who:** crime reporter at the Sentinel. Round spectacles, ink-stained cuffs, always eating. He talks too much and runs from danger, then comes back.
- **In the story:** gets Vale into the newspaper's archive on the Society's members and keeps watch outside Calder House in Night 4.
- **Fate:** in Rest he prints the evidence. In The Mantle he writes the legend of the new Jack. In The Quiet Ledger he is bought off and drinks.

### Josephine "Josie" Marsh (friend, 38)

- **Who:** landlady of the Gilded Lantern and a former stage actress. Sharp tongue, warm hands, knows everyone in Islington.
- **In the story:** runs the hub, takes in Maud after Night 1, looks after Lydia by day, and lends Vale a bear mask from her theatre trunk for Night 4.
- **Fate:** in Rest she hosts the wake for Jack at the Gilded Lantern. In The Quiet Ledger she sells up and leaves London.

### Abel Thorne (friend, 45)

- **Who:** lamplighter and former Royal Navy seaman. Huge and soft-spoken, he carries a long brass-tipped pole and a ring of gas keys.
- **In the story:** knows the gas mains. In Night 7 he cuts the lamps along Turnmill Lane so Vale and Wick can run in darkness from the Society's hired men. In Night 8 he waits outside Cutler's Court with a cart.
- **Fate:** in Rest he helps carry the boy to the churchyard. In The Mantle he relights every lamp along Vale's roofline at dawn. In The Quiet Ledger he keeps lighting lamps and says nothing.

### Reverend Ezra Lowe (friend, 58)

- **Who:** vicar of St. James, Clerkenwell, and a former army chaplain. Gentle, tired, and unsure of his own faith since the war.
- **In the story:** opens the parish register for Vale in Night 3 and mentions that the 1832 coffin was sealed and never opened. In Night 8 he prepares a grave in the open churchyard.
- **Fate:** in Rest he reads the burial service at dawn and marks the grave with the boy's name. In the other endings he leaves the parish.

### Constable Ned Pruitt (police officer, 23)

- **Who:** the youngest constable at the station. Freckled, earnest, and still convinced the uniform means something. Hobb treats him as a fool.
- **In the story:** he follows Vale to Barnes Common in Night 5 and sees something take Harcourt from the far gate. In Night 6 he warns Vale that the Commissioners' office has ordered Vale's desk searched.
- **Fate:** in Rest he testifies at the trial. In The Quiet Ledger he is transferred to the docks. In The Mantle he is the officer assigned to hunt Vale.

### Dr. Henry Linley (doctor, 52)

- **Who:** police surgeon and Vale's oldest friend. Stout and balding, dry-humoured, smelling of camphor and snuff. He is not Dr. Pell, who wrote the 1832 surgeon's note.
- **In the story:** between Nights 4 and 5 he shows Vale Lord Fenwick's body at the hub: soot in the lungs and a small child's handprint in soot on the chimney bricks where he was found. He treats Lydia, and receives Ruth in Night 6 if Vale carries her out.
- **Fate:** he refuses to sign a false report in every ending. In Rest he signs the true certificate for Jack Tolley.

### Maud Pepper (the girl scared by Jack, 17)

- **Who:** the housemaid attacked at the Old Ford garden gate in Night 1. Small and sharp-eyed. Since then she is afraid of the dark, sleeps with a lamp lit, and flinches at any sound on a roof.
- **In the story:** she opened the gate because a man said he was a policeman and asked her to bring a light. Her testimony is the first clue that there may be two kinds of attacker: the first boots were loud, and the second sound was soft. Her employer dismisses her after Night 1 and Josie hires her at the Gilded Lantern. In the hub she describes the two sounds, which teaches the player to tell them apart.
- **Fate:** in Rest she testifies and finally sleeps without a lamp. In The Mantle she hears boots on the roof overhead and does not scream. In The Quiet Ledger she is paid to stay silent and keeps her lamp lit for the rest of her life.

## Investigation: what people say they saw

**The rule: Jack is barely seen.** The game is the investigation. The player spends nearly all of it reading: walking a scene, questioning witnesses who disagree, reading documents, and arguing it out with the friends at the Gilded Lantern. Nobody gets a clean look at the attacker, and neither does the player. Across all eight nights there are exactly three glimpses of the Leaper, each under three seconds, each open to a second explanation.

| Glimpse | What the player sees | What it cannot prove |
| --- | --- | --- |
| Night 3, the attic window | A silhouette on a chimney stack across the street, then nothing. No landing sound. | It could be a man on a rope, or the thing Abel's lamps lean toward. |
| Night 5, Barnes Common | A shape at the very edge of the lantern light by the gibbet, and the soot word UP on the post afterwards. | A shape and a word. No face, no body, nothing Vale could draw. |
| The ending, any ending | The last look: a small silhouette on a rooftop against the dawn, one hand raised. The player has free control and the figure waits for them to look up. | That it is a boy. It could be a sweep, a child or a chimney pot. The game cuts to black before the player can decide. |

Between glimpses the Leaper is only evidence: blue light under a door, soot on a sill, a cold draught, lamps leaning toward the chimneys, a sound the player is told about but never hears. Everything frightening is something a witness describes, and the player decides how far to believe it.

### The nightly loop

1. **The scene.** Walk the place where it happened in first person. Read what is there: scorch marks, soot, scratches, a dropped glove, a notice on a wall. Anything that matters goes in the notebook.
2. **The witnesses.** Talk to whoever saw, heard or lost something. Each interview is a short topic menu: *What did you see? What did you hear? Where were you standing? Who else was there?* and, once Vale carries evidence, *Show an item*. Nothing is a combat or a chase: a bad question costs the player a witness's trust, not health.
3. **The hub.** Back at the Gilded Lantern, the friends read the night's statements and argue. Each of them backs a theory (below), and each is right about something.
4. **The deduction.** Vale sorts every statement on the witness board into one of three columns: *a man in a costume*, *something else*, or *panic and rumour*. The board never tells the player whether they sorted it correctly. It only shows what the pile looks like.

### The three theories

The Theories page in the notebook holds three answers to the town's question, each with evidence for and against, updated as the player sorts statements. The game lets the player settle on Hoax. It never confirms the other two and never rules them out.

| Theory | For | Against |
| --- | --- | --- |
| **Hoax:** a man or men in a costume, doing it for a wager | Millbank boasting at Lambeth Street. Maud's blue flame matches what Miss Alsop described. A coronet showing under painted-over arms. A seven-foot wall with crates stacked beside it. Hammersmith in 1804 was a man in a sheet. | Bow and Peckham on the same night, an hour apart. The soot letters. Gentlemen who burned in their own chimneys. |
| **Beast:** an animal or a creature loose in the city | The claws. The leaps. The red eyes everybody mentions. The Lord Mayor's letter says "a bear" among the other guesses. | The scratches are evenly spaced and cold, so metal. Beasts do not choose carriages with arms on the door. Nothing has been found, no tracks, no dung, no carcass. |
| **Something worse:** a ghost, a devil, a judgement | Nell's candle. Abel's leaning lamps. The cold. The small handprint in soot. A word smeared where no hand could reach. | Every earlier "devil" the city has had turned out to be a man. Rev. Lowe is the loudest voice for it and the least likely to be disinterested. |

The answer the game gives is the hoax. Most of the attacks on maids and servants were men in costume, and the man who paid for them, covered for them and then began silencing them is the Marquess. That answer closes the case, and the player is meant to feel they have earned it. A careful player will also notice what it does not cover: the wet landing in Night 1, the child's marks (the cap Lydia drew and the handprint in Fenwick's chimney), the word UP on the gibbet, and whatever the Marquess keeps looking at behind Vale. The notebook lists these four under *Unanswered*. Only the last shot of the game touches them, and it explains nothing.

### The witnesses

Every witness is a real person with something to lose, and every account is a little wrong in a way the player can find.

| Witness | What they say they saw | What it suggests | The catch |
| --- | --- | --- | --- |
| Maud Pepper, the girl who was scared | He came over the wall, laughed, breathed blue fire and tore her sleeve with claws. | A costumed man. The fire is the same fire Miss Alsop described in 1838. | Her first account to Dr. Linley the night it happened is plainer than the one she gives a week later, after the rumours reach her. The Devil grows in the retelling. |
| Mrs. Dobbs, washerwoman, Old Ford | A Devil, twelve foot, red eyes. | Panic: sheets, steam and a lantern behind her washing would make anyone look twelve foot. | She heard no footsteps before it was over the yard wall. Filed as panic, with one true thing in it. |
| Tom Bright, cab driver | A carriage with its arms painted over, leaving Bow Lane at a gallop. A coronet still showing under the paint. | A gentleman, not a beast. The hoaxers have money and a coach. | He saw the carriage, not the attacker. He knows his coronets and he is frightened to say whose it is. |
| Dr. Linley | Maud's wounds: four scratches, evenly spaced at about an inch and a half, with a cold, clean edge. | Metal, not a cat. Someone wearing steel on his fingers. | Steel explains the scratches. It does not explain the distance he covered in the dark. |
| A Peckham baker's boy | A figure went over a seven-foot wall in one jump. | Something superhuman. | There were crates stacked against the wall on the other side, and he never saw the take-off. |
| Wick and the Saffron Hill children | "It only goes for the gents. It never touches us." | A pattern: servants are frightened by one kind of attacker, gentlemen are hurt by another. | Children say what pays. Wick will tell the player so himself. |
| Nell Tolley | Her boy Jack climbed chimneys and died in a flue six years ago. "He still goes up." | Something worse. | Grief, and no proof. She has never actually seen it. |
| Rev. Lowe | "The Devil walks London and the parish knows his name." | Rumour. | His sermon repeats details that only the newspapers had, so the rumour has been feeding him, not the other way round. |
| Lydia Vale | No words. A charcoal boy covered in soot beside a chimney. A sweep's cry hummed. | Something else, and not a monster: a child. | A drawing is not testimony. Dr. Linley calls it shock. It is also the only account that does not frighten its witness. |
| Sir Rupert Harcourt (Night 5) | A wager and a lark: girls and servants, boots that go clack-twang. "Not me, Inspector. We never frightened anyone half as much as he does." | The hoax is real, and so is the other thing. | He is on laudanum, giggling, and he would say anything that makes someone else the monster. |

### Sorting the testimonies

The witness board is where the player does the thinking. Laid side by side, the statements argue with each other:

- **Height.** Heights run from five feet (Maud) to twelve (Mrs. Dobbs). The tall accounts are the frightened ones.
- **Laughter.** The hoaxers laugh and talk; it is how Maud's attacker sounded. The other thing is silent, and only ever seen by people who say it did not make a sound.
- **The claws.** Dr. Linley finds clean, cold metal, which means a gauntlet. The accounts from the chimney side of the city (Wick, Abel's lamps) describe a cold that arrives before anything is touched. Steel does not do that.
- **Where and when.** Bow and Peckham in the same hour cannot be one man. So there are at least two attackers.
- **Who it picks.** The maids and the servants are frightened for sport. The gentlemen with carriages are the ones who burn.

A player who sorts honestly ends up with a pile that fits neither "it is all a man" nor "it is all a devil". That is the point.

### The friends argue it out

Each friend backs a theory at the hub, and each is wrong in a way that is useful.

| Friend | Theory | What they get right | What they miss |
| --- | --- | --- | --- |
| Barnaby Quill, *Sentinel* | **Hoax.** "A man in armour. Where does he keep his coat?" | The papers and the Lord Mayor made half of this. | The ones who are not hoaxes. |
| Dr. Linley | **A man.** He trusts the wounds. | The scratches are steel. | The distance, and the cold. |
| Josie | **A man.** She has built a Devil out of tin and a lamp for a pantomime. | Blue flame is spirit and salt, not hell. | Why the flame sometimes burns with nothing in the lamp. |
| Abel Thorne, lamplighter | He will not name it. He says "the lamps lean." | Something is near before it is seen. | He cannot say what. |
| Rev. Lowe | **The Devil.** | He is the only one who takes the dead boy seriously. | He has the wrong name for it. |
| Constable Pruitt | **A gang.** "Several of them, sir, working the roofs." | There is more than one attacker. | The attacker who left no footprints. |

### Jump scares: people, not monsters

The investigation is full of frights, and none of them is Jack. The player learns to expect an explanation for every scare, which is what makes the three unexplained moments land.

**Rules for every scare**

- Each is caused by a person, an animal or a prop, and the notebook says so afterwards in one line.
- Each has a tell the player can learn to read: the audio drops to silence, a lamp gutters, or a text box stops mid-word. Then a one-second beat, then the payoff.
- Never two in a row. A quiet scene or a conversation always follows.
- A scare never costs health. Only guards in the stealth set pieces can catch Vale.
- Every scare gives a clue or a character beat. The man with the shovel shows how armed the neighbourhood is. Lydia's grip shows what she has been drawing.

| Night | Where | The tell | The scare | Who it was | Notebook line |
| --- | --- | --- | --- | --- | --- |
| 1 | Old Ford yard, reading the scorch ring | The yard dog stops barking | The privy door bangs open and a man swings a shovel at Vale, shouting "Devil!" | A carter lodging with Mrs. Dobbs, who has sat up with a shovel since the attack | "Not one of them would hit a real devil. They hit coats." |
| 1 | The Gilded Lantern, Josie's trunk | Vale lifts the lid for a bear mask | A painted Devil on a spring leaps into the lamplight | Josie's old pantomime jack-in-the-box | "Wire and tin. I saw how it is done. It was no comfort." |
| 2 | Pell & Son, among the clocks | Every clock stops at once, because the hired men have stopped the main weight | A cupboard door opens in the silence and a figure tumbles out holding a poker | Pell's shop boy, hiding since the shop was shut | "Everyone in this city is hiding from the same thing." |
| 3 | The Saffron Hill roofs | Wick goes quiet | Wick drops from the eaves above, upside down: "Too slow, sir." | Wick, who can make every leap Jack makes | "A boy who can do all of it. I should remember that." |
| 3 | Lydia's room at night | Her bed is empty and the window is open | Lydia stands in the dark with her back to him, humming. She turns, hands black with charcoal, and takes his wrist. | His sister, drawing in her sleep | "She has drawn it again. One arm raised." |
| 4 | Leap Night, the ballroom | The music cuts mid-bar | Every masked face turns to Vale at once, then raises a glass to the Marquess on the stairs behind him | The Society's toast | "They turned together. They have done that before." |
| 5 | Barnes Common, before the chase | Fog, and Hobb's lantern goes away | A rattle bursts out of the gorse and a lantern is thrust into Vale's face | Constable Pruitt, who followed him | "Pruitt followed me. Hobb did not." |
| 6 | The station records room | A drawer is warm and Pruitt keeps the door | A clerk steps out of the stacks with a lamp and a list: "Inspector Vale?" | A clerk from the Commissioners' office | "They are quicker with paper than with anything else." |
| 6 | Hobb's back bedroom | The stairs fill with smoke | A small figure in a nightgown at the top of the stairs: "Is Papa gone?" | Ruth, Hobb's daughter | None. The player simply carries her out. |
| 8 | Cutler's Court, the stair | A stuffed hound on the landing, under a dust sheet | It lunges to the end of its chain | A live mastiff the hired men tied there | "Every trophy in this house is real. Some are still breathing." |

**Glimpse budget (the build must hold to it).** Jack appears on screen only in the three glimpses above. No clean model, no face, no roaming enemy, no chase in which the player can see the Leaper. Anywhere the older plan put it in view, use one of these instead: a sound described in a text box, blue light under a door, soot, a draught that blows the lantern flame sideways, a lamp that leans.

## Locations: London, 1837 to 1838

The year. The world is 1837-38 London, and the eight playable nights are in 1838. The legend starts in autumn 1837, so Lydia's attack, the first station sheets and the Peckham letter's backstory sit there. The nights run from late February to mid-March 1838 because the two dated attacks, Alsop on 19 February and Scales on 28 February, fall then. Every night card shows 1838.

The moment. This is the first year of Queen Victoria's reign. She came to the throne in June 1837, the opera house in the Haymarket was renamed Her Majesty's Theatre that year, and Dickens was publishing Oliver Twist in monthly parts, with Fagin's den on Field Lane, a few streets from Night 3. The Metropolitan Police were nine years old and their district would be widened the year after the story, so the outer places feel like the edge of the law.

How the places connect. There is no fast travel and no loading hub. Each night opens on a title card (date and place), then a short walk or cab ride through fog with one line of Vale's notebook, then the location. Between nights Vale always returns to the Gilded Lantern. Distances are approximate and only set the length of the walk.

| Night | Place | Real basis | From the Lantern |
| --- | --- | --- | --- |
| 1 | Old Ford, a walled garden gate | Real village and real Bearbinder Lane. The house and Maud are invented. | About 3 miles east, by cab with Hobb |
| 2 | Pell & Son, Clerkenwell, and the Bow Lane cab rank | Clerkenwell was London's clock, watch and instrument district. | About 1 mile south. Bow Lane is another mile. |
| 3 | Saffron Hill, St. James's vestry, Vale's house | Saffron Hill and Field Lane were the city's thieves' rookery. | 1 to 1.5 miles. Vale's house is five minutes away. |
| 4 | Calder House | Invented town house on an invented square north of Holborn. | About 2 miles, by cab |
| 5 | Barnes Common | Real common, marshy and remote. No railway until 1846. | 6 to 7 miles south-west, by hired cab |
| 6 | Hobb's house in Lambeth, and the station | Real Lambeth beside St. George's Fields and Bethlem. The station is invented. | About 3 miles south, across the river |
| 7 | Turnmill Lane foundry and the Clerkenwell roofs | Real Turnmill Street and the old Fleet valley, a thieves' quarter. | About 1 mile south |
| 8 | Cutler's Court | Invented. An old courtier's house of the kind Clerkenwell and Charterhouse once held. | About 1.5 miles south, by Smithfield |

Light. Gas lamps burn on main streets, in the City and in the Haymarket (gas lighting began in London in 1807, and by 1842 most main streets were lit). The game treats Clerkenwell side streets as patchy, Old Ford as one oil lamp at a corner, and Barnes Common as none. The nights climb down that ladder: a lit street in Night 2, no lamp at all in Night 5.

Law. Each place sits on a real division's ground: Clerkenwell on G (Finsbury), Islington on N, Old Ford on K (Stepney), Lambeth on L, and Barnes nearest to V (Wandsworth). Vale's station is invented and stands on G ground. Constables carry rattles and truncheons, not whistles, and the street word for them is peelers.

How to read an entry. Each place below has the same five lines: Real basis, Site plan (the spaces, the loop, the hiding places and the shortcut), Look and sound, Finds and scares (short; the case files own the detail), and Build notes (the kit pieces).

### The Gilded Lantern, Islington (hub)

- **Real basis.** Islington was the first village north of the City. The Angel inn at the foot of the High Street was a coaching inn where the Royal Mail coaches for the North left, and a toll gate there marked the edge of the village. Building spread from the 1830s as omnibuses let clerks and artisans live further out. The Lantern is invented: a coaching-road tavern a few minutes north of the Angel, with a yard and a trunk room left over from Josie's stage days.
- **Site plan.** One small floor plan with no loading between rooms. The taproom: fire, long bar, Quill's window table and Abel's pole by the door. Each friend stands in a fixed place, and a talk starts when Vale faces them. The snug: a round table under one hanging lamp, where the case map, the deduction page and the Rumours page live. The back room: stone floor and a slab, a cold room that Dr. Linley uses as his dead room (inquests were commonly held in taverns, with the body laid in a back room until the coroner sat). The cellar: oil casks for refills and Josie's strongbox for autosave. The upper landing: Lydia's room with the door ajar and a lamp lit all night, and Maud's cot. The yard: stable, Abel's cart (Night 8) and his ladder.
- **Look and sound.** The only warm place in the game: ochre lamplight, a fire, wood and ale. Rain on the sign. Nothing hostile ever happens here, which is what makes it a hub. Over the door hangs the gilt lantern the pub is named for, which Abel lights at dusk, and the lit sign is the picture on every title card.
- **What changes.** The rooms track the case without anyone saying so. Maud sits nearest the fire after Night 1. Linley's back room is locked until Night 4 ends, then holds Lord Fenwick. If Ruth was carried out in Night 6, a second small bed stands in that room. In Rest and The Quiet Ledger the Lantern is the morning-after scene, and Abel goes to the door to look at the lamps.
- **Build notes.** Five small interior kits (taproom, snug, back room, cellar, landing) share one wall and beam set. One warm flickering point light per room. No fog indoors. The fire is the one animated prop.

### Night 1: Old Ford and the Bearbinder Lane gate

- **Real basis.** Old Ford was a village on the eastern edge of London, near the River Lea, with factories already standing behind the green by 1838. The real Alsop attack happened in Bearbinder Lane, between Bow and Old Ford. The game keeps the lane and puts Maud's attack at an invented house a few doors away, so no real victim has lines.
- **Site plan.** The night starts in the station front room: forty seconds at Hobb's desk (the sheet, the desk book, the Peckham letter pinned behind), then the cab. At Old Ford: the lane (unpaved, wheel ruts, one oil lamp at the corner where Hobb's cab waits); the gate (iron, set in a seven-foot brick wall, with a gravel strip in front); and Mrs. Dobbs's yard across the lane (wet sheets on lines, a copper boiler, a view of the lane). Maud sits on the kitchen step inside the gate with her sleeve rolled. All five gate finds lie within one metre of ground, so the notebook is learned on one screen. The only dark stretch is the wall walk: Hobb sends Vale along the outside of the wall to the rain barrel at the far corner, about thirty seconds alone. The loop returns through the lane to the cab.
- **Look and sound.** Wet gravel, brick and soot brown under a low moon, with one amber lamp and Vale's lantern. Dogs in the lane, a factory engine ticking over somewhere, drip from the barrel. The spring sound (tik, twang) is heard here for the first time.
- **Finds and scares.** The gate holds the gouges, oilcloth, coil, prints and scorch ring. The flowerbed beyond the barrel is Hidden. The fear beat is the barrel hide while something soft and heavy lands behind the wall; the player never sees it (Unanswered 1).
- **Build notes.** Lane strip with modular seven-foot wall pieces, one gate prefab, a gravel decal with two print decals (the small one swaps to wet), a barrel prefab with a hide-in animation, and sheets as simple cloth planes on lines.

### Night 2: Pell & Son, Clerkenwell, and the Bow Lane cab rank

- **Real basis.** Clerkenwell was where London's clocks, watches and scientific instruments were made. Since the early 1700s it was the centre of the working trade, with instrument makers jostling clockmakers, and a single movement passed through twenty or more specialist hands. A shuttered shop full of ticking clocks is period-correct. Bow Lane is a narrow City lane near Cheapside, with a hackney stand at its corner.
- **Site plan.** Two places. Bow Lane at dusk is short and open, with gas lit: the corner post (the paint flake), Tom Bright's cab on the stand, and a fast talk. Pell & Son after dark is a full loop on three levels. Front shop: counter, repair benches and the order spike, with the minutes running. Back parlour: the silent long-case clock, Pell's desk, the blotter and the shaving glass. Workshop behind: the workbench with molds, mouthpiece and spirit tin, and a stack of crates that is the hiding place. Coal cellar below, with a chute up to the pavement as the way out. The set piece plays in that order: read the spike, find the strongbox, grab the molds, hear the hired man at the front door, hide in the crate while spirit is poured, drop through the hatch to the cellar and climb the chute with the fire behind.
- **Look and sound.** Brass, glass and clock faces on every wall, with pendulums throwing moving bars of shadow. One street lamp through the shutters. The sound is a bed of forty overlapping ticks that covers Vale's footsteps and anyone else's. The silent clock is found by ear. When the spirit is poured the ticks fall away one by one.
- **Finds and scares.** Key: paint flake, boot molds, the silent clock. Careful: spike, mouthpiece, blotter, and the heel print in the cellar. The scares are human: boots through crate slats, a gap in a heel, Pell's hurried whisper and the single word Tolley.
- **Build notes.** One clock prop set in six shapes with many face skins and one looping tick, a pendulum animation, a crate hide prefab, a spirit-pour decal, and a simple flame of flat planes with an orange point light that spreads across the front shop.

### Night 3: Saffron Hill, the vestry and Vale's attic

- **Real basis.** Saffron Hill ran from Field Lane into Vine Street, a squalid neighbourhood of poor people and thieves between Holborn and Clerkenwell, once the saffron gardens of Ely House. Field Lane was a narrow alley where stolen goods and second-hand clothes were sold, and respectable people feared to enter it. Dickens put Fagin's den there in Oliver Twist, published in parts from 1837. St. James's is the real parish church of Clerkenwell Green. Vale's house is invented, a tall terrace in Pentonville, the suburb built up in the late 1700s near the Angel.
- **Site plan.** Four places, mostly free in order until the walk home. Saffron Hill street level: narrow, high-sided, with lines of second-hand clothes strung across the lane, and a back court with a lit brazier where Wick and the children talk. Nell's laundry: one steamy ground-floor room with lines, a dresser and drawer, and the boy's cap on a nail. The high road: ladders and planks from the back court up to the roofs, a ten-minute route from Saffron Hill to Clerkenwell that never touches the street, marked with chalk (the quicker way out in Night 4). Lowe's vestry at St. James's: a stove, shelves of registers, the sexton. The last leg is Vale's house: the hall stand with the cane, Lydia's room with the charcoal wall, and the attic stair to the window.
- **Look and sound.** The closest streets in the game: three-storey houses leaning together, wet slate, ochre windows, washing lines like cobwebs. Rain on slate, a pigeon loft, a child's cry, and Lydia humming the sweep's cry through the house. The roofs give the only wide view, rows of chimney stacks against far gas light. Blue appears once, in the attic.
- **Finds and scares.** Key: the cap, Wick's high road, the far stack. Careful: the register and the sexton. Hidden: Nell's wrapper in the dresser drawer, Lydia's drawings behind her wardrobe, the cane at the hall stand. The scare is the attic glimpse: two seconds, no face, no landing sound.
- **Build notes.** A narrow street kit with leaning facades in two widths, a roof kit (stacks in three heights, plank, ladder, hook and chalk decal), a washing-line prefab, a vestry with one stove and a register shelf, and a Pentonville hall and attic kit whose window frames the far stack at a fixed distance.

### Night 4: Calder House

- **Real basis.** Invented, on an invented square north of Holborn, built to the plan of a Georgian town house: a basement with kitchen and coal vault, a ground floor of dining room and library, a first floor of reception rooms, a back stair for servants, and a mews behind. Older noble houses such as Newcastle House on Clerkenwell Close had long since become cabinet-makers' workshops, so the Society's money lives in the newer squares.
- **Site plan.** Five zones over three levels and one clock. Mews and carriage yard behind: the coach under its cover with the arms painted out, and the rack of six iron blocks with one hook bare. Cloakroom off the hall: masks are checked and the footman can be paid. Ground floor: hall, dining room (the head table with the place cards, and the courses carried in are the visible clock, about twenty minutes) and library (the Marquess's desk). First floor: the ballroom full of ghosts, bears and devils and, behind it, the trophy room with its cases, the wall of small trophies and the Wager Book on a stand. The servants' back stair joins basement, ground and first floors and is the stealth route, with curtains and wardrobes as hiding places. The escape: the footman raises the alarm, a chase down the back stair, through the basement kitchen to the coal vault, and up the chute onto the pavement into fog.
- **Look and sound.** The only crowded, warm and loud place in the game, and the first where Vale is hidden by being seen: candle-light, wax, silk and masks. A string quartet through the floor and a murmur of guests with no words, so overheard lines are text that fades in beside the speaker. Outside the door the fog is the contrast.
- **Finds and scares.** Key: the place cards, the 1832 leaf of the Wager Book, the coach. Careful: the tally leaves, the trophy cases, the Marquess's desk, the footman. Hidden: the lower shelf of the trophy wall. The scares are all people: a hand on a sleeve, a mask that turns, the footman's shout.
- **Build notes.** One town-house kit with three floor heights and a servants' passage layer, a crowd kit (six bodies, three masks each, one murmur loop), a patrol sight cone shared by every guard, the dinner clock as a tray prop that changes courses, and the coal vault with its chute as the last room.

### Night 5: Barnes Common

- **Real basis.** Barnes was a village on the Thames south-west of London that stayed hard to reach until the railway arrived in 1846. Its common was virtually marshland before it was drained later in the century, on acid sand and gravel over clay, with gorse and broom on the open ground and ponds around the green. Gibbeting, hanging a murderer's body in chains on a post, was abolished in 1834 and the last in Britain was in 1832, so in 1838 any gibbet on a common is an old relic. The game puts an empty one here, in the same year as the boy's death.
- **Site plan.** One open loop around the pond, with no walls, signs or lamps. The cab road at the south edge, where Hobb leaves Vale. The gorse belt west of the pond, the hiding place. The frozen pond in the middle, thin at the edges. The rise to the north-east with the gibbet post. The ditch along the south-east, where the chase ends. A gate by the pond and a far gate at the edge of the common, where Pruitt arrives late and sees Harcourt taken. The beats run in order: the gorse and the clack-twang of boots, the chase through fog to the ditch, the reversal, then the gibbet.
- **Look and sound.** The emptiest place in the game: fog, black gorse, white ice, a circle of ochre lantern light and, at the end, blue. Nothing to orient by, so sound is the map: boots, water, wind in gorse. The spring sound comes slow and wet. Fog is the draw distance, about six metres at the pond and fifteen on the road. The Fenwick scene that leads into this night plays in the Lantern's back room.
- **Finds and scares.** Key: Harcourt's boots in the ditch. Careful: under the gorse, and the gibbet arm. Hidden: the word UP on the post. The second glimpse of the Leaper is the shape on the post, and Harcourt is dragged up into the fog.
- **Build notes.** A heightmap with a pond mesh and one fog volume. Gorse as a low-poly clump in three sizes. One gibbet prop (post, arm, empty hook, chain). Ice as a flat translucent plane with a crack decal. No navmesh, since there is no combat.

### Night 6: The station and Hobb's house in Lambeth

- **Real basis.** Lambeth was the riverside district opposite Westminster, with the Bethlem asylum on St. George's Fields a few streets away (it had added two new wings in the 1830s to relieve overcrowding) and streets that were sliding from a grand eighteenth-century suburb toward crowded inner-city lanes. Lambeth Stairs is a river landing. It was L Division's ground, and Hobb lives outside his own division, which is why no one at the station knows his street. The station is invented: a front office with a charge desk, cells behind and offices above, like the early Metropolitan station houses.
- **Site plan.** The station: the front office (the desk from Night 1), the passage with the notice board (the closing report), and the stairs to the records room with its shelves and inquest file. Pruitt warns that Vale's desk will be searched, so the records room is a timed visit of about three minutes that ends with boots on the stair. Then the cab across the river to Hobb's house: the front parlour (Hobb at the hearth, the drawer of envelopes), the single staircase, the back bedroom (Ruth, the headboard), the kitchen and the yard with the coal hole at the back. The set piece runs parlour, stairs, bedroom, down with Ruth, kitchen, yard. Hobb leaves by the front door. The hired men are only heard, in the street and the yard.
- **Look and sound.** A narrow brick terrace on a wet street, the first interior that is warm and lived in, and then every hearth burns blue and the warmth becomes the threat. The house is a little too nice for a policeman's pay: the best clock in the street, a new rug. Ruth's cough upstairs, boots outside, the roar in the flues. Smoke pushes the camera down: Vale stoops, the lantern is useless, and he follows the blue light of each hearth.
- **Finds and scares.** Key: the closing report, the inquest file, the envelopes. Careful: the surgeon's line on the inquest page, and Hobb's yard by the coal hole. Hidden: Ruth's headboard. The set piece decides the Mercy flag.
- **Build notes.** Station: one corridor kit with two rooms. House: a two-floor terrace kit with one staircase and a back bedroom. A hearth prop with a blue-flame swap. Smoke as a height-fog volume that rises every ten seconds. A carry state for Vale (slower, lantern held low).

### Night 7: The Turnmill Lane foundry and the Clerkenwell roofs

- **Real basis.** Turnmill Street ran beside the old Turnmill Brook, the upper Fleet, and was known as a thieves' quarter. The Fleet valley held some of London's worst slums, and its lower stretch had silted into a rubbish-filled ditch. In the later 1830s a Parliamentary committee endorsed driving a new road through the area, so the old streets were already marked for clearance and a disused foundry fits. "Turnmill Lane" and the foundry are invented.
- **Site plan.** Three parts. The lane: Abel has cut the gas, and Vale and Wick run between dead lamps, which are the nine lamps Abel pinned on the case map. The foundry: a yard with the cart and a chained dog's kennel, a casting hall with sand molds on the floor and the shelf of boots, the casting floor with a cold furnace where Pell confesses, and a loft stair to a roof hatch. Pell walks out to the yard with open hands. The rooftop chase: from the foundry roof across Clerkenwell on planks, ladders and chimney stacks, with the hired men's lanterns and the dog below. Wick falls behind and Vale goes back along the same route. Last, Saffron Hill at dawn: Nell's window with a candle in it.
- **Look and sound.** Blackened brick and cold iron, rusted ladles and sand, lit only by Vale's lantern until the hired men's lanterns arrive and the fire follows. A drip in the cold crucible, Pell's whisper, a dog's chain. On the roofs the loud sound is the player's own: boots on slate and planks flexing.
- **Finds and scares.** Key: Pell's note (brought by Wick), the floor plan, the cart, Pell's confession. Careful: the shelf of boots. Hidden: Abel's lamps, Nell's window. The scares are the dog, the lanterns, and Pell's silhouette against a blue glow.
- **Build notes.** A foundry kit (casting floor, cold furnace, sand-mold decals, ladle and crucible props), the Night 3 roof kit reused with longer spans and two go-back gaps, the dog as a sound and a low silhouette only, and a blue-glow lighting cue.

### Night 8: Cutler's Court

- **Real basis.** Invented: an old courtier's house of the kind Clerkenwell and Charterhouse once held, when noble families lived round the Close and Charterhouse Square (Rutland House stood in the square). Houses like it were later divided into workshops. This one stands in a back court behind Smithfield and was kept sealed as the Society's hunting lodge.
- **Site plan.** One slow, one-way path through a house that catches fire behind Vale. Outside: a fogbound court and a boarded door, with Abel waiting beyond with the cart. The hall of wager boards, with stuffed game on the walls and a chained mastiff in the passage. The main stair. The library, with its flue torn open at the bricked hearth. The hearth room, where the Marquess sits at his desk with the sack. Each room burns once Vale has left it, so there is no backtracking, and hired men scatter ahead of him. The choice is made in the hearth room: pull the sack out cold and carry it back the way he came, stay and take the offer, or lift Harcourt's boots from the wall and go after the Marquess.
- **Look and sound.** A cold house with a fire in it. In the hearth room Vale's breath shows although the fire roars, because the room is colder than the fire allows. Soot brown and gaslight ochre fight blue flame. Every sound is a human boot, the chain, or fire. The camera locks on the Marquess in the hearth room, who keeps glancing at the corner behind Vale and losing his sentence.
- **Finds and scares.** Key: the wager boards. Careful: the stair, the offer, the hearth. Hidden: the sack, in the Marquess's hands. The last scare is the Marquess looking past Vale.
- **Build notes.** A hunting-lodge kit (hall with hanging boards, stuffed game props, stair, library, hearth room with the torn flue), a fire that spreads room by room with a blue-flame swap, breath vapour in the hearth room only, a chained mastiff prop that lunges to chain length, and a locked-camera mode.

### Elsewhere in London, and the ending places

- **Quill's desk.** The Sentinel is invented, and its office stands off Fleet Street, where most London papers had theirs. One small warm room: Quill's desk, a shelf of bound back numbers, and the society column pinned over it. It uses the Lantern's interior kit.
- **Mansion House.** The Lord Mayor's residence, where the Peckham letter was read in January 1838. It is a title card and a door, never a level. Lady Day (25 March), a real quarter day, is the deadline Hobb keeps quoting.
- **The Haymarket.** Her Majesty's Theatre, renamed for the new Queen in 1837, and the Theatre Royal across the road. It is the alibi: Harcourt's box, and the Peppers' night out. It exists only as the Haymarket column on the case board.
- **Harley Street and Highbury.** Paper only: the physician's retainer and the house deed in the Marquess's offer. They are never visited.
- **The churchyard (Rest).** The open churchyard of St. James's, Clerkenwell, at cold dawn: a lych-gate, a gravel path, one fresh grave, the nave rising behind. The player has control on the path, and the church roof is the last look.
- **The ridge (The Mantle).** A Clerkenwell roofline at dawn, with slate, chimney stacks and the dome of St. Paul's on the horizon. First-person leaps with Harcourt's boots end on a ridge, and the far chimney stack is the last look.
- **The Great Exhibition, 1851 (The Quiet Ledger).** The iron and glass hall in Hyde Park, the only daylight in the game after eight nights of dark. White glass, a nave of girders, living elms inside the transept and the glass fountain. Vale is a superintendent and Lydia hums at a window. The silhouette stands on the girders above the glass.
- **Build notes.** The churchyard and ridge reuse the Saffron Hill and roof kits. The exhibition is the one new large kit: a repeating girder bay, a glass roof plane and a crowd of the Night 4 bodies in daylight.

### Building the places

- **Kits, not models.** Each place is assembled from a small kit: street (two widths, leaning facades, gas lamp, area railings), roofs (stack, plank, ladder, hook), interior shell (wall, beam, door, stair) and a handful of props per night. Reuse is the plan: the roof kit serves Nights 3 and 7 and The Mantle, the Lantern interior serves Quill's desk and Linley's room, and the Night 4 crowd returns in the exhibition.
- **One light rule per place.** Interiors get one flickering point light per room. Exteriors get only Vale's lantern and the street lamps the entry names. Fog is the draw distance (about six metres on the common, fifteen on a road) over a flat-colour sky.
- **Blue is for the unexplained.** Blue appears only where the story puts it: the Night 1 scorch ring, the attic edge, the lantern on the common, Hobb's hearths, the foundry glow and Cutler's Court.
- **One sound loop per place.** Ticking clocks (Night 2), rain on slate (Night 3), a murmur with no words (Night 4), wind and ice (Night 5), flues (Night 6), cold iron (Night 7), fire (Night 8). A player should know where they are with their eyes closed.
- **Walks.** The cab or walk between places is 30 to 60 seconds of fog and one notebook line. There is no fast travel.
- **Sources for this section.** [Survey of London on Turnmill Street](https://prod.british-history.ac.uk/survey-london/vol46/pp182-202), [Saffron Hill](https://www.victorianlondon.org/districts/saffronhill.htm), [the lost River Fleet](https://londonmuseum.org.uk/collections/london-stories/lost-rivers-the-fleet), [Clerkenwell's clock and instrument trades](https://museumoflondon.org.uk/discover/made-london-past-future-making-design), [Clerkenwell Close](https://www.british-history.ac.uk/node/100788), [Bearbinder Lane and the Alsops](https://www.bhsproject.co.uk/families_bradford.shtml), [Old Ford in 1838](https://archive.british-history.ac.uk/node/15899), [Barnes](https://londongardenstrust.org/conservation/inventory/site-record/?ID=RIC003), [gibbeting and its end](https://link.springer.com/article/10.1007/s10761-014-0275-0), [London's gas lamps](https://www.londonmuseum.org.uk/collections/london-stories/gas-lamps-illuminated-london/), [Her Majesty's Theatre](https://lwtheatres.co.uk/theatres/his-majestys/about-his-majestys-theatre), [the Angel, Islington](https://api.jdwetherspoon.com/pub-histories/england/london/the-angel-islington), [St. George's Fields and Bethlem](https://ideal-homes.gre.ac.uk/case-studies/st-georges-field/6.html), and [the early Metropolitan Police divisions](https://historybytheyard.co.uk/175_years_ago.htm).

## Act I: The beginning (Nights 1-3)

Act I turns a prank into a puzzle. Vale starts with a hoaxer's footprints and ends on his own roof, watching a shape he cannot explain.

### Night 1: Bearbinder Lane

It is late February 1838 and Mansion House wants a name before Lady Day. Vale and Hobb go to Old Ford, a few doors from the Bearbinder Lane house where Jane Alsop was attacked days ago. Another young woman, the maid Maud Pepper, was attacked last night at a garden gate with the same trick: a man who said he was a policeman and asked her to bring a light. This night teaches movement, the lantern, the notebook and the spring sound.

- **Clues:** a blue-green scorch ring on the iron gate, claw gouges, a strip of white oilcloth on the latch, a snapped steel coil stamped "J.P. Clerkenwell", and a small bare sooty footprint beside the big boot marks.
- **Maud's testimony:** "He laughed like a gentleman. Then something else was on the roof, and he stopped laughing."
- **Fear beat:** Hobb sends Vale to check the garden wall alone. A slow tik... twang sounds overhead, the lantern gutters, and something soft and heavy lands on the far side of the wall. Only its shadow crosses the lantern light. Vale hides in a rain barrel until it passes. Nothing is there when he climbs out. Hobb waves it off: wire and tin, a hoaxer in a cloak.

### Night 2: The Clockmaker

The coil leads to Pell & Son, a shuttered instrument shop in Clerkenwell. Vale breaks in after dark. Dozens of ticking clocks hide his footsteps, and anyone else's.

- **Clues:** boot molds, a flame mouthpiece prototype, and Pell's ledger listing six sets billed to "A.H., Calder House" for the "Society of the Leap". This is Evidence 1.
- **Set piece:** the Society's hired man arrives to burn the shop. Vale hides in a crate while spirit is poured around him, then slips out through the coal cellar with the fire at his back.
- **Pell:** hiding in the cellar, he says in a hurried hush, "It isn't us anymore. Someone is wearing the boots and no one is in them." He says one name, "Tolley", and bolts up the coal chute.

### Night 3: Saffron Hill

Tolley is an entry in the parish register: a climbing boy, dead in 1832, "misadventure". Wick, a crossing-sweeper who knew him, takes Vale to Nell Tolley's laundry. She says gentlemen chased her son over the roofs, and a magistrate with a silver hound's-head cane took their money and wrote "misadventure". She never learned his name. She shows Vale the boy's cap.

- **At home:** Lydia has charcoaled a soot-faced boy and a chimney across her bedroom wall and hums a sweep's street cry. In the hall umbrella stand sits the silver hound's-head cane that was Vale's father's. Vale does not look at it twice.
- **Act I turn:** the spring sound again, outside. Vale climbs to the attic and sees a small cloaked silhouette crouched on the next chimney stack, edged in blue light. This is the first glimpse: two seconds, no face, and gone without the sound of a landing.
- **Result:** Vale decides it was a boy on a rope between the stacks, and says so out loud, twice. Hobb offers to get him a card to Calder's masquerade, "Leap Night", at Calder House.

## Act II: The middle (Nights 4-6)

Act II turns the hunt inside out. The false Jack is caught, the Commissioners close the case on the wrong man, and Vale learns his own father signed the boy's death away.

### Night 4: Calder House

The papers report a new attack in Limehouse, where Lucy Scales was blinded by blue flame, and Millbank walks free because he cannot breathe fire. Vale enters Leap Night, the Society's masquerade, on the card Hobb arranged. Guests dress as the three disguises from the Peckham letter: ghost, bear and devil, and Josie has lent Vale a bear mask from her theatre trunk. The Marquess retires upstairs with three men in cloaks, a shuttered bull's-eye lantern in his hand. This is a stealth night: blend with the crowd, follow the Marquess, then slip through curtains, wardrobes and servants' passages.

- **Trophy room:** glass cases hold boots, claws and flame mouthpieces. A wall of small trophies from victims shows ribbons, buttons and a hair comb. Vale finds the Wager Book. The 1832 entry reads "ten guineas to run the sweep's boy to ground, flue or fall", signed by six men. The witness line is torn away. This is Evidence 2.
- **Overheard:** Lord Fenwick was found burned inside his own chimney and another member is missing. The Marquess says "It is picking us off" and then "If the Commissioners want a Jack now that Millbank has failed them, we give them Harcourt."
- **Escape:** a footman spots Vale. A chase follows through the servants' corridors and out through the coal chute into the fog.

### Night 5: Barnes Common (midpoint)

Hobb brings a tip: Harcourt hunts at Barnes Common tonight. Before leaving, Vale takes his father's silver hound's-head cane from the hall stand, out of habit. Hobb leaves Vale alone on the open common "to fetch the constables".

- **Chase:** fog, gorse, a frozen pond and a gibbet post. The false Jack's boots go clack-twang, sharp and metallic. Vale runs him down in a ditch and unmasks Sir Rupert Harcourt, giggling on laudanum.
- **The reversal:** Harcourt says "Not me, Inspector. We never frightened anyone half as much as he does. The sweep. He's real." The spring sound comes again, slow and wet. The lantern flame turns blue.
- **The shape:** at the very edge of the lantern light a shape sits on the gibbet post. This is the second glimpse. The soot word UP smears across the post, and Harcourt is dragged up into the fog, his screaming moving overhead and then stopping. The shape turns toward the hound's head on Vale's cane, and a caption reads \[a small child's sound\]. Then the flame steadies and the post is empty.

### Night 6: Hobb's House

The Commissioners close the case: Harcourt was Jack and drowned in the pond. In the station records room, Vale finds the 1832 inquest file for J. Tolley, climbing boy, "misadventure", countersigned A. Vale, J.P. This is Evidence 3, and it is his father's name.

- **Confrontation:** Vale goes to Hobb's terraced house in Lambeth. Hobb confesses six years of Society money, and that he steered Vale to Harcourt as the scapegoat. His daughter Ruth coughs upstairs.
- **Set piece:** the Marquess's hired men have followed Vale. They pour spirit down Hobb's flue and light it, the same trick used on the boy in 1832 and on Fenwick, and every hearth in the house burns blue. Smoke fills the stairs. Vale must reach Ruth in the back bedroom and carry her out by the kitchen door. The hired men are only heard, on the street and in the yard, and never seen.
- **Outcome:** Hobb drops the Society's purse on the hearth and goes out the front door to draw the hired men away from Ruth. If Vale carried her out in time, that sets the Mercy flag. Hobb is found in the river at Lambeth stairs two days later, and the Sentinel calls it a drowning. Wick then brings a note from Pell: "Turnmill Lane foundry, midnight. I know where the boy lies."

## Act III: The end (Nights 7-8)

Act III is a race to Cutler's Court. It ends with one choice, and one last look.

### Night 7: Turnmill Lane

Pell waits in a disused foundry. He confesses that he wrote the 1832 surgeon's note and helped brick the boy behind the hearth of the Society's old hunting house in Cutler's Court. He says Jack died in the flue, and half believes the fire is what holds him. He asks Vale to carry the bones out cold and bury them in the open, by his mother.

- **The clock:** the Marquess and the last two members plan to burn the remains at midnight to destroy the evidence. That would bind the boy to the flame for good. Pell gives Vale the key to the sealed house and a floor plan.
- **Pell's end:** the hired men arrive with a dog. Pell walks out to meet them with open hands so that Vale can reach the roof. The player sees only Pell's silhouette against a blue glow before the Society's men set the foundry alight.
- **Rooftop chase:** Vale and Wick flee across Clerkenwell on planks, ladders and chimney stacks, with the hired men's lanterns and a loose dog below them in the yard. Wick falls behind and Vale must go back for him.
- **Close:** they reach Saffron Hill before dawn. Nell Tolley's candle is lit in her window. Vale tells her he will bring her boy home.

### Night 8: Cutler's Court

The sealed townhouse is boarded up and fogbound. Vale goes in alone with Pell's key, the cane and the ledger. Inside, the old hunting lodge is hung with wager boards and stuffed game. The Marquess and his hired men have torn open the bricked hearth and lit a great fire to burn what is inside.

- **The house:** a slow room-by-room approach through a house that is slowly catching blue fire. Society men and hired men panic and scatter ahead of Vale. Every sound is a human boot (clack) or the fire. The only threat is people: hired men with cudgels, and a chained mastiff.
- **The hearth room:** the Marquess holds the boy's sweep sack. He offers Vale a superintendent's rank, the best physician in Harley Street for Lydia and a house in Highbury. The room is far colder than the fire allows. The Marquess keeps glancing at the corner behind Vale and losing his sentence. The camera stays locked on him, and Vale never turns round.
- **The choice:** Vale can pull the sack from the fire and carry it out cold, take the Marquess's offer, or pick up Harcourt's boots from the wall and go after the Marquess himself.

### The three endings

| Ending | Trigger | Final scene |
| --- | --- | --- |
| Rest | Pull the sack from the fire and carry it to Nell Tolley before dawn | A cold dawn burial in Reverend Lowe's open churchyard. Lydia speaks her first word since the attack, "Home". The case is closed as a hoax. The player gets control in the churchyard, and when they look up, a small silhouette on the church roof raises a hand and sits. Cut to black. |
| The Mantle | Put on Harcourt's boots and chase the Marquess across the roofs | A first-person leap from roof to roof over a waking London. Headlines: "Spring Heeled Jack returns." Vale stops on a ridge at dawn and the case is closed as a hoax. When the player looks across the roofs, a small figure on a far chimney stack raises a hand. Cut to black. |
| The Quiet Ledger | Accept the Marquess's offer and let the bones burn | London, 1851, the Great Exhibition. Vale is a superintendent. Lydia hums the sweep's cry by a window. The case was closed as a hoax long ago. On the iron girders above the glass, a small silhouette raises a hand. Cut to black. |

Two flags and one object decide the details inside each ending:

- **Truth:** Vale holds all three pieces of evidence (Pell's ledger, the Wager Book page, the 1832 inquest file). A notebook copy of the Wager Book page counts as holding it. In Rest, Truth lets Quill print the evidence and sends the surviving Society members to trial. Without it the Marquess escapes abroad and the burial is private.
- **Mercy:** Vale carried Ruth out of Hobb's house in Night 6. In Rest she stands beside Nell at the grave. Without it, Nell stands alone.
- **Cane:** Vale carries the hound's-head cane from Night 5 onward. In Rest he lays it in the grave. In the other two endings he keeps it.

### The last look

Every ending closes on the same beat, because the game is built to end on one image: the player believes the case is solved, and then sees something on a roof.

1. **Case closed.** The notebook's last page reads "Hoax: a conspiracy of gentlemen, a wager and a death in a flue." The Commissioners' report says the same. In Rest and The Quiet Ledger the friends settle on it at the Gilded Lantern the next morning. **QUILL:** "A man in armour, Edmund. I said it from the start." **LINLEY:** "A man. The wounds always said so." **JOSIE:** "A man with a tinderbox and a very good tailor." Abel says nothing and goes to the door to look at the lamps. In The Mantle Vale closes his own case on the ridge, alone.
2. **Unanswered.** The notebook adds a last list: the wet landing in Night 1, the child's marks (the cap Lydia drew and the handprint in Fenwick's chimney), the word UP on the gibbet, and what the Marquess was looking at behind Vale. The Rumours page shows two lines still unmarked: Jack Tolley, and Abel's lamps.
3. **The look.** Control returns on a short walk with no objectives: the churchyard path, the ridge, the nave of the Great Exhibition. Nothing happens. The game waits until the camera pitches up by about 20 degrees. The figure is already there: a flat black silhouette on the nearest roofline against the dawn, one hand raised, perfectly still. If the player has not looked up after twenty seconds, the nearest lamp leans toward the roof and the camera tilts up on its own.
4. **The cut.** The silhouette is on screen for three seconds, never closer, and never moves except for the hand. Then a hard cut to black and one soft, wet twang. No score. Then the title card, and then the epilogue card below.

**Historical epilogue.** After the last look and the cut to black, every ending shows the same white-on-black card: "1877. A sentry at Aldershot challenges a figure on the camp road. It strikes him and leaps away. 1904. A figure is seen on the rooftops of Everton, Liverpool. It is the last sighting on record." One last line follows. Rest: "None of them was Jack Tolley." The Mantle: "The boots were never found." The Quiet Ledger: "No one ever caught him."

## Night-by-night case files

Each night has a case file of five to eight finds. Three are enough to finish the night. The rest separate a player who followed the case from one who read it, and they are what the hub, the endings and the Unanswered list remember. Crake, Dacre, Mowbray (Sir Giles's surname), Sallow, Gosling and Sweetapple & Co. are invented, like the rest of the Society.

**How a find works**

- Tiers. Key finds are in plain sight and feed the night's deduction page. Careful finds need a second look: the lantern held low, a page tilted to the light, a measurement with Vale's pocket rule, or a question asked in the right order. Hidden finds are optional and change a notebook line, a hub line or an ending line.
- Links. On the case board Vale pins two finds together, taken from tonight's page, his coat or the notebook's copied pages. A true link writes a notebook line by itself. A false one writes "Nothing" and the pin drops. Three false pins in a row lock the board until Vale has examined something new or heard a witness, so trying every pair does not work. A deduction question opens once its link is pinned, and the link board below lists every true pair.
- Carried items. Some finds go in Vale's coat so he can show them to a witness: the coil, the oilcloth, a paint flake, the cap, a ledger page. Anything Vale cannot take, such as a desk book, he copies into the notebook, and a notebook page can be shown to a witness like an object.
- Deduction pages. Each night ends on a page of two or three questions. Two can be answered from Key finds alone. A third, harder one appears only if the player holds the Careful finds it needs. Right answers unlock the shortcut or topic named in the case file, and wrong answers cost nothing.
- Guidance. There are no markers or arrows. The night's notebook page shows dashed blank slots for finds not yet made, so the player knows how many remain but not what they are. Slots count Key and Careful finds only, and Hidden finds never get one. If Vale stays in a scene for eight minutes with a Key find unfound, he mutters one line aimed at the room, such as "The gate again."
- Human answers. Every find has an answer a careful player can reach, except four: the wet landing, the child's marks (the cap Lydia drew and the handprint in Fenwick's chimney), the word UP and what the Marquess looks at. These are the Unanswered items, and each case file marks where they surface.

**Six threads run across the nights.** Each is planted early, built in the middle and paid off late, so a clue found in Night 1 matters in Night 6.

| Thread | Planted | Built | Pays off |
| --- | --- | --- | --- |
| The costume: who made it and who wore it | Night 1: a steel coil stamped "J.P. Clerkenwell" | Night 2: six numbered boot molds and Pell's ledger | Night 4: six trophy cases, one empty. Night 5: Harcourt's boots marked R.H. 3 |
| The coach: who has money and a coachman | Night 1: white coach-hood oilcloth on the latch | Night 2: a black paint flake from the Bow Lane post, Bright's coronet | Night 4: the repainted coach in the carriage yard |
| The hired men: who does the burning | Night 2: a left heel print with three hobnails missing, an empty spirit tin from Sweetapple & Co. | Night 4: Sweetapple's bill and Crake's name. Night 5: a tin and the same heel in the gorse | Night 6: the same heel in Hobb's yard. Night 8: the left heel on the stair |
| The cover-up: who closed the cases | Night 1: Hobb's sheet signed in before Maud reached the station | Night 3: Nell's money wrapper, stamped with a leaping figure. Night 5: Hobb's tip on a Calder House list | Night 6: the closing report in Hobb's hand, the envelopes, the inquest fee |
| The boy: who Jack Tolley was | Night 1: a small bare print in wet soot | Night 3: the register, the cap, Nell, Lydia's drawing. Night 4: a knee-pad in the trophy room | Night 7: Pell's confession. Night 8: the sack, stitched J.T. |
| The lamps: what leans | Night 4 or 5: Abel's round book, nine lamps lean | Night 5: the nine pinned on the map | Night 7: the line ends at Cutler's Court |

### Night 1 case file: The gate at Old Ford

The question: who attacked Maud, and how did he get the gate open? The player reaches a tall man in carriage cloth who knew her habits. The one thing the player cannot close is what landed behind the wall.

| Find | Where | What it tells Vale | Tier |
| --- | --- | --- | --- |
| Claw gouges | Gatepost | Four gouges an inch and a half apart. Vale's pocket rule matches them to Linley's measure on Maud's arm. The top gouge sits at six foot one, so the man was tall, not twelve foot. | Key |
| White oilcloth strip | Gate latch | Coach-hood cloth with a Long Acre selvage, sold by the yard to carriage makers. His cloak came off a carriage, so he had money and stables. | Key |
| Steel coil | Under the gatepost | Stamped "J.P. Clerkenwell". It goes in Vale's coat and leads to Pell. | Key |
| Two sets of prints | Gravel by the gate | A big boot with a square heel plate and a toe cleat. Beside it, a small bare print in soot that is still wet. | Key |
| Scorch ring | Iron gate | Blue-green, at five foot ten, the height of a mouth. It smells of spirit of wine. | Careful |
| Station sheet and desk book | Hobb's desk, before leaving | The sheet says "Hoax. Action: none." The desk book shows it signed in at eight in the morning. Maud reached the station at noon. | Careful |
| The flowerbed | Far side of the wall, after the rain barrel | One deep dent in wet earth with no tread and no scrape, as if a sack had dropped from a height. Hobb says coal. Vale finds none. | Hidden |
| Peckham letter | Hobb's desk, pinned behind the station sheet | A resident of Peckham writes that men of rank have wagered a companion would not dare frighten the villages round London in three shapes. The Commissioners have known since January, and Hobb still wrote Hoax. | Careful |

- Ask and show. Maud, "Who else was in the house?": nobody. The master and mistress were at the Haymarket, the cook was at her sister's, and the coachman drove them out. Someone knew the house would be empty, and Night 4 shows who told him. Mrs. Dobbs, "Who else was there?": the master sweep Gosling's cart stood in the lane until noon, and after it nobody with soot on him came up the lane. Linley, shown the torn sleeve at the hub, confirms the gouge spacing.
- Red herring. Hobb jumps on Gosling, whose climbing boy leaves black prints everywhere. A player who asks about the cart learns it left at noon, and soot on cold stone dries within the hour, so the wet print was made after. A player who skips the question lets Hobb file the boy, and the notebook carries the mistake until the Night 3 register corrects it.
- Deduction page. How tall was he? (About six foot, in a helmet. Link: claw gouges + Linley's measure.) What does his cloak say? (A carriage, so a gentleman. Link: oilcloth + the two sets of prints.) Third question, with Mrs. Dobbs asked about the cart: whose is the small print? (Not the sweep's boy: the soot is wet. Link: wet print + Mrs. Dobbs.) Right answers unlock the back alley to Pell's shop, which skips one patrol in Night 2.
- Unanswered 1, the wet landing. The dent and the wet print are all the game gives. The notebook writes only "No tread. No scrape."

### Night 2 case file: Pell & Son

The question: who made the costume, and who ordered it? The player ends with a name in a ledger, six sets of initials, and the first sight of the men who burn things for the Society.

| Find | Where | What it tells Vale | Tier |
| --- | --- | --- | --- |
| Black paint flake | Corner post, Bow Lane, at dusk | A curl of black paint over grey primer over a thread of gilt: a coach panel with its arms painted out. It goes in Vale's coat for Bright. | Key |
| Boot molds | Pell's workbench | Six pairs numbered 1 to 6, with initials scratched into each toe plate: A.H., T.F., R.H., G.D., G.M., E.S. Six men, six sets. | Key |
| The silent clock | Back parlour | Dozens of clocks tick, and one long-case clock does not. Vale finds it by ear. Behind its pendulum door is a strongbox with Pell's ledger: "To A.H., Calder House, for the Society of the Leap." Evidence 1. | Key |
| Order spike | Front shop | Clock repairs, and one slip: "A.H.: man will call tonight." The hired man's visit is no accident, and Vale has minutes. | Careful |
| Mouthpiece and spirit tin | Workbench | A leather and tin mouthpiece with a sponge that holds a mouthful of spirit. The tin is labelled "Sweetapple & Co., Holborn: spirit of wine". The blue fire is a trick. | Careful |
| Blotter | Pell's desk | Backwards ink. Held to the shaving glass it reads "...Tolley ... in the flue ... I cannot stop hearing it." | Careful |
| Heel print | Coal cellar floor, after the escape | A hobnailed left heel in coal dust with three nails missing, the same gap Vale saw through the crate slats. One of the three men can be known by his heel. | Careful |

- Ask and show. Bright at the Bow Lane cab rank, shown the flake: "That's off a panel with the arms painted out." He still will not name the owner. The coronet is all he gives: four strawberry leaves with a pearl between, a marquess's.
- Red herring. Pell. He knows springs, owns the molds and has the most to hide. His prints at the cellar door show a built-up left heel and a stick, so Pell cannot leap. He is the maker, not the wearer.
- Deduction page. Who made the costume? (Pell, six sets. Link: steel coil + Pell's ledger.) Who ordered it? (A.H. of Calder House, and if Bright was asked, his coronet makes it a marquess's. Link: Pell's ledger + the paint flake.) Third question, with the heel print in hand: is it six men or more? (Six gentlemen in the molds, and a hired man with a gapped left heel who is none of them. Link: boot molds + heel print.) Right answers open Wick's roof short cut to Nell's laundry in Night 3.
- Seen but not caught. The three hired men appear only as boots through crate slats and a gap in a heel. Only one name comes, Crake's, in Night 4, and the other two are never named.

### Night 3 case file: Saffron Hill

The question: who is Tolley, and why does the thing on the roof move like a boy? The player ends with a dead child, a mother, and two readings of the roof.

| Find | Where | What it tells Vale | Tier |
| --- | --- | --- | --- |
| The climbing cap | Nell's laundry | Soot ground into the wool, a burned patch on the crown, a torn peak and a red patch on the left. Inside the band, J.T. in red cross-stitch. | Key |
| Wick's high road | Back court and the roofs | Planks, hooks and chalk marks carry a boy from Saffron Hill to Clerkenwell in ten minutes without touching the street. | Key |
| The far stack | Attic window, after the glimpse | A fresh rope groove in the mortar and an iron ring on the side, a sweep's hook. A rope swing would explain the silent landing. | Key |
| Parish register | Lowe's vestry | "Tolley, John, climbing boy, aged twelve. Misadventure. Coffin sealed by order." Held to the lantern, the last three words are in different ink from the line above. | Careful |
| The sexton | Lowe's vestry, topic: Who carried it? | Two men carried the coffin and it rattled when they turned the corner. A body does not rattle. | Careful |
| Nell's wrapper | Nell's dresser drawer | Brown paper that wrapped three guineas six years ago, sealed with a small leaping figure in red wax. | Hidden |
| Lydia's drawings | Behind her wardrobe | Forty sheets, the first dated the week after the attack, all the same boy with one arm raised. His cap has a torn peak and a red patch on the left. Lydia has never seen Nell's cap. Vale writes: "Half the sweep boys in London wear one like it." That is his denial, and the game lets it stand as the first mark of Unanswered 2. | Hidden |
| The hound's-head cane | Hall stand | Optional. Father's, with a nick in the left ear. If the player links it to Nell's description, Vale writes "Half the magistrates in London carry a hound's head" and strikes it out. In Night 6, once the inquest file is in the notebook, the same pin restores the struck line and adds: "A. Vale, J.P.: a hound's head with the left ear nicked, and it stands in my hall." | Hidden |

- Ask and show. Nell, in this order: What was he like? What did you see? Who came? Only then does the money topic open, and the wrapper with it. She adds one detail about the magistrate: a silver hound's head with the left ear nicked. Wick, shown the cap: "Red patch. His mam sewed it, and she sewed it crooked."
- Red herring. Wick. He can run the whole high road and drops from the eaves in the scare. The brazier children say he was with them the night of the Peckham attack, and his feet are grey with street dirt, not black with soot.
- Deduction page. Who is Tolley? (A twelve-year-old climbing boy, dead in 1832. Link: climbing cap + Nell.) Was the shape on the roof a boy on a rope? (The page lists the rope groove and the high road for it and the soft landing against it, and writes no verdict. Link: Wick's high road + the far stack.) Third question, with the register and the sexton in hand: why was the coffin sealed? (To hide what was not in it. Link: register + sexton.) Right answers unlock Wick's chalk mark on the Calder House coal chute, which is a quicker way out in Night 4. Without the mark the chute is still there, and a draught from the cellar steps gives it away.
- Rumours. The Saffron Hill child's line about Jack Tolley goes into the notebook unmarked and stays unmarked to the end.

### Night 4 case file: Calder House

The question: who are the six, and what did they do? This is the densest night. Vale has about twenty minutes of the Society's dinner, a clock the player can see in the courses being carried through, and cannot read everything, so what he reads is a choice.

| Find | Where | What it tells Vale | Tier |
| --- | --- | --- | --- |
| Place cards | Dining room, head table | Six cards: Calder, Fenwick (face down, black ribbon), Harcourt, Dacre (pinned through), Sir Giles Mowbray, Sallow. Matched to the initials on Pell's molds, they name all six. | Key |
| Wager Book, 1832 leaf | Trophy room | "Ten guineas to run the sweep's boy to ground, flue or fall." Six sets of initials, the witness line torn away. Tearing it out takes five seconds and makes a noise. Evidence 2. A player who only reads it gets a notebook copy, and the copy counts toward Truth. The torn leaf only means the Marquess has the original in front of him in Night 8. | Key |
| The coach | Carriage yard, on the stealth route | A black coach with fresh paint on the door and gilt arms under it, a coronet on the roof lamp, a strip torn from the edge of the folded hood, and a curl of paint missing by the wheel. Behind it a rack of six iron blocks hangs five, and the sixth hook is bare. Shown the Bow Lane flake, the panel fits. | Key |
| Wager Book, tally leaves | Same book, next pages | Every attack since September: place, hour, points, initials. "Pepper, Old Ford, gate, eleven: R.H., 4 pts. Intelligence from the Peppers' coachman, 5s." Bow and Peckham on one night are R.H. and T.F. Reading it takes 25 seconds, and a patrol crosses the room every minute. | Careful |
| Trophy cases | Trophy room | Five of six cases hold boots. The empty one is R.H. 3. T.F. 2 is scorched inside. A.H. 1, the Marquess's pair, is still wrapped in tissue. | Careful |
| The Marquess's desk | Library | A Sweetapple & Co. bill for forty gallons of spirit of wine a month, and a note: "Crake: Pell's. Leave nothing." | Careful |
| The footman | Cloakroom, for a coin | "Mr. Crake keeps the keys. He and two more come when he whistles. They don't dance." | Careful |
| Lower shelf | Trophy wall | Ribbons, buttons, a tortoiseshell comb with a swallow, Lydia's, and a child's leather knee-pad tagged "The sweep, 1832". Vale can slip one into his coat unseen, not both. | Hidden |

- The comb or the pad. The comb goes to Lydia, who closes her hand on it and hums louder. The pad goes to Nell in Night 7, who names the knots she tied it with. Either way the other stays on the wall.
- Overheard. The Marquess and the three cloaked men finish the tally aloud: Harcourt is to be the Commissioners' Jack.
- Red herring. The Marquess as the Jack. He walks with a stick and his own boots are still in tissue, so he is the organiser, not a leaper.
- Deduction page. Who are the six? (The cards and the molds. Link: boot molds + place cards.) Whose coach is it? (The Marquess's: the coronet, the flake and the painted-out arms. Link: paint flake + coach.) Third question, with the tally leaves read: how did two men work Bow and Peckham in one night, and how did they know where the maids would be? (R.H. and T.F., on coachmen's tips. Link: Maud's empty house + tally leaf.) Right answers mark the dry path around the frozen pond in Night 5.

### Night 5 case file: Barnes Common

The question: is Harcourt the Jack? The player can prove he wore the boots, and prove he did not kill Fenwick. The night closes on what nobody can prove.

| Find | Where | What it tells Vale | Tier |
| --- | --- | --- | --- |
| Fenwick's body | Linley's back room, between Nights 4 and 5 | Soot in the lungs, so he was alive in the flue. On a brick from his chimney, a child's left handprint in soot, spread flat as if to push. Linley will not put it in his report. He also found an unsent letter in the waistcoat (see the props table), and the notebook reads the cough in it as a frightened man's ear. | Key |
| The society column | Quill's desk | The Sentinel puts Sir R. Harcourt in a Haymarket box the night Fenwick burned, with eleven witnesses. Harcourt did not kill Fenwick. | Key |
| Harcourt's boots | The ditch | R.H. 3 stamped inside the cuff. Mold, empty case and man are now one chain. | Key |
| Hobb's tip | A station form | "Barnes Common tonight, after ten", written on the back of a Calder House linen list. Hobb is carrying paper from inside the house. | Careful |
| Under the gorse | West of the pond | Flattened gorse where three men waited, an empty Sweetapple tin and the gapped left heel. The hired men were here before Vale. | Careful |
| The gibbet arm | Gibbet | A new iron block hung from the arm, fresh grease, rope scars in the bark. Harcourt was hauled up by tackle and men in the fog. | Careful |
| Abel's round book | The hub, after Night 4 or 5 | Eight hundred lamps on his round, nine lean. Vale pins them on the case map. Nothing joins them yet. | Hidden |
| The word UP | Gibbet post, after the shape goes | Nine feet up, smeared in wet soot with three fingers. No ladder marks and no foothold. The stroke is the width of the handprint on Fenwick's brick. | Hidden |

- Harcourt, by topic. Who ordered the boots? "Calder." Who is Crake? "Hale's man. Quiet. He doesn't dance." Who killed Fenwick? "Not me. I was at the Haymarket. Ask anyone." The girl on this common in October? "She wouldn't look at me. She looked past me, at the roof, and then she wasn't afraid." Shown the boots: "Number three. Damn it, they're numbered."
- Red herring. Harcourt as the whole case. The Commissioners close it on him in Night 6, so a player who stops here ends where they did.
- Deduction page. Whose boots are these? (R.H. 3, Harcourt's. Link: Harcourt's boots + boot molds.) Did he kill Fenwick? (No: the Haymarket box. Link: Haymarket column + Fenwick's body.) Third question, with the tip form in hand: who told Vale where to be? (Hobb, on paper from Calder House. Link: Hobb's tip + place cards.) Right answers open the records room's back stair in Night 6, which skips the first patrol.
- Unanswered 2 and 3. The first is the child's marks, begun with Lydia's drawing of the cap in Night 3 and carried here by the handprint. The second is the word UP. They come from different nights and different places. Pinned together, Vale writes "The same hand?" and nothing more. This is also the second glimpse.

### Night 6 case file: Hobb's house

The question: who kept it quiet, and whose name is on the verdict? The player proves Hobb's guilt from his own handwriting, then finds what it cost him in the back bedroom.

| Find | Where | What it tells Vale | Tier |
| --- | --- | --- | --- |
| Closing report | Station notice board | Closes the case on Harcourt, "found drowned in the pond on Barnes Common", dated the morning before the pond was dragged. The text is in Hobb's looped hand, the same as the Night 1 sheet. | Key |
| Inquest file | Records room | "Verdict: misadventure. Present: A. Vale, J.P." Evidence 3. Clipped inside the cover is a receipt: "10 gns. rec'd of A.H. A.V." Once this is in the notebook, the denied cane link from Night 3 writes its true line. | Key |
| Envelopes | Hobb's drawer | Twenty-four, "For O.H., quarterly", each stamped with the leaping figure from Nell's wrapper. Beside each, Hobb's pencil sums for Ruth's doctor, matching to the shilling. | Key |
| The surgeon's line | Inquest file, same page | The name is scratched out. A pencil laid flat across the page lifts the dent beneath it: "J. Pell." | Careful |
| Hobb's yard | By the coal hole | The gapped left heel in the mud again, and a Sweetapple tin by the flue stack. The hired men lit the fire, not Hobb. | Careful |
| Ruth's headboard | Back bedroom | A chalk boy with one arm raised. "The sooty boy sits with me when Papa is out. He coughs too." The rumour has reached every child in London, and Ruth has a fever. | Hidden |

- Hobb, by topic. Why did you write "Hoax" at eight in the morning? Shown the Night 1 desk book, Hobb stops lying. Without it he denies the sheet and gives less. Who is Crake? "Calder's steward. He sends the envelopes and he lights the fires." Shown the tip on the linen list: "Crake gave me that."
- Red herring. Hobb as Harcourt's killer. His boots are dry, the heel in the yard is not his, and hauling a man up a gibbet takes three.
- Deduction page. Who closed the case early? (Hobb, on the Society's word. Link: closing report + the Night 1 sheet.) Whose name is on the verdict? (Aldous Vale's. Link: inquest file + parish register.) Third question, with the yard searched: who lit the flue? (Crake's men, by the heel and the tin. Link: Hobb's yard + the gorse.) Right answers unlock the foundry's back door in Night 7.
- The cost of looking. The smoke gives Vale about a minute to reach Ruth. The chalk boy is the only find in that room, and every second spent on it is a second on the stairs. Mercy is decided there.

### Night 7 case file: Turnmill Lane

The question: where is the boy, and can Pell be trusted? A forged note would send Vale into a trap, so the player's first job is to check it.

| Find | Where | What it tells Vale | Tier |
| --- | --- | --- | --- |
| Pell's note | Brought by Wick | "Turnmill Lane foundry, midnight. I know where the boy lies." Laid beside the ledger and the blotter, it has the same crossed 7 and the same dropped g. It is Pell's, not a trap. | Key |
| Floor plan | From Pell | Cutler's Court, with a cross by the library hearth, seventeen courses of brick up. The key to the sealed house comes with it. | Key |
| The cart | Foundry yard | Sweetapple barrels, forty gallons, and chalk on the tailboard: "C. Court 12." The Society will burn the hearth at midnight. | Key |
| Pell's confession | The casting floor | By topic. What did you write? (The 1832 surgeon's note.) What was in the coffin? ("Sawdust and stones, ten shillings to the sexton.") Shown the pencil rub of his name: "You found it. I hoped no one would." | Key |
| The shelf of boots | Casting hall | A finished pair tagged G.D. 4, never collected. The morning Sentinel reports a gentleman pulled from the river at Blackfriars. Dacre was silenced the same week Fenwick burned. | Careful |
| Abel's lamps | The case map | The nine pinned lamps run in a line from Saffron Hill through Turnmill Lane to Cutler's Court. A player who pinned them already knows the street before Pell names the room. | Hidden |
| Nell's window | Saffron Hill, at dawn | If Vale kept the knee-pad from Night 4, Nell names the knots she tied it with and asks to hold it. If he kept the comb, she says nothing and watches him. | Hidden |

- Red herring. The trap. The Society could have forged the note to draw Vale to the foundry. The hand comparison settles it, and a player who skips the check goes in uneasy.
- Deduction page. Is the note Pell's? (Yes, the hand matches. Link: Pell's note + Pell's ledger.) Where is the boy, and when will they burn it? (Behind the hearth in Cutler's Court, at midnight, by the cart. Link: floor plan + cart.) Third question, with the shelf of boots in hand: who is left to burn it? (The Marquess, Mowbray and Sallow. Link: shelf of boots + place cards.) Right answers open a shorter roof route home, with a plank bridge that holds.
- Pell's end. The player sees only his silhouette against blue light. Everything he said is in the notebook before he walks out, so the confession outlives him.

### Night 8 case file: Cutler's Court

The question: what is the fire for, and what does the dead boy need? Every proof is already in Vale's coat. This is the night the player uses it.

| Find | Where | What it tells Vale | Tier |
| --- | --- | --- | --- |
| Wager boards | Hall | Slate boards for every wager since 1829. The 1832 board reads "Sweep's boy, flue or fall: 10 gns." The newest reads "Three shapes, ghost, bear, devil: 500 gns. Won: R.H." The whole thing began as a bet, and Harcourt won it. | Key |
| The stair | Main stair | A hired man's boot with the gapped left heel, the first time the player sees the heel on a whole man. Hobb described a man who drags his left heel, and it is Crake. He runs. | Careful |
| The offer | The Marquess's desk, hearth room | A superintendent's commission, signed and undated; a retainer for a Harley Street physician for Lydia; the deed to a house in Highbury. All are dated before Night 5, so the Marquess priced Vale in the first week. | Careful |
| The hearth | Library, the torn-open flue | Small fingermarks scored in the soot as far up as the brick, and then nothing. A boy climbed as far as he could. | Careful |
| The sack | In the Marquess's hands | Red cross-stitch J.T., in the same hand as the cap's band. A player who compared them in Night 3 knows it is the boy's. Anyone else takes the Marquess's word. | Hidden |

- The hearth room, by topic. What was the 1832 wager? "A game, Inspector. Boys were cheaper then." Who killed Fenwick, Dacre and Harcourt? "Not I. Look at me, Edmund. Do I look like a man who climbs?" What is behind me? He tells Vale not to turn round. Shown the ledger, the Wager Book leaf and the inquest file in turn, he answers each: "Pell was always sentimental." "A schoolboy's hand." "Your father's receipt, Inspector. It says ten guineas." Holding all three sets Truth.
- Answering "Not I". The heel, the tin and the tackle show whose hands did it. A player who pinned those links can say so aloud, and the Marquess still invites him to make the arrest. A player who pinned nothing still holds the three papers.
- Deduction page. What began it? (A wager: the boards show 1832 and the three shapes. Link: wager board + the Peckham letter.) Who did the killing? (Crake's men, on the Marquess's order. Link: heel on the stair + Hobb's description. The tin and tackle links from Nights 5 and 6 are not needed to open it, but they change what Vale says to the Marquess.) Third question, with the cap in hand: is the sack the boy's? (By the stitching, yes. Link: sack + cap.) A last line, asked of nobody: what does the Marquess keep looking at? The page writes "Unanswered" and stops. This is the last page, and it hands over to the endings.
- Unanswered 4. The room is colder than the fire allows and the camera never leaves the Marquess. Nothing here is found and nothing is explained.

### The link board

Every true pair, 39 in all. Each pin joins two things Vale holds: a find from tonight, a carried item, a copied notebook page or a witness statement. Vale writes one dry sentence per true link, and any other pair writes "Nothing". Each deduction question names the one link that opens it. A question whose link was never pinned stays shut, the night still ends, and its shortcut simply does not unlock. For the build: every link has a pair, a line, a night, an opens field and a state (true, or denied until a later find restores it).

| Pin together | Vale writes | Night | Opens |
| --- | --- | --- | --- |
| Claw gouges + Linley's measure on Maud's arm | "Four blades an inch and a half apart, and the top mark is at six foot one." | 1 | How tall was he |
| White oilcloth strip + the two sets of prints | "Coach-hood cloth and a gentleman's heeled boot." | 1 | What does his cloak say |
| Wet print + Mrs. Dobbs on the sweep's cart | "Gosling's boy was gone by noon, and this soot is wet." | 1 | Whose is the small print (third question) |
| Hobb's sheet + the desk book | "He wrote Hoax at eight o'clock, four hours before she spoke." | 1 | Notebook only, pays in Night 6 |
| Peckham letter + Hobb's sheet | "The Commissioners had the bet in January, and Hobb wrote Hoax anyway." | 1 | Notebook only, pays in Night 8 |
| Steel coil + Pell's ledger | "J.P. is Josiah Pell, and he made six sets for one house." | 2 | Who made it |
| Pell's ledger + the black paint flake | "A.H. of Calder House, and a coach with its arms painted out." | 2 | Who ordered it |
| Oilcloth + the paint flake | "A coach hood and a coach panel: someone with a carriage, and a cloak cut from it." | 2 | Notebook only |
| Boot molds + the heel print | "Six pairs for six gentlemen, and a heel on the cellar floor that fits none of them." | 2 | Is it six men or more (third question) |
| Climbing cap + Nell on "What was he like?" | "J.T. in the cap, and John, twelve, who climbed." | 3 | Who is Tolley |
| Wick's high road + the far stack | "A road over the roofs, and a rope groove where it ends." | 3 | Was the shape a boy on a rope |
| Register + the sexton | "Sealed by order, and nothing in it: a box with no boy." | 3 | Why was the coffin sealed (third question) |
| Climbing cap + the wet print | "A boy's foot in wet soot, six years after the boy." | 3 | Notebook only |
| Climbing cap + Lydia's drawings | "Lydia has never seen this cap, and half the sweep boys in London wear one like it." | 3 | Hidden: Josie's hub line. The patch is on the left in both. Part of Unanswered 2 |
| Hound's-head cane + Nell's description | "Half the magistrates in London carry a hound's head." Vale strikes it out. | 3 | Hidden. Denied until Night 6, when finding the inquest file restores the struck line |
| Boot molds + the place cards | "Six initials, six names, one table." | 4 | Who are the six |
| Paint flake + the repainted coach | "The scrape fits, and the arms under the paint are a marquess's." | 4 | Whose coach |
| White oilcloth strip + the coach | "The strip fits the torn edge of the hood. His cloak was cut from this coach." | 4 | Notebook only |
| Maud's empty house + the tally leaf | "The Peppers' coachman sold an empty house for five shillings." | 4 | How did two men work Bow and Peckham (third question) |
| Ledger + the Sweetapple bill | "Pell sold the boots and Sweetapple sells the fire, and one house pays for both." | 4 | Notebook only |
| Harcourt's boots + the boot molds | "R.H. 3 in the cuff, and R.H. on the third mold." | 5 | Whose boots are these |
| Haymarket column + Fenwick's body | "Harcourt had eleven witnesses at the Haymarket and could not have burned Fenwick." | 5 | Did he kill Fenwick |
| Hobb's tip + the place cards | "Hobb's paper came out of the house he was meant to be watching." | 5 | Who told Vale where to be (third question) |
| Gibbet arm + the coach | "A new block on the gibbet, and a bare hook in the coach yard." | 5 | Notebook only. Becomes "your tackle" in Night 8 |
| Heel print at Pell's + the gorse | "One left heel at Pell's, and the same one on the common." | 5 | Notebook only. Becomes "Crake's heel" in Night 8 |
| Fenwick's handprint + the word UP | "The same hand?" | 5 | Notebook only, Unanswered 2 and 3 |
| Closing report + the Night 1 sheet | "The same looped H wrote the Commissioners' report." | 6 | Who closed the case early |
| Inquest file + the parish register | "My father's name is on the verdict that shut the lid." | 6 | Whose name is on the verdict |
| Hobb's yard + the gorse | "The same heel and the same Sweetapple tin, in Hobb's yard and on the common." | 6 | Who lit the flue (third question). Becomes "Crake's tin" in Night 8 |
| Nell's wrapper + Hobb's envelopes | "The same leaping man is pressed in Nell's wax and on Hobb's envelopes." | 6 | Notebook only, pays in Night 8 |
| Hound's-head cane + Nell's description, after the inquest file | "A. Vale, J.P.: a hound's head with the left ear nicked, and it stands in my hall." | 6 | Hidden. Restores the Night 3 struck line |
| Pell's note + Pell's ledger | "The same crossed seven and the same dropped g, so it is not a trap." | 7 | Is the note Pell's |
| Floor plan + the cart | "A cross by the library hearth, and C. Court 12 on the tailboard: they burn it at midnight." | 7 | Where is the boy, and when |
| Shelf of boots + the place cards | "Fenwick, Harcourt, and now Dacre. That leaves the Marquess, Mowbray and Sallow." | 7 | Who is left to burn it (third question) |
| Pencil rub + Pell's confession | "J. Pell wrote the surgeon's line, and then he scratched himself out." | 7 | A deeper Pell topic |
| Abel's nine lamps + the case map | "Nine lamps in a line, and the line ends at a locked house." | 7 | Hidden: the street before Pell names it |
| Wager board + the Peckham letter | "The man from Peckham was right: it was a bet, and Harcourt won it." | 8 | What began it |
| Heel on the stair + Hobb's description | "Crake. Every fire had his left foot." | 8 | Who did the killing |
| Sack + the cap | "The same red cross-stitch, in Nell's crooked hand. It is him." | 8 | Is the sack the boy's (third question) |

## Gameplay systems

There is no combat and no roaming monster. The game is an investigation: Vale reads scenes, questions witnesses, argues theories at the hub, and survives a few scripted scares and guards. Eight systems carry every night.

- **Movement:** walk, a short sprint that drains stamina (shown only as heavier breathing), crouch and a lean key for corners. Doors open slowly and creak; slamming one makes noise.
- **Lantern:** one flask of oil lasts about eight minutes of burning. The light shrinks as oil drops. Snuffing it hides Vale but makes the notebook unreadable. A blue flicker means a spirit flame is near, and it is not always the Society's.
- **The spring sound:** rare and always scripted, never a proximity meter. The hoaxers' boots sound sharp and metallic (clack-twang). One other sound is soft and wet, and it is heard only in Night 1, at the Night 3 and Night 5 glimpses, in the Night 8 hearth room and in the final cut to black. The player is never told what it is, but a careful player learns to tell the two sounds apart.
- **Hiding:** barrels, wardrobes, crates, curtains, coal chutes and under carts. Hold a key to hold your breath. The longer a guard lingers, the louder the heartbeat. Hiding is used only in scripted set pieces (Nights 1, 2, 4, 6 and 7).
- **Notebook:** clues sketch themselves in as Vale finds them. Each night ends with a one-page deduction of two or three questions drawn from the clues. Right answers unlock a shortcut or safe route next night. Wrong answers never block progress, and a question whose link was never pinned stays shut and costs only its shortcut. Each night has a case file of finds in three tiers (key, careful, hidden). Vale pins two finds together to make a link: a true link writes a notebook line, a false one writes "Nothing", and neither costs anything. Inspecting is hands-on: turn an object, hold the lantern low, tilt a page to the light, lay the pocket rule on a mark, rub a pencil across a page, hold a page to a mirror, or listen for the one clock that does not tick. See Night-by-night case files. A Rumours page lists what the town says about Jack, and Vale marks each one true, false or partly true as the evidence comes in. Two rumours are never marked. A Theories page holds Hoax, Beast and Something worse, and a witness board sorts every statement.
- **Interviews:** every witness has a topic menu (what did you see, what did you hear, where were you standing, who else was there, show an item). Each topic can be asked once, and what a witness says changes with what Vale is carrying. Statements go onto a witness board that sorts them into *a man in a costume*, *something else* and *panic and rumour*.
- **Jump scares:** scripted scares caused by people, animals and props, never by Jack. Each has a tell, a one-second beat and a payoff, and each ends with one notebook line that turns the fright into a clue. See the Investigation section.

Small tools: a coin to throw and pull a guard away, matches, and a lantern snuffer. Autosave happens at each door and hiding spot. Getting caught is a cut to black and a sound, then a restart at the last checkpoint, with no game-over screen.

Each night runs 25 to 35 minutes: about 15 for the Key and Careful finds, 8 for witnesses and 5 for the hub and the deduction page, with the Hidden finds on top. That is roughly four hours in total.

## Key dialogue

Nothing in this game is spoken. Like Fears to Fathom, the player does all the reading: characters talk in on-screen text boxes that advance one line at a time, and the rest of the story lives in notes, letters, clippings and Vale's notebook. Claude Code should use the lines below as written and write every other line in the same voice. Each text box holds one to three short sentences or fragments, because the player is reading while holding a lantern. A longer speech is split across several boxes at its sentence breaks, one key press between them.

**Voice rules**

- **How it reads.** The speaker's name sits in small caps above one text box at a time, and the player presses a key to advance. Every talk can be re-read from the notebook.
- **Every talk is a clue.** Each conversation teaches the player one thing about the case, and Vale writes it in the notebook straight afterwards. A line that adds no clue, no rumour and no dread gets cut.
- **Period and plain.** Say "constable", "peeler" (the street word for police), "the station", "the Commissioners", "Mansion House". No modern idiom. Swear lightly: "damn", "Lord", "God help us".
- **Subtext first.** People talk around the worst fact and say it flat when they finally do. Nobody ever says "this is scary".
- **Class shows in sentence length.** Gentlemen speak in long, courteous sentences that never contain the word "hunt". The poor and the young speak in short ones that do.
- **Jokes die.** Friends joke at the worst moment, and the joke is cut off when the spring sound starts. A line that stops mid-word is a scare cue.
- **Silence is a line.** Lydia says nothing until the Rest ending, when one word appears on screen. Whatever is on the roofs never speaks at all.
- **Notebook lines** are Vale's private thoughts: one to three clipped fragments, dry, never a joke, cut down to the clue. "He apologised to the carriage." is the model.

**The thing on the roofs: its sounds and its one word**

- It never talks and is never voiced. Its sounds are a small dry cough, soot trickling inside a flue and three knocks from inside a wall. The sweep's cry appears only as a caption, such as \[a small cry, deep in the chimney\].
- It has one word in the whole game, and it is never spoken. It appears as soot smeared on a surface, in black letters with a blue edge. In Night 5, UP is smeared across the gibbet post as Harcourt is taken. That is the word a master shouted at a boy at the foot of a flue. Any other soot in the game is only soot.

### The case Vale is solving

**The town's problem.** Since last autumn a leaping, flame-breathing figure has been frightening women on lonely roads and at garden gates, from the commons south of the river to Old Ford and Limehouse. The papers call it Spring-heeled Jack, the Lord Mayor wants a name before Lady Day, and everyone in London believes something different. Vale has three questions to answer: who is wearing the costume, why, and what else is on the roofs?

**The case board.** The notebook fills this in night by night, and each night ends with a deduction page of two or three questions drawn from the row.

| Night | The town's question | What the player reads or is told | What Vale writes down |
| --- | --- | --- | --- |
| 1 | Who attacked Maud? | Maud's account, the oilcloth strip and steel coil at the gate, Hobb's station sheet | A costumed man used the word "policeman" to open a door. Something else landed on the roof. |
| 2 | Who made the costume? | Pell's ledger and Pell's warning | Six sets were billed to Calder House for "the Society of the Leap". Someone called Tolley is wearing them now. |
| 3 | Who is Tolley? | The parish register, Lowe, Nell and Wick, Lydia's drawing | A twelve-year-old climbing boy died in 1832 after gentlemen chased him. The figure on the roof moved like a boy: a boy on a rope, or a hoaxer who knows the story. |
| 4 | Who is the Society? | The Wager Book, the tally leaves, the Marquess overheard | Rich men hunted a child for a bet. Now they are dying, and they mean to give the Commissioners Harcourt. |
| 5 | Is Harcourt the Jack? | Fenwick's letter, Harcourt's confession, the soot letters on the gibbet | Harcourt is the costume, and a frightened one. He is not the whole of it: someone wrote UP on the post. Hobb knew where the stick had been. |
| 6 | Who kept it quiet? | The inquest file, Hobb's envelopes, Hobb's confession | Hobb took the Society's money. My father signed the verdict. |
| 7 | Where is the boy? | Pell's confession and floor plan | Behind the hearth in Cutler's Court, and the Society will burn it at midnight. |
| 8 | What does the dead boy need? | The hearth room | Vale chooses. |

**What the town says.** These appear as small grey lines when Vale stands near a crowd. The notebook's Rumours page marks each one true, false or partly true as the evidence comes in.

- A washerwoman in Old Ford: "It's the Devil, sir. It breathes blue fire." *Partly true. A man with a spirit mouthpiece breathes blue fire, but he is not the Devil.*
- A cab driver in Bow: "It's a gentleman's lark. It was in the paper." *True, and the Wager Book proves it.*
- A drinker in the Morgan's Arms: "They've got him. Millbank." *False. Millbank walks free.*
- A Sentinel headline: "Man in armour alarms maid." *Partly true. The helmet and claws are real metal.*
- A child on Saffron Hill: "It's Jack Tolley come back for the gents. Don't say his name after dark." *The notebook never marks this one, to the end.*
- Abel at the hub: "The lamps lean when it's near." *The notebook never marks this one either.*

**What the player reads.** Each of these is a prop the player opens and reads, and each is a short text of three sentences at most.

| Found | What it says | What it proves |
| --- | --- | --- |
| Pinned on Hobb's desk, Night 1 | "A resident of Peckham writes that men of rank have wagered a companion would not dare frighten the villages round London in three shapes: a ghost, a bear and a devil." | The whole thing began as a bet, and the Commissioners have known since January. |
| Station sheet, Night 1 | "PEPPER, M., housemaid, 17. Assailant cloaked, gave himself out as police. Action: none. Hoax. O.H." | Hobb closes cases before anyone investigates them. |
| Sentinel clipping on Quill's desk | "The Old Ford Outrage. A person calling himself a police officer begged a young woman to bring a light, and by its glare she saw a helmet, white oilskin, claws of iron and a breath of blue flame." | What the public knows, and the costume's look. |
| Pell's ledger, Night 2 | "Six sets, No. 4 steel. Six spirit mouthpieces. To A.H., Calder House, for the Society of the Leap. Payment on delivery, no questions." | Evidence 1: who ordered the costume. |
| Parish register, Night 3 | "March 1832. Tolley, John, climbing boy, aged twelve. Misadventure. Coffin sealed by order." | A boy died, and someone ordered the coffin shut. |
| Unsent letter in Fenwick's waistcoat, found by Linley, between Nights 4 and 5 | "Ambrose, the chimney in my dressing room has been warm for three nights and no one has lit it. I hear a child cough. I am sending Lady Fenwick to Bath." | Fenwick was frightened of something in his own chimney before he died, and the notebook reads it as a guilty man's ear. |
| Wager Book page, Night 4 | "Ten guineas to the gentleman who runs the sweep's boy to ground, flue or fall." Six sets of initials, and the witness line torn away. | Evidence 2: the Society hunted a child for a bet. |
| Inquest file, Night 6 | "Held at the Barley Mow, Saffron Hill. No relatives attending. Verdict: misadventure. Present: A. Vale, J.P." | Evidence 3: Vale's father signed it off. |
| Envelopes in Hobb's drawer, Night 6 | "For O.H., quarterly", stamped with a small leaping figure. | Six years of Society money. |
| Floor plan from Pell, Night 7 | A hand-drawn plan of Cutler's Court with a cross by the hearth. | Where the boy lies. |

### Witness interviews

Every interview is a topic menu: *What did you see? What did you hear? Where were you standing? Who else was there?* The player picks the order, and each topic can be asked once. A witness who recognises an item gives more when shown it: Dr. Linley with Maud's torn sleeve, Tom Bright with a flake of the painted panel, Wick with a handful of soot. Nothing here is voiced. Every line is a text box, read one line at a time.

**Night 1: Mrs. Dobbs, washerwoman** *(Old Ford yard)*

- *(What did you see?)* **MRS. DOBBS:** "A Devil, Inspector. Twelve foot if he was an inch. Eyes like two red coals."
- *(Where were you standing?)* **MRS. DOBBS:** "Behind my washing. Four sheets and a shift on the line, and the lamp lit behind them." **VALE:** "So you saw him through the linen." **MRS. DOBBS:** "I saw him between the linen. That's different."
- *(What did you hear?)* **MRS. DOBBS:** "Nothing. That's what I keep telling them. No boots on the cobbles, no gate. He was in the yard, and then he was on the wall, and I never heard him do either."
- **NOTEBOOK:** Twelve foot, behind four sheets and a lamp. File under panic, with one true thing: no footsteps.

**Night 1: Dr. Linley on Maud's wounds** *(the hub, after midnight)*

- **LINLEY:** "Look at the spacing, Edmund. A cat's claws are never evenly spaced. These are an inch and a half apart, all four, and every one has the same clean edge." **VALE:** "A knife?" **LINLEY:** "Four knives, set by hand into something she was never meant to see. Beasts do not hone."
- **LINLEY:** "That is what the wounds say. They cannot tell me how he reached her without a sound."
- **NOTEBOOK:** Four blades, set by hand. A man's work. Linley cannot say how he arrived.

**Night 2: Tom Bright, cab driver, and the coronet** *(the Bow Lane cab rank)*

- **BRIGHT:** "Black coach, Inspector, took Bow Lane at a gallop. Arms painted out on the door with a lick of black. But the roof lamp had a coronet cast in the brass, and they never thought of the brass."
- **VALE:** "What kind of coronet?" **BRIGHT:** "Four strawberry leaves with a pearl between each. That's a marquess. I know my coronets, sir. I've waited at enough doors."
- *(Who else was there?)* **BRIGHT:** "I've said what I saw. I'll not say whose. A cabman has a licence to lose."
- **NOTEBOOK:** A marquess's coach, and a driver too frightened to name him. That is not a beast.

**Night 3: Wick and the Saffron Hill children** *(a back court, a lit brazier)*

- **WICK:** "A penny for it, Inspector." **VALE:** "For what?" **WICK:** "For what I say. Everyone pays for what I say. I'd better tell you now so you know what it's worth."
- **WICK:** "There's two kinds. One laughs and goes for the girls. The other makes no sound and only ever goes for the gents." **VALE:** "How do you know it makes no sound?" **WICK:** "Because the girls tell it loud, and the gents' footmen never tell at all."
- **SMALL GIRL:** "Tell him about the cold." **WICK:** "Cold comes first. Before it comes, the cold comes. My fingers go."
- **NOTEBOOK:** Two kinds of attacker, and the children have sorted them better than the *Sentinel*. The hoaxers frighten maids. The other thing only ever goes for gentlemen.

**After Night 3: the hub debate** *(the Gilded Lantern. The three theory slips lie on the table. Each friend picks one up.)*

- **QUILL:** "A prank, Edmund. Hammersmith was a shoemaker in a sheet. Miss Alsop's fiend was a young man from Peckham with a wager and a lantern. Give London a ghost and it will faint on cue, and some clever fellow will oblige it."
- **LINLEY:** "A man. I have measured the wounds. I will put my name to a man with steel on his fingers."
- **JOSIE:** "A man with a tinderbox, a bucket of spirits and a good tailor. I once made a Devil for a Christmas pantomime out of a tin shade and a lamp. Blue flame is only spirit and salt, love. Every theatre has it."
- **PRUITT:** "Gangs, sir. More than one. You can't be in Bow and Peckham in the same hour, not on foot."
- **ABEL:** "I don't say what it is. I say the lamps lean."
- **VALE:** "They're all right." **JOSIE:** "That's not an answer, Edmund." **VALE:** "It's the only one I've got."
- **NOTEBOOK:** Three theories, and none of them explains the wet landing. A man in steel boots lands with a clack. This landed like a sack.

*Rule for the scene: the player moves the three theory slips on the board before leaving the table, but the hub never tells them which is right.*

### Act I dialogue

**Night 1: the gate at Old Ford** *(the first conversation, and it teaches the notebook)*

- **HOBB:** "Another maid, another gate. Mansion House wants a name by Lady Day and the Sentinel wants it by breakfast."
- **VALE:** "And Millbank?"
- **HOBB:** "In a cell at Lambeth Street, telling anyone who'll listen he's the Devil. Case shut by Saturday, Edmund."
- **VALE:** "Then why am I standing in a wet garden?"
- **HOBB:** "Because you're the only inspector in London who doesn't believe a confession."

**Night 1: Maud in the kitchen** *(her lamp is lit at noon)*

- **VALE:** "Tell me what he said, Miss Pepper. His words, not yours."
- **MAUD:** "'I'm a policeman. Bring a light, we've caught Jack in the lane.' Like he was hailing a cab."
- **VALE:** "And you brought it."
- **MAUD:** "I saw it was a cloak, sir. I did see. But he said policeman, and you're meant to open for that."
- **VALE:** "It was not your fault."
- **MAUD:** "Whose, then? You lot told us to trust the coat."
- **NOTEBOOK:** She opened the door for the word, not the man. Remember who gave her the word.
- **MAUD:** "He laughed like a gentleman. Then something else was on the roof, and he stopped laughing."
- **VALE:** "What did the second one sound like?"
- **MAUD:** "The first came down like a dropped tray. The other came down like wet washing."

**Night 1: after the rain barrel** *(Vale climbs out shaking; Hobb has not moved from the gate)*

- **HOBB:** "Wire and tin, Edmund. Some tailor in Houndsditch is getting rich."
- **VALE:** "Wire and tin don't land like wet cloth."
- **HOBB:** "Then it's a very good tailor."
- **NOTEBOOK:** Hobb did not ask what I saw.

**Night 2: the hired men** *(overheard from inside the crate while spirit is poured)*

- **FIRST MAN:** "Spirit on the floor, Jem. Not on the clocks, he said. The clocks'll tell the whole street."
- **JEM:** "What'll tell the whole street when this lot's alight?"
- **FIRST MAN:** "Nobody. That's the beauty of it. Mind the crate."

**Night 2: the cellar of Pell & Son** *(Pell talks low and fast from behind the casks; the shop clocks tick over every line)*

- **PELL:** "Put out the light. For pity's sake. It comes to a light."
- **VALE:** "Dr. Pell. Inspector Vale, of the Metropolitan Police."
- **PELL:** "Police. Yes. Everyone is police tonight."
- **VALE:** "You made the springs."
- **PELL:** "A gentleman's toy, I was told. A forfeit. Sheffield steel, wound to the hundredth of an inch. I was proud of them."
- **VALE:** "Whose toy?"
- **PELL:** "It isn't us anymore. Someone is wearing the boots, Inspector, and no one is in them."
- **VALE:** "Who?"
- **PELL:** "Tolley." *(He is up the coal chute before Vale can ask again.)*

**Night 3: Nell Tolley's laundry** *(she does not stop ironing)*

- **VALE:** "Mrs. Tolley, I'm told your son..."
- **NELL:** "Jack. His name's Jack. Everyone's in a rush to say that name these days, and not one of them means him."
- **VALE:** "I'm sorry."
- **NELL:** "Don't be sorry in my kitchen. Be useful. Wick, tell the gentleman what the gentlemen did."
- **WICK:** "They had him on the leads, sir. The roofs. For sport. He were twelve and he knew every flue on the Hill, and they run him till he went down one."
- **NELL:** "A magistrate with a silver dog's head on his stick took their money and wrote 'misadventure'. I never learned his name. I learned his stick."
- **NELL:** "Six winters I've lit that candle. It never leaned. Lately it leans toward the chimney, as if something were drawing on it. I'm not afraid. Is that wicked?"

**Night 3: Lydia's room** *(Lydia answers only in charcoal and humming)*

- **VALE:** "You drew a chimney."
- *(Lydia hums a street cry she has never heard.)*
- **VALE:** "Where did you learn that? You were never on Saffron Hill."
- *(She looks at the window, then draws a small figure on the stack with one arm raised, as if in greeting.)*
- **NOTEBOOK:** She is not afraid of it. I have never envied my sister before.

**Night 3: the attic** *(the Act I turn, and nobody speaks)*

- *(A small cloaked figure crouches on the next stack, edged in blue. A dry cough carries across the street. Then a caption, with no voice:)* \[a small cry, deep in the chimney\]
- **NOTEBOOK:** A boy on a rope. It must be a boy on a rope.
- **HOBB:** *(next morning)* "Leap Night at Calder House, Edmund. The Marquess's masquerade. I can get you a card."
- **VALE:** "Why would you?"
- **HOBB:** "Because you won't sleep until you've looked a lord in the eye. I'd rather you did it behind a mask."

### Act II dialogue

**Night 4: Leap Night** *(crowd murmurs, heard from behind a mask)*

- "A ghost, a bear and a devil. The man from Peckham had us to the life."
- "Calder's boots are Pell's best work. Pity about Pell."
- "A wager is a gentleman's only honest labour."
- "Don't stare at the bear, my dear. He's a bishop."

**Night 4: the Marquess upstairs** *(overheard from behind a curtain, a shuttered lantern at his elbow)*

- **MARQUESS:** "Fenwick was found in his own chimney, gentlemen. In it. I will hear it spoken of as an accident, or I will hear it not at all."
- **SIR GILES:** "Ambrose. It is picking us off."
- **MARQUESS:** "It is a mob, an idea, a fashion. The papers want a Jack. We offered them Millbank, a loud fool in white overalls who could not light a pipe with his breath. They will want another."
- **MARQUESS:** "If the Commissioners want a Jack now that Millbank has failed them, we give them Harcourt."
- **SIR GILES:** "Harcourt is one of us."
- **MARQUESS:** "Harcourt is a boy who talks in his sleep and takes laudanum. Do you know what a gentleman is, Giles? A man who always has someone to give."
- **NOTEBOOK:** The Wager Book: "ten guineas to run the sweep's boy to ground, flue or fall." Six signatures. Gentlemen keep accounts.

**Night 4: caught in the corridor** *(the footman is very polite)*

- **FOOTMAN:** "Beg pardon, sir. Which of the gentlemen are you?"
- **VALE:** "The bear."
- **FOOTMAN:** "There are four bears, sir. His lordship asked for one."

**Night 5: the common** *(Hobb leaves Vale at the gate)*

- **HOBB:** "Harcourt hunts the common tonight. The gate by the pond. I'll fetch the constables."
- **VALE:** "Fetch them now, Obadiah."
- **HOBB:** "I'll be quicker alone. You've your father's stick, I see."
- **VALE:** "It was in the stand."
- **HOBB:** "So it was." *(A beat too long.)*
- **NOTEBOOK:** He said "so it was" as if he knew where that stick had been.

**Night 5: Harcourt in the ditch** *(laudanum, giggling, terrified)*

- **HARCOURT:** "Inspector. Oh, it's the Inspector. Don't hit me. I only ever frightened them. Girls, mostly. Servants. It was a wager. A lark."
- **VALE:** "My sister was a lark."
- **HARCOURT:** "Your... the seamstress? On the common? Lord. I said sorry. I said it in the carriage, after, to all of them. I said it quite loud."
- **NOTEBOOK:** He apologised to the carriage.
- **HARCOURT:** "Not me, Inspector. We never frightened anyone half as much as he does."
- **VALE:** "Who?"
- **HARCOURT:** "The sweep. He's real. Listen. That isn't Pell's steel. It's wet."
- *(A slow, soft twang. The lantern flame turns blue and gutters. At the very edge of the light a shape sits on the gibbet post, and soot letters smear across it:)* **UP**

**Night 5: the far gate** *(Pruitt, white-faced, rattle forgotten in his hand)*

- **PRUITT:** "Sir. Sir, I saw it. It came off the gibbet like washing off a line. It took him up a tree and there wasn't a tree."
- **VALE:** "Constable, you will say nothing until I have spoken to you."
- **PRUITT:** "Sir, I'll swear it in the box."
- **VALE:** "Don't. A man who swears to this in a box is sent to Bedlam. Wait until we can swear to why."

**Night 6: the records room** *(Pruitt keeps the door)*

- **PRUITT:** "They're coming for your desk, sir. The Commissioners' office sent a clerk with a list."
- **VALE:** "Let them. There is nothing in it but string."
- *(Vale opens the 1832 file.)*
- **NOTEBOOK:** Aldous Vale, J.P. My father's hand. He made his A like a gate. He signed twice, at the top and at the foot, as if one signature might not hold.

**Night 6: Hobb's kitchen** *(Ruth coughs upstairs; a pot boils over and nobody moves)*

- **HOBB:** "I wondered who'd come. I hoped it would be Pruitt."
- **VALE:** "You left me on the common."
- **HOBB:** "I sent you after Harcourt. I swear on the girl upstairs I did not know what else was out there. I thought it was a night's run, a body in a pond, and the case shut."
- **VALE:** "How long, Obadiah?"
- **HOBB:** "Six years of envelopes. Some months it was Ruth's physician. Some months it was Ruth's roof. Slowly dying is expensive, Edmund. Nobody tells you that."
- **VALE:** "You buried reports."
- **HOBB:** "One name, once. A scullery girl on Peckham Rye. She'd have been a number anyway."
- **VALE:** "What was her name?"
- **HOBB:** "...I can't. That's the worst of it. I don't remember."
- *(The hearth gutters blue, and a smell of spirit comes down the flue. Upstairs, Ruth stops coughing.)*
- **HOBB:** "Edmund. The fire's gone blue."
- **VALE:** "Where is she?"
- **HOBB:** "Back bedroom. The grate's cold. It's been cold a week. We couldn't afford coal."

**Night 6: Hobb's end** *(purse in his hand, the chimney breast glowing)*

- **HOBB:** *(to the street door)* "I took his money. Not for me. It doesn't matter why. She's upstairs and she's a child. Let her be, and take me."
- **HOBB:** *(to Vale, not turning)* "Out the back. They'll be watching the front. Tell her I've gone to fetch the doctor."
- **VALE:** "Obadiah..."
- **HOBB:** "She'll like that. It's what I always say."

### Act III dialogue

**Night 7: Pell in the foundry** *(he sits on a cold furnace; Vale keeps the lantern low)*

- **PELL:** "You came. I would have wagered against it. That is my disease, Inspector. I put a price on everything."
- **VALE:** "Tell me about the boy."
- **PELL:** "He was twelve. We gave him a shilling to show a gentleman a chimney. The Marquess said: a forfeit. Ten guineas to the man who runs him to ground. We ran him over the leads for an hour. He knew every flue on the Hill. He chose Cutler's Court because the stack had a window, and from it he could see his mother's candle."
- **VALE:** "And the fire?"
- **PELL:** "Harcourt lit it. A lark. He thought the smoke would bring him down coughing. I stood at the foot of the flue with my surgeon's bag and I listened. I did not hear a child, Inspector. I heard a boy who knew he was being listened to, and had stopped crying so as not to give us the satisfaction."
- **PELL:** "When the coughing stopped, the Marquess said he had fainted. I put my arm up the flue to the elbow. I touched his heel. It was still warm."
- **VALE:** "My father."
- **PELL:** "Arrived in gloves, with the dog's head on his stick. He asked whose boy it was. No one answered, so it was written down as no one's. Then we bricked him in. The flue was his grave already, and we were tidy men."
- **PELL:** "Carry him out cold, Inspector. Cold, and under open sky, where his mother can see him. The fire is what holds him."

**Night 7: Pell's end** *(boots in the yard, and a dog; Pell stands and opens his hands)*

- **PELL:** "I'm here. I've been listening for those boots for six years. I am not hiding any more. I am only very tired."

**Night 7: the roofs** *(Wick leads; the yard dog is loud below)*

- **WICK:** "Don't look at the chimneys, sir. You look at one, it looks back."
- **WICK:** "Left foot on the slate, right hand on the lead. Jack taught me. He said a roof forgives you once."
- *(The plank cracks under Wick.)*
- **WICK:** "Go on, sir! Go on, I'll..."
- **VALE:** "I said I'd bring one boy home. I will not lose two."

**Night 7: Saffron Hill, before dawn** *(the candle is lit in the window)*

- **VALE:** "Mrs. Tolley. I am going to bring him home."
- **NELL:** "Don't promise me, Inspector. A man promised me once, with a silver stick. You carry the same dog."
- **VALE:** "It was my father's. He signed the paper."
- **NELL:** *(a long moment; she does not shut the door)* "Then you know what you owe."
- **VALE:** "Everything."
- **NELL:** "Bring me my boy, and we'll see what everything comes to."

**Night 8: the hearth room** *(the fire is blue at the edges and the room is far too cold; the camera stays on the Marquess)*

- **MARQUESS:** "Inspector. Edmund, if you will allow it. Your father and I shared a table for thirty years. He understood that justice is a matter of what can be afforded."
- **VALE:** "He was paid ten guineas."
- **MARQUESS:** "Twenty. He negotiated."
- **MARQUESS:** "A superintendent's rank. The best physician in Harley Street for your sister. A house in Highbury. You will need something to do with your hands, now the world has ended."
- **VALE:** "What is in the sack?"
- **MARQUESS:** "A boy's sack and a boy's soot. It will be ash in a quarter of an hour, and then there will be nothing left to hang a ghost on."
- **VALE:** "Fenwick in his chimney. Harcourt in the pond. Who did that, Ambrose?"
- **MARQUESS:** "Not I. Look at me, Edmund. Do I look like a man who climbs? Don't turn round. Whatever you do. Arrest me, if you like. It is so much better to arrest me."

**Night 8: the choice** *(one exchange for each ending)*

- **Rest:** *(Vale wraps his coat round his hands and drags the sack from the fire.)* **VALE:** "No, Ambrose." *(The flames lean toward him, and the sack in his arms is cold when it should be burning.)* **(He says it to the sack.)** *VALE:* "Cold. I have you."
- **The Mantle:** *(Vale takes Harcourt's boots from the wall.)* **MARQUESS:** "What are you doing with those?" **VALE:** "Ten guineas to run a gentleman to ground, flue or fall. I'll take the wager."
- **The Quiet Ledger:** **VALE:** "In writing. Lydia's physician and the house, in writing." **MARQUESS:** "Of course." *(Vale turns his back on the fire. Behind him nothing moves, and the silence is the loudest sound in the game.)* **NOTEBOOK:** I wrote it down. That is how it is done.

**The last lines of each ending**

- **Rest** *(the churchyard at dawn)*: **LOWE:** "Jack Tolley, aged twelve, of this parish. He was somebody's." **NELL:** *(lifting the small sack)* "He weighs nothing. He always did. We never could fatten him." **LYDIA:** "Home." *(Her first word. Control returns on the path to the lych-gate. When the player looks up, a small silhouette on the church roof raises a hand, and sits. Cut to black.)*
- **The Mantle** *(dawn over the roofs, newsboys below)*: **NEWSBOY:** "Spring Heeled Jack returns! Peer found in a chimney! Read all about it!" **NOTEBOOK:** The boots weigh nothing. That is how they get you to put them on. (Control returns on the ridge. On a far chimney stack, a small silhouette raises a hand. Cut to black.)
- **The Quiet Ledger** *(1851, a glass roof)*: **LYDIA:** *(humming the sweep's cry)* **VALE:** "Lydia. Please." *(She does not stop. Control returns in the nave. High on the iron girders a small silhouette raises a hand, and the nearest lamps lean. Cut to black.)* **NOTEBOOK:** Superintendent Vale. Paid in full.

### Hub dialogue at the Gilded Lantern

Three or four short exchanges are on offer each visit, and they change as the nights pass. The friends joke early and stop joking late.

**After Night 2** *(warm, and a little too loud)*

- **QUILL:** "The Sentinel has it that the Devil of Old Ford is a man in armour. Armour, Edmund! Where does a man in armour keep his coat?"
- **JOSIE:** "In the same place you keep my four shillings, Barnaby. Nowhere I can find."

**After Night 3** *(Maud explains the two sounds, which teaches the player to tell them apart)*

- **MAUD:** "There were two, sir. One like a dropped tray. One soft, like a sheet coming off a line. I only heard the soft one once, and I've not stopped hearing it."
- **JOSIE:** "Lamp stays up, love. In my house we've never run short of oil, only of gentlemen worth the trouble."
- **QUILL:** "Lambeth Street has turned Millbank loose. Miss Alsop swore her man breathed fire, and Millbank, to his credit, admitted the most he could breathe was gin."

**After Night 4** *(the church)*

- **LOWE:** "The register has him buried in March of 'thirty-two, Edmund. The sexton says the coffin was sealed. Sealed coffins are for fevers. He had no fever."
- **LOWE:** "I buried men at Badajoz and said the words over every one, and never once wondered if anyone was listening. Now I wonder if the words are what it cannot hear."

**After Night 4 or 5** *(Abel, who says little, says this to Vale alone)*

- **ABEL:** "Eight hundred lamps on my round. Seven hundred and ninety-one burn straight. The rest lean."
- **VALE:** "Lean which way?"
- **ABEL:** "Toward the chimneys, Inspector. I don't say it to anyone. I'm saying it to you."

**Between Nights 4 and 5** *(Linley, in the back room with Lord Fenwick)*

- **LINLEY:** "Soot in the lungs, which tells me he was breathing while he was up there. And here, on the brick. A hand. A child's, left, spread flat as if to push."
- **LINLEY:** "Put that in my report and I'm in Bedlam. Leave it out and I'm in hell. I find I prefer Bedlam, Edmund. The company's better."

**After Night 5** *(Pruitt, still shaking, will not sit)*

- **PRUITT:** "Sir, did I do right? On the common?"
- **VALE:** "I have never known, Constable."
- **PRUITT:** "My mother says a policeman is a man who walks toward the noise."
- **VALE:** "Your mother is right. She has not heard this noise."

**Any visit** *(Lydia at the window, Josie at her shoulder)*

- **JOSIE:** "She ate half a plate, Edmund. And she hummed. Is it a hymn?"
- **VALE:** "It's a street cry."
- **JOSIE:** "Whose street?"
- **VALE:** "I am beginning to think I know."

### Case file dialogue: the extra topics

These are the lines for the topic menus, the show-an-item beats and the notebook notes in the case files. Each is a clue, and most end on one dry notebook line.

**Night 1: Hobb, on the print** *(the gravel by the gate)*

- HOBB: "Soot, Edmund. A sweep's boy on a lark, and Gosling's lad, I'd put my pension on it."
- VALE: "On a wet path, at eleven at night?"
- HOBB: "Boys are wet."
- NOTEBOOK: Hobb has chosen a culprit who cannot answer back.

**Night 1: Maud, "Who else was in the house?"** *(her lamp is lit at noon)*

- MAUD: "Nobody, sir. The master and missus were at the Haymarket, and cook was at her sister's in Stepney."
- VALE: "Who drove them?"
- MAUD: "Mr. Dunn, the coachman, sir. He'd not tell a soul."
- NOTEBOOK: The house stood empty, and somebody knew it.

**Night 1: Mrs. Dobbs, "Who else was there?"** *(behind her washing)*

- MRS. DOBBS: "Gosling's cart, till noon. His boy left black feet all up my step."
- VALE: "And after noon?"
- MRS. DOBBS: "Rain till ten, Inspector. Nobody with soot on him came up this lane after, and I'd have heard."
- NOTEBOOK: A sooty man in the lane would have been heard. Nothing was.

**Night 1: the flowerbed** *(after the rain barrel)*

- NOTEBOOK: A deep dent in wet earth. No tread, no scrape. Hobb says coal, and there is no coal.

**Night 2: the silent clock and the blotter** *(Pell's back parlour and desk)*

- NOTEBOOK: Forty clocks tick and one does not. That is where a man hides things.
- NOTEBOOK: The blotter, read in a shaving glass: "Tolley ... in the flue ... I cannot stop hearing it."

**Night 2: Bright, shown the paint flake** *(the Bow Lane cab rank)*

- BRIGHT: "Black over grey over gold. Somebody had a crest scraped off that door and a painter in by lamplight, and he was in a hurry."
- VALE: "Do you know the crest?"
- BRIGHT: "I know where it wasn't. Put that away, sir, before anyone asks me what I think of it."
- NOTEBOOK: Thirty years driving the gentry. He says nothing. I cannot blame him.

**Night 3: the sexton** *(Lowe's vestry, his boy holding the lamp)*

- VALE: "The coffin for John Tolley. You carried it?"
- SEXTON: "Me and my lad, sir. Four streets and a grave."
- VALE: "Was it heavy?"
- SEXTON: "It rattled at the church gate, Inspector, and I've carried children who don't."
- VALE: "Who sealed it?"
- SEXTON: "A gentleman's man. Ten shillings, and no questions."
- NOTEBOOK: A box sealed by order, with no boy in it.

**Night 3: Nell, asked what Jack liked to eat** *(she puts the iron down for the first time)*

- VALE: "What did he like to eat, Mrs. Tolley?"
- NELL: "Potatoes out of the ash. He'd come in black to the elbow and eat them hot and burn his mouth and laugh."
- NELL: "Nobody asks that. They ask how he died."
- (The topic about the money opens.)
- VALE: "Did they pay you?"
- NELL: "Three guineas in brown paper. The coin went on the rent, and I kept the paper and don't know why."
- (She gives it to him. A small red leaping figure is pressed in the wax.)
- NOTEBOOK: Three guineas for a boy, in paper they sealed like a charity.

**Night 3: Wick, shown the cap** *(the back court, by the brazier)*

- WICK: "That's Jack's. Red patch, sewn crooked, his mam's doing. He wouldn't let her mend the peak. Said it was lucky torn."
- NOTEBOOK: Wick did not look at the cap while he talked about it.

**Night 3: the far stack** *(the attic window, after the glimpse)*

- NOTEBOOK: A groove in the mortar, a sweep's ring in the brick. A boy on a rope would leave both. He would also land loudly.

**After Night 3: Josie, on the drawings** *(the hub, if Vale found them)*

- JOSIE: "Forty behind the wardrobe, Edmund, the first dated the week after the common. The cap has a patch."
- VALE: "On the left."
- JOSIE: "On the left. How do you know?"
- VALE: "Nell Tolley's cap has it on the left."
- JOSIE: "Then she has seen it."
- VALE: "Lydia has not left the house."
- (Josie says nothing. At the door, Abel turns the lamp down a little.)

**Night 4: the cloakroom, for a coin** *(the cloakroom footman, not the one in the corridor)*

- VALE: "Half a crown, and you saw no bear."
- FOOTMAN: "There are a great many bears tonight, sir. It is not my place to count them."
- VALE: "Who keeps the trophy room?"
- FOOTMAN: "Mr. Crake keeps the keys, sir. He and two more come when he whistles, and they don't dance."
- NOTEBOOK: He gave me four sentences and watched the door through every one.

**Night 4: the Wager Book** *(the tally leaves, read by a patrol's clock)*

- NOTEBOOK: The tally runs back to September: points, hours, initials. A coachman's five shillings in the margin.
- (If Vale tears the 1832 leaf out.) NOTEBOOK: The leaf tore loud, and I have perhaps a minute.

**Night 4: the trophy wall** *(one thing goes in the coat)*

- NOTEBOOK: Ribbons, buttons, a boy's knee-pad tagged "The sweep, 1832", and Lydia's comb.
- VALE: "That is my sister's comb."
- NOTEBOOK: They kept her comb as they kept his pad. I can carry only one.
- (If he takes the pad.) NOTEBOOK: The pad is in my coat. Lydia's comb stays on the wall.
- (If he takes the comb.) NOTEBOOK: The comb is in my coat. The boy's pad stays on the wall.

**After Night 4: the hub, if Vale took the comb** *(Lydia at the window)*

- (Vale lays the comb on the sill. Lydia takes it without looking.)
- JOSIE: "That's hers, Edmund. Where was it?"
- VALE: "On a wall in Calder House, with the rest of what they took."
- (Lydia closes her hand on it and hums louder.)

**Night 5: Quill's desk** *(the Sentinel, after midnight)*

- QUILL: "Box nine, the Haymarket, the night Fenwick burned. Sir Rupert Harcourt, eleven witnesses and a cracked opera glass."
- VALE: "You were there."
- QUILL: "Next box along, Edmund. He yawned through the second act."
- NOTEBOOK: Harcourt wore the boots. He did not burn Fenwick. Someone else lit that flue.

**Night 5: Abel's round book** *(the hub, Abel alone in the corner)*

- VALE: "Show me which nine."
- ABEL: "Here, sir. By number, and by the night I first found it leaning."
- VALE: "You set them right."
- ABEL: "Every morning, sir. By evening they've leaned again."
- NOTEBOOK: Nine lamps, nine dates, and nothing joins them yet.

**Night 5: Harcourt, shown the boots** *(the ditch, after the pond)*

- VALE: "R.H. 3, Sir Rupert. They are stamped inside the cuff."
- HARCOURT: "Number three. Damn it, they're numbered."
- VALE: "Who ordered them?"
- HARCOURT: "Calder."
- VALE: "And Crake?"
- HARCOURT: "Hale's man. Quiet. He doesn't dance."

**Night 5: the gibbet** *(before the shape, and after)*

- NOTEBOOK: A new iron block on the arm, fresh grease. Rope scars in the bark.
- NOTEBOOK: Hauling a man up takes tackle and three men. The fog hid them better than it hid the work.

**Night 6: the station and Hobb's house** *(the records room, the kitchen, the drawer)*

- NOTEBOOK: Closed on Harcourt in Hobb's looped hand. Dated the morning before the pond was dragged.
- (Shown the copied desk book.) VALE: "You signed in at eight, Obadiah. Maud Pepper reached the station at noon."
- HOBB: "I wrote what I was given to write."
- (Without it.) HOBB: "Eight is when I always sign in, Edmund."
- (Shown the linen list.) HOBB: "Crake gave me that."
- VALE: "Who is Crake?"
- HOBB: "Calder's steward. He sends the envelopes, lights the fires and drags his left foot."
- NOTEBOOK: Twenty-four envelopes, one a quarter for six years. Beside each, a sum for Ruth's physician, to the shilling.
- NOTEBOOK: The surgeon's name is scratched out. A pencil laid flat lifts "J. Pell" from the dent.
- NOTEBOOK: The same left heel by the coal hole. A Sweetapple tin by the stack. Hobb did not light this fire.

**Night 6: Ruth's room** *(the headboard, the smoke on the stair)*

- NOTEBOOK: A chalk boy, one arm raised. Under him, in a child's hand: "The sooty boy sits with me when Papa is out. He coughs too."
- (If Vale reads it before lifting her.) NOTEBOOK: The smoke is on the stair, and I stood over a drawing.

**Night 7: the casting floor, by topic** *(before Pell's account of the boy)*

- VALE: "What did you write at the inquest?"
- PELL: "That a boy had died of a fall. A surgeon says it, and it is so."
- VALE: "What was in the coffin?"
- PELL: "Sawdust and stones, ten shillings to the sexton."
- (Shown the pencil rub.) VALE: "J. Pell. You signed the surgeon's line and scratched it out."
- PELL: "You found it. I hoped no one would."
- NOTEBOOK: His note, laid by the ledger and the blotter: same crossed seven, same dropped g. Pell's, not a trap.

**Night 7: the yard and the shelf** *(the cart, the unclaimed boots)*

- NOTEBOOK: Chalk on the tailboard: "C. Court 12". Forty gallons of spirit behind it.
- NOTEBOOK: G.D. 4, finished, never collected. This morning's Sentinel has a gentleman pulled from the river at Blackfriars.
- (If the nine lamps are pinned.) NOTEBOOK: Nine lamps in a line, Saffron Hill to Cutler's Court. The line ends at a locked house.

**Night 7: Saffron Hill, before dawn** *(plays before "Mrs. Tolley. I am going to bring him home.")*

- (If Vale kept the pad. He holds it out.) NELL: "Two loops and a half hitch. He'd pull the bow loose to show he was grown."
- NELL: "May I hold it?"
- (She holds it a long moment, and gives it back.)
- (If Vale kept the comb.) (Nell says nothing, and watches his hands.)
- NOTEBOOK: I have nothing of the boy's to put in her hands.

**Night 8: the hall, the stair and the library** *(before the hearth room)*

- NOTEBOOK: Slate boards back to 1829. The 1832 board: "Sweep's boy, flue or fall: 10 gns."
- NOTEBOOK: The newest board: "Won: R.H." It began as a bet, and Harcourt collected.
- (On the stair.) VALE: "Crake." (He runs.)
- NOTEBOOK: A left heel drags on the stair. A man who runs at his own name answers to it.
- NOTEBOOK: Small fingermarks climb the soot as far as the brick. Nothing above them.
- NOTEBOOK: A commission, a retainer, the deed to a house. All dated before Night 5. He priced me in the first week.

**Night 8: the hearth room, by topic** *(the Marquess does not turn. These play before "Who did that, Ambrose?" and the exchange above plays last, once.)*

- VALE: "What was the 1832 wager?"
- MARQUESS: "A game, Inspector. Boys were cheaper then."
- (Shown the ledger.) MARQUESS: "Pell was always sentimental."
- (Shown the Wager Book leaf.) MARQUESS: "A schoolboy's hand."
- (Shown the inquest file.) VALE: "Ten guineas, Ambrose. For a verdict."
- MARQUESS: "Your father's receipt, Inspector. Ten, as written."
- NOTEBOOK: He answered each paper with a sentence and denied none of them.
- (If "heel at Pell's + the gorse", "Hobb's yard + the gorse" and "gibbet arm + the coach" are all pinned, before "Who did that, Ambrose?".) VALE: "Crake's heel on your stair. Crake's tin in Hobb's yard, and your tackle on the gibbet."

**Night 8: the sack** *(Vale holds it against the cap from Night 3, or cannot)*

- NOTEBOOK: "J.T." in red cross-stitch, the cap band's crooked hand. It is the boy's.
- (If the cap was never compared.) NOTEBOOK: I have only the Marquess's word that it is the boy's. It is not worth much.
