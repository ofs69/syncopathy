# Getting started
  - Select **Open files** or drag files onto the player. Choose one video or audio file and, optionally, one `.funscript`. You can open both together in either order.
  - If you open a script first, **Waiting for media** means it will attach to the first media file you open. The player does not search for matching scripts.
  - Opening new media by itself clears the previous script. To replace just the script, open it while the intended media is loaded.
  - Use the arrow next to **Open files** to check filenames and manage the current files. **Unload script** keeps the media open. **Close media** clears both files.
  - Press **Ctrl+O** to open files or **Space** to play or pause. You can change these shortcuts in Settings.
  - Plain `.funscript` files are supported. Script tokens are unsupported.
  - You can also launch Syncopathy with media and script paths, for example `syncopathy "My video.mp4" "My video.funscript"`. Providing a path starts Simple Mode automatically.

# Video Players
  - Syncopathy has two video player modes: embedded and external.
  - External mode is the default. It opens `mpv` in a separate window that you can move freely.
  - Embedded mode shows the `mpv` video inside the `Video Player` tab instead of opening a separate window.

# Connecting your device
  - Choose one of four device backends.
  - If you use The Handy, choose Handy HSP (Bluetooth or Web).
    - Use exclusive Bluetooth mode (pulsing blue LED 🔵) or exclusive Wi-Fi mode (constant magenta LED 🟣).
    - Do not use hybrid mode, which alternates between blue 🔵 and magenta 🟣.
  - The Handy HDSP backend is similar to using The Handy with Buttplug, except it does not require Intiface.
  - For other devices, use Buttplug Stroker.
    - This requires Intiface, and your device must be connected through it.