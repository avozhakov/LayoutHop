# LayoutHop

![LayoutHop app icon](Artwork/AppIcon.png)

LayoutHop is a macOS menu bar utility that switches keyboard layouts with a single tap of Fn/🌐. You can assign a different key or key combination. It runs in the menu bar without a Dock icon.

## Build and install

You need macOS 13 or later and the Xcode Command Line Tools (`xcode-select --install`). Clone this repository and run the following command from its root. The script builds a locally signed app for both Apple Silicon and Intel.

```sh
bash build.sh
```

Move `build/LayoutHop.app` to `/Applications` and open it. Quit the running copy before updating. macOS may ask you to grant permission again after a rebuild.

## Set up the shortcut

1. Add at least two input sources under **System Settings → Keyboard → Text Input**.
2. Click the keyboard icon in the menu bar and choose **Enable Input Monitoring…**. Enable LayoutHop under **System Settings → Privacy & Security → Input Monitoring**. If macOS asks you to quit and reopen the app, follow the prompt.
3. To use a single tap of Fn/🌐, open **System Settings → Keyboard** and set **Press Fn key to** or **Press Globe key to** to **Do Nothing**. Press and release Fn to switch to the next enabled input source.

To choose a different shortcut, select **Settings… → Record**. You can record a single key, a single modifier, or a combination such as `⌥ + Space` or `⌃ + ⇧`. Shortcuts made up entirely of modifier keys trigger when you release them. For shortcuts that use an ordinary key, choose **Enable Global Shortcut…** if macOS needs additional permission to keep that key from reaching the active app.

macOS handles Caps Lock and media keys. Secure input can temporarily suspend the global shortcut. LayoutHop runs locally and saves your shortcut and menu bar icon preference.

## Hide the menu bar icon

Choose **Hide Menu Bar Icon** in the LayoutHop menu. The shortcut keeps working in the background. To open settings while the icon is hidden, open LayoutHop from Finder again while the app is running. Use **Show Menu Bar Icon** to restore it.

## Project structure

- `Sources/` contains the app, keyboard event handling, and input source switching.
- `Artwork/` contains the icon generator and preview.
- `build.sh` builds and signs the app bundle.
