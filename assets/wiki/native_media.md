# Getting Started
  - Add a media library path under `Settings` -> `Media Library Paths` -> `Add Media Path`.
  - Click `Refresh` in the top-right corner of the `Media` tab to scan the path recursively for media and `.funscript` files.
  - Connect your device and play videos from the media library.
  - To skip media library management, start the application with `-s` or `--simple`.

# Video Players
  - Syncopathy has two video player modes: embedded and external.
  - External mode is the default. It opens `mpv` in a separate window that you can move freely.
  - Embedded mode shows the `mpv` video inside the `Video Player` tab instead of opening a separate window.

# Manual control
  - Use the hand icon next to the play button to move the device yourself. The video keeps playing, and the device carries on from where it is.
  - Taking over from a playing script keeps its speed. If the device was standing still, it waits until you press **Start**.
  - Set the speed and depth in the panel beside the video. The **Manual** tab has the same controls and more: how evenly the strokes go up and down, rests at either end, and how far all of this varies from stroke to stroke.
  - Save your settings as presets in the **Manual** tab. Switch between them there, in the panel beside the video, or with **Q** and **E**.
  - Tap the script icon beside it to switch back at any time, or tap the green hand icon in the top bar. The device rejoins the video at its current position.
  - The funscript graph shows your strokes while you are in control, even without a script. The fainter part is what comes next with the current settings.
  - Press **M** to switch, **S** to start or pause, **Up** and **Down** for speed, and **Left** and **Right** to move the depth. You can change these shortcuts in Settings.
  - The keys work while the Syncopathy window has the focus. With the external player, click back into Syncopathy first.
  - Without a device, the strokes only show in the graph. A device that you connect meanwhile stands still until you press **Start**.
  - Without a video, select **Control manually** on the empty player.
  - The device never starts by itself after it reconnects or after a restart.

# Connecting your device
  - Choose one of four device backends.
  - If you use The Handy, choose Handy HSP (Bluetooth or Web).
    - Use exclusive Bluetooth mode (pulsing blue LED 🔵) or exclusive Wi-Fi mode (constant magenta LED 🟣).
    - Do not use hybrid mode, which alternates between blue 🔵 and magenta 🟣.
  - The Handy HDSP backend is similar to using The Handy with Buttplug, except it does not require Intiface.
  - For other devices, use Buttplug Stroker.
    - This requires Intiface, and your device must be connected through it.
