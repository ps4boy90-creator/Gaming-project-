# Game Voice Changer

A Windows app that changes your voice while you talk, in any online game or voice chat. Pick one of six
built-in female voices, or upload a recording of someone and sound like them.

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

## Add someone's voice

Press **Add a voice from a recording**, or drop a file on the window. MP3, WAV, M4A and most video files work.
Use 8 to 25 seconds of one person talking, without music or noise. Only add people who agreed to it.
The first time, the app downloads a 353 MB model that analyses voices.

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

`gvc/engine.py` is the streaming converter, `gvc/live.py` connects it to sound devices, `gvc/ui.py` is the
window. The GitHub workflow builds the installer and tests the installed app on Windows with live sound.
Licences are in `THIRD_PARTY.md`.
