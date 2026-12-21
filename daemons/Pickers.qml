import QtQuick
import Quickshell
import Caelestia.Config
import Caelestia.Models
import Caelestia.State
import qs.components.misc
import qs.services
import qs.modules.launcher.services

// Fork addition: replaces the CLI's fuzzel menus. `caelestia emoji pick`,
// `caelestia clipboard pick` and `caelestia clipboard delete` call these over
// quickshell IPC (target "picker") and fall back to fuzzel if they don't get "ok".
Scope {
    id: root

    function open(mode: string): string {
        if (Hypr.hasFullscreenWindow(Hypr.focusedMonitor))
            return "fullscreen";

        const screenState = ShellState.forActive();
        if (!screenState)
            return "no-screen"; // no focused monitor known (e.g. not running under Hyprland)
        Picker.request(screenState, `${GlobalConfig.launcher.actionPrefix}${mode} `);
        screenState.launcher = true;
        return "ok";
    }

    // Load the emoji list in the background at startup so the picker is instant
    Component.onCompleted: EmojiIndex.load()

    // Hyprland global shortcuts (caelestia:emoji etc.): no process spawn, so
    // these open instantly. The IPC handler below is for the CLI.
    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "emoji"
        description: "Open the emoji and Unicode picker"
        onPressed: root.open("emoji")
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "clipboard"
        description: "Open the clipboard history picker"
        onPressed: {
            Clipboard.deleteMode = false;
            Clipboard.refresh();
            root.open("clipboard");
        }
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "clipboardDelete"
        description: "Open the clipboard history picker in delete mode"
        onPressed: {
            Clipboard.deleteMode = true;
            Clipboard.refresh();
            root.open("clipboard");
        }
    }

    InternalIpc.Handler {
        function emoji(): string {
            return root.open("emoji");
        }

        function clipboard(): string {
            Clipboard.deleteMode = false;
            Clipboard.refresh();
            return root.open("clipboard");
        }

        function clipboardDelete(): string {
            Clipboard.deleteMode = true;
            Clipboard.refresh();
            return root.open("clipboard");
        }

        target: "picker"
    }
}
