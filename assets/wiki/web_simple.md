# Getting started
  - Select **Open files** or drag files onto the player. Choose one video or audio file and, optionally, one `.funscript`. You can open both together in either order.
  - If you open a script first, **Waiting for media** means it will attach to the first media file you open. The player does not search for matching scripts.
  - Opening new media by itself clears the previous script. To replace just the script, open it while the intended media is loaded.
  - Use the arrow next to **Open files** to check filenames and manage the current files. **Unload script** keeps the media open. **Close media** clears both files.
  - Press **Ctrl+O** to open files or **Space** to play or pause. You can change these shortcuts in Settings.
  - Plain `.funscript` files are supported. Script tokens are unsupported.

# In the browser
  - **Expand video** hides the navigation. Press Escape to return. **Browser fullscreen** in the top bar toggles the browser window itself.
  - Keep the tab visible for reliable synchronization. Background tabs can interrupt timing.
  - If your browser reserves a keyboard shortcut, use **Open files** or change the shortcut in Settings.
  - Playback uses the browser’s built-in player. If a format will not play, try the desktop app from **Settings → Web version**. The media library is available on desktop.
  - Settings are saved in this browser when storage is available. If storage is blocked, they last only until you reload or close the tab. Reopen your files after a reload.

# Manual control
  - Use the hand icon next to the play button to move the device yourself. The video keeps playing, and the device carries on from where it is.
  - Taking over from a playing script keeps its speed. If the device was standing still, it waits until you press **Start**.
  - Set the speed and depth in the panel beside the video. The **Manual** tab has the same controls and more: how evenly the strokes go up and down, rests at either end, and how far all of this varies from stroke to stroke.
  - Save your settings as presets in the **Manual** tab. Switch between them there, in the panel beside the video, or with **Q** and **E**.
  - Tap the script icon beside it to switch back at any time, or tap the green hand icon in the top bar. The device rejoins the video at its current position.
  - The funscript graph shows your strokes while you are in control, even without a script. The fainter part is what comes next with the current settings.
  - Press **M** to switch, **S** to start or pause, **Up** and **Down** for speed, and **Left** and **Right** to move the depth. You can change these shortcuts in Settings.
  - Without a device, the strokes only show in the graph. A device that you connect meanwhile stands still until you press **Start**.
  - Without a video, select **Control manually** on the empty player.
  - The device never starts by itself after it reconnects or after a restart.

# Connecting your device
  - Select a connection under **Settings → Player Backend**. You can play media without connecting a device.
  - **Handy HSP Bluetooth** and **Handy HDSP** require Web Bluetooth and compatible hardware. Try Chrome or Edge. Use exclusive Bluetooth mode, tap **Connect** and choose the device in the browser prompt. If the connection drops, tap **Connect** again.
  - **Handy HSP Web** uses Wi-Fi and requires a connection key. The Handy API receives the key and script movement data. The media file stays on your device. The key is saved in this browser when storage is available. Clear the field to forget it.
  - For other devices, choose **Buttplug Stroker** and connect your device through Intiface.
