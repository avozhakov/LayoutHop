# LayoutHop

![LayoutHop app icon](Artwork/AppIcon.png)

LayoutHop is a macOS menu bar utility that switches keyboard layouts with a single tap of Fn/🌐. You can assign a different key or key combination. It runs in the menu bar without a Dock icon.

## Build and install

You need macOS 13 or later and the Xcode Command Line Tools (`xcode-select --install`). Clone this repository and run the following command from its root. The script builds a locally signed app for both Apple Silicon and Intel.

```sh
bash build.sh
```

Move `build/LayoutHop.app` to `/Applications` and open it. Quit the running copy before updating.

By default the app gets an ad-hoc signature, which changes with every build. macOS then stops recognizing the permission you granted earlier: LayoutHop still looks enabled in **Privacy & Security**, but the shortcut does not work. Remove LayoutHop from the list with **−** and grant the permission again. To keep permissions across rebuilds, create a code signing certificate once in **Keychain Access → Certificate Assistant → Create a Certificate…** (type **Code Signing**) and build with its name:

```sh
SIGN_IDENTITY="LayoutHop Local" bash build.sh
```

## Set up the shortcut

1. Add at least two input sources under **System Settings → Keyboard → Text Input**.
2. Click the keyboard icon in the menu bar and choose **Enable Input Monitoring…**. Enable LayoutHop under **System Settings → Privacy & Security → Input Monitoring**. If macOS asks you to quit and reopen the app, follow the prompt.
3. To use a single tap of Fn/🌐, open **System Settings → Keyboard** and set **Press Fn key to** or **Press Globe key to** to **Do Nothing**. Press and release Fn to switch to the next enabled input source.

To choose a different shortcut, select **Settings… → Record**. You can record a single key, a single modifier, or a combination such as `⌥ + Space` or `⌃ + ⇧`. Shortcuts made up entirely of modifier keys trigger when you release them. For shortcuts that use an ordinary key, choose **Enable Global Shortcut…** and enable LayoutHop under **Privacy & Security → Accessibility**.

| Shortcut | Permission | Why |
| --- | --- | --- |
| Modifiers only, such as Fn/🌐 or Right ⌘ | Input Monitoring | LayoutHop only observes modifier presses and lets them through. |
| Includes an ordinary key, such as `⌥ + Space` | Accessibility | LayoutHop must keep the key from reaching the active app, which Input Monitoring does not allow. |

An Accessibility grant also works for modifier-only shortcuts. LayoutHop checks for the permission every few seconds until it is granted, so you do not need to restart the app.

macOS handles Caps Lock and media keys. Secure input can temporarily suspend the global shortcut. LayoutHop runs locally and saves only your shortcut.

## Hide the menu bar icon

macOS controls whether the icon is shown. On macOS 26 or later, turn off LayoutHop under **System Settings → Menu Bar → Allow in the Menu Bar**, then quit and reopen LayoutHop: macOS applies this switch only when the app starts. The shortcut keeps working in the background. To open settings while the icon is hidden, open LayoutHop from Finder again while the app is running.

## Project structure

- `Sources/` contains the app, keyboard event handling, and input source switching.
- `Artwork/` contains the icon generator and preview.
- `build.sh` builds and signs the app bundle.
