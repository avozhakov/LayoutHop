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
2. Click the keyboard icon in the menu bar and choose **Enable Global Shortcut…**. Grant LayoutHop the requested permission under **Privacy & Security**, then reopen its menu.
3. To use a single tap of Fn/🌐, open **System Settings → Keyboard** and set **Press Fn key to** or **Press Globe key to** to **Do Nothing**. Press and release Fn to switch to the next enabled input source.

To choose a different shortcut, select **Set Shortcut… → Record**. You can record a single key, a single modifier, or a combination such as `⌥ + Space` or `⌃ + ⇧`. Shortcuts made up entirely of modifier keys trigger when you release them.

macOS handles Caps Lock and media keys. Secure input can temporarily suspend the global shortcut. LayoutHop runs locally and stores only your chosen shortcut.

## Project structure

- `Sources/` contains the app, keyboard event handling, and input source switching.
- `Artwork/` contains the icon generator and preview.
- `build.sh` builds and signs the app bundle.
