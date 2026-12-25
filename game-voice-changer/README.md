# Game Voice Changer

A Windows app that changes your voice while you talk, in any online game or voice chat. Pick one of six
built-in female voices, or upload a recording of someone: the app trains itself on that voice, and you sound
like them live.

Everything runs on your PC. Your voice is never sent anywhere.

## Set it up (once)

1. Open the repository's **Actions** page, choose the newest green **Game Voice Changer (Windows)** run, and
   download **GameVoiceChangerSetup** at the bottom. You need to be signed in to GitHub.
2. Unzip it and run `GameVoiceChangerSetup.exe`. The app is not code-signed, so Windows may show a blue
   "Windows protected your PC" box: choose **More info**, then **Run anyway**.
3. In the app, press **Install VB-CABLE**, then **Install Driver**, and restart your PC. This adds the virtual
   microphone that games listen to.

## Play

1. Put on headphones. With speakers, the game's sound gets into your microphone and is converted too.
2. Pick a voice and press **Turn on**.
3. Start your game. While the app is on, it is the Windows default microphone, so games set to "default" use it.
   If a game or Discord has its own microphone setting, choose **CABLE Output** there.

**Ctrl + Alt + V** switches between the changed voice and your real voice, even inside a game.

If you use push-to-talk, keep holding the key for about half a second after you finish. The changed voice
arrives 0.35 to 0.5 seconds after you speak, and letting go early cuts off the end.

## Upload someone's voice

Press **Upload a voice**, or drop files on the window. MP3, WAV, M4A and most video files work, and you can pick
several recordings of the same person at once. Avoid music and noise. If other people talk in the recording too, the
app keeps the one who talks most. Only add people who agreed to it. The first time, the app downloads a 353 MB model
that analyses voices.

You can use the voice right away. If there are at least 30 seconds of talking, training then starts by itself and makes
it closer; the bar under the voice's name shows how far it is. More talking gives a closer voice: 5 minutes is best.
Press **+** next to a voice to add more recordings of that person later. When it is done, the app switches to the trained voice, also if you are talking at that moment.

- Training pauses while the voice changer is on, so your game keeps its processor time. Leave the app open and turned
  off for a while after uploading.
- You can close the app. Training continues where it stopped the next time you open it.
- The app checks the result with several test speakers. If the trained version is not clearly closer, it keeps the
  first impression.

## With an NVIDIA graphics card

If your PC has an NVIDIA card with 6 GB of memory or more, the app offers a one-time setup: a 2.8 GB download, with about
9 GB of free disk space needed while it installs. From then on every uploaded voice is trained on the card with a larger
model (RVC v2). Compared with the light version, words come out clearer and the voice keeps its full sound range. Voices you
uploaded before are trained again by themselves.

- Upload at least a minute of clean talking; 5 to 10 minutes is best. Good recordings matter more than long ones.
- Training stops and frees the card's memory when you turn the voice changer on, and continues when you turn it off.
- While you play, the card works on your voice about ten times a second. If that costs too many frames, set **Speed** to
  Closest match, which needs the card less often.
- If a game leaves no room on the card, the app carries on with the light version of the voice.

## If something is off

| Problem | Try |
|---|---|
| Voice is not high enough | Move **Voice pitch** right. The voice then matches the recording a little less |
| Keyboard or fan noise comes through as odd sounds | Move **Ignore noise below** right |
| Quiet words get cut off | Move **Ignore noise below** left |
| Too much delay | Set **Speed** to Fastest |
| Voice breaks up while a game runs | Set **Speed** to Balanced or Closest match, which need less processor time, or cap the game's frame rate |
| Game does not hear you | Choose **CABLE Output** as the microphone in the game's audio settings |

The app makes a normal Windows microphone and does not touch the game, its files or its memory.

## For developers

```
python -m pip install -r requirements-build.txt
python tools/prepare_models.py --out models
python -m pytest
python main.py
```

`gvc/training.py` trains the converter on one voice (`python main.py --train VOICE_FOLDER`),
`gvc/rvc.py`, `gvc/rvc_training.py` and `gvc/rvc_live.py` are the graphics-card voices, `gvc/gpu.py` sets the card up,
`gvc/engine.py` is the streaming converter, `gvc/live.py` connects it to sound devices, `gvc/ui.py` is the
window. The GitHub workflow builds the installer and tests the installed app on Windows with live sound.
Licences are in `THIRD_PARTY.md`.
